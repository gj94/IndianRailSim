// The trains going past the camera in the wet (game/weather_passing.gd, docs/wet-weather.md
// "A train goes past in the rain"). Presentation only. Zero trains and no wash: passing_any() is
// false and nothing else here need run (a uniform branch), so the dry costs nothing.
//
//   bool  passing_any()            a train is running near the camera on wet track
//   vec3  passing_air(vec3 p)      m/s: the air the trains drag at a scene position (the bow's push
//                                  off the nose, the layer beside the train that thickens towards
//                                  its tail, the wake closing in behind). As air_at() in the script.
//   vec4  passing_beside(int i, vec3 p)  train i at a place: x metres behind its nose (< 0 ahead of it),
//                                  y metres behind its tail (< 0: the tail has yet to come), z metres
//                                  out from its side (0 at the body), w which side (+-1, right +)
//   vec2  passing_water_slope(vec2 xz)  slope to add to standing water's normal: the pulse running out
//                                  from the nose and tail, the slipstream's streaks beside the train
//   float passing_push(vec2 xz)    0..1: how hard the air is driving water across a floor there
//   float passing_wash(vec2 xz)    0..1: water thrown there by trains, still wet (define PASSING_WASH
//                                  before including; needs weather_ground.gdshaderinc for the origin)
//   passing_state: x trains, y the clock (s), z the wash map is live, w water to lift 0..1
#ifndef WEATHER_PASSING_INC
#define WEATHER_PASSING_INC
global uniform vec4 passing_state;
global uniform mat4 passing_0;
global uniform mat4 passing_1;
global uniform mat4 passing_2;
bool passing_any() { return passing_state.x > .5; }
mat4 passing_train(int l_i) { return l_i == 0 ? passing_0 : (l_i == 1 ? passing_1 : passing_2); }

vec4 passing_beside_of(mat4 l_t, vec2 l_xz) {
	vec2 l_d = l_xz - l_t[0].xz;
	vec2 l_along = l_t[1].xy;
	float l_s = dot(l_d, l_along);
	float l_lat = dot(l_d, vec2(-l_along.y, l_along.x)) - l_t[1].z * l_s * l_s * .5;
	return vec4(l_t[2].x - l_s, l_t[2].y - l_s, max(abs(l_lat) - 1.65, 0.0), l_lat < 0.0 ? -1.0 : 1.0);
}
vec4 passing_beside(int l_i, vec3 l_p) { return passing_beside_of(passing_train(l_i), l_p.xz); }

vec3 passing_air(vec3 l_p) {
	vec3 l_total = vec3(0.0);
	for (int l_i = 0; l_i < int(passing_state.x + .5); l_i++) {
		mat4 l_t = passing_train(l_i);
		vec4 l_b = passing_beside_of(l_t, l_p.xz);
		if (l_b.x < -40.0 || l_b.z > 14.0) continue;
		float l_v = l_t[1].w;
		float l_low = 1.0 - smoothstep(4.0, 8.0, l_p.y - l_t[0].y);
		float l_push = exp(-l_b.x * l_b.x / 40.0) * exp(-l_b.z / 2.6) * .30;
		float l_drag = 0.0;
		if (l_b.x > 0.0 && l_b.y < 0.0) {
			l_drag = .42 * exp(-l_b.z / (.5 + min(l_b.x * .009, 1.7))) * smoothstep(0.0, 6.0, l_b.x);
		} else if (l_b.y >= 0.0) {
			float l_q = (l_b.y - 6.0) / 7.0;
			l_drag = .55 * exp(-l_b.y / max(l_v * 1.6, 8.0)) * exp(-l_b.z / 2.4);
			l_push -= .16 * exp(-l_q * l_q) * exp(-l_b.z / 2.0);
		}
		vec2 l_a = l_t[1].xy;
		vec2 l_air = l_a * l_drag + vec2(-l_a.y, l_a.x) * l_b.w * l_push;
		l_total += vec3(l_air.x, 0.0, l_air.y) * (l_v * l_low);
	}
	return l_total;
}

float passing_push(vec2 l_xz) {
	float l_most = 0.0;
	for (int l_i = 0; l_i < int(passing_state.x + .5); l_i++) {
		mat4 l_t = passing_train(l_i);
		vec4 l_b = passing_beside_of(l_t, l_xz);
		if (l_b.x < -6.0 || l_b.z > 12.0) continue;
		float l_v = min(l_t[1].w / 30.0, 1.3);
		float l_on = smoothstep(-6.0, 2.0, l_b.x) * exp(-max(l_b.y, 0.0) / 30.0);
		l_most = max(l_most, l_on * exp(-l_b.z / 2.6) * l_v * l_v);
	}
	return min(l_most, 1.0);
}

vec2 passing_water_slope(vec2 l_xz) {
	vec2 l_slope = vec2(0.0);
	for (int l_i = 0; l_i < int(passing_state.x + .5); l_i++) {
		mat4 l_t = passing_train(l_i);
		vec4 l_b = passing_beside_of(l_t, l_xz);
		if (l_b.x < -8.0 || l_b.z > 16.0) continue;
		float l_v = min(l_t[1].w / 30.0, 1.3);
		vec2 l_a = l_t[1].xy;
		vec2 l_out = vec2(-l_a.y, l_a.x) * l_b.w;
		// The nose's pulse and the tail's suction: wave trains running out from the track at a slant
		// (a wake's arms), then shivering cat's paws dragged along beside the train.
		float l_since_nose = l_b.x - l_b.z * 1.4;
		float l_since_tail = l_b.y - l_b.z * 1.4;
		float l_fade = exp(-l_b.z / 3.2);
		vec2 l_arm = normalize(l_out - l_a * .55);
		float l_env = (step(0.0, l_since_nose) * exp(-l_since_nose / 26.0) + step(0.0, l_since_tail) * exp(-l_since_tail / 40.0) * .8);
		// (Bent and broken up by the lie of the floor: a ruler-straight comb of waves looked drawn.)
		float l_bend = sin(l_xz.x * .83 + sin(l_xz.y * .57) * 1.9) * 1.3 + sin(l_xz.y * 1.31 - l_xz.x * .41) * .9;
		float l_some = .35 + .65 * smoothstep(-.5, .8, sin(l_xz.x * .47 + l_xz.y * .36 + l_bend));
		float l_phase = l_since_nose * 2.86 - l_b.z * 6.2 + l_bend;
		float l_waves = sin(l_phase) * .6 + sin(l_phase * 2.3 + l_bend * 1.7) * .4;
		l_slope += l_arm * l_waves * l_some * l_env * l_fade * .15 * l_v * l_v;
		float l_beside = smoothstep(0.0, 8.0, l_b.x) * exp(-max(l_b.y, 0.0) / 45.0);
		vec2 l_q = vec2(dot(l_xz, l_a), dot(l_xz, l_out));
		float l_t0 = passing_state.y * l_t[1].w * .3;
		float l_paws = sin(l_q.x * 9.0 - l_t0 * 9.0 + sin(l_q.y * 7.0 + l_t0 * 1.7) * 1.6) * .6 + sin(l_q.x * 21.0 - l_t0 * 13.0 + l_q.y * 13.0) * .4;
		float l_gust = .5 + .5 * sin(l_q.x * .9 - l_t0 * 1.1 + sin(l_q.y * 1.3) * 1.4);
		l_slope += (l_a * .8 + l_out * .4) * l_paws * l_gust * l_beside * exp(-l_b.z / 2.8) * .15 * l_v * l_v;
	}
	return l_slope;
}

#ifdef PASSING_WASH
global uniform sampler2D passing_wash_map : filter_nearest, repeat_enable;
float passing_wash_cell(ivec2 l_c) {
	vec2 l_w = texelFetch(passing_wash_map, l_c & ivec2(127), 0).rg;
	float l_age = passing_state.y - l_w.g;
	return l_w.r <= 0.0 || l_age < 0.0 ? 0.0 : l_w.r * (.35 * exp(-l_age / 14.0) + .65 * exp(-l_age / 420.0));
}
float passing_wash(vec2 l_xz) {
	if (passing_state.z < .5) return 0.0;
	vec2 l_p = l_xz + mod(weather_water.zw, vec2(128.0)) - .5;
	vec2 l_i = floor(l_p), l_f = l_p - l_i;
	l_f = l_f * l_f * (3.0 - 2.0 * l_f);
	ivec2 l_c = ivec2(l_i) + ivec2(1 << 14);
	return mix(mix(passing_wash_cell(l_c), passing_wash_cell(l_c + ivec2(1, 0)), l_f.x),
		mix(passing_wash_cell(l_c + ivec2(0, 1)), passing_wash_cell(l_c + ivec2(1, 1)), l_f.x), l_f.y);
}
#endif
#endif
