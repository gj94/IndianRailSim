shader_type particles;
// The falling drops of game/weather_rain.gd: a box of rain that travels with the camera.
// Drops live in world space (a moving train runs through them) and wrap round the box, so
// it never runs out ahead of a fast train and never needs a refill. A drop that lands (the
// heightfield collider: ground, platforms, canopies, roofs, the hill over a tunnel) or falls
// out of the bottom starts again at the top somewhere else in the box.
// CUSTOM goes to the streak shader: xyz the drop's velocity (m/s, world), w its size
// (0 = not shown at this rain rate).
render_mode disable_velocity, disable_force;
#include "res://game/shaders/weather_passing.gdshaderinc"

uniform vec3 box_centre;
uniform vec3 box_half = vec3(14.0, 10.0, 14.0);
uniform vec2 wind = vec2(0.0);   // m/s, world x/z, gusts included
uniform float gust = 0.0;        // 0..1: gust bands sweep through the rain downwind
uniform float fall = 8.0;        // fall speed of the mean drop, m/s
uniform float density = 1.0;     // share of the drops shown (the rain rate)
uniform float turbulence = .35;  // m/s of sway, more in a storm
uniform bool show_landings = false; // development: a drop that lands stays there, drawn fat

uint mixu(uint x) {
	x ^= x >> 16u; x *= 0x7feb352du; x ^= x >> 15u; x *= 0x846ca68bu; x ^= x >> 16u;
	return x;
}
float rnd(uint x) { return float(mixu(x)) * (1.0 / 4294967295.0); }
float cell(vec2 c) { ivec2 q = ivec2(c) + ivec2(1 << 20); return rnd(uint(q.x) * 1597334677u ^ uint(q.y) * 3812015801u); }
float field(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(cell(i), cell(i + vec2(1.0, 0.0)), f.x), mix(cell(i + vec2(0.0, 1.0)), cell(i + vec2(1.0)), f.x), f.y);
}

void start() {
	uint s = uint(INDEX) * 3u + RANDOM_SEED;
	vec3 r = vec3(rnd(s), rnd(s + 1u), rnd(s + 2u)) * 2.0 - 1.0;
	TRANSFORM = mat4(1.0);
	TRANSFORM[3].xyz = box_centre + r * box_half;
	VELOCITY = vec3(0.0);
	CUSTOM = vec4(0.0, -fall, 0.0, 0.0);
}

void process() {
	uint id = uint(INDEX);
	float size_r = rnd(id * 7u + 1u);
	float size = mix(.55, 1.45, size_r);
	// Bigger drops fall faster (about 5 m/s for drizzle, 9 for a big drop).
	float speed = fall * mix(.74, 1.2, size_r);
	vec3 p = TRANSFORM[3].xyz;
	vec2 wdir = length(wind) > .01 ? normalize(wind) : vec2(1.0, 0.0);
	// Gust bands 60-80 m apart travel downwind: the slant swings as one passes.
	float band = sin(dot(p.xz, wdir) * .09 - TIME * 1.6 * (1.0 + length(wind) * .08)) * .5 + .5;
	vec2 w = wind * (1.0 + .45 * gust * band);
	float ph = rnd(id * 7u + 2u) * 6.2831;
	vec3 sway = turbulence * vec3(sin(TIME * 2.3 + ph), 0.0, cos(TIME * 1.9 + ph * 1.7));
	vec3 v = vec3(w.x, -speed, w.y) + sway;
	// A train going past drags the rain beside it along and draws it in behind its tail.
	if (passing_any()) v += passing_air(p);
	p += v * DELTA;
	vec3 rel = p - box_centre;
	bool held = show_landings && COLLIDED;
	bool again = !held && (COLLIDED || rel.y < -box_half.y);
	float rel_y = rel.y;
	rel.xz = mod(rel.xz + box_half.xz, 2.0 * box_half.xz) - box_half.xz;
	if (again) {
		uint s = id * 2654435761u + floatBitsToUint(TIME);
		rel.xz = (vec2(rnd(s), rnd(s + 17u)) * 2.0 - 1.0) * box_half.xz;
		// From the top again, less the way it had already fallen past its end in this step: a long
		// frame, or rain shown again after a tunnel, used to put every drop back in one thin layer
		// at the top, and the rain then came in sheets with nothing between (23 Dec 2026).
		float past = COLLIDED ? clamp(abs(COLLISION_DEPTH), 0.0, 1.9 * box_half.y) : mod(max(-box_half.y - rel_y, 0.0), 1.9 * box_half.y);
		rel.y = box_half.y * (1.0 - .08 * rnd(s + 31u)) - past;
	}
	if (rel.y > box_half.y) rel.y -= 2.0 * box_half.y; // the camera dropped fast (a ghat)
	// Heavy rain comes in sheets: curtains some ten metres across and longer along the wind travel
	// downwind, thick with drops, thinner between them; the harder it gusts the plainer.
	vec2 at = box_centre.xz + rel.xz;
	vec2 sheet_at = vec2(dot(at, wdir) * .035 - TIME * .24, dot(at, vec2(-wdir.y, wdir.x)) * .085);
	float sheet = smoothstep(.25, .75, field(sheet_at + 300.0) * .7 + field(sheet_at * 2.7 + 700.0) * .3);
	float here = density * mix(1.0, mix(.45, 1.45, sheet), smoothstep(.2, .7, density) * (.55 + .45 * gust));
	float mine = rnd(id * 7u + 3u);
	float shown = smoothstep(mine - .02, mine + .02, here);
	if (held) {
		CUSTOM = vec4(0.0, -.5, 0.0, 8.0);
	} else {
		TRANSFORM[3].xyz = box_centre + rel;
		CUSTOM = vec4(v, shown * size);
	}
}
