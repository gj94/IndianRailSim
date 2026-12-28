shader_type spatial;
render_mode cull_disabled, diffuse_burley, alpha_to_coverage;
// Rice standing in rows on the field (docs/ground-as-it-is.md "Paddy", game/paddy_rice.gd): one instance is
// 2 m square, eight rows a quarter of a metre apart, each of tufts of many blades.
// INSTANCE_CUSTOM: r the crop's stage, g the plot's seed, b a seed of its own.
// UV2: x the row (0..7), y a seed of the tuft.
uniform sampler2D sprigs : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D macro_noise : filter_linear, repeat_enable;
global uniform vec4 weather_wind; // x, z m/s, gust, phase
#include "res://game/shaders/paddy_crop.gdshaderinc"
#include "res://game/shaders/land_plant.gdshaderinc"
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc" // nothing unless the material opts in
varying vec3 crop;
varying float foot;
varying float ripe;
varying vec2 plant_wet;
void vertex() {
 vec3 o = MODEL_MATRIX[3].xyz;
 float eye = distance(o, CAMERA_POSITION_WORLD);
 float seed = fract(INSTANCE_CUSTOM.b + UV2.y);
 // Every second row goes between 38 and 62 m, the rest into the field between 95 and 140 m.
 float from = mod(UV2.x, 2.0) > .5 ? mix(38.0, 50.0, seed) : mix(95.0, 125.0, seed);
 float keep = 1.0 - smoothstep(from, from + 14.0, eye);
 float stage = INSTANCE_CUSTOM.r;
 vec2 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
 float broad = textureLod(macro_noise, at / 9.481481, 0.0).r;
 float fine = textureLod(macro_noise, at / 3.2, 0.0).r;
 foot = VERTEX.y;
 float high = mix(.26, .78, smoothstep(.07, .42, stage)) * mix(1.0, .90, smoothstep(.72, .90, stage));
 VERTEX.y *= high * mix(.82, 1.14, broad * .6 + seed * .4) * keep;
 crop = paddy_crop(stage, clamp(broad * .7 + fine * .3, 0.0, 1.0), .5) * mix(.88, 1.10, seed);
 ripe = smoothstep(.68, .86, stage);
 vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
 plant_wet = land_plant_wet(p);
 float speed = length(weather_wind.xy);
 float ph = dot(weather_wind, weather_wind) == 0.0 ? TIME : weather_wind.w;
 float sway = foot * foot * keep;
 vec3 push = vec3(sin(p.x * .7 + p.z * .5 + ph * 1.2), 0.0, cos(p.x * .5 + p.z * .8 + ph)) * .025 * sway;
 if (speed > .05) push += vec3(weather_wind.x, 0.0, weather_wind.y) / speed * min(speed * .012, .14) * sway;
 if (world_motion > 0.0) push += wm_wave(p, .13 * sway * wm_near(p, CAMERA_POSITION_WORLD, 90.0, 140.0));
 VERTEX += transpose(mat3(MODEL_MATRIX)) * push; // (turned, not scaled)
 // A closed crop is lit as one surface, a little by each tuft's own side.
 NORMAL = normalize(vec3(NORMAL.x * .3, 1.0, NORMAL.z * .3));
}
void fragment() {
 vec4 c = texture(sprigs, UV);
 vec2 texel = UV * vec2(textureSize(sprigs, 0));
 float lod = max(0.0, .5 * log2(max(dot(dFdx(texel), dFdx(texel)), dot(dFdy(texel), dFdy(texel)))));
 ALPHA = clamp(c.a * (1.0 + .20 * min(lod, 5.0)), 0.0, 1.0);
 ALPHA_SCISSOR_THRESHOLD = .34;
 ALPHA_ANTIALIASING_EDGE = .22;
 ALPHA_TEXTURE_COORDINATE = texel;
 float grain = dot(c.rgb, vec3(.299, .587, .114));
 vec3 col = crop * mix(.50, 1.18, smoothstep(.05, .75, foot)) * mix(.80, 1.25, smoothstep(.04, .28, grain));
 // The ears hang gold over greener leaves.
 col = mix(col, vec3(.26, .20, .075) * mix(.8, 1.2, grain * 3.0), ripe * smoothstep(.55, .9, foot) * .45);
 ALBEDO = col;
 if (!FRONT_FACING) NORMAL = -NORMAL; // (lit as one surface from both sides)
 ROUGHNESS = .85;
 SPECULAR = .16;
 BACKLIGHT = col * .25 * foot;
 if (plant_wet.x > 0.0) {
  ALBEDO = land_leaf_albedo(ALBEDO, plant_wet.x);
  ROUGHNESS = land_leaf_roughness(ROUGHNESS, plant_wet.x);
  SPECULAR = land_leaf_specular(SPECULAR, plant_wet.x);
 }
}
