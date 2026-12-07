// Shared by game/shaders/coach_window_rain.gdshader and its TAA marker: the procedural drops
// on a coach's side window (beads at a stand, runners driven back along the glass on the move).
// Needs uniforms time, speed, wet, back.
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

// Static beads in cells of `cell` metres; (offset from centre, coverage, rim).
vec4 beads(vec2 p, float cell, float density) {
	vec2 c = floor(p / cell);
	vec2 h = hash22(c);
	if (hash12(c * 1.31 + 4.7) > density) return vec4(0.0);
	float r = cell * mix(0.16, 0.40, h.y * h.y);
	vec2 centre = (c + 0.2 + 0.6 * h) * cell;
	vec2 rel = p - centre;
	float d = length(rel) / r;
	return d < 1.0 ? vec4(rel / r, 1.0, d) : vec4(0.0);
}

// Running drops in lanes along `dir`; lane width `lane` metres, a drop every `gap` metres per
// lane moving at `v` m/s. Head plus a trail of shrinking droplets behind it.
vec4 runners(vec2 p, vec2 dir, float lane, float gap, float v, float size, float density) {
	vec2 across = vec2(-dir.y, dir.x);
	float a = dot(p, across);
	float u = dot(p, dir);
	float k = floor(a / lane);
	vec2 h = hash22(vec2(k, 7.0));
	if (hash12(vec2(k, 3.3)) > density) return vec4(0.0);
	float lane_speed = v * mix(0.6, 1.4, h.x);
	// The drop meanders a little across its lane.
	float w = (fract(a / lane) - 0.5) * lane - sin(u * 31.0 + h.y * 20.0) * lane * 0.12;
	float head = mod(time * lane_speed + h.y * gap, gap);
	float du = mod(u - head + gap * 0.5, gap) - gap * 0.5;
	float r = size * mix(0.7, 1.3, h.y);
	// Head: a drop a little longer than wide, pointing the way it runs.
	vec2 q = vec2(du / (r * 1.3), w / r);
	float d = length(q);
	if (d < 1.0) return vec4(across * q.y + dir * q.x * 0.8, 1.0, d);
	// Trail behind the head: a thin wet line (the rivulet the drop has cut), then droplets
	// every 1.6 r, shrinking and drying with distance.
	if (du < 0.0 && du > -gap * 0.7) {
		float fade = 1.0 - (-du) / (gap * 0.7);
		float rib = r * 0.32 * fade;
		if (abs(w) < rib && du > -gap * 0.45) return vec4(across * (w / max(rib, 1e-5)) * 0.6, 0.75 * fade, abs(w) / max(rib, 1e-5));
		float spacing = r * 1.6;
		float j = floor(-du / spacing);
		float c = -(j + 0.5) * spacing;
		float tr = r * 0.42 * (1.0 - (-du) / (gap * 0.7)) * mix(0.6, 1.2, hash12(vec2(k, j)));
		if (hash12(vec2(j, k) + 9.1) < 0.75) {
			vec2 rel = vec2(du - c, w);
			float dd = length(rel) / max(tr, 1e-5);
			if (dd < 1.0) return vec4(across * (w / tr) + dir * (du - c) / tr, 0.8, dd);
		}
	}
	return vec4(0.0);
}

// The drop at glass point g (metres along the coach, up): (offset in radii, coverage, distance).
vec4 window_drops(vec2 at) {
	// Air pushes the water back at about a tenth of the train's speed; gravity pulls it down.
	float drive = clamp(speed / 9.0, 0.0, 5.0);
	vec2 dir = normalize(vec2(back * drive, -1.0));
	float moving = smoothstep(1.0, 6.0, speed);
	float runner_v = mix(0.05, 0.35 + speed * 0.018, moving);
	vec4 m;
	// Beads a few millimetres across, scattered (not a carpet); running drops in lanes.
	vec4 b1 = beads(at, 0.017, wet * mix(0.42, 0.07, moving));
	vec4 b2 = beads(at + 0.0057, 0.010, wet * mix(0.5, 0.1, moving));
	vec4 r1 = runners(at, dir, 0.06, 0.34, runner_v, 0.0034, wet * mix(0.10, 0.75, moving));
	vec4 r2 = runners(at + vec2(0.021, 0.0), dir, 0.038, 0.24, runner_v * 1.3, 0.0024, wet * mix(0.04, 0.65, moving));
	m = r1.z > 0.0 ? r1 : (r2.z > 0.0 ? r2 : (b1.z > 0.0 ? b1 : b2));
	return m;
}
