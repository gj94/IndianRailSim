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
// Where a splash shows (8 December 2026, the user: splashes "were showing in places with no
// standing water like rails. So we should be selective"): not on the track bed (rails, sleepers
// and ballast drain: no water stands there), and elsewhere only where water stands, by the same
// pattern the wet surfaces draw their puddles with (game/shaders/weather_wet.gdshaderinc
// wet_puddle, at a spot of average readiness, with the ground water map's water there and the
// land's shape), so the crowns land in the puddles.
// Track centre lines near the eye, xz of each end (this scene's coordinates); track_half metres
// either side of one is track bed.
uniform vec4 track[24];
uniform int track_count = 0;
uniform float track_half = 2.3;
// weather_water (zw the floating origin's x and z) and the ground water map: standing water and
// the shape of the land at the place a drop lands (9 Dec 2026; the include has no derivatives,
// so it serves a particles shader).
#include "res://game/shaders/weather_ground.gdshaderinc"

uint mixu(uint x) {
	x ^= x >> 16u; x *= 0x7feb352du; x ^= x >> 15u; x *= 0x846ca68bu; x ^= x >> 16u;
	return x;
}
float rnd(uint x) { return float(mixu(x)) * (1.0 / 4294967295.0); }

float cells_hash(vec2 cell) {
	vec3 p = fract(vec3(mod(cell, vec2(4096.0)).xyx) * .1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float cells_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cells_hash(i), cells_hash(i + vec2(1, 0)), f.x), mix(cells_hash(i + vec2(0, 1)), cells_hash(i + vec2(1)), f.x), f.y);
}
vec2 cells_at(vec2 xz, float per_metre) { return xz * per_metre + mod(weather_water.zw * per_metre, vec2(4096.0)); }
// Standing water where a drop lands, 0 none .. 1 (as wet_puddle in weather_wet.gdshaderinc, with
// its soaked shore): the ground water map's standing water there, the land's gather (hollows,
// drains, flats; none on slopes or the formation), at a spot of average readiness.
float standing(vec2 xz) {
	float amount = ground_water(xz);
	if (amount <= .002) return 0.0;
	vec4 land = weather_land_raw(xz);
	float n = cells_noise(cells_at(xz, .25)) * .52 + cells_noise(cells_at(xz, 1.0)) * .32 + cells_noise(cells_at(xz, 4.0)) * .16;
	float level = n + .10 + land.x * .8 * .42 - smoothstep(.06, .25, length(land.zw)) * .7;
	float line = mix(1.12, .50, sqrt(amount)) - .22 * smoothstep(.8, 1.0, amount);
	return smoothstep(line - .10, line, level);
}
bool on_track(vec2 xz) {
	for (int i = 0; i < track_count; i++) {
		vec2 a = track[i].xy, ab = track[i].zw - a;
		float t = clamp(dot(xz - a, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0);
		vec2 d = xz - (a + ab * t);
		if (dot(d, d) < track_half * track_half) return true;
	}
	return false;
}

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
			// Only where water stands, and never on the track bed.
			vec2 xz = TRANSFORM[3].xz;
			if (on_track(xz) || CUSTOM.z > standing(xz)) CUSTOM.w = 0.0;
		} else if (CUSTOM.y > .12) {
			CUSTOM.w = 0.0; // nothing under it (outside the collider): no splash
		}
	} else {
		CUSTOM.y += DELTA;
		if (CUSTOM.y > life) CUSTOM.w = 0.0;
	}
}
