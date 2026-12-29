// The water on a coach's side window: shared by game/shaders/coach_window_rain.gdshader and its TAA marker
// (docs/windshield-rain.md "Coach windows"). No simulation: every drop is worked out from its own numbers. What
// moves is counted up on the CPU (game/coach_window_rain.gd `Flow`), so a change of speed never makes a drop jump.
//  - Beads: hits that sit, grow and go; long at a stand, about a second at speed.
//  - Runners: a drop that lets go, runs by fits and starts, clears the beads out of its path and leaves a thin line and
//    small drops behind it.
//  - Streams: long threads at speed, winding and trembling, two and two running together into one.
// Glass metres: x along the coach, y up; `o` the middle of the window, about which the slant turns with the speed.
uniform vec2 dir = vec2(0.0, -1.0);  // the way the water runs
uniform vec3 gone = vec3(0.0);       // how far runners and streams are (in their own gaps), and the hits (in lives); below WRAP
uniform float wet = 0.0;             // 0 dry .. 1 soaked: what sits on the glass
uniform float flow = 0.0;            // 0 .. 1: fresh water coming down on it now
uniform float pour = 0.0;            // 0 up to medium rain, 1 in a storm: more, longer and thicker streams
uniform float moving = 0.0;          // 0 at a stand .. 1 from some 35 km/h
uniform float tremble = 0.0;         // the wind's clock, radians

const float SERIALS = 64.0;          // (WRAP / 16: the counters start again with the same drops)
const float RUN_LANE = 0.031;
const float RUN_GAP = 0.34;
const float STREAM_LANE = 0.050;
const float STREAM_GAP = 1.7;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// The nearest of two finds: (offset in radii, coverage, distance 0 middle .. 1 rim).
vec4 over(vec4 a, vec4 b) { return a.z > 0.0 && (b.z <= 0.0 || a.w < b.w) ? a : b; }

// The runner of this lane at q (along the way it runs, across it): metres behind its head, metres off its path, its
// radius (0: none), the lane's own number.
vec4 runner(vec2 q) {
	float k = floor(q.y / RUN_LANE);
	vec2 h = hash22(vec2(k + 40.0, 7.0));
	float p = gone.x * floor(mix(10.0, 23.0, h.x)) / 16.0 + h.y * 9.0;
	float behind = p - q.x / RUN_GAP;
	float n = floor(behind + 0.16);
	vec2 s = hash22(vec2(mod(n, SERIALS) + 3.0, k + 71.0));
	float many = mix(0.34, 0.62, moving) * flow;
	float r = mix(0.0014, 0.0030, s.y * s.y) * mix(1.5, 0.95, moving) * smoothstep(0.0, 0.05, many - s.x);
	// It sticks, and goes on when more water has reached it.
	float d = (behind - n + 0.078 * mix(1.0, 0.45, moving) * sin(TAU * (p * 2.0 + s.y))) * RUN_GAP;
	float w = (fract(q.y / RUN_LANE) - 0.5) * RUN_LANE
		- RUN_LANE * (0.13 * sin(q.x * 27.0 + h.y * 40.0) + 0.08 * sin(q.x * 71.0 + h.x * 60.0) + 0.24 * (s.x / max(many, 0.05) - 0.5));
	return vec4(d, w, r, h.y);
}

vec4 runners(vec2 q) {
	vec4 m = runner(q);
	float d = m.x, w = m.y, r = m.z;
	if (r < 0.0002 || abs(w) > r * 1.05) return vec4(0.0);
	// The head: a round bead when slow, drawn out at speed.
	vec2 e = vec2(-d / (r * mix(1.15, 1.9, moving)), w / r);
	float a = length(e);
	if (a < 1.0) return vec4(e, 1.0, a);
	float t = d / (RUN_GAP * 0.72);
	if (d < 0.0 || t > 1.0) return vec4(0.0);
	// The line it draws, thinning out, then what is left of the line: small drops that stay where they are.
	float rib = r * mix(0.62, 0.16, min(t * 2.2, 1.0)) * (1.0 + 0.25 * sin(q.x * 410.0 + m.w * 50.0));
	if (t < 0.45 && abs(w) < rib) return vec4(0.0, w / rib * 0.7, 0.85 * (1.0 - t), abs(w) / rib);
	float every = 0.0042;
	vec2 s = hash22(vec2(floor(q.x / every) + 900.0, floor(q.y / RUN_LANE) + 5.0));
	float tr = max(min(r * 0.55, 0.0016) * (0.35 + 0.65 * s.x) * (1.0 - t), 1e-5);
	vec2 rel = vec2((fract(q.x / every) - 0.5) * every, w - (s.y - 0.5) * r * 0.6);
	float b = length(rel) / tr;
	return s.y < 0.8 && b < 1.0 && t > 0.2 ? vec4(rel / tr, 0.9, b) : vec4(0.0);
}

// Two threads of a lane, that run together further back.
vec4 streams(vec2 q) {
	float many = flow * smoothstep(0.25, 1.0, moving);
	if (many < 0.02) return vec4(0.0);
	float k = floor(q.y / STREAM_LANE);
	vec2 h = hash22(vec2(k + 23.0, 19.0));
	float a = (fract(q.y / STREAM_LANE) - 0.5) * STREAM_LANE;
	float wind = 0.0011 * sin(q.x * 37.0 - tremble * 3.0 + h.x * 30.0) + 0.0005 * sin(q.x * 131.0 - tremble * 11.0 + h.y * 30.0);
	float path = STREAM_LANE * (0.13 * sin(q.x * 11.0 + h.x * 50.0) + 0.06 * sin(q.x * 29.0 + h.y * 50.0)) + wind;
	// (Where they meet creeps to and fro.)
	float meet = (h.y - 0.5) * 0.7 + 0.05 * sin(tremble + h.x * 20.0);
	float apart = 1.0 - smoothstep(meet - 0.11, meet, q.x);
	vec4 best = vec4(0.0);
	for (int i = 0; i < 2; i++) {
		float w = a - path - (float(i) * 2.0 - 1.0) * STREAM_LANE * 0.21 * apart;
		if (abs(w) > 0.0042) continue;
		vec2 hi = hash22(vec2(k + 23.0, 31.0 + float(i)));
		float p = gone.y * floor(mix(12.0, 21.0, hi.x)) / 16.0 + hi.y * 9.0;
		float behind = p - q.x / STREAM_GAP;
		float n = floor(behind);
		float f = behind - n;
		vec2 s = hash22(vec2(mod(n, SERIALS) + 11.0, k * 2.0 + float(i) + 131.0));
		float there = smoothstep(0.0, 0.06, many * mix(0.9, 1.05, pour) - s.x);
		float ends = mix(mix(0.45, 0.75, pour), 0.94, s.y);
		if (there <= 0.0 || f > ends) continue;
		// Swellings hurry along it; the front is a drop, the end thins out.
		float swell = 0.5 + 0.5 * sin(TAU * (behind * 9.0 + p * 6.0 + s.y * 5.0));
		float r = mix(0.0009, 0.0019, hi.y * hi.y) * there * (0.7 + 0.8 * swell * swell * swell) * mix(1.0, 1.45, pour) * smoothstep(0.0, 0.25, (ends - f) * 2.0);
		float nose = (f - 0.002) / 0.002;
		// (Never nothing: a line's last point divided by it, one pixel without a number, and TAA made that a white blot.)
		r = max(max(r, 1e-5), 0.0028 * there * sqrt(max(1.0 - nose * nose, 0.0)));
		float b = abs(w) / r;
		if (b < 1.0) best = over(vec4(0.0, w / r * 0.75, 0.9, b), best);
	}
	return best;
}

// Beads in cells of `cell` metres, one at a time in each.
vec4 beads(vec2 g, vec2 o, float cell, float density, float salt) {
	vec2 c = floor(g / cell);
	vec2 h = hash22(c + salt);
	float p = gone.z * floor(mix(10.0, 23.0, h.x)) / 16.0 + h.y * 7.0;
	float n = mod(floor(p), SERIALS);
	float f = fract(p);
	vec2 s = hash22(c * 1.7 + vec2(n * 3.1, salt + 5.0));
	if (s.x > density) return vec4(0.0);
	float size = hash12(c + vec2(salt, n * 1.9));
	float go = smoothstep(0.90, 1.0, f);
	float r = cell * mix(0.10, 0.34, size * size) * smoothstep(0.0, 0.02, f) * mix(0.7, 1.0, f) * smoothstep(0.0, 0.05, density - s.x);
	vec2 centre = (c + vec2(0.36) + 0.28 * vec2(fract(s.x * 57.0), s.y)) * cell;
	vec2 side = vec2(-dir.y, dir.x);
	vec2 rel = g - centre;
	// Letting go: drawn out along the way the water runs, and off.
	vec2 e = vec2((dot(rel, dir) - go * go * cell * 0.3) / (1.0 + 1.6 * go), dot(rel, side) * (1.0 + 1.5 * go)) / max(r * (1.0 - 0.6 * go), 1e-5);
	float a = length(e);
	if (a >= 1.0) return vec4(0.0);
	// A runner has just taken it along.
	vec4 m = runner(vec2(dot(centre - o, dir), dot(centre - o, side)));
	if (m.z > 0.0003 && m.x > -m.z && m.x < RUN_GAP * 0.6 && abs(m.y) < m.z + r) return vec4(0.0);
	return vec4(e, 1.0, a);
}

// The water at glass point g: offset in radii (glass axes), coverage, distance from the middle.
vec4 window_drops(vec2 g, vec2 o) {
	vec2 side = vec2(-dir.y, dir.x);
	vec2 q = vec2(dot(g - o, dir), dot(g - o, side));
	vec4 m = over(streams(q), runners(q));
	if (m.z <= 0.0) m = beads(g, o, 0.019, wet * mix(0.62, 0.34, moving), 0.0);
	if (m.z <= 0.0) m = beads(g, o, 0.0077, wet * mix(0.55, 0.45, moving), 17.0);
	return vec4(dir * m.x + side * m.y, m.z, m.w);
}
