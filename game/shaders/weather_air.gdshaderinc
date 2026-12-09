// The air between the eye and the land in changing weather (game/weather_air.gd, docs/weather.md
// "The air over the land"): rain falling on distant land as grey veils, the light in them (sun
// through a storm's edge, a lightning flash), the rainbow. Shared by the veil pass
// (game/shaders/weather_air_veil.gdshader) and the sky (game/shaders/day_night_sky.gdshader).
// Needs game/shaders/weather_sky_cells.gdshaderinc first (the cells' data and their shapes).

// The rain a view ray meets: summed over the cells, from plan distance s_from to s_to, along
// the plan direction hn. The cells' rain as the sky draws its curtains (the same profile,
// extinction and core), so a veil on the land carries on into the curtain in the sky above it.
// Returns (optical depth, depth x plan distance, depth x darkness, depth x rain rate).
// `land` (plan, camera-relative): also how dark the cells' low body over it is (air_cloud_dark,
// worked out in the same pass over the cells: one read of each cell's data).
vec4 air_rain_along(vec2 hn, float s_from, float s_to, int count, sampler2D cells, vec2 land, out float dark_over) {
	vec4 acc = vec4(0.0);
	dark_over = 0.0;
	for (int i = 0; i < count; i++) {
		vec4 p = texelFetch(cells, ivec2(i, 1), 0);
		if (p.w <= .002) continue;
		vec4 g = texelFetch(cells, ivec2(i, 0), 0);
		vec4 q = texelFetch(cells, ivec2(i, 2), 0);
		vec4 r = texelFetch(cells, ivec2(i, 3), 0);
		float gl = texelFetch(cells, ivec2(i, 4), 0).x;
		float dark = max(sc_dark(p), gl);
		if (r.w > .01 && q.x >= 0.0) {
			vec2 lf = sc_frame(land - g.xy - q.yz * SC_BODY_AHEAD, r.x) / (g.zw * mix(1.0, r.w, SC_BODY_WIDE));
			dark_over = max(dark_over, (1.0 - smoothstep(.55, 1.05, length(lf))) * p.w * smoothstep(.45, 1.0, dark));
		}
		if (p.x <= .005) continue;
		// (Quick reject: the ray's line passes outside the rain's bounding circle, or the circle
		// lies wholly behind the eye or beyond the land.)
		float along = dot(g.xy, hn);
		float big = max(g.z, g.w);
		if (abs(hn.x * g.y - hn.y * g.x) > big || along + big < s_from || along - big > s_to) continue;
		vec2 o2 = sc_frame(-g.xy, r.x) / g.zw;
		vec2 dr = sc_frame(hn, r.x) / g.zw;
		float ar = dot(dr, dr);
		float tr = -dot(o2, dr) / ar;
		vec2 cr = o2 + dr * tr;
		float e2 = dot(cr, cr);
		if (e2 >= 1.0) continue;
		float hh = sqrt((1.0 - e2) / ar);
		float s0 = max(tr - hh, s_from), s1 = min(tr + hh, s_to);
		if (s1 <= s0) continue;
		float len = sc_depth(e2, ar, s0 - tr, s1 - tr);
		// The front face on the advancing side (as the sky's curtains).
		if (q.x >= 0.0 && p.x > .35 && dot(q.yz, q.yz) > 1.0) len += .33 / .45 * sc_front(hn, g.xy, normalize(q.yz), s0, s1);
		float rc = max(q.w, 1.0);
		float pc = dot(r.yz, hn);
		float perp = abs(hn.x * r.z - hn.y * r.y);
		float core = 0.0;
		if (perp < rc) {
			float hc = sqrt(rc * rc - perp * perp);
			float c0 = clamp(pc - hc, s0, s1) - pc, c1 = clamp(pc + hc, s0, s1) - pc;
			core = sc_depth(perp * perp / (rc * rc), 1.0 / (rc * rc), c0, c1);
		}
		float sigma = .0033 * pow(p.x, 1.6);
		float tau = sigma * (.45 * len + .9 * core) * p.w;
		acc += vec4(tau, tau * .5 * (s0 + s1), tau * dark, tau * p.x);
	}
	return acc;
}

// How much of the cells' cloud is over a plan point (camera-relative): 0 open sky .. 1 under
// solid cloud. (The cloud's ellipse at the base, as the sky's base layer has it.)
float air_cloud_over(vec2 at, int count, sampler2D cells) {
	float cover = 0.0;
	for (int i = 0; i < count; i++) {
		vec4 p = texelFetch(cells, ivec2(i, 1), 0);
		if (p.w <= .002) continue;
		vec4 g = texelFetch(cells, ivec2(i, 0), 0);
		vec4 q = texelFetch(cells, ivec2(i, 2), 0);
		vec4 r = texelFetch(cells, ivec2(i, 3), 0);
		if (r.w <= .01) continue;
		vec2 lf = sc_frame(at - g.xy - q.yz, r.x) / (g.zw * r.w);
		float rb = length(lf);
		cover += (1.0 - smoothstep(.45, 1.05, rb)) * p.w;
	}
	return clamp(cover, 0.0, 1.0);
}

// How dark the cells' cloud over a plan point is (0 none .. 1 under a peak storm's core): the
// land under a storm's base lies in its shade even with no sun out.
float air_cloud_dark(vec2 at, int count, sampler2D cells) {
	float d = 0.0;
	for (int i = 0; i < count; i++) {
		vec4 p = texelFetch(cells, ivec2(i, 1), 0);
		if (p.w <= .002) continue;
		vec4 g = texelFetch(cells, ivec2(i, 0), 0);
		vec4 q = texelFetch(cells, ivec2(i, 2), 0);
		vec4 r = texelFetch(cells, ivec2(i, 3), 0);
		if (r.w <= .01 || q.x < 0.0) continue;
		// The low body's footprint (as the sky's base: a little beyond the rain).
		vec2 lf = sc_frame(at - g.xy - q.yz * SC_BODY_AHEAD, r.x) / (g.zw * mix(1.0, r.w, SC_BODY_WIDE));
		float cover = (1.0 - smoothstep(.55, 1.05, length(lf))) * p.w;
		float dk = max(sc_dark(p), texelFetch(cells, ivec2(i, 4), 0).x);
		d = max(d, cover * smoothstep(.45, 1.0, dk));
	}
	return d;
}

// A rainbow's colours by angle from the antisolar point (degrees): the primary bow 40.6
// (violet, inside) .. 42.4 (red, outside), the secondary 50.4 (red, inside) .. 53.6 (violet),
// a little under half as bright, the sky between them (Alexander's band) darker than outside
// and the inside of the primary brighter. Returns the factor the sunlit rain's back-scattered
// light is multiplied by (1 where there is no bow).
vec3 air_spectrum(float x) {
	// x 0 violet .. 1 red, smeared by the sun's disc and the drops' sizes (pastel, never pure).
	// (Squares written out: pow() of a negative base is undefined in GLSL.)
	vec3 d = (vec3(x) - vec3(.82, .52, .20)) / vec3(.22, .20, .21);
	vec3 c = exp(-d * d) * vec3(1.0, 1.0, .9);
	float v = (x + .02) / .10;
	c += vec3(.35, 0.0, .45) * exp(-v * v); // violet: a touch of red with the blue
	return c;
}
// The rainbow, the steam and the low cloud on the hills: each on only once a real picture of
// it has been seen to look right (9 Dec 2026).
const bool AIR_RAINBOW = false; // off: no picture of it in the right conditions yet (9 Dec 2026)
const bool AIR_STEAM = false; // off: no picture of it with the sun out on wet ground yet
const bool AIR_HILL_CLOUD = false; // off: its banks read as pale lumps, not cloud on the hills
const bool AIR_GROUND_MIST = false; // off: no picture of it yet
vec3 air_bow(vec3 vd, vec3 sun) {
	if (!AIR_RAINBOW) return vec3(1.0);
	float th = degrees(acos(clamp(dot(vd, -sun), -1.0, 1.0)));
	if (th > 62.0) return vec3(1.0);
	vec3 bow = air_spectrum((th - 40.5) / 2.1) * 1.25;
	bow += air_spectrum((53.9 - th) / 3.3) * .50;
	float inside = (1.0 - smoothstep(39.0, 41.0, th)) * smoothstep(10.0, 38.0, th);
	float band = smoothstep(42.0, 43.0, th) * (1.0 - smoothstep(49.6, 50.6, th));
	return vec3(1.0 + .35 * inside - .30 * band) + bow;
}

// The light the rain gives back to the eye (its colour where it is thick; scaled by its
// opacity by the caller):
//  `light` the light under the deck (the clear zenith's brightness, less the deck), `dk` the
//  rain's darkness (its cloud's), `sunlit` 0..1 how much sun reaches the rain there,
//  `tint` the sun's colour, `vd` the view direction, `sun` towards the sun.
vec3 air_rain_light(float light, float dk, float sunlit, vec3 tint, vec3 vd, vec3 sun, float streak) {
	float deep = smoothstep(.55, 1.0, dk);
	vec3 c = light * vec3(.47, .50, .54) * (1.0 - .45 * dk) * (.85 + .25 * streak) * mix(1.0, .45, deep);
	if (sunlit > .001) {
		// Drops scatter mostly forward: a shaft between the eye and the sun shines silver;
		// with the sun behind the eye it is dimmer, with its rainbow.
		float mu = dot(vd, sun);
		float fwd = .30 + 1.6 * pow(max(mu, 0.0), 6.0) + .9 * pow(max(mu, 0.0), 40.0);
		vec3 back = air_bow(vd, sun) * .22 * (1.0 - smoothstep(-.3, 0.0, mu));
		c += tint * sunlit * (fwd * smoothstep(-.3, .2, mu) * .55 + back);
	}
	return c;
}
