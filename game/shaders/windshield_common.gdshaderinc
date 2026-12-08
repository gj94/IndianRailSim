// Shared by the windscreen water shaders (game/shaders/windshield_film.gdshader and its TAA
// marker windshield_film_mark.gdshader): hashes, value noise and the micro-droplet cells.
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
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}
// One layer of micro-droplets of cell size `cell` (metres): each cell may hold one drop,
// present when its hash is under the mist density. (direction to the centre in radii, radius
// in metres or 0 for none, distance in radii)
vec4 micro(vec2 p, float cell, float density, float seed) {
	vec2 c = floor(p / cell);
	vec2 h = hash22(c + seed * 97.0);
	vec4 best = vec4(0.0);
	if (hash12(c * 1.37 + seed * 31.0) < density) {
		float r = cell * mix(0.18, 0.42, h.y);
		vec2 centre = (c + 0.25 + 0.5 * h) * cell;
		vec2 rel = p - centre;
		float d = length(rel) / r;
		if (d < 1.0) best = vec4(rel / r, r, d);
	}
	return best;
}
// The two micro-droplet layers of the film at mist density `mist`. On the move the air drives
// the droplets along `flow` (unit, glass axes): the cells stretch along it by `stretch` and
// slide `shift` metres, so a beaded film becomes streaks running up and out over the glass.
// Three sizes: beads of 3-7 mm, 1.6-3.8 mm and 1-2 mm. `mpp` is the glass's metres per screen
// pixel there: a droplet under a pixel or two across cannot be drawn as a lens (it would
// flicker as black sand), so `fine` says how well this one is resolved, 0..1, and the caller
// draws the unresolved ones as haze. (direction to the centre in radii, radius in metres or 0,
// distance in radii)
vec4 micro_drops_at(vec2 at, float mist, float seed, vec2 flow, float stretch, float shift, float mpp, out float fine) {
	// Past a point more mist means the droplets join into a film, not more droplets.
	float density = mist * (1.0 - 0.45 * mist * mist) / (1.0 + 0.35 * (stretch - 1.0));
	vec2 across = vec2(-flow.y, flow.x);
	vec2 q = vec2(dot(at, across), (dot(at, flow) - shift) / stretch);
	vec4 m = micro(q + vec2(0.0077, 0.0041), 0.0165, density * 0.6, seed + 0.71);
	if (m.z <= 0.0) m = micro(q, 0.0090, density * 0.8, seed);
	if (m.z <= 0.0) m = micro(q + vec2(0.0031, 0.0019), 0.0052, density * 0.95, seed + 0.37);
	fine = mpp > 0.0 ? smoothstep(0.7, 2.2, m.z / mpp) : 1.0;
	m.xy = across * m.x + flow * m.y;
	return m;
}
vec4 micro_drops(vec2 at, float mist, float seed, vec2 flow, float stretch, float shift) {
	float fine;
	return micro_drops_at(at, mist, seed, flow, stretch, shift, 0.0, fine);
}
