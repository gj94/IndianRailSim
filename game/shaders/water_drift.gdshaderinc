// Where a raft of water hyacinth is at this hour (game/water_drift.gd place() has the same sums: keep them in step).
// It goes to and fro on a straight beat of its group's own, clear of everything along all of it; its place comes from the
// hour of the day alone. The instance's matrix holds: x: the beat (x, z) and the raft's radius; y: its place in the group
// (x, z) and how far the group opens in midstream; z: the group's number 0..1, whether the tide moves it (1) or the
// breeze (0), the raft's number 0..1; origin: the beat's beginning, on the water.
#ifndef WATER_DRIFT_INC
#define WATER_DRIFT_INC
uniform float drift_clock = 8.0; // hours
struct Drift { vec3 at; float turn; float radius; vec2 seed; };
float drift_along(float group, float tide, float h) {
	float day = 6.2831853 / 24.0;
	float slow = tide > .5 ? .50 * sin(day * 2.0 * h + 1.3) : .55 * cos(day * (h - 15.0));
	float w = .5 + slow + .30 * sin(day * floor(9.0 + fract(group * 7.3) * 6.0) * h + group * 6.2831853);
	return .5 - .5 * cos(3.14159265 * clamp(w, 0.0, 1.0));
}
Drift drift_of(mat4 m) {
	Drift d; float day = 6.2831853 / 24.0; float group = m[2].x; float own = m[2].z;
	float u = drift_along(group, m[2].y, drift_clock);
	float swing = group * 40.0 + 1.1 * sin(day * floor(4.0 + fract(group * 13.7) * 5.0) * drift_clock + group * 20.0);
	vec2 o = vec2(m[1].x, m[1].z) * (1.0 + m[1].y * 4.0 * u * (1.0 - u));
	o = vec2(o.x * cos(swing) - o.y * sin(swing), o.x * sin(swing) + o.y * cos(swing));
	d.at = m[3].xyz + vec3(m[0].x * u + o.x, 0.0, m[0].z * u + o.y);
	d.radius = m[0].y; d.seed = vec2(own * 311.0, group * 173.0);
	d.turn = own * 6.2831853 + swing + .9 * sin(day * floor(3.0 + fract(own * 5.1) * 6.0) * drift_clock + own * 30.0);
	return d;
}
#endif
