shader_type spatial;
// The plume a passing train leaves (game/weather_spray.gd, docs/wet-weather.md "A train goes past
// in the rain"). One instance per slot of track. INSTANCE_CUSTOM: x when the nose went by, y when
// the tail did (1e9: not yet), z how hard the nose threw water, w the slot's seed. COLOR: r speed
// (/40 m/s), g what is on the left (weather_spray_common.gdshaderinc sp_is), b on the right, a which train (0..2).
// Basis: x the way the train runs, y up, z right; origin the track's middle at the rail top.
// UV2.x the quad: 0-1 the mist beside the train (left, right), 2-4 the wake, 5-6 the bow's (left,
// right). Mist is a flat ribbon drawn out along the track, densest at the rails; the drops you can
// see fly in weather_spray_drops.gdshader. Everything is worked out from the clock: each is born
// again every `period` while the train runs by, and its last birth before the tail is what stays.
// Lit at its corners, not at every pixel: tens of puffs lie over one another and every lamp of a
// station would be worked out for each (most of what the wake cost).
render_mode fog_disabled, vertex_lighting, diffuse_lambert_wrap, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords, specular_disabled, ambient_light_disabled;
#include "res://game/shaders/weather_spray_common.gdshaderinc"
uniform vec4 trains[4];
uniform vec3 wind = vec3(0.0);
uniform float amount = 1.0;
uniform float share = .30; // of the wake's puffs, by the graphics quality (weather_spray.gd)

void vertex() {
	float q = UV2.x;
	quad = UV;
	vec3 along = MODEL_MATRIX[0].xyz, right = MODEL_MATRIX[2].xyz, base = MODEL_MATRIX[3].xyz;
	float t_nose = INSTANCE_CUSTOM.x, t_tail = INSTANCE_CUSTOM.y, seed = INSTANCE_CUSTOM.w;
	float k = INSTANCE_CUSTOM.z;
	float speed = COLOR.r * 40.0;
	vec4 its = trains[int(COLOR.a * 3.0)];
	float since_nose = now - t_nose, since_tail = now - t_tail;
	bool gone = t_tail < 1.0e8;
	if (!gone) { speed = max(its.x, .1); }
	float r0 = sp_hash(seed + q * 3.7);
	float alpha = 0.0, size = 1.0, age = 0.0;
	vec3 p = vec3(0.0); // along, up, right
	puff = vec4(0.0); half_m = 1.0; over = 1.0; shape = vec3(1.0, 0.0, 1.0);
	float len = 1.0;      // half its length along the track
	float clump = sp_clump(base);
	float side = mod(q, 2.0) < .5 ? -1.0 : 1.0;
	if (q > 4.5) side = -side;                    // 5 left, 6 right
	float code = side < 0.0 ? COLOR.g : COLOR.b;
	float wall = sp_is(code, 1.0) ? 1.0 : 0.0;
	float road = sp_is(code, 2.0) ? 1.0 : 0.0;    // a film on a hard road and full flangeways: more to throw
	float deck = sp_is(code, 3.0) ? .45 : 1.0;    // no bed under an open deck: only what lies on the steel
	if (q < 1.5) {
		const float period = 1.05;
		float at = (gone ? min(now, t_tail) : now) / period + r0;
		float n = floor(at);
		float birth = (n - r0) * period;
		if (birth >= t_nose && since_nose > 0.0) {
			age = now - birth;
			float r1 = sp_hash(seed + q + n * 1.7), r2 = sp_hash(seed * 1.3 + q * 5.1 + n * 2.9), r3 = sp_hash(seed * 2.1 + q + n * .7);
			// It builds up along the train: the first vehicles meet clean air.
			float built = mix(.45, 1.0, smoothstep(0.0, 3.0, birth - t_nose + r3));
			float force = gone ? k : its.y;
			float life_now = clamp((gone ? min(age, t_tail - birth) : age) / period, 0.0, 1.0);
			alpha = smoothstep(0.0, .25, life_now) * (1.0 - smoothstep(.55, 1.0, life_now));
			float lasts = mix(1.1, 2.6, r1);
			if (gone) alpha *= 1.0 - smoothstep(lasts * .15, lasts, since_tail);
			alpha *= built * force * mix(.40, .36, wall) * mix(mix(.35, 1.2, clump), 1.5, road) * deck;
			float ran = (1.0 - exp(-age / .8)) * .8 * speed * mix(.28, .50, r2);
			float rise = 1.0 - exp(-age / .6);
			// Between the train and a platform's wall it has nowhere to go but up: thin rags of it
			// stand a hand or two over the coping and drift on across it.
			float up = mix(.30 + .22 * rise, .62 + .38 * rise * r1, wall);
			p = vec3(ran + (r3 - .5) * 1.4, up, side * mix(1.55 + r3 * .4 + rise * 1.1 * r2, 1.66 + r3 * .2 + rise * .5 * r2, wall));
			size = mix(.38, .72, rise) * mix(.85, 1.2, r2);
			len = mix(1.5, 2.9, rise) * mix(.85, 1.25, r3);
			shape = vec3(len, mix(.12, .72, wall), mix(.36, .30, wall));
			puff = vec4(0.0, seed + q * 9.1 + n * 3.3, clamp(life_now * .6 + (gone ? since_tail * .3 : 0.0), 0.0, 1.0), 0.0);
		}
	} else if (q < 4.5) {
		// The wake: sucked in behind the last coach, rolling after it low over the track, then left
		// hanging in shreds.
		age = since_tail - r0 * .35;
		// Most places have none: fewer, thicker ones cost less and lie less evenly.
		if (gone && age > 0.0 && sp_hash(seed * 2.7 + q * 1.3) < share) {
			float r1 = sp_hash(seed + q * 1.9), r2 = sp_hash(seed * 1.7 + q * 4.3), r3 = sp_hash(seed * .9 + q * 2.2);
			// Most of it falls out within a few seconds; the finest hangs on in patches.
			float lasts = mix(3.0, 12.0, r1 * r1);
			alpha = smoothstep(0.0, .22, age) * (.80 * exp(-age / 1.7) + .20) * (1.0 - smoothstep(lasts * .35, lasts, age)) * k * min(.185 / share, .7) * mix(.10, 1.25, clump);
			float ran = (1.0 - exp(-age / 1.3)) * 1.3 * speed * mix(.25, .55, r2);
			float spread = 1.0 - exp(-age / 2.5);
			// Rolls: two counter-turning swirls behind the train's sides, dying away.
			float turn = age * 3.6 * exp(-age * .25) * (r3 < .5 ? -1.0 : 1.0) + r2 * 6.283;
			float swirl = .38 * exp(-age * .45);
			float up = mix(.45, 1.15, r1 * r1) + spread * .30 * r3;
			p = vec3(ran + (r3 - .5) * 3.0, max(up + sin(turn) * swirl, .3), (r2 * 2.0 - 1.0) * (1.1 + spread * 1.9) + cos(turn) * swirl);
			size = mix(.65, 1.05, r3) + spread * .55;
			len = mix(1.7, 2.6, r1) + spread * 1.6;
			shape = vec3(len, .35, mix(1.0, .60, spread));
			puff = vec4(0.0, seed + q * 7.7, clamp(age * .16, 0.0, 1.0), 0.0);
		}
	} else {
		// The bow: water lying on the rail and the bed pushed out and up by the nose, one throw a slot.
		age = since_nose;
		if (age > 0.0 && age < .95) {
			float r1 = sp_hash(seed + q * 1.9), r2 = sp_hash(seed * 1.7 + q * 4.3);
			float u = age / .95;
			alpha = smoothstep(0.0, .06, u) * (1.0 - smoothstep(.55, 1.0, u)) * min(k, 1.3) * mix(.34, .55, road) * deck;
			vec4 b = sp_bow(age, speed, k, wall, road, r1, r2);
			p = vec3(b.x, b.y, side * b.z);
			alpha *= smoothstep(-.10, .10, b.y);
			size = .30 + sqrt(u) * .55;
			len = size * 1.6;
			shape = vec3(len, .3, .7);
			puff = vec4(0.0, seed + q * 5.3, u * .7, 0.0);
		}
	}
	vec3 at_w = base + along * p.x + right * p.z + vec3(0.0, p.y, 0.0);
	// The wind has it once it is off the train.
	float blown = max(age - .8, 0.0);
	at_w += wind * (blown - 1.5 * (1.0 - exp(-blown / 1.5))) * .55;
	vec3 to_eye = CAMERA_POSITION_WORLD - at_w;
	float dist = max(length(to_eye), .01);
	alpha *= amount * smoothstep(.5, 2.6, dist - size * .3) * (1.0 - smoothstep(75.0, 95.0, dist));
	// Those of the wake right before the eye would fill the picture and hide the rest.
	if (q > 1.5 && q < 4.5) alpha *= smoothstep(1.5, 5.0, dist - size * .5);
	if (alpha < .008) {
		VERTEX = base; alpha = 0.0;
	} else {
		vec3 view = to_eye / dist;
		// Seen along the track the puffs of a hundred metres lie one behind another.
		alpha *= mix(1.0, q > 1.5 && q < 4.5 ? .38 : .6, smoothstep(.75, 1.0, abs(dot(view, along))) * smoothstep(6.0, 25.0, dist));
		// Drawn out along the track, turned to the eye.
		vec3 side_w = normalize(cross(vec3(0.0, 1.0, 0.0), view) + vec3(1e-4, 0.0, 0.0));
		vec3 up_w = cross(view, side_w);
		float with = dot(side_w, along);
		VERTEX = at_w + side_w * quad.x * mix(size * 1.1, len, abs(with)) + up_w * quad.y * size;
	}
	puff.x = alpha; half_m = size; over = p.y;
	// Lit from above and, scattering it on, from behind: brightest looking into a lamp.
	ROUGHNESS = 1.0;
	NORMAL = normalize(vec3(0.0, .8, 0.0) - to_eye / dist);
}

void fragment() {
	vec2 d = sp_ribbon(quad);
	float a = puff.x * d.x, shade = d.y;
	if (a < .003) discard;
	// Fine drops all through it while it is fresh, near enough to be seen.
	float fine = (1.0 - smoothstep(8.0, 26.0, -VERTEX.z)) * (1.0 - puff.z);
	if (fine > .02 && a > .01) {
		float drops = texture(drops_map, vec2(quad.x * shape.x * .42, quad.y * half_m * .80) + vec2(fract(puff.y * .37), fract(puff.y * .59) + now * .25)).r;
		a *= mix(1.0, .55 + 3.2 * drops, fine); shade = mix(shade, 1.15, drops * fine);
	}
	a *= sp_soft(SCREEN_UV, VERTEX, INV_PROJECTION_MATRIX, max(half_m * .45, .25));
	ALPHA = clamp(1.0 - exp(-a * 1.4), 0.0, .93);
	ALBEDO = vec3(1.20, 1.24, 1.28) * shade;
	EMISSION = sky_light * shade * mix(.10, .46, daylight);
	ROUGHNESS = 1.0;
}
