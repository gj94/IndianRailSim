// The land in the weather (docs/wet-weather.md "The land in the rain", LAND, 9 Dec 2026):
// how the ground, the lineside, cuttings, fields and plants take the ground water map
// (weather_ground.gdshaderinc: x film wetness, y soil saturation, z standing-water supply,
// w rain now, all at the place). Presentation only. Every pattern is in world metres plus
// the floating origin's phase (wet_cells), so nothing jumps when the origin moves.
#ifndef LAND_WET_INC
#define LAND_WET_INC
#include "res://game/shaders/weather_wet.gdshaderinc"
#include "res://game/shaders/land_plant.gdshaderinc"


// A position inside a 4096 m tile that keeps its value when the origin moves (the origin is
// a multiple of 1024 m): for patterns drawn in a turned frame (flow along a slope or a drain).
vec2 land_tile_xz(vec2 xz) { return xz + mod(weather_water.zw, vec2(4096.0)); }

// Wetness as it shows on the ground, from the film value at the place:
// - the front's edge and the drying broken into patches (2-8 m), not a ruled line;
//   drying is led by the land: crowns and slopes first, hollows and the shade last, and
//   soaked soil (saturation) stays dark longest;
// - the first drops: single dark spots on dry ground near the eye, more and wider ones as the
//   film grows, patches of 2-8 m closing round them (28 Dec 2026: before, all the ground darkened evenly).
// `gather` about -1 (crown, slope) .. 1 (hollow, drain); `footprint` a pixel in metres.
float land_wetness(vec2 xz, vec4 g, float gather, float footprint) {
 float w = g.x;
 if (w <= .001) return 0.0;
 float n = wet_noise(wet_cells(xz, .125)) * .6 + wet_noise(wet_cells(xz, .5)) * .4;
 float raining = smoothstep(0.0, .08, g.w);
 float drying_bias = (n - .5) * .7 + gather * .55 + (g.y - .5) * .45;
 float wetting_bias = (n - .5) * 1.1 + gather * .15;
 float bias = mix(drying_bias, wetting_bias, raining);
 float pw = clamp(w + bias * w * (1.0 - w) * 5.0, 0.0, 1.0);
 // Half a film already reads as plainly wet ground (the wet front's edge, 50-200 m wide, must
 // show as a line between dry and dark); the first tenth is only single drops, near the eye.
 float shown = smoothstep(.05, .55, pw);
 float res = (1.0 - smoothstep(.006, .016, footprint)) * raining * (1.0 - smoothstep(.35, .60, pw));
 if (res <= 0.0) return shown;
 // More drops, and each soaks out wider, until they join.
 vec2 q = wet_cells(xz, 8.0);
 vec2 c = floor(q), f = fract(q);
 float h = wet_hash(c + vec2(3.0, 17.0));
 float present = smoothstep(h, h + .06, pw * 2.4);
 vec2 centre = vec2(.32) + .36 * vec2(wet_hash(c + vec2(9.0, 2.0)), wet_hash(c + vec2(1.0, 7.0)));
 float rad = mix(.07, .17, fract(h * 13.7)) * mix(.8, 1.85, smoothstep(.0, .4, pw));
 float spot = present * (1.0 - smoothstep(rad * .7, rad, length(f - centre)));
 return max(shown, spot * res);
}

// How readily water stands at a place: broad sheets in the low ground (16 m), pools (4 m),
// and the fine edge (1 m, 25 cm); from afar a field floods in connected sheets, not in a
// camouflage of 4 m blots.
float land_puddle_level(vec2 xz, float gather) {
 float n = wet_noise(wet_cells(xz, .0625)) * .34 + wet_noise(wet_cells(xz, .25)) * .36 + wet_noise(wet_cells(xz, 1.0)) * .20 + wet_noise(wet_cells(xz, 4.0)) * .10;
 return n + gather * .42;
}

// Standing water at a level spot, as wet_puddle but from the place's own supply:
// x under water, y the soaked shore. `gather` -1..1 as above.
vec2 land_puddle(vec2 xz, float gather, float supply) {
 if (supply <= .002) return vec2(0.0);
 float level = land_puddle_level(xz, gather);
 float line = puddle_line(supply) + .03;
 // A softer rim than wet_puddle's: over soil and grass the water's edge is a wet margin,
 // not a cut-out (on paving it can be sharp).
 float soft = max(.045, fwidth(level) * 1.5);
 return vec2(smoothstep(line, line + soft, level), smoothstep(line - .14, line + soft * .5, level));
}

// As land_puddle, with z the water's depth 0..1: shallow at the waterline (grass and stones
// show through, half a mirror), deepening inward to a full mirror.
vec3 land_puddle_depth(vec2 xz, float gather, float supply) {
 if (supply <= .002) return vec3(0.0);
 float level = land_puddle_level(xz, gather);
 float line = puddle_line(supply) + .03;
 float soft = max(.045, fwidth(level) * 1.5);
 return vec3(smoothstep(line, line + soft, level), smoothstep(line - .14, line + soft * .5, level), smoothstep(line, line + .22, level));
}

// How low the railway's own land lies, for the water standing in it, -1..1: the ground and the raised
// carpet of growth ask the same function, so a pool goes on under the plants. `hollow` the verge's wet
// hollows (verge_ground.gdshaderinc fields x: taro and ferns grow there), `r` metres beyond the outer
// track (the side drain's strip), `shape` the land's own gather (weather_land_raw x).
// (The railway's bank sheds; the uneven verge on it holds back about half. With the whole of it 3 to 5 %
// of the verge stood under water after an hour of heavy rain, now 6 to 45 % by the place, 0 to 10 % after 10 min.)
float land_verge_gather(float broad, float hollow, float r, float shape) {
 return (broad - .5) * .5 + smoothstep(.54, .68, hollow) * 1.25 + (smoothstep(4.5, 6.0, r) - smoothstep(8.0, 10.5, r)) * .2 - .5 + (shape < 0.0 ? shape * .4 : shape);
}
// The water's depth (m) at a puddle level, below 0 where it does not reach.
float land_pool_depth(float level, float supply) { return min((level - puddle_line(supply) - .03) * 1.5, .28); }

// The air moving over a pool: the slope (world x,z) of small uneven ripples, two scales drifting across
// each other and lying still in patches. (Dead still, a pool mirrored the round bushes behind it as an
// even row of scallops.) Near the eye only (`eye` metres away).
vec2 land_pool_air(vec2 xz, float time, float eye) {
 float seen = 1.0 - smoothstep(25.0, 35.0, eye);
 if (seen <= 0.0) return vec2(0.0);
 vec2 p = land_tile_xz(xz);
 // (Three bent waves and not noise: ten noises a pixel in every pool cost half a millisecond at 4K.)
 float bend = sin(dot(p, vec2(.9, 1.3)) + time * .1) * 1.7 + sin(dot(p, vec2(-.53, .37))) * 2.3;
 vec2 t = vec2(.88, .46) * cos(dot(p, vec2(3.7, 1.9)) + bend + time * .9) * .014;
 t += vec2(-.35, .93) * cos(dot(p, vec2(-2.3, 6.1)) - bend * 1.3 - time * 1.1) * .016;
 t += vec2(.79, .61) * cos(dot(p, vec2(11.3, 8.7)) + bend * 2.1 + time * 1.9) * .012 * (.5 + .5 * sin(dot(p, vec2(.31, .23)) + bend * .6));
 return t * seen;
}
// The ground's water under a crown (`shelter` from crown_shelter.gdshaderinc, docs/trees.md): the leaves
// keep the first minutes of rain, so the film and the drops come late there; what soaks in and stands
// less so (it also runs in from the open).
vec4 land_under_crown(vec4 g, float shelter) {
 float k = max(shelter, 0.0);
 return g * vec4(1.0 - k, 1.0 - .6 * k, 1.0 - .6 * k, 1.0 - k);
}
// How much of the sky a pool beside the line mirrors, for its SPECULAR: seen low it shows the bushes and
// trees behind it, dark, and the sky only between and above them. `rise` the sine of the angle it is
// seen at. (With the bare sky at every angle a pool under cloud read as a slab of grey concrete.)
float land_pool_mirror(vec2 xz, float rise, float eye) {
 float n = .5;
 if (eye < 35.0) {
  vec2 p = land_tile_xz(xz);
  n += (.3 * sin(p.x * .7 + 1.9 * sin(p.y * .43)) + .2 * sin(p.y * 1.7 + p.x * .6)) * (1.0 - smoothstep(25.0, 35.0, eye));
 }
 return mix(.40, .95, smoothstep(.10, .42, rise + (n - .5) * .16));
}

// Running water drawn along one direction `ang` (radians, the way it runs, world x,z):
// threads that wander a little across the slope and converge, with surges running down them.
// x: how much of the pixel is a thread (0..1), y: a surge (bright, frothy), z: the across slope
// of the thread's surface (to tilt the normal), w unused.
vec3 land_flow_lanes(vec2 p, float ang, float time, float speed, float threads) {
 vec2 d = vec2(cos(ang), sin(ang));
 float along = dot(p, d), across = dot(p, vec2(-d.y, d.x));
 float warp = wet_noise(vec2(across * .31, along * .07)) * 1.8 + wet_noise(vec2(across * 1.1, along * .3)) * .35;
 float t1 = wet_noise(vec2(across * threads + warp, along * .2 - time * speed * .05));
 float x = t1 - .5;
 float width = .07 + .05 * wet_noise(vec2(across * .7, along * .5));
 float thread = 1.0 - smoothstep(0.0, width, abs(x));
 float surge = wet_noise(vec2(across * threads + warp, along * 1.4 - time * speed * 1.4));
 return vec3(thread, thread * smoothstep(.55, .85, surge), sign(x) * thread * (1.0 - thread));
}

// Water running down a slope (an embankment, a bank, a cutting's foot) in heavy rain, or
// along a drain. `down` is the way it runs (world x,z, normalised), `amount` 0..1 how much
// runs (the supply and the rain, times the slope), `speed` m/s. Directions are snapped to
// 12 steps and, near a change of direction, the two nearest blended, so the turned pattern never swirls where the
// direction changes. Returns x: water (0 dry .. 1 a sheet), y: froth on surges, zw: the
// slope (world x,z) to tilt the surface by.
vec4 land_runoff(vec2 xz, vec2 down, float amount, float speed, float time, float footprint) {
 if (amount <= .002) return vec4(0.0);
 vec2 p = land_tile_xz(xz);
 float ang = atan(down.y, down.x);
 float k = ang / 6.2831853 * 12.0;
 float i0 = floor(k), t = k - i0;
 float threads = 2.2;
 // Only the pixels near a change of direction draw both frames (up to 9 degrees off).
 float bt = smoothstep(.3, .7, t);
 vec3 f = bt < 1.0 ? land_flow_lanes(p, i0 / 12.0 * 6.2831853, time, speed, threads) : vec3(0.0);
 if (bt > 0.0) f = mix(f, land_flow_lanes(p + vec2(13.7, 5.1), (i0 + 1.0) / 12.0 * 6.2831853, time, speed, threads), bt);
 // Threads thinner than a pixel become a film over the slope, not shimmer.
 float resolved = 1.0 - smoothstep(.015, .045, footprint);
 float thread_amount = smoothstep(.05, .45, amount);
 float sheet = smoothstep(.55, 1.0, amount);
 float water = max(f.x * thread_amount * resolved, sheet * (.55 + .45 * f.x)) + thread_amount * (1.0 - resolved) * .35;
 vec2 across = vec2(-down.y, down.x);
 vec2 tilt = across * f.z * .6 * resolved * thread_amount + down * f.y * .25 * resolved;
 return vec4(clamp(water, 0.0, 1.0), f.y * max(thread_amount * resolved, sheet), tilt);
}

// Water down a steep face (a laterite or rock cutting), along the face's own fall line:
// threads that wander, join and split (two families at different spacings), begin and end
// at places fixed to the face, a darker wet streak round each with a thin glossy core, surges
// running down the cores; joined into a sheet in a downpour. One turned frame per call
// (`ang`: the face's horizontal direction, radians); land_face_flow blends two.
// x: the wet streak 0..1, y: the core, z: a surge in the core, w: the core's across slope.
vec4 land_face_lanes(vec2 p, float ang, float y, float amount, float time, float footprint) {
 vec2 t = vec2(cos(ang), sin(ang));
 float a = dot(p, t);
 float warp = (wet_noise(vec2(a * .35, y * .18)) - .5) * 1.6;
 float u = a + warp;
 float t1 = wet_noise(vec2(u * 1.7, y * .035));
 float t2 = wet_noise(vec2(u * 2.9 + 7.3, y * .05 + 3.1));
 // Width in noise units (about a metre and a half of face per unit across), never under
 // about a pixel and a half, so far threads stay solid instead of flickering.
 // Fuller in a downpour: a face running with water reads plainly from the cab at 30-80 m.
 float w = max((.035 + .045 * fract(t1 * 7.3 + t2 * 3.1)) * mix(.8, 1.9, amount), footprint * 3.0);
 float d1 = abs(t1 - .5), d2 = abs(t2 - .5);
 float run1 = smoothstep(0.0, .12, wet_noise(vec2(u * .6, y * .09)) - (1.0 - amount) * .85 + .02);
 float run2 = smoothstep(0.0, .12, wet_noise(vec2(u * .8 + 3.0, y * .11 + 5.0)) - (1.0 - amount) * 1.05 + .02);
 float core1 = (1.0 - smoothstep(w * .3, w, d1)) * run1;
 float core2 = (1.0 - smoothstep(w * .3, w, d2)) * run2;
 float streak = max((1.0 - smoothstep(w, w * 4.5, d1)) * run1, (1.0 - smoothstep(w, w * 4.5, d2)) * run2);
 float core = max(core1, core2);
 float surge = core > 0.0 ? smoothstep(.55, .85, wet_noise(vec2(u * 1.7, y * .7 + time * 2.2))) * core : 0.0;
 float tilt = sign(t1 - .5) * core1 * (1.0 - core1) + sign(t2 - .5) * core2 * (1.0 - core2);
 return vec4(streak, core, surge, tilt);
}
// `n` the face's world normal: the fall line is across its horizontal direction; nothing on an
// overhang (n.y < 0). `amount` 0..1 (the supply, the rain, how much land above feeds it).
vec4 land_face_flow(vec2 xz, float y, vec3 n, float amount, float time, float footprint) {
 amount *= smoothstep(-.12, .05, n.y);
 if (amount <= .002) return vec4(0.0);
 vec2 h = vec2(-n.z, n.x);
 if (dot(h, h) < 1e-6) return vec4(0.0);
 vec2 p = land_tile_xz(xz);
 // The lanes run straight down whatever horizontal direction the frame takes; a frame off the
 // face's own by up to 22 degrees only spaces them 8 % wider, so 8 directions do, and only
 // the pixels near a change of direction draw two frames and blend (cost: about one frame).
 float k = atan(h.y, h.x) / 6.2831853 * 8.0;
 float i0 = floor(k);
 float t = smoothstep(.3, .7, k - i0);
 vec4 f = t < 1.0 ? land_face_lanes(p, i0 / 8.0 * 6.2831853, y, amount, time, footprint) : vec4(0.0);
 if (t > 0.0) f = mix(f, land_face_lanes(p + vec2(17.3, 4.1), (i0 + 1.0) / 8.0 * 6.2831853, y, amount, time, footprint), t);
 float sheet = smoothstep(.72, 1.0, amount) * (.45 + .55 * wet_noise(vec2(dot(p, normalize(h)) * .7, y * .4 + time * 1.6)));
 f.x = max(f.x, sheet);
 return f;
}

// Turbid monsoon runoff: brown with laterite silt, paler in froth.
vec3 land_muddy_water(float froth) { return mix(vec3(.105, .074, .046), vec3(.30, .26, .20), froth); }

#endif
