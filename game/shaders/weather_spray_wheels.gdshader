shader_type spatial;
// The water off a bogie's wheels (game/weather_spray.gd). One instance per bogie near the eye.
// Basis: x the way the train runs, y up, z right; origin the bogie's middle at the rail top.
// INSTANCE_CUSTOM: x seed, y how hard, z speed (m/s), w metres behind the nose. UV2.x the quad: the
// even ones the left rail, the odd ones the right; two in five from the leading axle. Each is a
// throw off the wheel's back: out and up, left behind, falling and thinning within a few metres.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords, specular_disabled, ambient_light_disabled;
#include "res://game/shaders/weather_spray_common.gdshaderinc"
uniform float amount = 1.0;

void vertex() {
	quad = UV;
	float q = UV2.x;
	vec3 along = MODEL_MATRIX[0].xyz, right = MODEL_MATRIX[2].xyz, base = MODEL_MATRIX[3].xyz;
	float seed = INSTANCE_CUSTOM.x, k = INSTANCE_CUSTOM.y, speed = INSTANCE_CUSTOM.z;
	float side = mod(q, 2.0) < .5 ? -1.0 : 1.0;
	float axle = mod(floor(q * .5), 2.0) < .5 ? 1.35 : -1.35;
	float period = .34;
	float at = now / period + floor(q * .5) * .1 + sp_hash(seed + q);
	float n = floor(at), u = at - n;
	float r1 = sp_hash(seed + q * 1.7 + n * 2.3), r2 = sp_hash(seed * 1.9 + q * 3.1 + n * 1.1), r3 = sp_hash(seed + q * 5.3 + n * .7);
	float age = u * period;
	// Thrown backwards off the tread: it keeps a third to two thirds of the train's way.
	float back = speed * mix(.35, .7, r1) * age;
	float out_m = .86 + mix(.3, 2.6, r2) * age * 1.6 + .1;
	float up = .06 + mix(.8, 3.2, r3) * k * age - 3.0 * age * age;
	vec3 p = vec3(axle - .45 - back, max(up, .08), side * out_m);
	float size = mix(.16, .62, sqrt(u)) * mix(.8, 1.3, r1);
	float alpha = smoothstep(0.0, .08, u) * (1.0 - smoothstep(.45, 1.0, u)) * k * .42;
	if (speed < 0.0) {
		// Hot brakes after a stop in the rain: wisps of steam curling up from the wheels.
		period = 2.6;
		at = now / period + sp_hash(seed + q * 2.3); n = floor(at); u = at - n;
		r1 = sp_hash(seed + q * 1.7 + n * 2.3); r2 = sp_hash(seed * 1.9 + q * 3.1 + n * 1.1);
		p = vec3(axle + (r1 - .5) * .5 + sin(u * 5.0 + r2 * 6.0) * .10, .35 + u * mix(1.0, 2.3, r2), side * (1.0 + u * .45 + r1 * .2));
		size = mix(.16, .75, u) * mix(.8, 1.2, r2);
		alpha = q > 11.5 ? 0.0 : smoothstep(0.0, .15, u) * (1.0 - smoothstep(.2, 1.0, u)) * k * .32;
	}
	vec3 at_w = base + along * p.x + right * p.z + vec3(0.0, p.y, 0.0);
	vec3 to_eye = CAMERA_POSITION_WORLD - at_w;
	float dist = max(length(to_eye), .01);
	alpha *= amount * smoothstep(.5, 1.8, dist) * (1.0 - smoothstep(50.0, 75.0, dist));
	puff = vec4(alpha, seed + q * 3.1 + n * 1.3, .35 + u * .5, speed < 0.0 ? 0.0 : 1.0);
	half_m = size; over = p.y;
	if (alpha < .004) {
		VERTEX = base;
	} else {
		vec3 view = to_eye / dist;
		// A streak along its way past the eye, turned to it.
		vec3 up_w = normalize(cross(view, along) + vec3(0.0, 1e-4, 0.0));
		if (up_w.y < 0.0) up_w = -up_w;
		float shown = length(cross(view, along));
		vec3 side_w = normalize(cross(up_w, view));
		VERTEX = at_w + side_w * quad.x * size * (speed < 0.0 ? 1.0 : mix(1.0, 2.6, shown)) + up_w * quad.y * size;
	}
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec2 d = sp_puff(quad, 1.0);
	// Torn along the way it flies.
	float streaks = texture(noise_map, vec2(quad.x * .10 + puff.y * .37, quad.y * .55 + puff.y * .61)).g;
	float flecks = texture(drops_map, vec2(quad.x * .40 + puff.y * .7, quad.y * .26 + puff.y * .3)).r;
	float a = puff.w < .5 ? puff.x * d.x * 2.2 : puff.x * d.x * (.4 + 1.9 * smoothstep(.35, .75, streaks)) + puff.x * flecks * (1.0 - smoothstep(.5, 1.0, dot(quad, quad))) * 2.2;
	if (a < .003) discard;
	a *= sp_soft(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX, max(half_m * .4, .12));
	ALPHA = clamp(1.0 - exp(-a * 1.5), 0.0, .92);
	ALBEDO = vec3(.86, .89, .92) * d.y;
	EMISSION = sky_light * mix(d.y, 1.1, flecks * .5) * mix(.10, .62, daylight);
	ROUGHNESS = 1.0;
}

void light() {
	float mu = max(-dot(LIGHT, VIEW), 0.0);
	vec3 l = LIGHT_COLOR * ATTENUATION / PI;
	l *= min(1.0, 2.2 / max(dot(l, vec3(.3, .59, .11)), 1e-4));
	DIFFUSE_LIGHT += l * (.5 + 1.8 * mu * mu * mu * mu);
}
