shader_type spatial;
render_mode cull_disabled, diffuse_burley, alpha_to_coverage;
// The verge's clump cards (agent verge, docs/verge-scenery.md, game/verge_growth.gd): three
// crossed cards a clump showing one cell of the painted atlas (tools/blender/scenery_verge.py).
// INSTANCE_CUSTOM: r the atlas cell ((cell + .5) / 8; + 1 hangs it upside down: a creeper
// sheet over a wall or up a trunk), g a tint seed, b wetness of the place,
// a dryness. The cards light as one mass (normals out of the clump's middle), sway a little
// in the wind, and darken and gloss in the rain (land_plant.gdshaderinc).
uniform sampler2D verge_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
global uniform vec4 weather_wind;
#include "res://game/shaders/land_plant.gdshaderinc"
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc" // agent motion (docs/world-motion.md): nothing unless the material opts in
varying vec3 mass_normal;
varying vec3 tint;
varying vec2 plant_wet;
varying float foot;
varying float hanging;
void vertex() {
 float code = INSTANCE_CUSTOM.r * 8.0;
 hanging = step(8.0, code);
 float cell = floor(mod(code, 8.0));
 vec2 at = vec2(mod(cell, 2.0), floor(cell / 2.0));
 // Each card its own part of the painting, some mirrored, so neighbours never repeat.
 float pick = fract(INSTANCE_CUSTOM.g * 13.7 + UV2.x * .371);
 vec2 uv = UV;
 if (fract(INSTANCE_CUSTOM.g * 5.3 + UV2.x * .53) > .5) uv.x = 1.0 - uv.x;
 uv.x = uv.x * .72 + pick * .28;
 foot = 1.0 - uv.y; // 0 at the foot, 1 at the card's top
 if (hanging > .5) uv.y = 1.0 - uv.y;
 uv = clamp(uv, vec2(.003, .004), vec2(.997, .996));
 UV = (at + uv) * vec2(.5, .25);
 // Tint: each clump its own shade; deeper and bluer in the wet, yellowing where dry.
 float seed = INSTANCE_CUSTOM.g;
 // Each clump its own hue (towards blue-green or towards yellow-brown) and value (+-20 %).
 vec3 t = mix(vec3(.82, 1.0, 1.0), vec3(1.1, 1.0, .78), fract(seed * 3.71) * fract(seed * 3.71)) * mix(.8, 1.2, fract(seed * 11.3));
 t *= mix(vec3(1.0), vec3(.86, .98, .86), smoothstep(.55, .8, INSTANCE_CUSTOM.b));
 t *= mix(vec3(1.0), vec3(1.08, 1.02, .86), smoothstep(.5, .85, INSTANCE_CUSTOM.a) * .7);
 tint = t;
 vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
 plant_wet = land_plant_wet(p);
 // Wind: the tops move, the feet stay; a breeze always, more in a gale.
 float ph = dot(weather_wind, weather_wind) == 0.0 ? TIME : weather_wind.w;
 float speed = length(weather_wind.xy);
 float sway = foot * foot * (1.0 + 1.8 * smoothstep(2.5, 11.0, speed)) * (1.0 - hanging * .8);
 vec3 push = vec3(sin(p.x * .9 + p.z * .7 + ph * 1.3), 0.0, cos(p.x * .6 + p.z * .9 + ph * 1.1)) * .035 * sway;
 if (speed > .05) push += vec3(weather_wind.x, 0.0, weather_wind.y) / speed * min(speed * .012, .14) * sway;
 if (world_motion > 0.0) {
  // Wind fronts running along the verge and the train's slipstream (docs/world-motion.md).
  float wm_k = foot * foot * (1.0 - hanging * .85) * wm_near(p, CAMERA_POSITION_WORLD, 70.0, 110.0);
  if (wm_k > 0.0) push += wm_wave(p, .11 * wm_k) + wm_slipstream(p, .30 * foot * (1.0 - hanging * .85));
 }
 mat3 m = mat3(MODEL_MATRIX);
 VERTEX += (transpose(m) * push) / vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2]));
 mass_normal = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
}
void fragment() {
 vec4 c = texture(verge_atlas, UV);
 // Keep the cover as the mip levels average blades with air: coverage scaled up with the
 // level, so distant clumps neither thin out nor shimmer away.
 vec2 texel = UV * vec2(textureSize(verge_atlas, 0));
 float lod = max(0.0, .5 * log2(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel)))));
 ALPHA = clamp(c.a * (1.0 + .14 * min(lod, 4.0)), 0.0, 1.0);
 ALPHA_SCISSOR_THRESHOLD = .34;
 ALPHA_ANTIALIASING_EDGE = .22;
 ALPHA_TEXTURE_COORDINATE = texel;
 // Graded to sit with the trees and the ground (albedo about .1): duller and darker than
 // the painting, darker inside the mass (where the coarse mip is solid) and at the foot.
 vec3 col = c.rgb * tint;
 col = mix(vec3(dot(col, vec3(.299, .587, .114))), col, .8) * .85;
 float dense = textureLod(verge_atlas, UV, lod + 3.0).a;
 col *= mix(1.0, .8, smoothstep(.5, .95, dense)) * vec3(.9, 1.0, .97);
 ALBEDO = col;
 // One mass, not cards: the normal leans out of the clump's middle (both faces alike).
 NORMAL = normalize(mass_normal);
 ROUGHNESS = .86;
 SPECULAR = .2;
 // Light through the blades and leaves in the sun; the foot is in the clump's own shade.
 BACKLIGHT = ALBEDO * .10 * smoothstep(.2, .7, foot);
 AO = mix(.4, 1.0, smoothstep(.0, .6, foot));
 AO_LIGHT_AFFECT = .6;
 if (plant_wet.x > 0.0) {
  ALBEDO = land_leaf_albedo(ALBEDO, plant_wet.x);
  ROUGHNESS = land_leaf_roughness(ROUGHNESS, plant_wet.x);
  SPECULAR = land_leaf_specular(SPECULAR, plant_wet.x);
 }
}
