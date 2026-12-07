shader_type particles;
// Spray and mist off a train's wheels in the rain (game/weather_spray.gd). Each particle is
// born at one of the bogie points passed in (32 at most), out on either side at rail level,
// moving with the train for an instant; air drag then slows it to the wind's speed while it
// spreads and rises a little, and it fades. CUSTOM: x age (s), y size now (m), z random,
// w opacity now.
render_mode disable_force;

uniform vec4 points[32];
uniform vec4 sides[32];
uniform int count = 0;
uniform vec3 train_velocity = vec3(0.0);
uniform vec3 wind = vec3(0.0);
uniform float strength = 0.0;

uint mixu(uint x) {
	x ^= x >> 16u; x *= 0x7feb352du; x ^= x >> 15u; x *= 0x846ca68bu; x ^= x >> 16u;
	return x;
}
float rnd(uint x) { return float(mixu(x)) * (1.0 / 4294967295.0); }

void start() {
	uint s = uint(INDEX) * 2654435761u + floatBitsToUint(TIME) + RANDOM_SEED;
	int n = max(count, 1);
	int k = min(int(rnd(s) * float(n)), n - 1);
	vec3 at = points[k].xyz;
	vec3 side = sides[k].xyz;
	float which = rnd(s + 1u) < .5 ? -1.0 : 1.0;
	// Off the wheels on the rail (broad gauge: the rails .84 m either side), low.
	vec3 p = at + side * which * mix(.75, 1.1, rnd(s + 2u)) + vec3(0.0, mix(-.35, .15, rnd(s + 3u)), 0.0);
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = p;
	VELOCITY = train_velocity * mix(.45, .85, rnd(s + 4u)) + side * which * mix(1.2, 4.0, rnd(s + 5u)) + vec3(0.0, mix(.1, .9, rnd(s + 6u)), 0.0);
	// No spray at all without a train in the list (count 0) or without strength.
	float shown = (count > 0 && rnd(s + 7u) < strength) ? 1.0 : 0.0;
	CUSTOM = vec4(0.0, 0.0, rnd(s + 8u), shown);
}

void process() {
	CUSTOM.x += DELTA;
	float age = CUSTOM.x / LIFETIME;
	// Air drag: the mist forgets the train's speed in about a third of a second.
	VELOCITY = mix(VELOCITY, wind + vec3(0.0, .15, 0.0), 1.0 - exp(-DELTA * 3.0));
	CUSTOM.y = mix(.6, 2.6, sqrt(clamp(age, 0.0, 1.0)));
	float fade = smoothstep(0.0, .08, age) * (1.0 - smoothstep(.35, 1.0, age));
	CUSTOM.w = CUSTOM.w > 0.0 ? max(fade, 1e-4) : 0.0;
}
