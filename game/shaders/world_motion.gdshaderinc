// The still things of the world, moving (agent motion, 13 Dec 2026, docs/world-motion.md).
// Vertex-shader motion only: wind that travels over fields and verges, palm crowns that nod
// and fronds that bob, the slipstream of the player's train in the growth beside the track,
// cloth on lines and poles. Nothing here costs the main thread anything; game/world_motion.gd
// writes three small uniforms a frame for the slipstream and that is all.
//
// Every function returns a displacement and every one is scaled by `world_motion`, a material
// uniform that is 0 by default: a material that never opts in (WorldMotion.opt_in) draws
// exactly as before, and TRAIN_GAME_NO_WORLD_MOTION=1 opts nothing in.
//
// The wind is the game's own (`weather_wind`, game/weather_driver.gd _wind: x, z m/s the way it
// blows, gust 0..1, a phase that runs faster in more wind and wraps at 1000 turns, so every
// rate here is a multiple of 0.1). A shader that already declares the global defines
// WORLD_MOTION_HAS_WIND before including this.
//
// Every parameter and local below is named l_...: a uniform that a shader declares AFTER
// this include takes the place of a local of the same name in these functions (the cloth
// shader's `flutter` uniform, 1.0, once stood in for a local `flutter` and threw every
// pennant a metre). Keep new ones l_... too (tests/test_world_motion.gd checks).
#ifndef WORLD_MOTION_INC
#define WORLD_MOTION_INC
#ifndef WORLD_MOTION_HAS_WIND
global uniform vec4 weather_wind;
#endif
uniform float world_motion = 0.0;
// The floating origin (game/geographic_world.gd rebase): render position + this = the place on
// the map, so the patterns below belong to the land and do not jump when the origin moves.
uniform vec3 world_motion_origin = vec3(0.0);
#ifndef WORLD_MOTION_HAS_HAND_OVER
global uniform vec4 detail_hand_over; // x: the player's vegetation distance factor (scenery_lod.gd)
#endif
// The player's train for the slipstream, world x, z of four points from its head to the end of
// its wake (a: head, one third; b: two thirds, wake end), and v: the way it runs (x, z), its
// speed m/s, the rail level there. Speed 0: no slipstream.
uniform vec4 world_motion_train[3]; // [0] a, [1] b, [2] v (one array: one call a frame to set it)

// The south-west monsoon's direction on this coast (weather_driver.gd WIND_TOWARDS). The
// travelling patterns run along this fixed axis (the real wind wanders 25 degrees about it;
// a pattern that turned with it would race across the map far from the origin).
const vec2 WM_MONSOON = vec2(.88, -.47);

// The wind now. With no weather running (look tools, menus) a light breeze on TIME.
vec4 wm_wind() {
	if (dot(weather_wind, weather_wind) == 0.0) return vec4(WM_MONSOON * 1.2, .2, TIME);
	return weather_wind;
}
// How lively the air is, 0.1 (a lull: nearly still) .. 1 (a breeze, 2 m/s) .. about 2.7 (a
// storm's gust).
float wm_activity(vec4 l_w) {
	float l_s = length(l_w.xy);
	return (.10 + .90 * smoothstep(0.0, 2.2, l_s) + .9 * smoothstep(2.5, 9.0, l_s)) * (1.0 + .5 * l_w.z);
}
// A world displacement in the model's own space (rotated, scaled instances).
vec3 wm_model(mat4 l_model, vec3 l_push) {
	mat3 l_m = mat3(l_model);
	return (transpose(l_m) * l_push) / vec3(dot(l_m[0], l_m[0]), dot(l_m[1], l_m[1]), dot(l_m[2], l_m[2]));
}
// 1 near the eye, 0 beyond `gone` metres: motion fades out before a model hands over to its
// billboard or leaves its visibility range, so nothing pops and nothing far shimmers.
float wm_near(vec3 l_world, vec3 l_eye, float l_whole, float l_gone) {
	return 1.0 - smoothstep(l_whole, l_gone, distance(l_world, l_eye));
}
// A tree's motion is whole within 28 m and gone by 52 m (times the vegetation distance): its
// billboard can take over from about 40 m (scenery_lod.gd bands), dithered in over 12 m.
float wm_tree_near(mat4 l_model, vec3 l_eye) {
	float l_f = max(detail_hand_over.x, .3);
	return wm_near(l_model[3].xyz, l_eye, 28.0 * l_f, 52.0 * l_f);
}
// A per-instance number 0..1 from where the instance stands.
float wm_seed(mat4 l_model) {
	return fract(sin(dot(mod(floor((l_model[3].xz + world_motion_origin.xz) * 4.0), 4096.0), vec2(12.9898, 78.233))) * 43758.5453);
}

// Wind running over a field or a verge: a broad front about 30 m long that travels downwind
// at about 6 m/s with shorter ripples riding on it, in patches. The tips bend downwind and dip
// as the front passes and stand up again behind it. `amp` metres at the tip in a breeze.
// How far the front has bent the growth at a place: 0 standing, about 1 as a breeze's front
// passes, up to about 2.5 in a storm's gust. (Also shades a paddy field where no blades are
// drawn: kerala_paddy.gdshader.)
float wm_wave_bend(vec3 l_p) {
	vec4 l_w = wm_wind();
	float l_s = length(l_w.xy);
	if (world_motion <= 0.0 || l_s < .05) return 0.0;
	vec2 l_place = l_p.xz + world_motion_origin.xz;
	float l_along = dot(l_place, WM_MONSOON);
	float l_across = dot(l_place, vec2(-WM_MONSOON.y, WM_MONSOON.x));
	float l_front = sin(l_along * .21 - l_w.w * 1.3 + sin(l_across * .07) * 2.0);
	float l_ripple = sin(l_along * .9 - l_w.w * 2.9 + l_across * .31);
	float l_patchy = .5 + .5 * sin(l_across * .045 + l_along * .013 + l_w.w * .2);
	float l_bend = (smoothstep(-.3, 1.0, l_front) * .75 + l_ripple * .25 * (.6 + .4 * l_front)) * mix(.45, 1.0, l_patchy);
	return l_bend * min(l_s * .45, 1.9) * (1.0 + .4 * l_w.z) * world_motion;
}
vec3 wm_wave(vec3 l_p, float l_amp) {
	float l_bend = wm_wave_bend(l_p);
	if (l_bend == 0.0) return vec3(0.0);
	vec4 l_w = wm_wind();
	vec2 l_dir = normalize(l_w.xy);
	return vec3(l_dir.x, -.3, l_dir.y) * (l_bend * l_amp);
}

// A broadleaf crown: its boughs ride slowly in the air, more at the top (`up` 0 at the
// lowest leaves .. 1 at the top), each tree at its own pace. `amp` metres at the top in a
// breeze. World displacement.
vec3 wm_crown(mat4 l_model, float l_up, float l_amp) {
	if (world_motion <= 0.0) return vec3(0.0);
	vec4 l_w = wm_wind();
	float l_seed = wm_seed(l_model);
	return vec3(sin(l_w.w * .6 + l_seed * 6.28), 0.0, cos(l_w.w * .4 + l_seed * 9.7)) * (l_amp * wm_activity(l_w) * l_up * l_up);
}

// A big-leaved plant (a banana clump, a jackfruit tree): its leaves lift and drop and turn at
// their own moments, a wave about a metre and a half long running through the plant, more
// towards the top (`height` the model's top, `amp` metres there in a breeze). Model-space
// displacement, the same on every surface of the plant, so leaves, stalks and fruit stay
// together. `near` from wm_tree_near().
vec3 wm_plant(vec3 l_v, mat4 l_model, float l_height, float l_amp, float l_near) {
	if (world_motion <= 0.0 || l_near <= 0.0) return vec3(0.0);
	float l_weight = clamp(l_v.y / l_height, 0.0, 1.0);
	l_weight *= l_weight;
	if (l_weight <= 0.0) return vec3(0.0);
	vec4 l_w = wm_wind();
	float l_seed = wm_seed(l_model);
	float l_lift = sin(l_w.w * 2.3 + l_v.x * 4.1 + l_v.z * 3.3 + l_seed * 6.28) + .5 * sin(l_w.w * 3.7 + l_v.x * 2.2 - l_v.z * 5.0);
	float l_turn = sin(l_w.w * 1.7 + l_v.y * 2.0 + l_v.z * 2.6 + l_seed * 4.0);
	return vec3(l_turn * .5, l_lift, l_turn * .3) * (l_amp * wm_activity(l_w) * l_weight * l_near * world_motion / max(length(l_model[1].xyz), .01));
}

float wm_segment(vec2 l_q, vec2 l_a, vec2 l_b) {
	vec2 l_ab = l_b - l_a;
	float l_t = clamp(dot(l_q - l_a, l_ab) / max(dot(l_ab, l_ab), .0001), 0.0, 1.0);
	return distance(l_q, l_a + l_ab * l_t);
}
// The slipstream of the player's train: growth within about 7 m of the track it runs on is
// dragged along with it and shaken, hardest right beside the coaches and at speed, and for a
// moment behind the last coach. 0..1.2: how hard at this place.
float wm_slipstream_at(vec3 l_p) {
	float l_speed = world_motion_train[2].z;
	if (world_motion <= 0.0 || l_speed < 4.0) return 0.0;
	float l_d = min(wm_segment(l_p.xz, world_motion_train[0].xy, world_motion_train[0].zw),
		min(wm_segment(l_p.xz, world_motion_train[0].zw, world_motion_train[1].xy),
		wm_segment(l_p.xz, world_motion_train[1].xy, world_motion_train[1].zw)));
	float l_k = 1.0 - smoothstep(2.4, 7.5, l_d);
	l_k *= 1.0 - smoothstep(4.0, 7.0, abs(l_p.y - world_motion_train[2].w - 1.0));
	return l_k * min(l_speed * l_speed / 780.0, 1.2) * world_motion;
}
// The displacement for a tip there: `amp` metres at full strength.
vec3 wm_slipstream(vec3 l_p, float l_amp) {
	float l_k = wm_slipstream_at(l_p);
	if (l_k <= 0.0) return vec3(0.0);
	float l_shake = sin(TIME * 17.0 + l_p.x * 3.1 + l_p.z * 2.7) * .5 + sin(TIME * 29.0 + l_p.x * 5.3 - l_p.z * 4.1) * .3;
	vec2 l_dir = world_motion_train[2].xy;
	return (vec3(l_dir.x, -.22, l_dir.y) * (.55 + .45 * l_shake)) * (l_k * l_amp);
}

// A coconut palm alive in the air: the whole tree nods a little from the root up (the bark
// too, so the crown stays on its trunk), every frond bobs and swings at its own pace and its
// leaflets shimmer along it. `crown` the trunk top and `reach_m` a frond's length, model
// space (scenery_frond.gdshader); `leaf` false for the trunk. `near` from wm_near().
// Model-space displacement; the same function in the leaflets' and the midribs' shaders.
vec3 wm_palm(vec3 l_v, mat4 l_model, vec3 l_crown, float l_reach_m, bool l_leaf, float l_near) {
	if (world_motion <= 0.0 || l_near <= 0.0) return vec3(0.0);
	vec4 l_w = wm_wind();
	float l_act = wm_activity(l_w) * l_near * world_motion;
	float l_seed = wm_seed(l_model);
	float l_ph = l_w.w;
	float l_scale = 1.0 / max(length(l_model[1].xyz), .01);
	// The trunk: bending from the root, a tall palm's crown a few centimetres either way.
	float l_up = clamp(l_v.y / max(l_crown.y, .5), 0.0, 1.3);
	float l_nod = .045 * min(l_crown.y * .1, 1.0) * l_act * l_up * l_up;
	vec3 l_d = vec3(sin(l_ph * .7 + l_seed * 6.28), 0.0, cos(l_ph * .5 + l_seed * 9.7)) * l_nod;
	if (l_leaf) {
		vec2 l_off = l_v.xz - l_crown.xz;
		float l_r2 = dot(l_off, l_off) / (l_reach_m * l_reach_m);
		float l_reach = min(l_r2, 1.2) * smoothstep(l_crown.y - 4.2, l_crown.y - 3.3, l_v.y);
		if (l_reach > 0.0) {
			float l_around = atan(l_off.y, l_off.x); // whole multiples keep it seamless round the crown
			float l_r = sqrt(l_r2);
			// Each frond rides up and down (its tip 9 cm in a breeze) and swings sideways.
			float l_bob = sin(l_ph * 1.3 + 3.0 * l_around + l_seed * 6.28) + .45 * sin(l_ph * 2.1 + 2.0 * l_around + l_seed * 4.0);
			float l_swing = sin(l_ph * .9 + 2.0 * l_around + l_seed * 3.1);
			vec2 l_tangent = vec2(-l_off.y, l_off.x) / max(length(l_off), .05);
			// Leaflets shimmering along the frond: a quick small wave running out to the tip.
			float l_shimmer = sin(l_ph * 5.3 - l_r * 7.0 + 5.0 * l_around + l_seed * 5.0);
			l_d += vec3(l_tangent.x * l_swing * .05, l_bob * .09 + l_shimmer * .018, l_tangent.y * l_swing * .05) * (l_act * l_reach);
		}
	}
	return l_d * l_scale;
}

// Windows at dusk: rooms come on a few at a time as the evening deepens (each at its own
// moment, `pick` 0..1 a number for the room), instead of every window of the land brightening
// together. At full night (and with world_motion off) this is `night` itself.
float wm_window_on(float l_night, float l_pick) {
	if (world_motion <= 0.0) return l_night;
	float l_on = smoothstep(l_pick * .72, l_pick * .72 + .10, l_night);
	// Half the rooms have a tube light: as it is switched on its starter stutters for a few
	// seconds before the tube holds.
	if (l_on > 0.0 && l_on < .012 && fract(l_pick * 13.7) > .5)
		return fract(sin(floor(TIME * 13.0) * 12.9898 + l_pick * 78.233) * 43758.5453) > .6 ? .55 : 0.0;
	return l_on;
}
// A lit room's light, alive: about one room in ten shows a television (blue-white, jumping
// with the picture), one in forty a tube light on its way out that stutters every few
// seconds. Near the eye only (`eye_m` metres): far windows keep their steady lamp.
vec3 wm_window_light(vec3 l_lamp, float l_pick, float l_seed, float l_eye_m) {
	if (world_motion <= 0.0) return l_lamp;
	float l_kind = fract(l_pick * 17.3 + l_seed * 3.7);
	float l_near = 1.0 - smoothstep(140.0, 240.0, l_eye_m);
	if (l_near <= 0.0) return l_lamp;
	if (l_kind < .10) {
		float l_cut = fract(sin(floor(TIME * 2.3 + l_kind * 90.0) * 12.9898 + l_pick * 78.233) * 43758.5453);
		float l_fine = fract(sin(floor(TIME * 11.0) * 39.3468 + l_pick * 11.135) * 24634.6345);
		return mix(l_lamp, vec3(.40, .58, 1.0) * mix(.35, 1.0, l_cut) * mix(.82, 1.0, l_fine), l_near);
	}
	if (l_kind > .975 && fract(TIME * .13 + l_kind * 50.0) < .12) {
		float l_f = fract(sin(floor(TIME * 24.0) * 12.9898 + l_kind * 78.233) * 43758.5453);
		return l_lamp * mix(1.0, mix(.12, 1.0, step(.45, l_f)), l_near);
	}
	return l_lamp;
}

// Cloth. `free` 0 where it is held (the line, the pole) .. 1 at its free edge; `seed` 0..1 for
// each piece; `normal` the cloth's face, world space. World displacement.
// Hanging from a line (washing, a sari over a wall, a banner): it leans downwind and swings
// about the line, each piece at its own pace, with a ripple running down it; in a storm it
// streams out. `length_m` the cloth's drop. `face` the cloth's face, world space (it swings
// across its line, to the downwind side, less when the wind blows along the line); a zero
// vector lets it swing straight downwind.
vec3 wm_cloth_hang(vec3 l_p, vec3 l_face, float l_free, float l_seed, float l_length_m) {
	if (world_motion <= 0.0 || l_free <= 0.0) return vec3(0.0);
	vec4 l_w = wm_wind();
	float l_s = length(l_w.xy);
	float l_act = wm_activity(l_w);
	vec2 l_dir = l_s > .05 ? l_w.xy / l_s : WM_MONSOON;
	vec2 l_way = l_dir;
	float l_caught = 1.0;
	vec2 l_f = l_face.xz;
	if (dot(l_f, l_f) > .0001) {
		// One way for both faces of a sheet; the lean changes side smoothly as the wind veers.
		l_f = normalize(l_f);
		if (l_f.x + l_f.y * .618 < 0.0) l_f = -l_f;
		float l_c = dot(l_dir, l_f);
		l_way = l_f;
		l_caught = l_c * (.4 + .6 * abs(l_c));
	}
	float l_ph = l_w.w + l_seed * 40.0;
	float l_swing = sin(l_ph * 1.7) * .6 + sin(l_ph * 2.9 + l_seed * 5.0) * .4;
	float l_ripple = sin(l_ph * 6.1 - l_free * 5.0 + l_p.x * 2.3 + l_p.z * 1.9);
	float l_lean = min(l_s * .06, .55) * l_caught + .10 * l_act * l_swing;
	float l_out_m = (l_lean * l_free + .035 * l_act * l_ripple * l_free * l_free) * l_length_m;
	// Swung out, the hem rises a little: the cloth keeps its length.
	float l_lift = l_out_m * l_out_m / max(2.0 * l_length_m * max(l_free, .2), .1);
	return vec3(l_way.x * l_out_m, l_lift, l_way.y * l_out_m) * world_motion;
}
// A flag or pennant held along one edge (free 0 at the hoist .. 1 at the fly): waves run out
// along it and grow towards the fly, across its face; it droops in a lull. `length_m` hoist
// to fly.
vec3 wm_cloth_flag(vec3 l_p, vec3 l_normal, float l_free, float l_seed, float l_length_m) {
	if (world_motion <= 0.0 || l_free <= 0.0) return vec3(0.0);
	vec4 l_w = wm_wind();
	float l_act = wm_activity(l_w);
	float l_ph = l_w.w + l_seed * 40.0;
	float l_wave = sin(l_ph * 7.3 - l_free * 6.5) * .6 + sin(l_ph * 11.9 - l_free * 11.0 + l_seed * 9.0) * .4;
	float l_flutter = .11 * min(l_act, 1.6) * l_wave * l_free * l_length_m;
	float l_droop = (1.0 - smoothstep(.15, 1.0, l_act)) * .35 * l_free * l_free * l_length_m;
	if (l_normal.x + l_normal.z * .618 + l_normal.y * .381 < 0.0) l_normal = -l_normal; // both faces of a sheet move one way
	return (l_normal * l_flutter + vec3(0.0, -l_droop, 0.0)) * world_motion;
}
// A flag on a pole, streaming: wherever its mesh points at rest, it flies downwind from its
// hoist, hangs limp down the pole in a lull and lifts as the wind picks up, with waves
// running out to the fly. `along` the unit direction from hoist to fly at rest (world),
// `d` this vertex's distance from the hoist along it (metres), `free` = d / length_m.
// `blast` 0..1.2: the slipstream of a passing train at the flag (wm_slipstream_at; 0 for none):
// the flag then stands out the way the train runs and beats hard.
vec3 wm_cloth_stream(vec3 l_along, float l_d, float l_free, float l_seed, float l_length_m, float l_blast) {
	if (world_motion <= 0.0 || l_d <= 0.0) return vec3(0.0);
	vec4 l_w = wm_wind();
	float l_s = length(l_w.xy);
	float l_act = wm_activity(l_w);
	vec2 l_dir = l_s > .05 ? l_w.xy / l_s : WM_MONSOON;
	float l_ph = l_w.w + l_seed * 40.0;
	float l_fly = smoothstep(.2, 1.05, l_act);
	if (l_blast > 0.0) {
		float l_take = min(l_blast * 1.6, 1.0);
		l_dir = normalize(mix(l_dir * max(l_fly, .05), world_motion_train[2].xy, l_take) + vec2(.0001, 0.0));
		l_fly = max(l_fly, l_take);
		l_act = max(l_act, 1.6 * l_take);
		l_ph += TIME * 9.0 * l_take;
	}
	// Limp: down the pole, a little downwind. Flying: downwind, sagging slightly.
	vec3 l_aim = normalize(mix(vec3(l_dir.x * .42, -1.0, l_dir.y * .42), vec3(l_dir.x, -.16 + .1 * sin(l_ph * 1.1), l_dir.y), l_fly));
	vec3 l_side = vec3(-l_dir.y, 0.0, l_dir.x);
	float l_wave = sin(l_ph * 7.3 - l_free * 6.5) * .6 + sin(l_ph * 11.9 - l_free * 11.0 + l_seed * 9.0) * .4;
	float l_flutter = (.05 + .09 * min(l_act, 1.6)) * l_wave * l_free * l_length_m * mix(.25, 1.0, l_fly);
	return ((l_aim - l_along) * l_d + l_side * l_flutter + vec3(0.0, l_flutter * .3, 0.0)) * world_motion;
}
#endif
