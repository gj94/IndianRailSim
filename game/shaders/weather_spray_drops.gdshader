shader_type spatial;
// The drops you can pick out in the water a passing train throws (game/weather_spray.gd): bursts off
// its wheels and off the nose, each a handful of short streaks that flies along with the train, up
// and out, and falls (9.8 m/s2). Same slots and clock as the mist (weather_spray_plume.gdshader).
// UV2.x the quad: 0-1 low off the wheels (left, right), 2-3 the higher throws that clear a platform's
// edge, 4-5 the bow's.
// Added to what is behind and marked for temporal anti-aliasing as the rain is
// (weather_rain_streak.gdshader, game/weather_rain_taa.gd): without the mark a burst seemed to hang in
// the air for a third of a second while the train went on.
render_mode blend_sub, fog_disabled, vertex_lighting, diffuse_lambert_wrap, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords, specular_disabled, ambient_light_disabled;
#include "res://game/shaders/weather_spray_common.gdshaderinc"
uniform vec4 trains[4];
uniform float amount = 1.0;
uniform float gain = 1.0;

void vertex() {
	float q = UV2.x;
	quad = UV;
	vec3 along = MODEL_MATRIX[0].xyz, right = MODEL_MATRIX[2].xyz, base = MODEL_MATRIX[3].xyz;
	float t_nose = INSTANCE_CUSTOM.x, t_tail = INSTANCE_CUSTOM.y, k = INSTANCE_CUSTOM.z, seed = INSTANCE_CUSTOM.w;
	vec4 its = trains[int(COLOR.a * 3.0)];
	bool gone = t_tail < 1.0e8;
	float speed = gone ? COLOR.r * 40.0 : max(its.x, .1);
	float force = clamp(gone ? k : its.y, 0.0, 1.3);
	float side = mod(q, 2.0) < .5 ? -1.0 : 1.0;
	float code = side < 0.0 ? COLOR.g : COLOR.b;
	float wall = sp_is(code, 1.0) ? 1.0 : 0.0;
	float road = sp_is(code, 2.0) ? 1.0 : 0.0;
	float deck = sp_is(code, 3.0) ? .45 : 1.0;
	float r0 = sp_hash(seed + q * 3.7);
	float clump = sp_clump(base);
	float alpha = 0.0, size = 1.0, len = 1.0, tilt = 0.0, turn = 0.0;
	vec3 p = vec3(0.0); // along, up, right
	if (q < 3.5) {
		float higher = step(1.5, q);
		float period = mix(.58, .86, higher);
		float at = (gone ? min(now, t_tail) : now) / period + r0;
		float n = floor(at), birth = (n - r0) * period, age = now - birth, u = age / period;
		if (birth >= t_nose && now > t_nose && u < 1.0) {
			float r1 = sp_hash(seed + q + n * 1.7), r2 = sp_hash(seed * 1.3 + q * 5.1 + n * 2.9), r3 = sp_hash(seed * 2.1 + q + n * .7);
			float built = mix(.45, 1.0, smoothstep(0.0, 3.0, birth - t_nose + r3));
			float up_v = mix(mix(1.5, 2.9, r1), mix(3.1, 4.7, r1 * r1), higher) * mix(1.0, .8, road) * sqrt(max(force, .2));
			float run_v = speed * mix(.24, .46, r2);
			float up = .14 + up_v * age - 4.9 * age * age;
			float out_v = mix(.9, 3.2, r3) * mix(1.0, 1.9, road);
			// Off a platform's wall it can only go up; what clears the edge falls on the floor.
			float out_m = mix(1.15 + out_v * age, min(1.15 + out_v * age, 1.80) + smoothstep(.90, 1.10, up) * higher * out_v * age * .30, wall);
			p = vec3(run_v * age * exp(-age * .35) + (r3 - .5) * 1.1, up, side * out_m);
			size = mix(.22, .62, sqrt(u)) * mix(.8, 1.2, r2);
			len = size * 2.0;
			tilt = (up_v - 9.8 * age) / max(run_v, 1.0);
			// Fewer high throws, and in places: a patch of deeper water, a joint, a gap.
			alpha = smoothstep(0.0, .08, u) * (1.0 - smoothstep(.70, 1.0, u)) * built * force * deck * mix(mix(.95, 1.3, road), mix(mix(.10, .95, clump), 1.2, road) * step(.35, r3), higher);
			alpha *= smoothstep(-.10, .10, up);
			turn = seed + q * 9.1 + n * 3.3;
		}
	} else {
		float age = now - t_nose;
		if (age > 0.0 && age < .95) {
			float r1 = sp_hash(seed + q * 1.9), r2 = sp_hash(seed * 1.7 + q * 4.3), u = age / .95;
			vec4 b = sp_bow(age, speed, k, wall, road, r1, r2);
			p = vec3(b.x, b.y, side * b.z); tilt = b.w;
			size = .28 + sqrt(u) * .62; len = size * 1.6;
			alpha = smoothstep(0.0, .06, u) * (1.0 - smoothstep(.60, 1.0, u)) * min(k, 1.3) * mix(.68, .95, road) * deck * smoothstep(-.10, .10, b.y);
			turn = seed + q * 5.3;
		}
	}
	vec3 at_w = base + along * p.x + right * p.z + vec3(0.0, p.y, 0.0);
	vec3 to_eye = CAMERA_POSITION_WORLD - at_w;
	float dist = max(length(to_eye), .01);
	alpha *= amount * smoothstep(.4, 1.6, dist) * (1.0 - smoothstep(38.0, 55.0, dist));
	puff = vec4(alpha, turn, 0.0, 1.0); half_m = size; over = p.y; shape = vec3(len, 0.0, 1.0);
	if (alpha < .01) {
		VERTEX = base;
	} else {
		// Along the way it flies, turned to the eye.
		vec3 view = to_eye / dist;
		vec3 side_w = normalize(cross(vec3(0.0, 1.0, 0.0), view) + vec3(1e-4, 0.0, 0.0));
		vec3 up_w = cross(view, side_w);
		float with = dot(side_w, along);
		float lean = clamp(tilt * with, -1.2, 1.2);
		VERTEX = at_w + normalize(side_w + up_w * lean) * quad.x * mix(size * 1.1, len, abs(with)) + normalize(up_w - side_w * lean) * quad.y * size;
	}
	ROUGHNESS = 1.0;
	NORMAL = normalize(vec3(0.0, .8, 0.0) - to_eye / dist);
}

void fragment() {
	float a = puff.x * sp_drops(quad);
	if (a < .02) discard;
	a *= sp_soft(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX, .10);
	a = min(a, 1.0) * gain;
	ALPHA = a > .03 ? 1.5 : .001;
	float k = a / ALPHA;
	ALBEDO = -vec3(.95, .98, 1.02) * k;
	EMISSION = -sky_light * k * mix(.12, .58, daylight);
	ROUGHNESS = 1.0;
}
