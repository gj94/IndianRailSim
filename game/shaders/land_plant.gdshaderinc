// The land in the weather, the part plants need (docs/wet-weather.md "The land in the rain",
// LAND, 9 Dec 2026): only the ground water map (weather_ground.gdshaderinc), so a plant's shader
// with uniforms called `albedo` or `roughness` can include it (weather_wet.gdshaderinc's
// functions take parameters of those names). land_wet.gdshaderinc includes this.
#ifndef LAND_PLANT_INC
#define LAND_PLANT_INC
#include "res://game/shaders/weather_ground.gdshaderinc"

// Whether any of the land's weather can show this frame (a uniform branch: nothing in
// clear weather).
bool land_weather_on() { return weather_ground_any() > 0.0; }

// The ground water at a place, 0..1 each.
vec4 land_water(vec2 xz) { return clamp(weather_ground(xz), vec4(0.0), vec4(1.0)); }

// Leaves in the rain: darker (the film fills the cuticle's microrelief), glossier, with a
// bright bead sheen; wet = the film at the plant. Applied to ALBEDO, ROUGHNESS, SPECULAR.
// Kept a little rougher than a mirror: a soaked banana leaf by the track takes the headlight
// as a soft sheen, not a white flash.
// (A crown is many leaves at every angle: at .40 / .44 a wet tree against a bright overcast
// turned silvery grey, as if frosted.)
vec3 land_leaf_albedo(vec3 colour, float wet) { return colour * mix(1.0, .74, wet); }
float land_leaf_roughness(float rough, float wet) { return mix(rough, min(rough, .55), wet); }
float land_leaf_specular(float spec, float wet) { return mix(spec, .30, wet); }

// A plant's wetness (per vertex, from the map at the plant): x the film on its leaves (they
// wet within a minute and stay wet while the soil is soaked and dripping), y the rain now.
// (0, 0) in clear weather without reading the map.
vec2 land_plant_wet(vec3 world) {
 if (!land_weather_on()) return vec2(0.0);
 vec4 g = land_water(world.xz);
 return vec2(max(g.x, g.y * .35), g.w);
}
// Rain beating on leaves: each leaf (a 30 cm cell of the model) knocked down a centimetre or
// two by drops at its own moments, more often in heavier rain, and weighed down a little by
// the water it holds. A displacement in the model's space (y up); `weight` 0 at the stem.
vec3 land_rain_knock(vec3 model_pos, vec2 wet, float time, float weight) {
 if (wet.x <= 0.0 && wet.y <= 0.0) return vec3(0.0);
 vec3 c = floor(model_pos * 3.3);
 float h = fract(sin(dot(c, vec3(12.9898, 78.233, 39.425))) * 43758.5453);
 float rate = mix(3.0, 11.0, wet.y) * mix(.7, 1.3, h);
 float knock = pow(max(sin(time * rate + h * 40.0), 0.0), 12.0) * wet.y;
 return vec3(0.0, -(.018 * knock + .025 * wet.x) * weight, 0.0);
}
// Water beads on a big leaf (banana) seen close: drops sit on the blade while it rains and
// run off down it towards the tip as they join, faster after the rain when the film drains.
// `q` the leaf's own coordinates scaled to beads (across, along: about 1.5 cm cells), `run`
// how fast they slide (cells a second). x: the bead (0..1), yz: its dome's slope.
vec3 land_leaf_beads(vec2 q, float wet, float time, float run) {
 if (wet <= 0.0) return vec3(0.0);
 // Each lane of beads (a column across the blade) slides at its own pace, towards the tip.
 float h = fract(sin(floor(q.x) * 12.9898) * 43758.5453);
 q.y -= time * run * mix(.4, 1.6, h);
 vec2 cell;
 cell = floor(q);
 vec2 f = fract(q) - .5;
 float k = fract(sin(dot(cell, vec2(39.3468, 11.135))) * 24634.6345);
 if (k > wet * .35) return vec3(0.0);
 vec2 c = (vec2(fract(k * 7.3), fract(k * 3.1)) - .5) * .4;
 vec2 d = f - c;
 float r = mix(.16, .30, fract(k * 5.7));
 float bead = 1.0 - smoothstep(r * .7, r, length(d));
 return vec3(bead, d / r * bead);
}
#endif
