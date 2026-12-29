// The drops on the bars of an open window (game/window_bars_rain.gd): where each is, shared by the picture and its TAA mark.
// One instance is one edge: a bar's underside, the lower edge of a pane, or (kind 1) the sill, where the rain itself lands.
// Its 48 quads are 48 places along it. Two and two they share a clock: both grow, one slides into the other, and that one
// falls, or at speed is torn off and blown back; what reaches the sill splashes there.
uniform float drips = 0.0;     // how many lives of a drop have gone by (below 1024, as the glass's counters)
uniform float rate = 0.25;     // lives a second now
uniform float wet = 0.0;
uniform float flow = 0.0;
uniform float moving = 0.0;
uniform float shift = 0.0;     // m: how far a drop slides along its bar while it hangs (wind, starting, braking)
uniform float blown = 0.0;     // m/s2 along the coach on a loose drop
uniform float tremble = 0.0;

const float PLACE = 0.0135;
const float GRAVITY = 9.8;

float bar_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

// custom: length, half thickness, seed, kind; more: metres down to the sill, the sill's depth inwards (signed), 0, 0.
// Returns the drop's middle in the coach's frame from the edge's start, and its radius (0: none); `going` its speed, `burst`
// 0 a drop .. else how far its splash has gone (0..1).
vec4 bar_drop(float place, vec4 custom, vec4 more, out vec3 going, out float burst) {
	going = vec3(0.0); burst = 0.0;
	float pair = floor(place * 0.5);
	float odd = place - pair * 2.0;
	float h1 = bar_hash(vec2(pair + 3.0, custom.z)), h2 = bar_hash(vec2(pair + 57.0, custom.z + 9.0));
	bool sill = custom.w > 0.5;
	float speed = floor(mix(10.0, 23.0, h1)) / 16.0 * (sill ? 3.0 : 1.0);
	float p = drips * speed + h2 * 7.0 + (sill ? odd * 0.37 : 0.0);
	float n = mod(floor(p), 64.0), f = fract(p);
	float now = rate * speed;
	float a = bar_hash(vec2(n * 3.1 + 5.0, pair + custom.z * 7.0)), b = bar_hash(vec2(n + 91.0, pair * 1.7 + custom.z));
	float z = (place + 0.25 + 0.5 * (sill ? a : h2)) * PLACE;
	if (sill) {
		// The rain on the sill: only its splash.
		float s = f / max(now * 0.16, 1e-3);
		if (s > 1.0 || b > flow * 0.8) return vec4(0.0);
		burst = max(s, 0.001);
		return vec4(more.y * bar_hash(vec2(n, place + 11.0)), 0.004, fract((place + a) * 0.0208 + 0.3 * h1) * custom.x, 0.0075);
	}
	if (z > custom.x - 0.006) return vec4(0.0);
	// (Every place has its drop in rain; as it dries, fewer.)
	float there = smoothstep(0.0, 0.1, wet * mix(1.05, 0.8, moving) - b);
	float loose = 1.0 - clamp(0.42 * now, 0.04, 0.45);
	float r = mix(0.0015, 0.0030, a) * mix(1.0, 0.8, moving) * there * mix(0.35, 1.0, smoothstep(0.0, loose * 0.9, f)) * smoothstep(0.0, 0.03, f);
	if (r < 0.0002) return vec4(0.0);
	float slid = shift * min(f / loose, 1.0) * min(f / loose, 1.0) * mix(0.5, 1.0, a);
	float meets = smoothstep(0.62, 0.74, f / loose);
	if (odd > 0.5) {
		if (meets >= 1.0) return vec4(0.0);
		z -= PLACE * meets;
	} else r *= 1.0 + 0.24 * meets;
	z = clamp(z + slid, 0.004, custom.x - 0.004);
	vec3 at = vec3(0.0, -r * 0.95, z);
	if (f < loose || odd > 0.5) {
		at.z += moving * 0.0004 * sin(tremble * 17.0 + place * 2.3);
		return vec4(at, r);
	}
	// Loose: it falls and is blown back.
	float t = (f - loose) / max(now, 0.02);
	going = vec3(0.0, -GRAVITY, blown) * t;
	at += going * t * 0.5;
	if (at.z < 0.0 || at.z > custom.x) return vec4(0.0);
	if (-at.y > more.x) {
		float land = sqrt(2.0 * more.x / GRAVITY);
		float s = (t - land) / 0.16;
		if (s > 1.0) return vec4(0.0);
		burst = max(s, 0.001);
		going = vec3(0.0);
		return vec4(0.0, -more.x + 0.004, at.z, 0.0075);
	}
	return vec4(at, r * 0.92);
}
