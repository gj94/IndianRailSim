shader_type spatial;
// What platform people hold and carry, and the animals among them (game/platform_life_props.gd).
// Vertex colour: rgb the colour, a the part (1 rigid; the animals' parts below). UV: roughness,
// metal. UV2: x how far a point of cloth is from its stick (or along an open wing), y how
// much a lens glows.
// Instance custom data: r seed; a what it is: 0 a thing (g wind 0..1 on the cloth, b the lamp
// lit 0..1), 1 a dog asleep, 2 a crow (g the time it was last startled, b how long it stays away, negative for one on a roof),
// 3 a fan's rotor (g its speed), 4 a clock hand (b 1 for the hour hand), 5 somebody asleep at night,
// 6 moths round a lamp, 7 a dog on its feet (g gait phase, b how much it walks).
// Everything runs on simulation_time: pause freezes it.
render_mode cull_disabled;
uniform float simulation_time = 0.0;
uniform float clock_seconds = 0.0;   // the railway's time of day
uniform float night_lamps = 0.0;      // 1 while the platform lamps burn: moths round them
uniform float sleepers = 0.0;        // 1 in the small hours: people asleep on the platform
varying float glow;
const vec3 CASES[6] = { vec3(0.015, 0.025, 0.09), vec3(0.11, 0.012, 0.015), vec3(0.012, 0.012, 0.014), vec3(0.05, 0.055, 0.02), vec3(0.06, 0.06, 0.065), vec3(0.09, 0.045, 0.02) };
const vec3 SHEETS[6] = { vec3(0.62, 0.60, 0.54), vec3(0.50, 0.48, 0.44), vec3(0.30, 0.36, 0.50), vec3(0.52, 0.42, 0.30), vec3(0.45, 0.24, 0.22), vec3(0.34, 0.44, 0.36) };
const vec3 BAGS[6] = { vec3(0.22, 0.02, 0.015), vec3(0.02, 0.10, 0.04), vec3(0.03, 0.06, 0.22), vec3(0.30, 0.22, 0.10), vec3(0.02, 0.02, 0.025), vec3(0.32, 0.12, 0.02) };

vec2 turn(vec2 p, float a) { float c = cos(a), s = sin(a); return vec2(c * p.x - s * p.y, s * p.x + c * p.y); }
float hash1(float n) { return fract(sin(n * 127.1) * 43758.5453); }

void vertex() {
	float seed = INSTANCE_CUSTOM.r;
	float what = INSTANCE_CUSTOM.a;
	float part = COLOR.a;
	float t = simulation_time;
	vec3 v = VERTEX;
	vec3 tint = vec3(1.0);
	glow = 0.0;
	if (what < 0.5) {
		// Cloth: hangs from the stick and ripples; a passing train's wind lifts and shakes it.
		float w = UV2.x;
		float wind = INSTANCE_CUSTOM.g;
		float ph = t * (4.0 + 9.0 * wind) + seed * 6.28 - w * 5.5;
		v.z += w * (0.018 + 0.05 * wind) * sin(ph) + w * w * 0.02 * sin(ph * 0.37 + 1.0);
		v.y -= w * w * (0.10 - 0.07 * wind) * (0.49 - min(v.y, 0.49) + 0.2);
		v.x -= w * w * 0.05 * (1.0 - wind);
		glow = max(UV2.y, 0.0) * INSTANCE_CUSTOM.b;
		// A porter's load: the case and the bag take a colour from the porter's seed.
		if (UV2.y < -1.5) { tint = BAGS[int(fract(seed * 53.7 + 0.17) * 5.999)]; }
		else if (UV2.y < -0.5) { tint = CASES[int(fract(seed * 31.3 + 0.61) * 5.999)]; }
	} else if (what < 1.5) {
		// The dog: ribs rise and fall, an ear flicks, the tail thumps once in a while.
		vec3 coat = seed < 0.45 ? vec3(0.36, 0.22, 0.10) : (seed < 0.65 ? vec3(0.20, 0.11, 0.05) : (seed < 0.8 ? vec3(0.04, 0.035, 0.03) : vec3(0.50, 0.38, 0.22)));
		tint = coat;
		float breath = sin(t * 1.7 + seed * 40.0);
		if (part > 0.7 && part < 0.9) { v.y += (v.y - 0.02) * 0.06 * breath; v.x *= 1.0 + 0.025 * breath; }
		float flick = smoothstep(0.985, 1.0, sin(t * 0.9 + seed * 17.0));
		if (part > 0.5 && part < 0.7) { v.y += 0.03 * flick * sin(t * 30.0); }
		float wag = smoothstep(0.93, 1.0, sin(t * 0.21 + seed * 9.0));
		if (part > 0.3 && part < 0.5) { v.y += max(0.0, v.z - 0.40) * 0.9 * wag * max(0.0, sin(t * 9.0)); }
	} else if (what > 2.5 && what < 3.5) {
		// A ceiling fan's rotor: g radians a second (0: switched off).
		v.xz = turn(v.xz, t * INSTANCE_CUSTOM.g + seed * 6.283);
	} else if (what > 6.5) {
		// The dog on its feet: g the gait phase (by the distance trotted), b how much it walks 0..1.
		vec3 coat = seed < 0.45 ? vec3(0.36, 0.22, 0.10) : (seed < 0.65 ? vec3(0.20, 0.11, 0.05) : (seed < 0.8 ? vec3(0.04, 0.035, 0.03) : vec3(0.50, 0.38, 0.22)));
		tint = coat;
		float ph = INSTANCE_CUSTOM.g * 6.2831853;
		float go = INSTANCE_CUSTOM.b;
		// A trot: diagonal legs together. Each leg swings about its shoulder or hip.
		float fl = step(0.85, part), fr = step(0.75, part) * step(part, 0.85), hl = step(0.65, part) * step(part, 0.75), hr = step(0.55, part) * step(part, 0.65);
		float swing = (fl + hr) * sin(ph) + (fr + hl) * sin(ph + 3.14159);
		float is_leg = fl + fr + hl + hr;
		if (is_leg > 0.5) {
			float pivot_z = (fl + fr) * -0.19 + (hl + hr) * 0.2;
			v.yz = vec2(0.36, pivot_z) + turn(v.yz - vec2(0.36, pivot_z), 0.5 * swing * go);
		}
		// The body bobs a little at a trot; the head nods; standing, it looks about; the tail waves.
		v.y += 0.012 * go * abs(sin(ph)) * step(0.3, v.y);
		if (part > 0.45 && part < 0.55) {
			float look = (hash1(floor(t * 0.5 + seed * 5.0)) - 0.5) * 1.2 * (1.0 - go);
			v.xz = vec2(0.0, -0.26) + turn(v.xz - vec2(0.0, -0.26), look);
			v.y += (0.012 * sin(ph * 2.0) * go - 0.05 * (1.0 - go) * smoothstep(0.5, 1.0, sin(t * 0.35 + seed * 9.0))) * smoothstep(-0.26, -0.5, v.z);
		}
		if (part > 0.35 && part < 0.45) { v.x += (v.y - 0.46) * 0.5 * sin(t * (4.0 + 5.0 * go) + seed * 7.0); }
	} else if (what > 5.5) {
		// Moths round a lamp, at night only: each scrap of wing goes with its moth (UV2.x) round
		// the lamp on a wandering path of its own, flickering as it beats.
		float id = UV2.x;
		float sp = 1.3 + 2.8 * hash1(id * 7.3 + seed);
		float ph = id * 40.0 + seed * 20.0;
		vec3 c = vec3(sin(t * sp + ph) * (0.18 + 0.5 * hash1(id * 3.1 + seed)),
			0.2 * sin(t * sp * 1.7 + ph * 2.0) - 0.12 - 0.25 * hash1(id * 9.7),
			cos(t * sp * 1.31 + ph * 1.7) * (0.18 + 0.5 * hash1(id * 5.7 + seed)));
		v = (c + v * (0.6 + 0.6 * abs(sin(t * 34.0 + ph)))) * night_lamps;
		glow = 0.9;
	} else if (what > 4.5) {
		// Somebody asleep under a sheet: there in the small hours only; the chest rises and falls.
		if (UV2.y < -2.5) { tint = SHEETS[int(fract(seed * 41.3 + 0.29) * 5.999)]; }
		if (part > 0.7 && part < 0.9) { v.y += (v.y - 0.02) * 0.07 * sin(t * 1.25 + seed * 40.0); }
		v *= sleepers;
	} else if (what > 3.5) {
		// A clock hand: b 0 the minute hand, 1 the hour hand; clockwise seen from in front (+Z).
		float turns = INSTANCE_CUSTOM.b < 0.5 ? clock_seconds / 3600.0 : clock_seconds / 43200.0;
		v.xy = turn(v.xy, -fract(turns) * 6.2831853);
	} else {
		// The crow: looks about, pecks, hops a step; startled, it takes off, and comes back later.
		// (A seed from 2 up is a pigeon: blue-grey, plumper, shorter in the tail, and it stays.)
		float pigeon = step(1.5, seed);
		seed = fract(seed);
		if (pigeon > 0.5) {
			tint = vec3(1.0);
			COLOR.rgb = mix(vec3(0.20, 0.23, 0.29), vec3(0.34, 0.36, 0.40), step(0.06, COLOR.r)) * (0.8 + 0.4 * hash1(seed * 3.0));
			v.x *= 1.25; v.z *= 0.86; v.y *= 0.92;
		}
		float since = t - INSTANCE_CUSTOM.g;
		// (b below zero: perched on a roof ridge, where it keeps its place between flights.)
		float perched = step(INSTANCE_CUSTOM.b, 0.0);
		float away = abs(INSTANCE_CUSTOM.b);
		float out_f = smoothstep(0.0, 3.5, since);                      // leaving
		float back_f = smoothstep(away - 4.0, away, since);            // returning
		float flight = since < 0.0 ? 0.0 : clamp(out_f - back_f, 0.0, 1.0);
		float airborne = step(0.02, flight) * step(since, away);
		// On the ground: a hop every few seconds between spots of its own.
		float period = 3.0 + 4.0 * hash1(seed * 31.0);
		float k = floor(t / period + seed * 10.0);
		float f = fract(t / period + seed * 10.0);
		float go = smoothstep(0.86, 1.0, f);
		vec2 from = (vec2(hash1(k + seed), hash1(k * 1.7 + seed + 3.0)) - 0.5) * 0.9;
		vec2 to = (vec2(hash1(k + 1.0 + seed), hash1((k + 1.0) * 1.7 + seed + 3.0)) - 0.5) * 0.9;
		float grounded = (1.0 - perched) * (1.0 - airborne);
		vec2 spot = mix(from, to, go) * grounded;
		float hop = sin(go * 3.14159) * 0.05 * grounded;
		float peck = smoothstep(0.55, 0.62, f) * (1.0 - smoothstep(0.70, 0.76, f)) * step(0.5, hash1(k * 3.1 + seed)) * (1.0 - airborne);
		float look = (hash1(floor(t * 0.8 + seed * 5.0)) - 0.5) * 1.6 * (1.0 - peck) * (1.0 - airborne);
		// Head and neck.
		if (part > 0.7 && part < 0.9) {
			v.xz = vec2(0.0, -0.05) + turn(v.xz - vec2(0.0, -0.05), look);
			v.yz = vec2(0.13, -0.03) + turn(v.yz - vec2(0.13, -0.03), 1.25 * peck);
		}
		// The body tips forward to peck, and levels out in flight.
		float tip = 0.55 * peck - 0.3 * airborne;
		v.yz = vec2(0.08, 0.0) + turn(v.yz - vec2(0.08, 0.0), tip);
		// Wings open and beat.
		if (part > 0.45 && part < 0.7) {
			float side = part > 0.55 ? -1.0 : 1.0;
			float beat = sin(t * 23.0 + seed * 9.0) * 0.95 + 0.15;
			vec2 open = turn(vec2(side * (0.05 + UV2.x * 0.27), 0.0), side * beat);
			vec3 spread = vec3(open.x, 0.135 + open.y, v.z * 0.6 + 0.02);
			v = mix(v, spread, airborne);
		}
		// Up and away along its own heading, in an arc; back the same way.
		float dist = flight * (26.0 + 22.0 * hash1(seed * 7.0));
		float height = sin(min(flight, 1.0) * 1.5708) * (7.0 + 6.0 * hash1(seed * 13.0));
		float gone = step(0.999, flight);
		v *= 1.0 - gone;
		v += vec3(spot.x, hop + height, spot.y - dist);
	}
	VERTEX = v;
	COLOR.rgb *= tint;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = UV.x;
	METALLIC = UV.y;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	EMISSION = COLOR.rgb * glow * 5.0;
}
