shader_type spatial;
// Hot particles thrown off a train: brake-block sparks at the wheel treads and molten
// drops from a pantograph arc (game/brake_sparks.gd, docs/night-effects.md). One
// MultiMesh at the world origin; each instance is a burst of sparks from one place, and
// the mesh holds one quad per spark (its number in VERTEX.z). The whole flight of every
// spark is worked out here from the burst's launch, so the CPU writes a burst once:
//   MODEL_MATRIX[3].xyz  where it was thrown (world)
//   MODEL_MATRIX[0].xyz  its mean velocity then (m/s, world)
//   MODEL_MATRIX[1].xyz  (height over the ground it lands on, drag time constant s, gravity scale)
//   MODEL_MATRIX[2].xyz  (streak exposure s, width m, spray m/s about the mean velocity)
//   INSTANCE_CUSTOM      (time thrown, life s, seed 0..1, brightness; negative: copper drops)
// Each spark takes its own spray, drag, life and a moment's delay from the seed and its
// number. Air drag is linear in the velocity (a small hot particle slows within a tenth of
// a second): v(t) = vt + (v0 - vt) e^(-t/tau), vt = g tau. In the train's own frame the
// sparks stream backwards and down from the wheel; from the lineside they flash down onto
// the rail, glance off it and go out.
// Drawn as a streak from where it was `exposure` seconds ago to where it is (as the eye
// and a camera shutter see a spark), at least `min_pixels` wide so it never flickers out
// below a pixel, dimmed (to half at most) by as much as it is widened.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
global uniform float train_night_glow;
uniform float now = 0.0;
uniform float min_pixels = 1.5;
// By day a spark is a faint fleck in the shade under the coach.
uniform float day_level = .35;
// Temporal anti-aliasing averages a thin moving streak with the dark it crossed: a third
// as bright, or less. With TAA (or FSR 2) on, game/train_effects.gd sets this to make it up.
uniform float taa_gain = 1.0;
varying float strength;
varying float age;
varying vec3 tint;
varying float flick_seed;
varying float lengthwise;

float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

vec3 fly(vec3 p0, vec3 v0, float tau, float gravity, float t) {
	vec3 vt = vec3(0.0, -9.81 * gravity * tau, 0.0);
	return p0 + vt * t + (v0 - vt) * tau * (1.0 - exp(-t / tau));
}

vec3 speed_at(vec3 v0, float tau, float gravity, float t) {
	vec3 vt = vec3(0.0, -9.81 * gravity * tau, 0.0);
	return vt + (v0 - vt) * exp(-t / tau);
}

// Where it is t seconds on. A spark that reaches the ground (the rail head and ballast, or a
// roof, `drop` below where it was thrown) glances off it: it keeps a third of its speed
// along the ground, kicked aside (`kick`), and slows faster. `landed`: seconds since then.
vec3 flight(vec3 p0, vec3 v0, float tau, float gravity, float drop, float t, vec3 kick, out float landed) {
	landed = -1.0;
	float ground = p0.y - drop;
	vec3 p = fly(p0, v0, tau, gravity, t);
	if (p.y >= ground) return p;
	float tc = t;
	for (int i = 0; i < 5; i++) {
		float above = fly(p0, v0, tau, gravity, tc).y - ground;
		float vy = speed_at(v0, tau, gravity, tc).y;
		tc = clamp(tc - above / min(vy, -.01), 0.0, t);
	}
	vec3 at = fly(p0, v0, tau, gravity, tc);
	at.y = ground;
	vec3 v = speed_at(v0, tau, gravity, tc);
	float along = length(v.xz);
	vec3 slide = vec3(v.x, 0.0, v.z) * .35 + kick * along * .3;
	float tb = tau * .6;
	landed = t - tc;
	return at + slide * tb * (1.0 - exp(-landed / tb));
}

void vertex() {
	float k = VERTEX.z;
	float seed = INSTANCE_CUSTOM.z * 97.0 + k * 13.17;
	float h_life = hash(seed + 1.0);
	float h_tau = hash(seed + 2.0);
	float h_delay = hash(seed + 3.0);
	vec3 r = vec3(hash(seed + 4.0), hash(seed + 5.0), hash(seed + 6.0)) * 2.0 - 1.0;
	float h_bright = hash(seed + 7.0);
	float h_lift = hash(seed + 8.0);
	float life = INSTANCE_CUSTOM.y * mix(.45, 1.2, h_life);
	float t = now - INSTANCE_CUSTOM.x - .07 * h_delay;
	vec3 shape = MODEL_MATRIX[1].xyz;
	vec3 look = MODEL_MATRIX[2].xyz;
	flick_seed = seed;
	lengthwise = 0.0;
	if (t < 0.0 || t > life || life <= 0.0) {
		// Not thrown yet, or burnt out: nothing drawn.
		VERTEX = vec3(0.0);
		strength = 0.0;
		age = 1.0;
		tint = vec3(0.0);
	} else {
		vec3 p0 = MODEL_MATRIX[3].xyz + vec3(0.0, (h_lift - .6) * .14, 0.0);
		vec3 v0 = MODEL_MATRIX[0].xyz + r * look.z;
		float tau = max(shape.y * mix(.55, 1.5, h_tau), .005);
		float drop = shape.x + (h_lift - .6) * .14;
		float a_kick = hash(seed + 9.0) * 6.2832;
		vec3 kick = vec3(cos(a_kick), 0.0, sin(a_kick));
		float landed;
		float landed_tail;
		vec3 head = flight(p0, v0, tau, shape.z, drop, t, kick, landed);
		vec3 tail = flight(p0, v0, tau, shape.z, drop, max(t - look.x, 0.0), kick, landed_tail);
		vec3 a = (VIEW_MATRIX * vec4(tail, 1.0)).xyz;
		vec3 b = (VIEW_MATRIX * vec4(head, 1.0)).xyz;
		vec3 mid = (a + b) * .5;
		float d = max(length(mid), .05);
		float pixel = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		float width = max(look.y, pixel * min_pixels);
		vec3 axis = b - a;
		float span = length(axis);
		vec3 along = span > 1e-4 ? axis / span : vec3(0.0, 1.0, 0.0);
		vec3 across = cross(along, normalize(-mid));
		across = length(across) > 1e-4 ? normalize(across) : vec3(1.0, 0.0, 0.0);
		// Quad: x across, y from tail (-.5) to head (+.5), round ends half a width long.
		float y = VERTEX.y + .5;
		lengthwise = y;
		VERTEX = mix(a, b, y) + along * (VERTEX.y * width) + across * (VERTEX.x * width);
		age = t / life;
		// Widened to stay visible: as much dimmer, but never below half.
		strength = abs(INSTANCE_CUSTOM.w) * mix(.45, 1.0, h_bright) * max(look.y / width, .5);
		float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
		// Temporal anti-aliasing loses most of a streak widened to stay on screen (thin, far).
		strength *= mix(day_level, 1.0, night) * mix(1.0, taa_gain, clamp(1.0 - look.y / width, 0.0, 1.0));
		// Glancing off the ground it soon goes out.
		if (landed > 0.0) strength *= exp(-landed / .09);
		float hue = fract(seed * .731);
		tint = INSTANCE_CUSTOM.w < 0.0 ? vec3(.95, 1.0, .80) : mix(vec3(1.0, .46, .12), vec3(1.0, .64, .26), hue);
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	if (strength <= 0.0) discard;
	float x = UV.x * 2.0 - 1.0;
	float core = exp(-x * x * 5.0);
	// Brightest at its head, where it is now.
	float along = mix(.35, 1.0, clamp(lengthwise, 0.0, 1.0));
	// Cools as it flies: from yellow-white through orange to a dull red, then gone.
	vec3 cooled = tint * mix(vec3(1.0), vec3(1.0, .42, .16), smoothstep(.1, .8, age));
	float fade = 1.0 - smoothstep(.55, 1.0, age);
	// A little flicker: iron sparks burn unevenly.
	float flick = .75 + .25 * sin(age * 47.0 + flick_seed * 61.0);
	ALBEDO = cooled * core * along * fade * flick * strength;
}
