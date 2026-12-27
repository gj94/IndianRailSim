shader_type spatial;
// The water a train shakes off a bridge (game/weather_spray.gd, docs/wet-weather.md "Crossings and
// bridges"): off the girders and between the sleepers of an open steel deck, over the kerb and out of
// the drain spouts of a concrete one, falling to the river or the ground; and where it falls on
// water, the pock marks. One instance per slot of track on a bridge, on the spray's clock.
// INSTANCE_CUSTOM: x when the nose went by, y when the tail did (1e9: not yet), z strength, w seed.
// COLOR: r metres from the deck's underside down to the water or ground, g the deck's underside
// below the rails, b half the deck's width (+ 100: only its right side is open air, - 100: only
// its left), a what it is: 3 steel over land, 4 concrete over land, + 10 over water.
// UV2.x the quad: 0-7 falling, 8-9 the marks on the water. As weather_spray_drops.gdshader it is
// added to what is behind and marked for temporal anti-aliasing.
render_mode blend_sub, fog_disabled, vertex_lighting, diffuse_lambert_wrap, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords, specular_disabled, ambient_light_disabled;
#include "res://game/shaders/weather_spray_common.gdshaderinc"
uniform float amount = 1.0;
varying float ring;    // 0 a falling drop's quad, else how far its mark on the water has run, 0..1

void vertex() {
	float q = UV2.x;
	quad = UV;
	vec3 along = MODEL_MATRIX[0].xyz, right = MODEL_MATRIX[2].xyz, base = MODEL_MATRIX[3].xyz;
	float t_nose = INSTANCE_CUSTOM.x, t_tail = INSTANCE_CUSTOM.y, k = min(INSTANCE_CUSTOM.z, 1.2), seed = INSTANCE_CUSTOM.w;
	float height = COLOR.r, under = COLOR.g, half_w = COLOR.b;
	bool on_water = COLOR.a > 9.0;
	bool steel = mod(COLOR.a, 10.0) < 3.5;
	float only = half_w > 50.0 ? 1.0 : (half_w < -50.0 ? -1.0 : 0.0);
	half_w -= only * 100.0;
	bool gone = t_tail < 1.0e8;
	float since_tail = gone ? now - t_tail : -1.0;
	// Falling through the air: at most about 7.5 m/s for drops of this size.
	const float VT = 7.5, G = 9.8;
	float falls = VT / G * acosh(exp(max(height, .3) * G / (VT * VT)));
	bool mark = q > 7.5;
	float period = mark ? .55 : falls + .15;
	float r0 = sp_hash(seed + q * 3.7);
	float at = now / period + r0;
	float n = floor(at), birth = (n - r0) * period, age = now - birth;
	float r1 = sp_hash(seed + q + n * 1.7), r2 = sp_hash(seed * 1.3 + q * 5.1 + n * 2.9), r3 = sp_hash(seed * 2.1 + q + n * .7);
	// How much runs off when this drop let go: at once under the engine, dying away behind the tail,
	// the last of it dripping for a quarter of a minute.
	float let_go = mark ? birth - falls : birth;
	float much = smoothstep(0.0, .5, let_go - t_nose);
	if (gone) { float late = max(let_go - t_tail, 0.0); much *= .75 * exp(-late / 2.2) + .25 * exp(-late / 7.0); }
	float side = r2 < .5 ? -1.0 : 1.0;
	if (only != 0.0) side = only;
	float alpha = 0.0, across;
	if (steel) {
		// Down the girders and through between the sleepers; a third of it off the footways' edges.
		across = r3 < .66 ? side * mix(.75, 1.35, sp_hash(r1 * 91.0 + seed)) : side * 3.1;
		alpha = .55;
	} else {
		// Over the kerb here and there, and in a stream from the spouts, one every few metres.
		float spout = step(.62, sp_hash(floor(seed * 7.0)));
		across = side * (half_w + mix(.02, .25, r3) + spout * .15);
		alpha = mix(.22, .95, spout);
	}
	alpha *= much * k * step(r1, .25 + .75 * much);
	vec3 p = vec3((r2 - .5) * 1.3, 0.0, across);
	vec3 to_eye;
	ring = 0.0;
	if (mark) {
		float u = age / period;
		p.y = -under - height + .05;
		ring = max(u, .02);
		half_m = mix(.10, .55, u);
		alpha *= on_water ? (1.0 - u) * .8 : 0.0;
	} else {
		p.y = -under - VT * VT / G * log(cosh(G * age / VT));
		alpha *= step(-under - height, p.y) * smoothstep(0.0, .06, age);
		half_m = .22 + .16 * r3;
	}
	vec3 at_w = base + along * p.x + right * p.z + vec3(0.0, p.y, 0.0);
	to_eye = CAMERA_POSITION_WORLD - at_w;
	float dist = max(length(to_eye), .01);
	alpha *= amount * smoothstep(.4, 1.6, dist) * (1.0 - smoothstep(60.0, 90.0, dist));
	float len = mix(.35, 1.0, smoothstep(0.0, .7, age));
	puff = vec4(alpha, seed + q * 9.1 + n * 3.3, 0.0, 1.0); over = p.y; shape = vec3(len, 0.0, 1.0);
	if (alpha < .01) {
		VERTEX = base;
	} else if (mark) {
		VERTEX = at_w + vec3(quad.x, 0.0, quad.y) * half_m;
	} else {
		// Hung along the fall (the streaks lie along the quad's x), turned to the eye.
		vec3 side_w = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye / dist) + vec3(1e-4, 0.0, 0.0));
		VERTEX = at_w + vec3(0.0, 1.0, 0.0) * quad.x * len + side_w * quad.y * half_m;
	}
	ROUGHNESS = 1.0;
	NORMAL = normalize(vec3(0.0, .8, 0.0) - to_eye / dist);
}

void fragment() {
	float a;
	if (ring > 0.0) {
		float r = length(quad);
		a = puff.x * (smoothstep(.62, .82, r) * (1.0 - smoothstep(.86, 1.0, r)) * .7 + (1.0 - smoothstep(0.0, .25, r)) * (1.0 - ring));
	} else {
		// Threads that have not broken up yet, thinning out as they fall, and the drops they break into.
		float s = puff.y;
		float strand = texture(noise_map, vec2(quad.x * shape.x * .09 + fract(s * .371), quad.y * half_m * 2.4 + fract(s * .713))).g;
		float ends = (1.0 - quad.x * quad.x) * (1.0 - quad.y * quad.y);
		a = puff.x * (smoothstep(.52, .74, strand) * ends * .75 + sp_drops(quad) * 1.3);
	}
	if (a < .02) discard;
	a = min(a, 1.0);
	ALPHA = a > .03 ? 1.5 : .001;
	float k = a / ALPHA;
	ALBEDO = -vec3(.95, .98, 1.02) * k;
	EMISSION = -sky_light * k * mix(.12, .58, daylight);
	ROUGHNESS = 1.0;
}
