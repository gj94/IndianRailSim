shader_type particles;
// Dry leaves and scraps lifted by the player's train (agent motion, docs/world-motion.md;
// game/world_motion.gd): beside a train at speed the litter of the cess is picked up, carried
// along for a moment, whirled and dropped. Each particle is born low beside the track along
// the stretch of the train nearest the camera (`wake_line[0]` to `wake_line[1]`, at the track's own level:
// the rail tops are half a metre above it), on either side, moving
// with the train; the air then lets it go, it flutters down, lies still and fades. CUSTOM: x age (s), y spin (rad/s, signed), z random, w shown (0 or 1).
render_mode disable_force;

uniform vec3 wake_line[3]; // [0] and [1] the ends of that stretch, [2] the train's velocity (one array: one call a frame)
uniform vec3 wind = vec3(0.0);
uniform float strength = 0.0;

uint mixu(uint x) {
	x ^= x >> 16u; x *= 0x7feb352du; x ^= x >> 15u; x *= 0x846ca68bu; x ^= x >> 16u;
	return x;
}
float rnd(uint x) { return float(mixu(x)) * (1.0 / 4294967295.0); }

void start() {
	uint s = uint(INDEX) * 2654435761u + floatBitsToUint(TIME) + RANDOM_SEED;
	float speed = length(wake_line[2].xz);
	vec3 along = speed > .1 ? vec3(wake_line[2].x, 0.0, wake_line[2].z) / speed : vec3(1.0, 0.0, 0.0);
	vec3 side = vec3(-along.z, 0.0, along.x);
	float which = rnd(s + 1u) < .5 ? -1.0 : 1.0;
	// Off the ballast shoulder and the cess, 1.9 to 3.4 m from the track's middle.
	vec3 p = mix(wake_line[0], wake_line[1], rnd(s)) + side * which * mix(1.9, 3.4, rnd(s + 2u)) + vec3(0.0, mix(.3, .6, rnd(s + 3u)), 0.0);
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = p;
	// Snatched along with the train, thrown outward and up.
	VELOCITY = along * speed * mix(.25, .6, rnd(s + 4u)) + side * which * mix(.3, 2.6, rnd(s + 5u)) + vec3(0.0, mix(.6, 2.6, rnd(s + 6u)) * min(speed / 25.0, 1.3), 0.0);
	float shown = rnd(s + 7u) < strength ? 1.0 : 0.0;
	CUSTOM = vec4(0.0, mix(6.0, 19.0, rnd(s + 8u)) * (rnd(s + 9u) < .5 ? -1.0 : 1.0), rnd(s + 10u), shown);
}

void process() {
	CUSTOM.x += DELTA;
	float floor_y = min(wake_line[0].y, wake_line[1].y) + .05;
	vec3 p = TRANSFORM[3].xyz;
	if (p.y <= floor_y && VELOCITY.y <= 0.0) {
		// Down: it lies where it fell, and is soon gone from sight (the level it lands on is
		// the track's, not the ground's: on a bank or a bridge it would lie in the air).
		VELOCITY = vec3(0.0);
		TRANSFORM[3].y = floor_y;
		CUSTOM.y = 0.0;
		CUSTOM.x = max(CUSTOM.x, 2.15);
	} else {
		// The air lets go of it in about half a second; a leaf falls slowly, sideslipping.
		vec3 drift = wind + vec3(sin(CUSTOM.x * 5.0 + CUSTOM.z * 40.0), 0.0, cos(CUSTOM.x * 4.1 + CUSTOM.z * 23.0)) * .7;
		VELOCITY.xz = mix(VELOCITY.xz, drift.xz, 1.0 - exp(-DELTA * 2.2));
		VELOCITY.y = max(VELOCITY.y - 5.5 * DELTA, -1.6);
	}
}
