shader_type sky;
// The rain cells are drawn in the half-resolution pass (soft cloud loses nothing there) and
// laid over the full-resolution sky; with no cells that pass writes nothing and costs next to
// nothing.
render_mode use_half_res_pass;
// Art-directed tropical sky driven by solar elevation: humid pale horizon,
// blue zenith, golden glow toward a low sun, sunset reds, blue hour, night.
// Procedural cumulus on a fixed dome, moon and stars. No TIME, POSITION or
// LIGHT uniforms: paused skies stay cached. Parameters update at a bounded
// rate from the simulation clock.
uniform sampler2D daylight_panorama : filter_linear_mipmap, repeat_enable; // unused, kept for compatibility
uniform vec3 sun_direction = vec3(0.7,0.7,0.1);
uniform vec3 sun_tint = vec3(1.0,0.95,0.88);
uniform float daylight = 1.0;
uniform float twilight = 0.0;
uniform float night = 0.0;
uniform float brightness = 1.0;
uniform float cloud_cover = 0.45;
uniform float overcast = 0.0; // weather: grey cloud deck, sun hidden
uniform float darkness = 0.0; // weather: the deck's darkening in heavy rain and storms (game/weather.gd dark)
uniform vec3 ground_colour = vec3(.075,.068,.052);
uniform vec3 moon_direction = vec3(0.0,-1.0,0.0); // toward the moon (day_night.gd)
uniform float moon_light = 1.0; // lit fraction of the disc, 0 new .. 1 full
// Weather over the map (game/weather_sky_cells.gd): the rain cells round the eye, five rows
// of SLOTS texels (see weather_sky_cells.gdshaderinc). The texture's contents are refreshed a
// few times a second without touching the material, so the cached cubemap is not re-rendered
// for it: the background shows the cells at once, the cubemap (ambient light, reflections,
// the haze's colour) takes them at its next bounded update. cell_count 0 (a fixed weather
// level): nothing of this runs and the sky is as before.
uniform sampler2D storm_cells : filter_nearest, repeat_disable;
uniform int cell_count = 0;
uniform int cell_debug = 0; // development: 1 colours the layers (red mass, green base, blue rain), 2 their opacity
uniform float haze_reach = 40000.0; // plan distance at which a cell is 63 % lost in the haze
#include "res://game/shaders/weather_sky_cells.gdshaderinc"
#include "res://game/shaders/weather_air.gdshaderinc"
// Under the cells' cloud the deck is theirs; where no cell's cloud is over the place a low ray
// meets the cloud base, the deck there is the weather's background cover (game/weather_air.gd
// sets it from the field round the camera): the bright slot under a storm's edge on its open
// side, lighting the land low from that side through the cached cubemap.
uniform float open_overcast = 1.0;
// How much of the cells the cubemap (ambient light, reflections) takes: half in ordinary rain
// (the camera's own sample already darkens the light), all of it under a peak storm's gloom, so
// a wet platform or the water under a storm wall mirrors the dark wall (day_night.gd).
uniform float cell_cubemap_share = .5;

float hash31(vec3 p) {
	p=fract(p*vec3(.1031,.11369,.13787));
	p+=dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
}
// Integer hash: a float hash of lattice corners is not bit-identical between
// neighbouring cells on the GPU (fused multiply-adds round differently), which
// tore the cloud noise into hard-edged shards along cell borders.
float hash21(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + .5)) + ivec2(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h) * (1.0 / 4294967295.0);
}
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
float fbm(vec2 p) {
	float v=0.0, a=.5;
	for (int i=0;i<5;i++) { v+=a*noise(p); p=p*2.03+vec2(17.1,9.2); a*=.5; }
	return v;
}

// Piecewise palette by solar elevation (degrees).
void palette(float e, out vec3 zenith, out vec3 horizon, out vec3 toward) {
	// Deep tropical blue overhead; a humid but not white horizon.
	vec3 z_day=vec3(.13,.31,.80), h_day=vec3(.64,.77,.92), t_day=vec3(.92,.95,.98);
	vec3 z_gold=vec3(.17,.30,.60), h_gold=vec3(.62,.66,.74), t_gold=vec3(1.45,.95,.55);
	vec3 z_set=vec3(.07,.11,.27), h_set=vec3(.30,.25,.33), t_set=vec3(1.35,.48,.17);
	vec3 z_civ=vec3(.018,.032,.085), h_civ=vec3(.06,.055,.10), t_civ=vec3(.36,.13,.07);
	vec3 z_night=vec3(.0025,.0045,.012), h_night=vec3(.010,.016,.030), t_night=h_night;
	float a=smoothstep(14.0,32.0,e), b=smoothstep(1.5,12.0,e), c=smoothstep(-4.0,1.5,e), d=smoothstep(-12.0,-4.0,e);
	zenith=mix(z_night,z_civ,d); zenith=mix(zenith,z_set,c); zenith=mix(zenith,z_gold,b); zenith=mix(zenith,z_day,a);
	horizon=mix(h_night,h_civ,d); horizon=mix(horizon,h_set,c); horizon=mix(horizon,h_gold,b); horizon=mix(horizon,h_day,a);
	toward=mix(t_night,t_civ,d); toward=mix(toward,t_set,c); toward=mix(toward,t_gold,b); toward=mix(toward,t_day,a);
}

vec3 clear_sky(vec3 dir, vec3 sun, float e) {
	vec3 zenith, horizon, toward;
	palette(e, zenith, horizon, toward);
	float up = clamp(dir.y, 0.0, 1.0);
	float grad = pow(1.0 - up, 3.2);
	vec3 base = mix(zenith, horizon, grad);
	// Warm band along the horizon on the sun's side.
	vec2 flat_dir = normalize(dir.xz + vec2(1e-5));
	vec2 flat_sun = normalize(sun.xz + vec2(1e-5));
	float side = pow(max(dot(flat_dir, flat_sun) * .5 + .5, 0.0), 3.0);
	base = mix(base, toward, side * pow(1.0 - up, 6.0) * (1.0 - smoothstep(20.0, 45.0, e) * .85));
	// Haze glow around the sun disc (forward scattering).
	float mu = max(dot(dir, sun), 0.0);
	base += toward * (pow(mu, 12.0) * .35 + pow(mu, 180.0) * 1.6) * smoothstep(-6.0, 0.0, e);
	return base * brightness;
}

// The sky without the rain cells: clear sky, cumulus, the overcast deck.
// `open`: the deck lighter where no cell's cloud is (a loop over the cells): worked out in the
// half-resolution pass and the cubemap only; the full-resolution sky draws the plain deck and the
// half-resolution pass adds the difference (it changes slowly across the sky).
vec3 background(vec3 dir, vec3 sun, float e, bool with_open) {
	vec3 colour = clear_sky(dir, sun, e);

	// Cumulus: a fixed cloud dome (no TIME, so cached), lit by the sun.
	if (dir.y > 0.0) {
		vec2 uv = dir.xz / (dir.y + 0.12) * 1.5;
		float base = fbm(uv * 1.2 + vec2(3.1, 7.7));
		float detail = fbm(uv * 4.3 + vec2(base * 2.0));
		float cover = smoothstep(1.0 - cloud_cover, 1.0 - cloud_cover + .25, base * .78 + detail * .32);
		cover *= smoothstep(0.0, 0.10, dir.y);
		// With weather over the map the cells fill the low sky; this dome's texture, drawn out
		// near the horizon, only streaks there (S-shaped swirls): it fades out lower down.
		if (cell_count > 0) cover *= smoothstep(.06, .30, dir.y);
		float lit = (.62 + .38 * smoothstep(-.3, .7, dot(dir, sun))) * (.62 + .38 * detail);
		vec3 sky_fill = clear_sky(vec3(0.0, 1.0, 0.0), sun, e);
		vec3 day_cloud = sun_tint * lit * 1.15 * daylight + sky_fill * .45;
		vec3 night_cloud = colour * .45 + vec3(.004,.006,.010);
		vec3 cloud = mix(day_cloud * brightness, night_cloud, night);
		colour = mix(colour, cloud, cover * (.9 - .5 * night));
	}

	// Overcast deck: flat grey, brighter towards the zenith; no blue, no sun.
	float oc = overcast, dk_deck = darkness;
	if (with_open && cell_count > 0 && overcast > open_overcast && dir.y < .45) {
		float hl = max(length(dir.xz), 1e-5);
		float sb = min(sc_reach(max(dir.y, .004) / hl, SKY_CELL_BASE), 60000.0);
		float open = (1.0 - air_cloud_over(dir.xz / hl * sb, cell_count, storm_cells)) * (1.0 - smoothstep(.04, .45, dir.y));
		oc = mix(overcast, open_overcast, open);
		dk_deck = darkness * (1.0 - open);
	}
	if (oc > 0.0) {
		float lum = dot(clear_sky(vec3(0.0,1.0,0.0), sun, e), vec3(.33));
		vec3 deck = vec3(.58,.61,.64) * clamp(lum * 1.35, .0, 1.2) * mix(.78, 1.0, smoothstep(-.05, .6, dir.y));
		if (dk_deck > 0.0) {
			// Heavy rain and storms: a dark nimbostratus with low ragged scud under it, darkest
			// overhead and in the scud; towards the horizon the rain itself hangs in paler,
			// uneven shafts. Static, like the cumulus (the sky stays cached).
			vec2 uv = dir.xz / (max(dir.y, 0.0) + .06);
			float scud = fbm(uv * .55 + vec2(41.0, 7.0));
			float rag = smoothstep(.40, .78, scud) * smoothstep(cell_count > 0 ? .12 : .02, .30, dir.y);
			// (Round the horizon on a circle, not by atan's angle: that wrapped from -pi to pi
			// behind the camera's north and drew a hard vertical seam through the shafts.)
			vec2 ring = normalize(dir.xz + vec2(1e-5)) * 7.0;
			float shafts = fbm(ring + vec2(dir.y * 3.0 + 3.0, 11.0 - dir.y * 2.0));
			float low = 1.0 - smoothstep(.0, .25, dir.y);
			deck *= 1.0 - dk_deck * (.66 + .26 * rag);
			deck *= 1.0 + dk_deck * low * (.45 + .6 * shafts);
			deck *= vec3(.97, .99, 1.02);
		}
		deck = mix(deck, colour * (1.0 - .6 * dk_deck), night * .7);
		colour = mix(colour, deck, oc * smoothstep(-.12, .05, dir.y));
	}
	return colour;
}

// The rain cells round the eye over `colour` (weather_sky_cells.gdshaderinc): their summed
// mass, base and rain, shaded once. Returns their opacity.
float cells_over(vec3 dir, vec3 sun, float e, inout vec3 colour) {
	if (cell_count <= 0 || dir.y <= -.06) return 0.0;
	float hl = max(length(dir.xz), 1e-5);
	float s_base = sc_reach(dir.y / hl, SKY_CELL_BASE);
	vec4 mass = vec4(0.0), base = vec4(0.0), rain = vec4(0.0);
	vec4 texsel = vec4(-1.0, 10000.0, -1.0, 10000.0);
	vec4 extra = vec4(0.0, -1.0, 10000.0, 0.0); // (shelf depth, third texture score and distance)
	for (int i = 0; i < cell_count; i++) {
		vec4 cp = texelFetch(storm_cells, ivec2(i, 1), 0);
		if (cp.w <= .002) continue;
		sc_cell(dir, texelFetch(storm_cells, ivec2(i, 0), 0), cp, texelFetch(storm_cells, ivec2(i, 2), 0), texelFetch(storm_cells, ivec2(i, 3), 0), texelFetch(storm_cells, ivec2(i, 4), 0).x, s_base, mass, base, rain, texsel, extra);
	}
	if (mass.x <= 1.0 && base.x <= .001 && rain.x <= .0005) return 0.0;
	// The mass's own shadow: how much of it lies a couple of kilometres towards the sun.
	float shadow = 1.0;
	if (mass.x > 1.0 && daylight > .01 && sun.y > -.05 && overcast < .85) { // under a full deck no sun reaches the cloud
		float s_m = mass.y / mass.x;
		vec3 at = vec3(dir.x / hl * s_m, SKY_EYE + sc_height(dir.y / hl, s_m), dir.z / hl * s_m) + sun * 2200.0;
		float dens = 0.0;
		for (int i = 0; i < cell_count; i++) {
			vec4 cp = texelFetch(storm_cells, ivec2(i, 1), 0);
			if (cp.w <= .002) continue;
			dens += sc_density(at, texelFetch(storm_cells, ivec2(i, 0), 0), cp, texelFetch(storm_cells, ivec2(i, 2), 0), texelFetch(storm_cells, ivec2(i, 3), 0));
		}
		shadow = exp(-2.8 * dens);
	}
	vec4 shared_texel = texelFetch(storm_cells, ivec2(cell_count, 0), 0);
	float lum = dot(clear_sky(vec3(0.0, 1.0, 0.0), sun, e), vec3(.33));
	vec4 c = sc_shade(dir, mass, base, rain, texsel, s_base, sun, lum, daylight, sun_tint, overcast, shadow, shared_texel.xy, shared_texel.zw, colour, haze_reach, extra);
	if (cell_debug == 1) c.rgb = vec3(clamp(mass.x / 3000.0, 0.0, 1.0), clamp(base.x, 0.0, 1.0), clamp(rain.x, 0.0, 1.0)) * c.a;
	if (cell_debug == 2) { colour = vec3(c.a); return 1.0; }
	colour = colour * (1.0 - c.a) + c.rgb;
	// The rainbow in sunlit rain with the sun behind the eye (weather_air.gdshaderinc): only
	// where the rain is, and only where sun reaches it.
	if (AIR_RAINBOW && rain.x > .0005 && daylight > .01 && sun.y > .02 && dot(dir, sun) < -.4 && overcast < .95) {
		float s_r = rain.y / rain.x;
		vec2 at = dir.xz / hl * s_r + sun.xz / sun.y * (SKY_CELL_BASE * .6);
		float sunlit = smoothstep(-.05, .10, sun.y) * (1.0 - .88 * overcast) * (1.0 - air_cloud_over(at, cell_count, storm_cells));
		vec3 bow = max(air_bow(dir, sun) - 1.0, vec3(0.0));
		colour += sun_tint * sunlit * .22 * bow * (1.0 - exp(-rain.x)) * (1.0 - .8 * clamp(c.a - (1.0 - exp(-rain.x)), 0.0, 1.0));
	}
	return c.a;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sun = normalize(sun_direction);
	float e = degrees(asin(clamp(sun.y, -1.0, 1.0)));
	if (AT_HALF_RES_PASS) {
		// The cells only, premultiplied: what they add over the sky behind them.
		COLOR = vec3(0.0); ALPHA = 0.0;
		if (cell_count > 0 && dir.y > -.06) {
			// (The open-side deck only where it differs from the plain one: the background is worked
			// out twice only low in the sky under a deck heavier than the field's background.)
			bool opens = overcast > open_overcast && dir.y < .45;
			vec3 plain = background(dir, sun, e, false);
			vec3 behind = opens ? background(dir, sun, e, true) : plain;
			vec3 c = behind;
			float a = cells_over(dir, sun, e, c);
			COLOR = c - plain * (1.0 - a);
			ALPHA = a;
		}
	} else {
	vec3 colour = background(dir, sun, e, AT_CUBEMAP_PASS);
	float cells_a = 0.0;
	if (cell_count > 0) {
		if (AT_CUBEMAP_PASS) {
			// The light the sky sheds (ambient, reflections) takes the cells at half strength:
			// the camera's own sample already darkens it, as a fixed level of the same rain does,
			// and the cells' full darkness on top made mid-afternoon rain darker than Heavy rain.
			vec3 lit = colour;
			cells_a = cells_over(dir, sun, e, lit) * cell_cubemap_share;
			colour = mix(colour, lit, cell_cubemap_share);
		} else {
			vec4 half_res = HALF_RES_COLOR;
			cells_a = clamp(half_res.a, 0.0, 1.0);
			colour = colour * (1.0 - cells_a) + half_res.rgb;
		}
	}
	if (AT_CUBEMAP_PASS) {
		vec3 ground = mix(vec3(.0015,.002,.003), ground_colour, daylight);
		colour = mix(colour, ground, 1.0 - smoothstep(-.15, .035, dir.y));
	}
	float sun_dot = dot(dir, sun);
	float disc = smoothstep(cos(.0050), cos(.0041), sun_dot);
	colour += sun_tint * 24.0 * disc * smoothstep(-.018, .015, sun.y) * (1.0 - overcast) * (1.0 - cells_a);
	if (!AT_CUBEMAP_PASS && night > .001 && dir.y > 0.0) {
		vec3 cell = floor(dir * 650.0);
		float stars = step(.9988, hash31(cell)) * pow(max(0.0, 1.0 - length(fract(dir * 650.0) - .5) * 2.0), 3.0);
		// Cloud hides the stars, and in rain the moon too.
		float veil = (1.0 - overcast) * (1.0 - cells_a);
		colour += vec3(.40,.46,.60) * stars * night * smoothstep(.04, .3, dir.y) * veil * veil;
		// Moon with its phase: a sphere lit from the sun's direction, so the
		// terminator falls where it should for any elongation.
		vec3 m = normalize(moon_direction);
		float moon_dot = dot(dir, m);
		float radius = .0058;
		vec3 off = dir - m * moon_dot;
		vec3 tx = normalize(cross(m, abs(m.y) < .99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)));
		vec3 ty = cross(tx, m);
		vec2 uv = vec2(dot(off, tx), dot(off, ty)) / radius;
		float rr = dot(uv, uv);
		float disc_m = (1.0 - smoothstep(.82, 1.0, sqrt(rr))) * step(0.0, moon_dot);
		vec3 normal = tx * uv.x + ty * uv.y - m * sqrt(max(1.0 - rr, 0.0));
		float lit = smoothstep(-.06, .10, dot(normal, sun));
		float earthshine = .025;
		float above = smoothstep(-.01, .02, m.y);
		float through = veil * sqrt(veil);
		colour += vec3(.9,.95,1.05) * disc_m * (lit + earthshine) * night * above * (.65 + .35 * hash31(floor(dir * 3000.0))) * through;
		colour += vec3(.02,.03,.05) * pow(max(moon_dot, 0.0), 60.0) * night * moon_light * above * mix(1.0, 2.5, overcast) * sqrt(veil);
	}
	COLOR = max(colour, vec3(0.0));
	}
}
