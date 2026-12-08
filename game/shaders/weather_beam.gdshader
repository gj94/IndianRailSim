shader_type spatial;
// A headlight's beam in the rain (game/weather_beams.gd): the light the falling water and
// the mist scatter out of the beam, the cone you see ahead of a train at night in heavy
// rain and the glare round an oncoming one. Drawn on the inside of a cone mesh round the
// beam; per pixel the view ray's path through the cone (entry worked out exactly, exit at
// the cone's far side or the first surface, from the depth buffer) and the light scattered
// along it, in closed form for a point lamp, shaped by the beam's angle and by scattering
// towards the eye.
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_front, fog_disabled, shadows_disabled;

uniform vec3 lamp_position;           // world
uniform vec3 lamp_direction = vec3(0.0, 0.0, -1.0); // world, unit
uniform float cos_half_angle = .97;   // the cone drawn (a little wider than the lamp's)
uniform vec3 colour = vec3(1.0, .95, .88);
uniform float strength = 0.0;         // lamp energy x the rain's density x the gain
uniform float sheet_phase = 0.0;      // drifting rain sheets (seconds of drift)
uniform float length_m = 140.0;       // the cone's length
uniform bool debug_flat = false;     // development: the cone drawn flat
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

float h3(vec3 p) {
	uvec3 q = uvec3(ivec3(floor(p)) + ivec3(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u) ^ (q.z * 2798796415u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u;
	return float(h) * (1.0 / 4294967295.0);
}
float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void fragment() {
	// View space: the eye at the origin.
	vec3 dir = normalize(VERTEX);
	float t_far = length(VERTEX);
	float depth = texture(depth_texture, SCREEN_UV).r;
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float t_scene = length(scene.xyz / scene.w);
	float t1 = min(t_far, t_scene);
	vec3 apex = (VIEW_MATRIX * vec4(lamp_position, 1.0)).xyz;
	vec3 axis = normalize((VIEW_MATRIX * vec4(lamp_direction, 0.0)).xyz);
	float c2 = cos_half_angle * cos_half_angle;
	vec3 co = -apex;
	float rd = dot(dir, axis), cd = dot(co, axis);
	float qa = rd * rd - c2;
	float qb = 2.0 * (rd * cd - c2 * dot(dir, co));
	float qc = cd * cd - c2 * dot(co, co);
	bool inside = cd > 0.0 && qc > 0.0;
	float t0 = 0.0;
	if (!inside) {
		float disc = qb * qb - 4.0 * qa * qc;
		t0 = t1;
		if (disc > 0.0 && abs(qa) > 1e-6) {
			float s = sqrt(disc);
			float ra = (-qb - s) / (2.0 * qa), rb = (-qb + s) / (2.0 * qa);
			float lo = min(ra, rb), hi = max(ra, rb);
			// The nearest crossing on the beam's own (forward) sheet of the double cone.
			if (lo > 0.0 && dot(dir * lo - apex, axis) > 0.0) t0 = lo;
			else if (hi > 0.0 && dot(dir * hi - apex, axis) > 0.0) t0 = hi;
		}
	}
	float light = 0.0;
	if (t1 > t0) {
		// A lamp's light falls off as 1/r^2, and the integral of 1/r^2 along a line is an
		// arctangent: the glow is strongest in the first metres of the beam and fades out
		// ahead, as rain round a headlight does (1/r, the lamp's own softer attenuation, lit a
		// long bright tube out to the cone's end).
		float tc = dot(apex, dir);
		float h = max(length(dir * tc - apex), 1.1);
		light = (atan((t1 - tc) / h) - atan((t0 - tc) / h)) / h;
		// Brightest along the beam's axis, soft to its edge; fading out before the cone ends.
		vec3 mid = dir * mix(t0, t1, .5) - apex;
		float c = dot(normalize(mid), axis);
		// (A wide, squared fall from the axis: with a soft edge only over the outer part, the cone's
		// outline showed on the ground ahead as a grey disc, 7 December 2026.)
		float edge = smoothstep(cos_half_angle, 1.0, c);
		light *= edge * edge;
		light *= 1.0 - smoothstep(length_m * .15, length_m * .7, length(mid));
		// Towards the lamp (an oncoming train) much brighter than from behind it.
		float into = max(-rd, 0.0);
		light *= .35 + 2.4 * pow(into, 6.0) + .35 * pow(max(rd, 0.0), 2.0);
		// Rain hangs in sheets that drift through the beam.
		vec3 world_mid = (INV_VIEW_MATRIX * vec4(dir * mix(t0, t1, .4), 1.0)).xyz;
		float sheets = vnoise(world_mid * vec3(.18, .05, .18) + vec3(0.0, sheet_phase * .6, sheet_phase * .25));
		light *= .55 + .9 * sheets;
	}
	ALBEDO = debug_flat ? vec3(.3, .0, .0) : colour * light * strength;
}
