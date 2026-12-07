shader_type particles;
// Splashes near the camera (game/weather_rain.gd). Each particle is a probe: it starts at a
// random place round the camera at the bottom of the rain's heightfield collider, under
// everything; on its first step the collider reports how far below the top surface it is
// (ground, ballast, a platform, a canopy roof, a train's roof), and it moves up onto that
// surface and splashes there for a moment. So splashes land where rain lands and never
// under a roof. CUSTOM: x 0 probing / 1 landed, y age (s), z random, w size (0 hidden).
render_mode disable_velocity, disable_force;

uniform vec3 centre;           // where the splashes gather (round and ahead of the camera)
uniform float radius = 12.0;
uniform float probe_y = -100.0; // world height just above the collider's bottom
uniform float density = 1.0;
uniform float life = .3;

uint mixu(uint x) {
	x ^= x >> 16u; x *= 0x7feb352du; x ^= x >> 15u; x *= 0x846ca68bu; x ^= x >> 16u;
	return x;
}
float rnd(uint x) { return float(mixu(x)) * (1.0 / 4294967295.0); }

void start() {
	uint s = uint(INDEX) * 2654435761u + floatBitsToUint(TIME) + RANDOM_SEED;
	float a = rnd(s) * 6.2831853;
	float r = radius * sqrt(rnd(s + 1u));
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = vec3(centre.x + cos(a) * r, probe_y, centre.z + sin(a) * r);
	VELOCITY = vec3(0.0);
	float shown = step(rnd(s + 2u), density);
	CUSTOM = vec4(0.0, 0.0, rnd(s + 3u), shown * mix(.6, 1.4, rnd(s + 4u)));
}

void process() {
	if (CUSTOM.x < .5) {
		CUSTOM.y += DELTA;
		if (COLLIDED) {
			// As ParticleProcessMaterial does: out along the normal by the depth.
			TRANSFORM[3].xyz += COLLISION_NORMAL * COLLISION_DEPTH;
			CUSTOM.x = 1.0;
			CUSTOM.y = 0.0;
			// Only on surfaces that face up (not the side of a wall or a coach).
			if (abs(COLLISION_NORMAL.y) < .55) CUSTOM.w = 0.0;
		} else if (CUSTOM.y > .12) {
			CUSTOM.w = 0.0; // nothing under it (outside the collider): no splash
		}
	} else {
		CUSTOM.y += DELTA;
		if (CUSTOM.y > life) CUSTOM.w = 0.0;
	}
}
