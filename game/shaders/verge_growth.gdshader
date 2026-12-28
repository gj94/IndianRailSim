shader_type spatial;
render_mode cull_disabled, diffuse_burley, alpha_to_coverage;
// What stands out of the carpet beside the line (docs/ground-as-it-is.md, game/verge_growth.gd): a
// handful of cards a plant, each showing one whole plant of the picture (4 x 4 cells,
// tools/blender/scenery_carpet.py). INSTANCE_CUSTOM: r the cell (+ 16: it hangs from its top, a
// creeper over a wall or up a trunk), g a seed, b 0 creepers .. .5 grass .. 1 straw, a the second cell.
// Its colour is the carpet's at that place (carpet.gdshaderinc), and with the distance it shrinks into it.
// The plant lights as one mass with its leaves' own relief, sways a little in the wind, and
// darkens and glosses in the rain (land_plant.gdshaderinc).
uniform sampler2D sprigs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D sprigs_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D macro_noise : filter_linear, repeat_enable;
global uniform vec4 weather_wind;
#include "res://game/shaders/carpet.gdshaderinc"
#include "res://game/shaders/land_plant.gdshaderinc"
#include "res://game/shaders/verge_ground.gdshaderinc"
#include "res://game/shaders/land_wet.gdshaderinc"
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc" // agent motion (docs/world-motion.md): nothing unless the material opts in
const vec2 FADE = vec2(38.0, 98.0); // plants go one after another between these (m)
// The empty part over each plant in its picture: the card ends there. Two thirds of a creeper's card are
// air, and air costs as much to draw as leaves.
const float AIR[16] = float[](.605, .48, .23, .48, .105, .105, .605, .105, .48, .605, .355, .23, .23, .23, .0, .105);
varying vec3 tint;
varying float dry;
varying vec2 plant_wet;
varying float foot;
void vertex() {
 float code = INSTANCE_CUSTOM.r;
 float hanging = step(15.5, code);
 float seed = INSTANCE_CUSTOM.g;
 // Every third card or so shows the plant's other view, some mirrored.
 float cell = fract(seed * 5.7 + UV2.x * .381) > .62 ? INSTANCE_CUSTOM.a : mod(code, 16.0);
 vec2 uv = UV;
 float cut = (1.0 - uv.y) * AIR[int(cell + .5)];
 vec3 outward = vec3(TANGENT.z, 0.0, -TANGENT.x);
 VERTEX -= (vec3(0.0, cos(UV2.y), 0.0) + outward * sin(UV2.y)) * cut;
 NORMAL = normalize(normalize(vec3(VERTEX.x, VERTEX.y * .9 + .15, VERTEX.z)) + (outward * cos(UV2.y) - vec3(0.0, sin(UV2.y), 0.0)) * .35 + vec3(0.0, .35, 0.0));
 uv.y += cut;
 if (fract(seed * 5.3 + UV2.x * .53) > .5) uv.x = 1.0 - uv.x;
 foot = 1.0 - uv.y; // 0 at the foot, 1 at the card's top
 UV = (vec2(mod(cell, 4.0), floor(cell / 4.0)) + mix(vec2(.004), vec2(.996), uv)) * .25;
 vec3 o = MODEL_MATRIX[3].xyz;
 vec3 t = carpet_tone(carpet_broad(macro_noise, o.xz), carpet_patches(macro_noise, o.xz), carpet_age(macro_noise, o.xz));
 // Each plant a little its own.
 t *= mix(vec3(.90, 1.0, 1.02), vec3(1.10, 1.02, .84), fract(seed * 3.71)) * mix(.84, 1.14, fract(seed * 11.3));
 tint = t;
 dry = INSTANCE_CUSTOM.b;
 // Smaller and smaller into the carpet, each at its own distance.
 float eye = distance(o, CAMERA_POSITION_WORLD);
 float from = mix(FADE.x, FADE.y - 22.0, fract(seed * 7.7));
 VERTEX *= 1.0 - smoothstep(from, from + 22.0, eye);
 vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
 plant_wet = land_plant_wet(p);
 // Where water stands beside the line (verge_carpet.gdshader) the plant's foot is under it by the
 // depth: the water cuts it there, stems and grass stand out, creeping leaves go under. (On top of the
 // water they floated like rafts.)
 if (land_weather_on() && hanging < .5 && eye < 100.0) {
  vec4 gw = land_water(o.xz);
  if (gw.z > .05) {
   vec2 map_xz = o.xz + weather_water.zw;
   float hollow = verge_noise(map_xz, 58.0, 11) * .7 + verge_noise(map_xz, 17.0, 12) * .3;
   float low = land_verge_gather(carpet_broad(macro_noise, o.xz), hollow, 0.0, weather_land_raw(o.xz).x);
   VERTEX.y -= max(land_pool_depth(land_puddle_level(o.xz, low), gw.z), 0.0) / max(length(MODEL_MATRIX[1].xyz), .01);
  }
 }
 // Wind: the tops move, the feet stay; a breeze always, more in a gale.
 float ph = dot(weather_wind, weather_wind) == 0.0 ? TIME : weather_wind.w;
 float speed = length(weather_wind.xy);
 float free = mix(foot, 1.0 - foot, hanging);
 float sway = free * free * (1.0 + 1.8 * smoothstep(2.5, 11.0, speed)) * (1.0 - hanging * .8);
 vec3 push = vec3(sin(p.x * .9 + p.z * .7 + ph * 1.3), 0.0, cos(p.x * .6 + p.z * .9 + ph * 1.1)) * .035 * sway;
 if (speed > .05) push += vec3(weather_wind.x, 0.0, weather_wind.y) / speed * min(speed * .012, .14) * sway;
 if (world_motion > 0.0) {
  // Wind fronts running along the verge and the train's slipstream (docs/world-motion.md).
  float wm_k = free * free * (1.0 - hanging * .85) * wm_near(p, CAMERA_POSITION_WORLD, 70.0, 110.0);
  if (wm_k > 0.0) push += wm_wave(p, .11 * wm_k) + wm_slipstream(p, .30 * free * (1.0 - hanging * .85));
 }
 mat3 m = mat3(MODEL_MATRIX);
 VERTEX += (transpose(m) * push) / vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2]));
}
void fragment() {
 vec4 c = texture(sprigs, UV);
 // Keep the cover as the mip levels average leaves with air: coverage scaled up with the
 // level, so distant plants neither thin out nor shimmer away.
 vec2 texel = UV * vec2(textureSize(sprigs, 0));
 float lod = max(0.0, .5 * log2(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel)))));
 ALPHA = clamp(c.a * (1.0 + .20 * min(lod, 5.0)), 0.0, 1.0);
 ALPHA_SCISSOR_THRESHOLD = .34;
 ALPHA_ANTIALIASING_EDGE = .22;
 ALPHA_TEXTURE_COORDINATE = texel;
 vec3 col = carpet_dry(c.rgb, dry) * tint * mix(1.18, .84, smoothstep(.55, .95, dry));
 ALBEDO = col;
 // Out of the plant's middle, on both faces alike, with the leaves' own relief.
 vec3 mass = normalize(NORMAL) * (FRONT_FACING ? 1.0 : -1.0);
 // (Small in the distance its leaves are smaller than a pixel: their relief is even, and not read.)
 float relief = .65 * (1.0 - smoothstep(1.8, 3.0, lod));
 if (relief > 0.0) {
  vec3 n = textureGrad(sprigs_n, UV, dFdx(UV), dFdy(UV)).xyz * 2.0 - 1.0;
  mass += (TANGENT * n.x + BINORMAL * n.y) * relief;
 }
 NORMAL = normalize(mass);
 ROUGHNESS = .78;
 SPECULAR = .25;
 // Light through the leaves in the sun; the foot stands in the growth's own shade.
 BACKLIGHT = col * .22 * smoothstep(.0, .5, foot);
 AO = mix(.5, 1.0, smoothstep(.0, .5, foot));
 AO_LIGHT_AFFECT = .3;
 if (plant_wet.x > 0.0) {
  ALBEDO = land_leaf_albedo(ALBEDO, plant_wet.x);
  ROUGHNESS = land_leaf_roughness(ROUGHNESS, plant_wet.x);
  SPECULAR = land_leaf_specular(SPECULAR, plant_wet.x);
 }
}
