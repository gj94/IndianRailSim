// What the plume and the wheel spray share (game/weather_spray.gd): how a puff is drawn and lit.
// Water thrown up by a train: a cloud of drops and mist, whiter than the air behind it because it
// scatters the sky's light, brighter on top than underneath, ragged where it is thin.
uniform float now = 0.0;
uniform vec3 sky_light = vec3(0.0);
uniform float daylight = 1.0;
uniform sampler2D noise_map : filter_linear_mipmap, repeat_enable; // r billows, g finer billows, b flecks (drops)
uniform sampler2D drops_map : filter_linear_mipmap, repeat_enable; // flying drops: short streaks along x
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
varying vec4 puff;     // x opacity, y seed, z how ragged it is by now, w how streaky (drops you can see)
varying vec2 quad;     // -1..1
varying float half_m;  // half its height, metres (for the soft meeting with what it cuts)
varying float over;    // height of its middle over the rail (metres)
varying vec3 shape;    // x half its length, metres; y the height it is densest at and under; z over which it thins out above that

// What a slot stands on or against, a code a side (game/weather_spray.gd): 0 the open bed, 1 a
// platform's wall, 2 a level crossing's road, 3 an open steel deck, 4 a ballasted concrete one.
bool sp_is(float l_code, float l_what) { return abs(l_code - l_what) < .5; }
float sp_hash(float l_n) {
	uint l_h = floatBitsToUint(l_n * 1.0001 + .5);
	l_h ^= l_h >> 16u; l_h *= 0x7feb352du; l_h ^= l_h >> 15u; l_h *= 0x846ca68bu; l_h ^= l_h >> 16u;
	return float(l_h) * (1.0 / 4294967295.0);
}

// How much water lies here: never even along the track, thicker where more lay, thin gaps between
// (waves that repeat every 1024 m, so the floating origin's jumps do not move them).
float sp_clump(vec3 l_base) {
	const float L_ROUND = 6.2831853 / 1024.0;
	return smoothstep(.12, .85, .5 + .28 * sin(l_base.x * L_ROUND * 53.0 + l_base.z * L_ROUND * 71.0) + .22 * sin(l_base.x * L_ROUND * 131.0 - l_base.z * L_ROUND * 97.0 + 1.7));
}
// Water lying on the rail and the bed pushed out and up by the nose, `l_age` seconds after it:
// x along, y up, z out from the track's middle (metres), w how steeply it flies (rise over run).
// Off a road (`l_road` 1) it goes low and wide: the wheels and the air push the film aside.
vec4 sp_bow(float l_age, float l_speed, float l_k, float l_wall, float l_road, float l_r1, float l_r2) {
	float l_out = mix(1.8, 4.4, l_r1) * mix(1.0, 1.9, l_road) * min(l_k, 1.2) * l_age;
	float l_rise = mix(2.2, 4.4, l_r2) * mix(.9, 1.1, l_wall) * mix(1.0, .72, l_road) * sqrt(min(l_k, 1.2));
	float l_run = l_speed * .22;
	float l_up = .18 + l_rise * l_age - 4.9 * l_age * l_age;
	return vec4(l_run * l_age, l_up, 1.35 + mix(l_out, min(l_out, .45) + smoothstep(.90, 1.10, l_up) * l_out * .5, l_wall), (l_rise - 9.8 * l_age) / max(l_run, 1.0));
}

// The puff's density at the pixel and the light on it: x alpha before the soft edges, y shade.
vec2 sp_puff(vec2 l_q, float l_fresh) {
	float l_r2 = dot(l_q, l_q);
	if (l_r2 >= 1.0) return vec2(0.0);
	float l_s = puff.y;
	float l_c = cos(l_s * 2.4), l_n = sin(l_s * 2.4);
	vec2 l_t = mat2(vec2(l_c, l_n), vec2(-l_n, l_c)) * l_q;
	vec2 l_uv = l_t * vec2(.21) + vec2(fract(l_s * .371), fract(l_s * .713)) + vec2(now * .013, -now * .021);
	vec4 l_a = texture(noise_map, l_uv);
	vec2 l_warp = (l_a.rg - .5) * .16;
	float l_b = l_fresh > .02 ? texture(noise_map, l_uv * 2.3 + l_warp).g : l_a.g; // (old mist is soft: one look-up)
	float l_body = l_a.r * .62 + l_b * .38;
	float l_round = 1.0 - l_r2;
	// The edge is where the billows end, not a circle: the thinner the cloud the more is torn away.
	float l_d = smoothstep(mix(.10, .34, puff.z), mix(.62, .80, puff.z), l_body * (.35 + .95 * l_round)) * l_round;
	// Lit from above: thick parts shade what is under them.
	float l_shade = clamp(.72 + .30 * l_q.y + (l_body - .5) * .75, .35, 1.25);
	return vec2(l_d, l_shade);
}
// Fine mist dragged along beside a train: drawn out along the way it goes, densest low down and torn
// away with height. x alpha before the soft edges, y shade.
vec2 sp_ribbon(vec2 l_q) {
	float l_ends = 1.0 - l_q.x * l_q.x;
	float l_h = over + l_q.y * half_m;                       // over the rail, metres
	float l_low = smoothstep(-1.0, -.55, l_q.y) * (1.0 - smoothstep(.35, 1.0, l_q.y));
	float l_up = max(l_h - shape.y, 0.0) / shape.z;
	if (l_ends <= 0.0 || l_up > 4.0) return vec2(0.0);
	float l_s = puff.y;
	vec2 l_uv = vec2(l_q.x * shape.x * .060 + fract(l_s * .371), l_q.y * half_m * .27 + fract(l_s * .713));
	vec2 l_a = texture(noise_map, l_uv + vec2(now * .017, -now * .012)).rg;
	float l_b = texture(noise_map, l_uv * vec2(1.3, 3.4) + (l_a - .5) * .08).g;
	float l_body = l_a.r * .5 + l_b * .5;
	// Holes and rags: more of them the higher it is and the older.
	float l_lo = .27 + .20 * min(l_up * .5, 1.0) + .12 * puff.z;
	float l_d = smoothstep(l_lo, l_lo + .42, l_body) * l_ends * l_low * exp(-l_up);
	return vec2(l_d, clamp(.80 + .16 * l_q.y + (l_body - .5) * .6, .45, 1.2));
}
// The drops themselves in a burst of water, 3-4 mm and in the open 5-15 cm of flight to a streak.
float sp_drops(vec2 l_q) {
	float l_r2 = dot(l_q, l_q);
	if (l_r2 >= 1.0) return 0.0;
	float l_s = puff.y;
	vec2 l_uv = l_q * vec2(shape.x / 2.0, half_m / 1.05) + vec2(fract(l_s * .173), fract(l_s * .419));
	float l_d = texture(drops_map, l_uv).r;
	// Not a cloud with an outline: sparser outwards, the last ones alone.
	return max(l_d - l_r2 * .50, 0.0) * 1.5;
}
float sp_soft(vec2 l_screen_uv, vec3 l_vertex, mat4 l_inv, float l_over_m) {
	float l_depth = textureLod(depth_texture, l_screen_uv, 0.0).r;
	vec4 l_w = l_inv * vec4(l_screen_uv * 2.0 - 1.0, l_depth, 1.0);
	return clamp((-l_w.z / l_w.w + l_vertex.z) / l_over_m, 0.0, 1.0);
}
