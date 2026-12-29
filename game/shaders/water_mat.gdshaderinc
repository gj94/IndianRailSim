// Water hyacinth grown together on still water (docs/track-edges.md, game/water_mat.gd): squares that lie on the water
// and rise with it (water_state.gdshaderinc, the water's own sums), lifted by the leaves' height. How closed it is comes
// from the squares' corners; where it is less than closed the lower leaves go first, so its edge is leaves on water.
// COLOR, at the four corners (00, 10, 11, 01): metres to the shore on open water, where the mat is cut; on a ditch's strip
// the lie of the ground over the instance's origin.
// INSTANCE_CUSTOM: their closure (0..100), plus 128 times: the water's kind; the most it may rise (5 cm); how brown.
// With RAFT: the water's kind, the most it may rise, how brown, how closed.
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaves_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear, repeat_enable;
uniform vec4 water_force = vec4(-1.0);
#include "res://game/shaders/land_plant.gdshaderinc"
#include "res://game/shaders/water_state.gdshaderinc"
#ifdef RAFT
#include "res://game/shaders/water_drift.gdshaderinc"
varying flat vec2 turned;
#endif
const vec2 FADE = vec2(330.0, 430.0);
const float TILE = 2.0;
varying vec2 xz;
varying float closed;
varying float brown;
varying vec3 tone;
varying vec2 plant_wet;
varying float deep;
varying float shore;
varying float bloom;
void vertex() {
#ifdef RAFT
 // A raft adrift (game/water_drift.gd): a disc; the leaves' picture and its clumps go with it.
 Drift adrift = drift_of(MODEL_MATRIX);
 vec4 extra = vec4(INSTANCE_CUSTOM.xyz, 0.0);
 turned = vec2(cos(adrift.turn), sin(adrift.turn));
 vec2 own = VERTEX.xz * adrift.radius;
 vec3 here = vec3(adrift.at.x + own.x * turned.x - own.y * turned.y, adrift.at.y, adrift.at.z + own.x * turned.y + own.y * turned.x);
 vec2 place = here.xz;
 xz = own + adrift.seed;
 float out_ = length(VERTEX.xz) + (textureLod(macro_noise, xz / 5.3, 0.0).r - .5) * .7 + (textureLod(macro_noise, xz / 1.9, 0.0).r - .5) * .35;
 closed = INSTANCE_CUSTOM.w * (1.0 - smoothstep(.52, .92, out_)) * (1.0 - smoothstep(.93, 1.0, length(VERTEX.xz)));
 brown = extra.z / 63.0;
 shore = 9.0;
#else
 vec2 f = clamp(VERTEX.xz * .5, vec2(0.0), vec2(1.0));
 vec4 extra = floor(INSTANCE_CUSTOM / 128.0);
 vec4 at = (INSTANCE_CUSTOM - extra * 128.0) * .01;
 closed = mix(mix(at.x, at.y, f.x), mix(at.w, at.z, f.x), f.y);
 brown = extra.z / 63.0;
 vec3 here = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
 xz = here.xz;
 float lie = mix(mix(COLOR.x, COLOR.y, f.x), mix(COLOR.w, COLOR.z, f.x), f.y);
 shore = extra.x > 3.5 ? 9.0 : lie;
 if (extra.x > 3.5) here.y += lie;
 vec2 place = xz;
#endif
 if (weather_ground_any() > 0.0 || water_force.x >= 0.0) {
  float flood = water_state(place, extra.x).x;
  here.y += extra.x > 3.5 ? .03 * flood : min(flood * rise_of(extra.x), extra.y * .05);
 }
 float eye = distance(place, CAMERA_POSITION_WORLD.xz);
 closed *= 1.0 - smoothstep(FADE.x, FADE.y, eye);
 // Clumps of a stride or two, knee high in the thick of it, and holes of open water.
 float a = textureLod(macro_noise, xz / 9.481481 + vec2(.21, .43), 0.0).r;
 float b = textureLod(macro_noise, xz / 2.694737 + vec2(.07, .81), 0.0).r;
 float c = textureLod(macro_noise, xz / 1.365333 + vec2(.57, .33), 0.0).r;
 float swell = smoothstep(.28, .72, a) * .35 + smoothstep(.28, .72, b) * .40 + smoothstep(.3, .7, c) * .25;
 float hole = smoothstep(.66, .74, textureLod(macro_noise, xz / 11.130435 + vec2(.83, .19), 0.0).r + (b - .5) * .25);
 closed = clamp(closed - hole * .95 - (1.0 - smoothstep(.55, 1.0, closed)) * ((b - .5) * .9 + (c - .5) * .6) * step(.01, closed), 0.0, 1.0);
 here.y += smoothstep(.12, .55, closed) * mix(.10, .46, swell);
 deep = mix(.45, 1.12, swell);
 bloom = smoothstep(.60, .70, textureLod(macro_noise, xz / 21.333333 + vec2(.35, .55), 0.0).r);
 // One stretch differs from the next: fresh, pale, or going brown.
 float broad = textureLod(macro_noise, xz / 46.545455 + vec2(.61, .22), 0.0).r;
 tone = mix(vec3(.28, .42, .35), vec3(.54, .62, .43), smoothstep(.34, .66, broad));
 brown = clamp(brown + smoothstep(.54, .70, textureLod(macro_noise, xz / 17.066667 + vec2(.4, .9), 0.0).r) * .9, 0.0, 1.0);
 plant_wet = land_plant_wet(vec3(place.x, 0.0, place.y));
#ifdef RAFT
 VERTEX = (VIEW_MATRIX * vec4(here, 1.0)).xyz; // (its matrix holds its beat, not its place)
 NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
#else
 VERTEX = (inverse(MODEL_MATRIX) * vec4(here, 1.0)).xyz;
 NORMAL = vec3(0.0, 1.0, 0.0);
#endif
}
void fragment() {
 vec2 uv = xz / TILE;
 vec4 c = texture(leaves, uv);
 float far = smoothstep(.02, .10, length(dFdx(uv)) + length(dFdy(uv)));
 float tall = mix(c.a, .5 + (c.a - .5) * 1.6, far);
 // (Thin places: only the topmost leaves; the picture's heights run from .1 to .9.)
 float need = (1.0 - closed) * 1.05 - .04;
 if (tall < need || shore < .08) discard;
 vec3 col = c.rgb * tone * deep;
 float l = dot(col, vec3(.30, .59, .11));
 // Yellowing first, then brown from below.
 col = mix(col, vec3(1.45, 1.10, .42) * l, brown * .55);
 col = mix(col, vec3(1.30, .86, .50) * l, brown * (1.0 - smoothstep(.35, .80, c.a)) * .9);
 if (bloom > 0.0) { // pale violet spikes over the leaves
  vec2 cell = floor(xz * 6.0); vec2 q = fract(xz * 6.0) - .5;
  float h = fract(sin(dot(mod(cell, 512.0), vec2(12.9898, 78.233))) * 43758.5453);
  float dot_ = step(h, .30 * bloom) * (1.0 - smoothstep(.20, .34, length(q + vec2(h - .15, .15 - h))));
  col = mix(col, vec3(.19, .12, .31) * mix(.6, 1.1, c.a), mix(dot_ * smoothstep(.45, .6, c.a), .10 * bloom, far));
 }
 ALBEDO = col;
 vec3 n = texture(leaves_n, uv).xyz * 2.0 - 1.0;
 vec3 up = normalize(vec3(n.x, 1.0, -n.y) * vec3(mix(.9, .45, far), 1.0, mix(.9, .45, far)));
#ifdef RAFT
 up.xz = vec2(up.x * turned.x - up.z * turned.y, up.x * turned.y + up.z * turned.x);
#endif
 NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
 ROUGHNESS = mix(.62, .85, far); SPECULAR = .14;
 AO = mix(.45, 1.0, smoothstep(.1, .6, c.a)); AO_LIGHT_AFFECT = .2;
 BACKLIGHT = col * .30;
 if (plant_wet.x > 0.0) {
  ALBEDO = land_leaf_albedo(ALBEDO, plant_wet.x);
  // (Hundreds of small wet leaves in one point of the picture shine as one dull sheet, not as sparks.)
  ROUGHNESS = mix(land_leaf_roughness(ROUGHNESS, plant_wet.x), .78, far);
  SPECULAR = mix(land_leaf_specular(SPECULAR, plant_wet.x), .16, far);
 }
}
