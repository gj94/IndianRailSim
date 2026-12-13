// Birds that fly, stand, stalk and perch with no script behind them (agent skywater,
// 13 Dec 2026, docs/sky-water-life.md). One MultiMesh instance is one bird; everything it
// does comes from its instance custom data, a few uniforms and `clock`.
//
// Mesh (game/sky_water_meshes.gd): VERTEX the flying pose, CUSTOM0.xyz the standing pose,
// CUSTOM0.w the neck's share of a strike, UV.x metres out along the wing, UV.y the wrist.
// Instance custom data:
//   mode 0 (on the ground or a perch): r seed, g the clock at which the group was put up
//          (-1: never), b the way they fly off (turns, 0..1), a spare
//   mode 1 (wheeling round the instance's origin): r seed, g radius / 100, b height / 100, a phase
//   mode 2 (crossing the sky on a line through the origin): r seed, g heading (turns),
//          b height / 100, a phase
shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, diffuse_lambert, specular_disabled;

// The clock is the renderer's TIME (wraps at 3600 s), so that the frame before is worked out
// with the time before: the motion vectors are then right, and temporal anti-aliasing keeps
// a small fast bird instead of blending it away. `clock_shift` is for tools only.
uniform float clock_shift = 0.0;
uniform float active = 1.0;     // share of these birds that are out now (hour, rain)
uniform int mode = 0;
uniform float flap_rate = 3.0;  // beats a second
uniform float flap_amp = .85;   // radians at the shoulder
uniform float glide = 0.0;      // share of the time on set wings
uniform float speed = 10.5;     // metres a second in the air
uniform vec4 loop_shape = vec4(70.0, 40.0, 10.0, 22.0); // mode 0's flight: out, across, up (m), seconds
uniform float sortie_period = 0.0; // mode 0: a flight of its own every so many seconds (0: only when put up)
uniform float stalk = 0.0;      // mode 0: radius of the slow walk (0: stays put)
uniform float strike = 0.0;     // mode 0: how often the head goes down (0..1)
uniform vec3 neck_pivot = vec3(0.0);
uniform float spread = 6.0;     // how loose a flock is, metres
uniform float formation = 0.0;  // mode 2: 0 a loose bunch .. 1 a V
uniform float line_length = 3000.0;
uniform float wander = 60.0;     // mode 2: how far the line swings from side to side, metres
uniform float brightness = 1.0;
uniform float big = 1.0;         // development: draws every bird this many times its size
uniform float mark = 0.0;        // development: 1 makes every bird glow magenta (to find them in a picture)

float h1(float n) { return fract(sin(n * 127.1 + 3.7) * 43758.5453); }

// Mode 0's flight, u 0..1: off along the line, out over the fields and round again to where it stood.
vec3 loop_at(float u, vec2 away, float turn, float seed) {
	float a = 6.2831853 * u;
	vec2 tg = vec2(-away.y, away.x) * turn;
	float air = smoothstep(0.0, .12, u) * (1.0 - smoothstep(.86, 1.0, u));
	vec2 xz = away * loop_shape.x * (.5 - .5 * cos(a)) + tg * loop_shape.y * sin(a);
	xz += (tg * (h1(seed * 71.0) - .5) + away * (h1(seed * 43.0) - .5)) * spread * air;
	float y = loop_shape.z * (.75 + .5 * h1(seed * 19.0)) * (smoothstep(0.0, .22, u) - smoothstep(.72, 1.0, u)) + h1(seed * 83.0) * spread * .3 * air;
	return vec3(xz.x, y, xz.y);
}

vec3 wheel_at(float t, float radius, float height, float phase, float turn) {
	float th = t * speed / radius * turn + phase * 6.2831853;
	vec3 p = vec3(cos(th), 0.0, sin(th)) * radius * (1.0 + .22 * sin(th * .37 + phase * 20.0));
	p += vec3(sin(t * .031 + phase * 9.0), 0.0, cos(t * .023 + phase * 5.0)) * radius * .5;
	p.y = height * (1.0 + .10 * sin(th * .21 + phase * 3.0));
	return p;
}

void vertex() {
	float clock = TIME + clock_shift;
	vec4 ic = INSTANCE_CUSTOM;
	float seed = ic.r;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float scale = length(MODEL_MATRIX[0].xyz) * big;
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 fly = VERTEX;
	vec3 st = CUSTOM0.xyz;
	float flapping = 1.0;   // 0 on set wings
	float hurry = 1.0;
	float w_stand = 0.0;
	vec3 off = vec3(0.0);
	vec3 fwd = vec3(0.0, 0.0, -1.0);
	float bank = 0.0;
	vec3 stand_at = vec3(0.0);
	vec3 stand_fwd = -normalize(MODEL_MATRIX[2].xyz);

	if (mode == 0) {
		// Standing: a slow walk in steps round a small circle, the head going down now and then.
		float sr = stalk * (.6 + .8 * h1(seed * 7.0));
		if (sr > 0.0) {
			float s2 = clock / 7.0 + seed * 31.0;
			float th = (floor(s2) + smoothstep(0.0, .45, fract(s2))) * .45 / max(sr, .5) + seed * 6.2831853;
			stand_at = vec3(cos(th), 0.0, sin(th)) * sr;
			stand_fwd = vec3(-sin(th), 0.0, cos(th));
		}
		float s3 = clock * .33 + seed * 20.0;
		float f3 = fract(s3);
		float peck = step(1.0 - strike, h1(floor(s3) + seed * 3.0)) * smoothstep(0.0, .22, f3) * (1.0 - smoothstep(.42, .8, f3));
		float ang = -1.25 * peck * CUSTOM0.w;
		vec3 q = st - neck_pivot;
		st = neck_pivot + vec3(q.x, q.y * cos(ang) - q.z * sin(ang), q.y * sin(ang) + q.z * cos(ang));
		// In the air: put up by the train (the manager writes the clock into g) or on its own.
		w_stand = 1.0;
		float dur = loop_shape.w;
		float dt = -1.0;
		if (ic.g >= 0.0) {
			dt = clock - ic.g;
			if (dt < 0.0) dt += 3600.0;
			dt -= h1(seed * 57.0) * 1.8;
		}
		if (sortie_period > 0.0 && (dt < 0.0 || dt > dur)) {
			float period = sortie_period * (.6 + .8 * h1(seed * 13.0));
			dt = mod(clock + h1(seed * 29.0) * period, period);
		}
		float u = dt / dur;
		if (u > 0.0 && u < 1.0) {
			float turn = fract(ic.b * 37.0) > .5 ? 1.0 : -1.0;
			vec2 away = vec2(cos(ic.b * 6.2831853), sin(ic.b * 6.2831853));
			off = loop_at(u, away, turn, seed);
			fwd = normalize(loop_at(min(u + .004, 1.0), away, turn, seed) - loop_at(max(u - .004, 0.0), away, turn, seed) + vec3(0.0, 1e-5, 0.0));
			w_stand = 1.0 - smoothstep(0.0, .035, u) * (1.0 - smoothstep(.955, 1.0, u));
			bank = .30 * turn * smoothstep(.05, .2, u) * (1.0 - smoothstep(.8, .95, u)); // the inside wing down
			hurry = 1.0 + .5 * (1.0 - smoothstep(0.0, .2, u));
			// Wings set for the last of the way down.
			flapping = 1.0 - .8 * smoothstep(.84, .93, u) * (1.0 - smoothstep(.95, .99, u));
		}
	} else if (mode == 1) {
		float radius = ic.g * 100.0;
		float turn = h1(ic.a * 53.0) > .5 ? 1.0 : -1.0;
		float t = clock - h1(seed * 57.0) * spread * 1.5 / speed;
		off = wheel_at(t, radius, ic.b * 100.0, ic.a, turn);
		vec3 ahead = wheel_at(t + .15, radius, ic.b * 100.0, ic.a, turn);
		fwd = normalize(ahead - off);
		vec3 side = normalize(cross(fwd, up));
		off += side * (h1(seed * 71.0) - .5) * spread + up * (h1(seed * 83.0) - .5) * spread * .5;
		bank = -atan(speed * speed / (9.81 * radius)) * turn; // into the turn: the inside wing down
	} else {
		float hd = ic.g * 6.2831853;
		vec3 dir = vec3(cos(hd), 0.0, sin(hd));
		vec3 side = vec3(-dir.z, 0.0, dir.x);
		float back = h1(seed * 57.0) * spread * 1.5;
		float lat = mix((h1(seed * 71.0) - .5) * spread, (h1(seed * 71.0) > .5 ? 1.0 : -1.0) * back * .75, formation);
		float s = mod(clock * speed + ic.a * line_length - back, line_length) - line_length * .5;
		float swing = sin(s * .004 + ic.a * 30.0) * wander;
		off = dir * s + side * (lat + swing) + up * (ic.b * 100.0 + (h1(seed * 83.0) - .5) * spread * .3 + wander * .1 * sin(s * .011 + ic.a * 11.0));
		fwd = normalize(dir + side * cos(s * .004 + ic.a * 30.0) * .004 * wander);
	}

	// The wing beat: the arm from the shoulder, the hand from the wrist a little behind it.
	float wd = UV.x;
	if (wd > 0.0) {
		float sx = sign(fly.x);
		float ph = (clock * flap_rate * hurry * (.9 + .2 * h1(seed * 3.0)) + seed * 17.0) * 6.2831853;
		float beat = glide > 0.0 ? smoothstep(glide - .08, glide + .08, .5 + .5 * sin(clock * .9 * (.6 + h1(seed * 5.0)) + seed * 40.0)) : 1.0;
		beat *= flapping;
		float a1 = mix(.14, flap_amp * (sin(ph) * .85 + .1), beat);
		float a2 = a1 + mix(-.06, flap_amp * .42 * sin(ph - 1.1), beat);
		float d1 = min(wd, UV.y);
		float d2 = max(wd - UV.y, 0.0);
		float shoulder = abs(fly.x) - wd;
		fly.x = sx * (shoulder + d1 * cos(a1) + d2 * cos(a2));
		fly.y += d1 * sin(a1) + d2 * sin(a2);
	}

	vec3 f = normalize(fwd);
	vec3 r = normalize(cross(f, up));
	vec3 u2 = cross(r, f);
	vec3 rb = r * cos(bank) + u2 * sin(bank);
	vec3 ub = u2 * cos(bank) - r * sin(bank);
	vec3 world_fly = origin + stand_at + off + scale * (rb * fly.x + ub * fly.y - f * fly.z);
	vec3 normal_fly = rb * NORMAL.x + ub * NORMAL.y - f * NORMAL.z;
	vec3 sr3 = normalize(cross(stand_fwd, up));
	vec3 world_stand = origin + stand_at + scale * (sr3 * st.x + up * st.y - stand_fwd * st.z);
	vec3 normal_stand = sr3 * NORMAL.x + up * NORMAL.y - stand_fwd * NORMAL.z;
	vec3 world = mix(world_fly, world_stand, w_stand);
	// Not out at this hour or in this rain: drawn as nothing.
	float shown = smoothstep(0.0, .04, active - h1(seed * 91.0) * .96);
	world = origin + (world - origin) * shown;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * normalize(mix(normal_fly, normal_stand, w_stand)));
}

void fragment() {
	ALBEDO = COLOR.rgb * brightness;
	ROUGHNESS = .85;
	EMISSION = vec3(6.0, 0.0, 6.0) * mark;
}
