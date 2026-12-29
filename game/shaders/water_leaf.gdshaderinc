// Leaves of water hyacinth standing in the mat close to the eye (game/water_mat.gd); the mat itself is water_mat.gdshader.
// INSTANCE_CUSTOM: the water's kind / 15, the most it may rise (5 cm) / 63, whether it flowers, how closed the mat is.
uniform sampler2D macro_noise : filter_linear, repeat_enable;
uniform vec4 water_force = vec4(-1.0);
#include "res://game/shaders/land_plant.gdshaderinc"
#include "res://game/shaders/water_state.gdshaderinc"
#ifdef RAFT
#include "res://game/shaders/water_drift.gdshaderinc"
#endif
const vec2 FADE = vec2(36.0, 52.0);
varying vec2 plant_wet;
void vertex() {
 vec3 foot = MODEL_MATRIX[3].xyz;
 vec2 on = foot.xz; // where the mat's clumps are looked up
#ifdef RAFT
 // On a raft adrift: COLOR's place is the mesh's, so where it stands on it, its size and turn ride in the custom data.
 Drift adrift = drift_of(MODEL_MATRIX);
 vec2 stand = floor(INSTANCE_CUSTOM.xy) * .01 - 5.0; vec2 more = fract(INSTANCE_CUSTOM.xy);
 float kind = floor(INSTANCE_CUSTOM.z); float flower = step(.5, fract(INSTANCE_CUSTOM.z)); float cap = floor(INSTANCE_CUSTOM.w) * .05; float full = fract(INSTANCE_CUSTOM.w);
 vec2 cs = vec2(cos(adrift.turn), sin(adrift.turn));
 foot = adrift.at + vec3(stand.x * cs.x - stand.y * cs.y, 0.0, stand.x * cs.y + stand.y * cs.x);
 on = stand + adrift.seed;
#else
 float flower = INSTANCE_CUSTOM.z; float full = INSTANCE_CUSTOM.w; float cap = INSTANCE_CUSTOM.y * 3.15;
 float kind = floor(INSTANCE_CUSTOM.x * 15.0 + .5);
#endif
 float eye = distance(foot.xz, CAMERA_POSITION_WORLD.xz);
 float keep = (1.0 - smoothstep(FADE.x, FADE.y, eye)) * (COLOR.a < .5 ? step(.5, flower) : 1.0);
 float rise = 0.0;
 if (weather_ground_any() > 0.0 || water_force.x >= 0.0) {
  float flood = water_state(foot.xz, kind).x;
  rise = kind > 3.5 ? .03 * flood : min(flood * rise_of(kind), cap);
 }
 // On the mat's own swells (water_mat.gdshader).
 float a = textureLod(macro_noise, on / 9.481481 + vec2(.21, .43), 0.0).r;
 float b = textureLod(macro_noise, on / 2.694737 + vec2(.07, .81), 0.0).r;
 float c = textureLod(macro_noise, on / 1.365333 + vec2(.57, .33), 0.0).r;
 float swell = smoothstep(.28, .72, a) * .35 + smoothstep(.28, .72, b) * .40 + smoothstep(.3, .7, c) * .25;
 float hole = smoothstep(.66, .74, textureLod(macro_noise, on / 11.130435 + vec2(.83, .19), 0.0).r + (b - .5) * .25);
 float closed = clamp(full - hole * .95 - (1.0 - smoothstep(.55, 1.0, full)) * ((b - .5) * .9 + (c - .5) * .6), 0.0, 1.0);
 keep *= smoothstep(.10, .25, closed);
 rise += smoothstep(.12, .55, closed) * mix(.10, .46, swell) - .06;
#ifdef RAFT
 float size = more.x * 2.0;
#else
 float size = length(MODEL_MATRIX[0].xyz);
#endif
 plant_wet = land_plant_wet(foot);
 vec3 v = VERTEX;
 float t = TIME * 1.7 + foot.x * .7 + foot.z * .5 + v.x * 5.0;
 v.xz += vec2(sin(t), cos(t * .8)) * v.y * .05;
 v += land_rain_knock(VERTEX, plant_wet, TIME, clamp(v.y * 5.0, 0.0, 1.0));
#ifdef RAFT
 float way = more.y * 6.2831853 + adrift.turn; v *= keep * size;
 mat2 about = mat2(vec2(cos(way), sin(way)), vec2(-sin(way), cos(way)));
 v.xz = about * v.xz; vec3 n = NORMAL; n.xz = about * n.xz;
 VERTEX = (VIEW_MATRIX * vec4(foot + v + vec3(0.0, rise, 0.0), 1.0)).xyz; NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
#else
 VERTEX = v * keep + vec3(0.0, rise / max(size, .01), 0.0);
#endif
}
void fragment() {
 ALBEDO = COLOR.rgb;
 ROUGHNESS = .72; SPECULAR = .08;
 BACKLIGHT = COLOR.rgb * .35;
 if (!FRONT_FACING) NORMAL = -NORMAL;
 if (plant_wet.x > 0.0) {
  ALBEDO = land_leaf_albedo(ALBEDO, plant_wet.x);
  ROUGHNESS = mix(ROUGHNESS, .62, plant_wet.x);
  SPECULAR = mix(SPECULAR, .18, plant_wet.x);
 }
}
