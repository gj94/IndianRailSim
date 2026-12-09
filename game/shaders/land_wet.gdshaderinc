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
// - the first drops: dark spots on dry ground near the eye (one cell in 8 a metre holds a
//   drop of 1-3 cm once the film value passes its seed), filling in until the film joins up.
// `gather` about -1 (crown, slope) .. 1 (hollow, drain); `footprint` a pixel in metres.
float land_wetness(vec2 xz, vec4 g, float gather, float footprint) {
 float w = g.x;
 if (w <= .001) return 0.0;
 float n = wet_noise(wet_cells(xz, .125)) * .6 + wet_noise(wet_cells(xz, .5)) * .4;
 float raining = smoothstep(0.0, .08, g.w);
 float drying_bias = (n - .5) * .7 + gather * .55 + (g.y - .5) * .45;
 float wetting_bias = (n - .5) * .45 + gather * .15;
 float bias = mix(drying_bias, wetting_bias, raining);
 float pw = clamp(w + bias * w * (1.0 - w) * 5.0, 0.0, 1.0);
 // A film shows at once: half a film already reads as plainly wet ground (the wet front's
 // edge, 50-200 m wide, must show as a line between dry and dark).
 float shown = smoothstep(0.0, .5, pw);
 float res = 1.0 - smoothstep(.006, .016, footprint);
 if (res <= 0.0) return shown;
 vec2 q = wet_cells(xz, 8.0);
 vec2 c = floor(q), f = fract(q);
 float h = wet_hash(c + vec2(3.0, 17.0));
 float present = step(h, pw * 1.6);
 vec2 centre = vec2(.3) + .4 * vec2(wet_hash(c + vec2(9.0, 2.0)), wet_hash(c + vec2(1.0, 7.0)));
 float rad = mix(.09, .22, fract(h * 13.7));
 float d = length(f - centre);
 float spot = present * (1.0 - smoothstep(rad * .75, rad, d));
 // The spots only add where the film is still thin, and never more than the film value
 // elsewhere: the near field's mean stays the far value's (no disc round the eye).
 // (Only the first second or two: the spots go as the film comes.)
 return max(shown, spot * res * (1.0 - smoothstep(.08, .3, pw)));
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
 float line = mix(1.12, .50, sqrt(supply));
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
 float line = mix(1.12, .50, sqrt(supply));
 float soft = max(.045, fwidth(level) * 1.5);
 return vec3(smoothstep(line, line + soft, level), smoothstep(line - .14, line + soft * .5, level), smoothstep(line, line + .22, level));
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
