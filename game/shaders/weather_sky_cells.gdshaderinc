// Rain cells seen in the sky (game/weather_sky_cells.gd, docs/weather.md "Sky, light and
// lightning"). Shared by the sky (game/shaders/day_night_sky.gdshader) and the lightning dome
// (game/shaders/weather_lightning_sky.gdshader).
//
// No outlines: every cell is a soft density, and the densities of all the cells along a view
// ray are summed before anything is shaded, so neighbouring cells merge into one mass. Three
// layers, each worked out along the ray in plan on a curved earth (the ray's height over the
// ground at plan distance s is s tan(e) + s^2 / 2R):
//  - the mass: an ellipsoid of cloud per cell whose density falls off smoothly to nothing at
//    its edge (the optical depth along the ray is exact: the integral of 1 - r^2 along the
//    chord); then eroded by billows (cellular noise, two sizes) sampled in space at the cloud,
//    fixed to the drifting air, so its edge breaks into rounded lumps; sheets in soft layers;
//  - the base: the underside at SKY_CELL_BASE, where the cells' cloud discs (soft, summed) are
//    textured by warped noise on the plane: a dark, ragged, slowly moving underside;
//  - the rain: curtains under the base over each rain disc, whose density falls off to its
//    rim (heavier in the core), streaked and slanted, paler than the base.
// Shading is done once per pixel by sc_shade() from the summed layers.
//
// Data per cell (camera-relative, refreshed twenty times a second, never per frame):
//   g = (rain centre x, z (m, from the eye, world axes), half length, half width (m): the
//        rain's ellipse, game/weather_field.gd `length`, `width`)
//   p = (rain 0..1 at the core, storm 0..1, cloud top (m), presence 0..1)
//   q = (seed (negative for a sheet of steady rain), cloud centre offset x, z from the rain's
//        (m, downwind), core radius (m))
//   r = (heading (the long axis, atan2(dx, dz)), core centre x, z (m, from the eye),
//        cloud scale (the cloud's ellipse over the rain's; 0 no cloud yet))
// and one shared texel: (noise anchor x, z (m): the camera's map place less the air's drift).
const float SKY_EARTH_R = 8.5e6;      // the earth's radius with the usual refraction (4/3)
const float SKY_CELL_BASE = 750.0;    // monsoon cloud base, m
const float SKY_EYE = 5.0;

float sc_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + .5)) + ivec2(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h) * (1.0 / 4294967295.0);
}
float sc_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(sc_hash(i), sc_hash(i + vec2(1, 0)), f.x), mix(sc_hash(i + vec2(0, 1)), sc_hash(i + vec2(1, 1)), f.x), f.y);
}
float sc_hash3(vec3 p) {
	uvec3 q = uvec3(ivec3(floor(p + .5)) + ivec3(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u) ^ (q.z * 2798796415u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h) * (1.0 / 4294967295.0);
}
float sc_noise3(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(sc_hash3(i), sc_hash3(i + vec3(1, 0, 0)), f.x), mix(sc_hash3(i + vec3(0, 1, 0)), sc_hash3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(sc_hash3(i + vec3(0, 0, 1)), sc_hash3(i + vec3(1, 0, 1)), f.x), mix(sc_hash3(i + vec3(0, 1, 1)), sc_hash3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}
float sc_fbm3(vec3 p) {
	float v = 0.0, a = .5;
	for (int i = 0; i < 4; i++) { v += a * sc_noise3(p); p = p * 2.07 + vec3(17.1, 9.2, 4.7); a *= .5; }
	return v / .9375;
}
float sc_fbm2(vec2 p) {
	float v = 0.0, a = .5;
	for (int i = 0; i < 5; i++) { v += a * sc_noise(p); p = p * 2.03 + vec2(17.1, 9.2); a *= .5; }
	return v / .96875;
}
// Billows: cellular noise. Returns 1 - the distance to the nearest feature point (a rounded
// lump round each point, 1 at its middle, about .3 between lumps) and, in `out_dir`, the way
// from that lump's middle to `p` (its surface's outward direction, for shading).
float sc_billow(vec3 p, out vec3 out_dir) {
	// Feature points kept to the middle half of each lattice cell, so the 8 cells round the
	// nearest lattice corner hold every point that matters (27 before: a third of the cost).
	vec3 b = floor(p - .5);
	float sum = 0.0; vec3 way = vec3(0.0);
	for (int z = 0; z <= 1; z++) for (int y = 0; y <= 1; y++) for (int x = 0; x <= 1; x++) {
		vec3 c = b + vec3(float(x), float(y), float(z));
		vec3 r = c + .25 + .5 * vec3(sc_hash3(c), sc_hash3(c + vec3(31.0, 17.0, 7.0)), sc_hash3(c + vec3(11.0, 53.0, 29.0))) - p;
		float d = length(r);
		float wgt = exp(-7.0 * d);
		sum += wgt; way -= r / max(d, 1e-3) * wgt;
	}
	out_dir = normalize(way + vec3(0.0, 1e-4, 0.0));
	float soft = -log(max(sum, 1e-6)) / 7.0;
	return 1.0 - clamp(soft + .12, 0.0, 1.0);
}

// Horizontal distance at which a ray of slope t (tan elevation) reaches height h over a
// curved earth: s^2/(2R) + t s = h; the stable root, good for any t.
float sc_reach(float t, float h) {
	return 2.0 * h / (t + sqrt(t * t + 2.0 * h / SKY_EARTH_R));
}
float sc_height(float t, float s) {
	return t * s + s * s / (2.0 * SKY_EARTH_R);
}
// A cell's darkness: a shower's cloud is grey, a deep storm's near black underneath.
float sc_dark(vec4 p) {
	return clamp(.20 + .40 * p.x + .20 * p.y + .25 * smoothstep(5000.0, 13000.0, p.z), 0.0, 1.0);
}
// A plan vector in a cell's own frame: x along its long axis (heading, atan2(dx, dz)), y across.
vec2 sc_frame(vec2 v, float heading) {
	float sh = sin(heading), ch = cos(heading);
	return vec2(v.x * sh + v.y * ch, v.x * ch - v.y * sh);
}
// The mass: an ellipsoid along the cell's long axis that stands on the base and fades out well
// under the top (a monsoon storm's top is soft and merges into the high cloud). Centre
// camera-relative; axes in the cell's frame (along, up, across).
void sc_mass_shape(vec4 g, vec4 p, vec4 q, vec4 r, out vec3 centre, out vec3 axes) {
	float top = max(p.z, SKY_CELL_BASE + 1500.0);
	vec2 c = g.xy + q.yz;
	// Centred near the base, so it is widest and densest there (the part under the base is not
	// drawn: there it is rain) and thins upwards to a soft top. A sheet of steady rain is a
	// low, flat deck (nimbostratus): no tower.
	bool is_sheet = q.x < 0.0;
	float half_h = is_sheet ? .30 * (top - SKY_CELL_BASE) + 400.0 : .78 * (top - SKY_CELL_BASE);
	float drop = dot(c, c) / (2.0 * SKY_EARTH_R); // the curve of the earth lowers a far mass
	centre = vec3(c.x, SKY_CELL_BASE + (is_sheet ? .10 : .05) * (top - SKY_CELL_BASE) - drop, c.y);
	axes = vec3(g.z * r.w * .9, half_h, g.w * r.w * .9);
}
// Exact integral of a 1 - |o + d u|^2 density along u in [u0, u1] (inside the unit ball).
float sc_depth(float d2, float a, float u0, float u1) {
	return (1.0 - d2) * (u1 - u0) - a * (u1 * u1 * u1 - u0 * u0 * u0) / 3.0;
}

// Optical depth of a 1 - r^2 density through an ellipsoid (centre camera-relative; axes along,
// up, across the heading) along the unit ray `vd`: false if the ray misses it. `s_near` the plan
// distance to its near part (eased where the eye is inside it, so no crease shows), `d2` how
// close the ray passes to its middle (0 through it, 1 at its edge).
bool sc_ellipsoid(vec3 vd, vec3 centre, vec3 axes, float heading, float floor_h, out float tau, out float s_near, out float d2) {
	tau = 0.0; s_near = 0.0; d2 = 1.0;
	vec3 o3 = vec3(0.0, SKY_EYE, 0.0) - centre;
	vec2 of = sc_frame(o3.xz, heading), df = sc_frame(vd.xz, heading);
	vec3 o = vec3(of.x, o3.y, of.y) / axes;
	vec3 d = vec3(df.x, vd.y, df.y) / axes;
	float a = dot(d, d);
	float ts = -dot(o, d) / a;
	vec3 cl = o + d * ts;
	d2 = dot(cl, cl);
	if (d2 >= 1.0) return false;
	float h = sqrt((1.0 - d2) / a);
	float t0 = max(ts - h, 0.0), t1 = ts + h;
	// Only the part above `floor_h` (over the curved ground): a flat base, and a ray from under
	// the cloud meets it where it reaches the base, however near the eye the ellipsoid starts.
	float hl = max(length(vd.xz), 1e-5);
	if (floor_h > 0.0) t0 = max(t0, sc_reach(vd.y / hl, floor_h - SKY_EYE) / hl);
	if (t1 <= t0) return false;
	tau = sc_depth(d2, a, t0 - ts, t1 - ts);
	float e0 = max(ts - h, t0);
	float soft0 = .5 * (e0 + sqrt(e0 * e0 + 1500.0 * 1500.0));
	s_near = (soft0 + .3 * (t1 - soft0)) * hl;
	return true;
}

// Keeps the two best (score, distance) pairs.
void sc_texsel(inout vec4 sel, float score, float dist) {
	if (score > sel.x) { sel.zw = sel.xy; sel.xy = vec2(score, dist); }
	else if (score > sel.z) sel.zw = vec2(score, dist);
}

// Adds one cell's share along the unit view direction `vd`:
//   mass  += (optical depth, depth x plan distance to its near part, depth x darkness, density 0..1)
//   base  += (cover at the base plane, cover x darkness, cover x rain under it, -)
//   texsel: (score, distance) of the two cells whose distances the mass's texture is read at,
//           best first (blended where they are close, so no seam shows where they swap)
//   rain  += (optical depth, depth x plan distance, depth x darkness, mass depth from sheets)
// `s_base` is where the ray meets the base plane (plan metres). Per cell (see the top):
//   g = (rain centre x, z, half length, half width), p = (rain, storm, top, presence),
//   q = (seed, cloud centre offset x, z, core radius), r = (heading, core centre x, z, cloud scale).
void sc_cell(vec3 vd, vec4 g, vec4 p, vec4 q, vec4 r, float gl, float s_base, inout vec4 mass, inout vec4 base, inout vec4 rain, inout vec4 texsel) {
	if (p.w <= .002 || r.w <= .01) return;
	float hl = length(vd.xz);
	vec2 hn = hl > 1e-5 ? vd.xz / hl : vec2(0.0, 1.0);
	float t = vd.y / max(hl, 1e-5);
	// A peak storm's gloom (the field's) takes it to its darkest.
	float dark = max(sc_dark(p), gl);
	vec2 c = g.xy + q.yz;
	// 1. The mass: exact optical depth of a 1 - r^2 density through the ellipsoid.
	vec3 centre, axes;
	sc_mass_shape(g, p, q, r, centre, axes);
	float tau, s_near, d2;
	// (Nothing of the mass under the base: there it is rain.)
	if (sc_ellipsoid(vd, centre, axes, r.x, SKY_CELL_BASE, tau, s_near, d2)) {
		tau *= p.w;
		mass += vec4(tau, tau * s_near, tau * dark, (1.0 - sqrt(d2)) * p.w);
		if (q.x < 0.0) rain.w += tau; // how much of the mass is sheet (layered, not billowed)
		// Its texture is read on a sphere round the eye through the cell's middle (fixed to
		// the cell's distance, so it neither stretches into streaks at grazing angles nor
		// slides much against the cell as the eye moves).
		// Its texture is read at one cell's distance: the cell that shows most here, nearer
		// ones first (mixing the cells' distances swept the noise into streaks where they meet).
		float tex_d = max(length(centre.xz) - .5 * axes.x, 2000.0);
		float score = (1.0 - exp(-tau / 450.0)) / (1.0 + tex_d / 15000.0);
		sc_texsel(texsel, score, tex_d);
	}
	// 1b. Its spread: high up a deep cell's cloud widens into the deck round it (a thin, wide
	//     layer, not a lump on its own), so the mass grows into the sky rather than ending.
	if (q.x >= 0.0 && p.z > 4000.0) {
		float top = p.z;
		vec3 wc = vec3(centre.x, SKY_CELL_BASE + .62 * (top - SKY_CELL_BASE), centre.z);
		vec3 wa = vec3(axes.x * 1.9, .20 * (top - SKY_CELL_BASE) + 300.0, axes.z * 1.9);
		float tv, sv, dv;
		if (sc_ellipsoid(vd, wc, wa, r.x, 0.0, tv, sv, dv)) {
			tv *= p.w * .45 * smoothstep(4000.0, 9000.0, top);
			mass += vec4(tv, tv * sv, tv * dark * .7, (1.0 - sqrt(dv)) * p.w * .6);
			rain.w += tv; // stratiform: soft layers, not billows
			float tex_d = max(length(centre.xz) - .5 * axes.x, 2000.0); // where the body's texture is read
			float score = .5 * (1.0 - exp(-tv / 450.0)) / (1.0 + tex_d / 15000.0);
			sc_texsel(texsel, score, tex_d);
		}
	}
	// 1c. The shelf: on a deep storm's leading edge (the gust front, where it is going) a long,
	//      low, layered shelf hangs under the base, from the same density (no outline).
	if (q.x >= 0.0 && dark > .7 && dot(q.yz, q.yz) > 1.0) {
		vec2 ahead = normalize(q.yz);
		vec2 sc2 = g.xy + ahead * (g.z * r.w * .95);
		vec3 shc = vec3(sc2.x, SKY_CELL_BASE + 150.0 - dot(sc2, sc2) / (2.0 * SKY_EARTH_R), sc2.y);
		vec3 sha = vec3(g.z * r.w * .22, 450.0, g.w * r.w * 1.05);
		float tsf, ssf, dsf;
		if (sc_ellipsoid(vd, shc, sha, atan(ahead.x, ahead.y), 0.0, tsf, ssf, dsf)) {
			tsf *= p.w * smoothstep(.7, .95, dark) * 2.0;
			mass += vec4(tsf, tsf * ssf, tsf * dark, (1.0 - sqrt(dsf)) * p.w * .8);
			rain.w += tsf * .6; // layered, smooth above
		}
	}
	// 2. The base: the cloud's ellipse (soft, cover falling to nothing past its rim) where the
	//    ray meets the base plane.
	if (s_base > 0.0) {
		vec2 at = hn * s_base;
		vec2 lf = sc_frame(at - c, r.x) / (g.zw * r.w);
		float rb = length(lf);
		if (rb < 1.1) {
			float cover = (1.0 - smoothstep(.35, 1.1, rb)) * p.w;
			float under = (1.0 - smoothstep(0.0, 1.0, length(sc_frame(at - g.xy, r.x) / g.zw))) * p.x;
			base += vec4(cover, cover * dark, cover * under, 0.0);
		}
	}
	// 3. The rain: a 1 - r^2 profile over the rain's ellipse (and again over the core), from
	//    where the ray enters it to where it leaves it or meets the base.
	if (p.x > .005) {
		vec2 o2 = sc_frame(-g.xy, r.x) / g.zw;
		vec2 dr = sc_frame(hn, r.x) / g.zw;
		float ar = dot(dr, dr);
		float tr = -dot(o2, dr) / ar;
		vec2 cr = o2 + dr * tr;
		float e2 = dot(cr, cr);
		if (e2 < 1.0) {
			float hh = sqrt((1.0 - e2) / ar);
			float s0 = max(tr - hh, 0.0), s1 = min(tr + hh, max(s_base, 0.0));
			if (s1 > s0) {
				float len = sc_depth(e2, ar, s0 - tr, s1 - tr);
				// The core: a circle round its own centre (towards the leading side).
				float rc = max(q.w, 1.0);
				float pc = dot(r.yz, hn);
				float perp = abs(hn.x * r.z - hn.y * r.y);
				float core = 0.0;
				if (perp < rc) {
					float hc = sqrt(rc * rc - perp * perp);
					float c0 = clamp(pc - hc, s0, s1) - pc, c1 = clamp(pc + hc, s0, s1) - pc;
					core = sc_depth(perp * perp / (rc * rc), 1.0 / (rc * rc), c0, c1);
					// Thinner up towards the base: no hard top to the core's column.
					core *= 1.0 - smoothstep(.25, 1.0, sc_height(t, pc + c0) / SKY_CELL_BASE);
				}
				len *= 1.0 - .7 * smoothstep(.35, 1.0, sc_height(t, s0) / SKY_CELL_BASE);
				// Extinction 3/V for the rain's visibility V (heavy 1.4 km .. light 9 km).
				float sigma = .0033 * pow(p.x, 1.6);
				float tau = sigma * (.45 * len + .9 * core) * p.w;
				tau *= smoothstep(-80.0, 120.0, sc_height(t, s1)); // far rain goes behind the ground
				// Its distance: the rain's middle, the same across the curtain (the chord's own
				// middle races about near its rim and at grazing angles, and drew the curtains'
				// streaks into rings).
				float s_mid = max(length(g.xy) - .3 * g.z, 1500.0);
				rain += vec4(tau, tau * s_mid, tau * dark, 0.0);
			}
		}
	}
}

// Density of one cell's mass at a point (camera-relative, m), for self-shadowing.
float sc_density(vec3 at, vec4 g, vec4 p, vec4 q, vec4 r) {
	if (p.w <= .002 || r.w <= .01) return 0.0;
	vec3 centre, axes;
	sc_mass_shape(g, p, q, r, centre, axes);
	vec3 rel = at - centre;
	vec2 f = sc_frame(rel.xz, r.x);
	vec3 u = vec3(f.x, rel.y, f.y) / axes;
	return max(1.0 - dot(u, u), 0.0) * p.w;
}

// The mass's opacity along `vd` after erosion, and what shading needs: its point (camera-
// relative), the nearest billow's outward direction (for shading). Shared with the lightning's glow.
float sc_mass_alpha(vec3 vd, vec4 mass, vec4 sel, float sheet_share, vec2 anchor, out vec3 w, out vec3 bdir, out float n) {
	w = vd * sel.y + vec3(anchor.x, SKY_EYE, anchor.y);
	float nd = clamp(mass.w, 0.0, 1.5);
	// Height on the cloud from the depth-weighted distance (continuous across cells; the
	// texture's distance jumps from cell to cell and would show as a seam).
	float hl0 = max(length(vd.xz), 1e-5);
	float hf = clamp((SKY_EYE + sc_height(vd.y / hl0, mass.y / max(mass.x, 1e-3)) - SKY_CELL_BASE) / 9000.0, 0.0, 1.0);
	// Convective cloud is rounded billows, sampled in space at the cloud (no warp, no stretch),
	// at fixed sizes: the big lumps weigh most low down and in the heart, the small ones
	// towards the edge and the top. (Scaling the coordinates by place instead swept the noise
	// through many cells across the cloud: concentric rings.)
	// Lobes of two sizes, the mix wandering over the mass (big low and in the heart).
	// (Only the sizes that show are worked out: the mix changes over kilometres, so whole
	// regions skip one.)
	vec3 bdA = vec3(0.0, 1.0, 0.0), bdB = vec3(0.0, 1.0, 0.0);
	float big = clamp(sc_noise3(w / 9000.0 + 2.0) * 1.6 - .3 + .35 * (1.0 - hf), 0.0, 1.0);
	float bA = big > .02 ? sc_billow(w / 2400.0, bdA) : 0.0;
	float bB = big < .98 ? sc_billow(w / 1250.0 + 5.0, bdB) : 0.0;
	float b1 = mix(bB, bA, big);
	bdir = normalize(mix(bdB, bdA, big) + vec3(0.0, 1e-4, 0.0));
	// Where a second cell shows nearly as much, its texture is blended in.
	float other = sel.z > 0.0 ? smoothstep(.8, 1.0, sel.z / max(sel.x, 1e-4)) * .5 : 0.0;
	if (other > .001) {
		vec3 bd2;
		float b1b = sc_billow((vd * sel.w + vec3(anchor.x, SKY_EYE, anchor.y)) / 1800.0, bd2);
		b1 = mix(b1, b1b, other);
		bdir = normalize(mix(bdir, bd2, other) + vec3(0.0, 1e-4, 0.0));
	}
	// The small lumps: plain value noise made puffy (cheaper than a second cellular pass).
	float b2 = 1.0 - abs(sc_noise3(w / 950.0 + 7.3) * 2.0 - 1.0);
	b2 = mix(b2, sc_noise3(w / 420.0 + 3.1), .35);
	float fine = clamp(.25 + .45 * hf + .35 * (1.0 - clamp(nd, 0.0, 1.0)), 0.0, .8);
	float billows = mix(b1, b2, fine);
	// A sheet (and the spreading layer's share of it) is stratiform: soft horizontal layers.
	// (Read at one fixed distance, so the layers run on unbroken across cells.)
	vec3 wl = vd * 12000.0 + vec3(anchor.x, SKY_EYE, anchor.y);
	float layers = sc_noise3(wl * vec3(1.0 / 4000.0, 1.0 / 700.0, 1.0 / 4000.0)) * .6 + sc_noise3(wl / 1500.0) * .4;
	n = mix(billows, .5 + (layers - .5) * .5, sheet_share);
	// Big towers and gaps so no mass keeps its ellipse (isotropic, in space).
	float lobes = sc_noise3(w / 8000.0 + 5.0);
	// Eroded from the edge in (mass.w: how far in from the ellipsoid's edge, summed): thin parts
	// break into separate billows, the heart stays whole. The noise fades out towards the
	// ellipsoid's edge, so no outline of it shows.
	float shape = nd * (.75 + 1.5 * lobes * lobes) + (n - .55) * .9 * smoothstep(0.0, .3, nd);
	// Finer: cauliflower detail and wisps that break the lobes' edges and faces, strongest
	// at the edge (where the mass thins) and at the top.
	// (One octave of ~400 m: a second at 150 m was dropped to stay within the budget.)
	float f1 = sc_noise3(w / 380.0 + 11.0);
	float edge = 1.0 - smoothstep(.15, .7, nd) * (1.0 - .5 * hf);
	shape += (f1 - .5) * .40 * edge;
	n = n + (f1 - .5) * .30;
	shape = mix(shape, nd * 2.2 + (n - .5) * .5, sheet_share); // a sheet is a deck, its edge frayed
	// A deep storm is a wall: solid out to near its edge (its leading edge and shelf too).
	shape += .45 * smoothstep(.6, 1.0, mass.z / max(mass.x, 1e-3)) * smoothstep(0.0, .12, nd);
	// Convective cloud is dense: opaque inside, never a veil the sky shows through.
	float dense = mix(450.0, 900.0, sheet_share);
	return (1.0 - exp(-mass.x / dense)) * smoothstep(.04, .42, shape) * smoothstep(0.0, .25, nd);
}
// The underside's cover where the ray meets the base plane (before the grazing fade).
float sc_base_cover(vec3 vd, vec4 base, float s_base, vec2 anchor, out float n, out float fine) {
	float hl = max(length(vd.xz), 1e-5);
	vec2 at = vd.xz / hl * s_base + anchor;
	vec2 warp = vec2(sc_noise(at / 4800.0 + 1.3), sc_noise(at / 4800.0 + 8.1)) - .5;
	n = sc_fbm2(at / 1100.0 + warp * 1.0);
	fine = sc_noise(at / 300.0 + warp * 2.0);
	return clamp((clamp(base.x, 0.0, 1.5) * 1.6 - (1.0 - n) * 1.05) / .45, 0.0, 1.0);
}

// One layer over what is behind it, nearest first.
void sc_over(inout vec3 col, inout float alpha, vec3 c, float a) {
	col += (1.0 - alpha) * a * c;
	alpha += (1.0 - alpha) * a;
}

// The summed layers shaded. `behind` is the sky behind the cells (for the haze), `lum` the
// clear zenith's brightness, `deck` the overcast deck's (how little sun reaches the clouds),
// `shadow` 0..1 the mass's own shadow towards the sun, `anchor` the noise anchor (shared
// texel), `wind` the curtains' slant direction. Returns premultiplied colour, alpha in .a.
vec4 sc_shade(vec3 vd, vec4 mass, vec4 base, vec4 rain, vec4 sel, float s_base, vec3 sun, float lum, float day,
		vec3 tint, float deck, float shadow, vec2 anchor, vec2 wind, vec3 behind, float far_haze) {
	float hl = max(length(vd.xz), 1e-5);
	vec2 hn = vd.xz / hl;
	float t = vd.y / hl;
	// The light under the deck: the clear sky's, less where the deck is.
	float light = lum * mix(1.0, .70, deck);
	float sunny = smoothstep(-.05, .10, sun.y) * day * (1.0 - .88 * deck);
	// Three layers, each (colour, alpha, plan distance).
	vec3 c_m = vec3(0.0), c_b = vec3(0.0), c_r = vec3(0.0);
	float a_m = 0.0, a_b = 0.0, a_r = 0.0;
	float s_m = 0.0, s_r = 0.0;
	if (mass.x > 1.0) {
		s_m = mass.y / mass.x;
		float dk = mass.z / mass.x;
		vec3 w, bdir; float n;
		a_m = sc_mass_alpha(vd, mass, sel, clamp(rain.w / mass.x, 0.0, 1.0), anchor, w, bdir, n);
		float hf = clamp((SKY_EYE + sc_height(t, s_m) - SKY_CELL_BASE) / 9000.0, 0.0, 1.0);
		float sheet_share = clamp(rain.w / mass.x, 0.0, 1.0);
		// Each billow lit as a round lump: bright on its side towards the sun, its top lit by
		// the sky, its underside in shade.
		float to_sun = dot(bdir, sun) * .5 + .5;
		float to_sky = bdir.y * .5 + .5;
		float lumps = mix(n, .5, sheet_share);
		float billow = mix(.35 + .65 * to_sky, .6, sheet_share);
		// Slate grey under a monsoon sky, darker low down and in deep cloud; where the sun gets
		// in (a break in the deck), the side towards it bright, in its own shade soft.
		// (No darker than a fixed level's deck for the same rain: Heavy rain's deck is about .4
		// of the zenith's light.)
		// A storm's lower body and base are in its own shadow: dark slate whatever the sun does;
		// the sun lights its upper towers only. (Lit all the way down, a storm with the sun
		// behind the eye was as pale as the deck round it and vanished into it.)
		float low = 1.0 - smoothstep(.04, .40, hf);
		vec3 grey = light * vec3(.60, .63, .68) * (.50 + .50 * smoothstep(0.0, .5, hf)) * (1.0 - .55 * dk) * (.62 + .30 * lumps + .35 * billow);
		grey *= 1.0 - .45 * low * dk;
		vec3 lit = tint * sunny * shadow * (.35 + .65 * hf) * mix(.15 + 1.0 * to_sun * to_sun, .6, sheet_share) * 1.6;
		lit *= mix(1.0, .25, low * (1.0 - sheet_share));
		// In open sun the cloud's own shade is lighter grey (the sky lights it), not slate.
		grey = mix(grey, grey * .75, sunny);
		// A deep, mature storm (rain near 1, top 11-15 km) lets little light through: its body
		// goes down to charcoal, 5-8 % of an overcast sky, with a blue-slate cast; an ordinary
		// shower stays at the fixed levels' greys. Its sunlit tops only high up.
		float deep = smoothstep(.55, 1.0, dk);
		grey *= mix(1.0, .06, deep) * mix(vec3(1.0), vec3(.84, .92, 1.07), deep);
		lit *= mix(1.0, .12, deep * (1.0 - smoothstep(.55, .95, hf)));
		c_m = grey + lit;
	}
	if (base.x > .001 && s_base > 0.0) {
		float dk = base.y / base.x;
		float under = base.z / base.x;
		float n, fine;
		a_b = sc_base_cover(vd, base, s_base, anchor, n, fine);
		// Seen edge-on far off, the underside is the mass's dark foot: the plane's texture would
		// only streak.
		float grazing = smoothstep(.35, .60, vd.y);
		// Dark, darker where it rains and where the cloud is deep; ragged lighter thin parts.
		a_b *= grazing;
		c_b = light * vec3(.52, .55, .60) * (1.0 - .62 * dk) * (1.0 - .25 * under) * (.45 + .75 * n + .30 * fine) * (1.0 + .45 * (1.0 - a_b));
		float deep_b = smoothstep(.55, 1.0, dk);
		c_b *= mix(1.0, .07, deep_b) * mix(vec3(1.0), vec3(.86, .93, 1.06), deep_b);
	}
	if (rain.x > .0005) {
		s_r = rain.y / rain.x;
		float dk = rain.z / rain.x;
		float z = SKY_EYE + sc_height(t, s_r) * .6;
		// Curtains: denser and thinner columns a kilometre or so apart, leaning downwind with
		// height, fixed to the drifting air; seen from close by they merge.
		vec2 at = hn * s_r + anchor + wind * z * .35;
		float streak = sc_noise3(vec3(at.x / 800.0, z / 2600.0, at.y / 800.0));
		streak = mix(.5, streak, smoothstep(1200.0, 5000.0, s_r));
		a_r = 1.0 - exp(-rain.x * (.40 + 1.2 * streak));
		// Grey under a dark storm, darker in heavy rain: the curtain hides what lies beyond it.
		// The rain core: a paler grey curtain against a black base, but dim under a deep storm.
		c_r = light * vec3(.47, .50, .54) * (1.0 - .45 * dk) * (.85 + .25 * streak) * mix(1.0, .45, smoothstep(.55, 1.0, dk));
	}
	// The air between: far cloud loses its contrast into the sky behind it.
	float h_m = 1.0 - exp(-s_m / far_haze), h_b = 1.0 - exp(-s_base / far_haze), h_r = 1.0 - exp(-s_r / far_haze);
	c_m = mix(c_m, behind, h_m * .70); a_m *= 1.0 - .35 * h_m;
	c_b = mix(c_b, behind, h_b * .85); a_b *= 1.0 - .45 * h_b;
	c_r = mix(c_r, behind, h_r * .85); a_r *= 1.0 - .45 * h_r;
	// The rain hangs under the base, so it is always in front of it; the mass stands over both
	// and is in front of them or behind them by distance, blended over a few kilometres so no
	// edge shows where the order changes.
	vec3 c1 = vec3(0.0); float a1 = 0.0;   // mass first
	sc_over(c1, a1, c_m, a_m); sc_over(c1, a1, c_r, a_r); sc_over(c1, a1, c_b, a_b);
	vec3 c2 = vec3(0.0); float a2 = 0.0;   // rain and base first
	sc_over(c2, a2, c_r, a_r); sc_over(c2, a2, c_b, a_b); sc_over(c2, a2, c_m, a_m);
	float s_g = mix(s_base, s_r, smoothstep(0.0, .08, a_r)); // (switching outright left a seam)
	float front = a_m > 0.0 ? smoothstep(-3000.0, 3000.0, s_g - s_m) : 0.0;
	return vec4(mix(c2, c1, front), mix(a2, a1, front));
}

// One cell's cloud as the sky draws it (its mass and base eroded alike), for the lightning's glow.
float sc_mask(vec3 vd, vec4 g, vec4 p, vec4 q, vec4 r, vec2 anchor) {
	vec4 mass = vec4(0.0), base = vec4(0.0), rain = vec4(0.0);
	vec4 texsel = vec4(-1.0, 10000.0, -1.0, 10000.0);
	float hl = max(length(vd.xz), 1e-5);
	float s_base = sc_reach(vd.y / hl, SKY_CELL_BASE);
	sc_cell(vd, g, p, q, r, 0.0, s_base, mass, base, rain, texsel);
	float a = 0.0;
	if (mass.x > 1.0) { vec3 w, bd; float n; a = sc_mass_alpha(vd, mass, texsel, clamp(rain.w / mass.x, 0.0, 1.0), anchor, w, bd, n); }
	if (base.x > .001 && s_base > 0.0) { float n, fine; a = a + (1.0 - a) * sc_base_cover(vd, base, s_base, anchor, n, fine); }
	return a + (1.0 - a) * .5 * (1.0 - exp(-rain.x));
}
