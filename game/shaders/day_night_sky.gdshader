shader_type sky;
// The rain cells are drawn in the half-resolution pass (soft cloud loses nothing there) and
// laid over the full-resolution sky; with no cells that pass writes nothing and costs next to
// nothing.
render_mode use_half_res_pass;
// Art-directed tropical sky driven by solar elevation: humid pale horizon,
// blue zenith, golden glow toward a low sun, sunset reds, blue hour, night.
// Clouds with bodies that drift (game/sky_clouds.gd), moon and stars. No TIME, POSITION or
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
// The light of towns and stations that a cloud deck sends back down at night: 0 none .. 1 over a city (day_night.gd).
// The land's share of it is a weak light in day_night.gd: this sky alone lights the ground by 1 to 2 of 255.
uniform float town_light = .4;
#include "res://game/shaders/town_glow.gdshaderinc"

// Clouds that drift (game/sky_clouds.gd, docs/day-night.md "Clouds with bodies"). Everything that moves
// comes in globals, which leave this material alone: the cached cubemap is not drawn again for them.
global uniform vec4 sky_cloud_a;    // for each picture of the sky: how far the clouds have moved against
global uniform vec4 sky_cloud_b;    // the eye since it was made (x, z, m), and its weight (and in the first the eye's height)
global uniform vec4 sky_cloud_c;
global uniform vec4 sky_cloud_air;  // the eye on the map of clouds (x, z, m), cumulus shown 0..1, broken sheet 0..1
uniform sampler2D cloud_sky_a : filter_linear, repeat_enable;
uniform sampler2D cloud_sky_b : filter_linear, repeat_enable;
uniform sampler2D cloud_sky_c : filter_linear, repeat_enable;
uniform sampler2D cloud_sheets : filter_linear_mipmap_anisotropic, repeat_enable;
const float CLOUD_TILE = 20000.0;

float hash31(vec3 p) {
	p=fract(p*vec3(.1031,.11369,.13787));
	p+=dot(p,p.yzx+19.19);
	return fract((p.x+p.y)*p.z);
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

// One picture of the clouds, read where this ray's cloud stood when it was made: first for a cloud of middling
// height, then for the height found there (the eye may have gone a hundred metres since).
vec4 cloud_picture(sampler2D picture, vec4 key, vec2 way, float t) {
	float h = 1050.0 - sky_cloud_a.w;
	vec4 f = vec4(0.0);
	for (int i = 0; i < 2; i++) {
		float s = sc_reach(t, h);
		vec3 then = normalize(vec3(way.x * s + key.x, t * s, way.y * s + key.y));
		f = textureLod(picture, vec2(atan(then.x, then.z) / TAU, clamp(sqrt(max(then.y, 0.0)), .001, .999)), 0.0);
		if (f.a < .02 || dot(key.xy, key.xy) < 4.0) break;
		h = 900.0 - sky_cloud_a.w + 1000.0 * f.b / f.a;
	}
	return f;
}

// Clouds over `colour`: high ice cloud, a broken sheet, cumulus. `hides` is how much of what is behind they hide.
vec3 clouds_over(vec3 dir, vec3 sun, float e, vec3 colour, out float hides) {
	hides = 0.0;
	if (dir.y <= .002 || overcast > .995) return colour;
	float hl = max(length(dir.xz), 1e-4), t = dir.y / hl;
	vec2 way = dir.xz / hl;
	float mu = max(dot(dir, sun), 0.0);
	// The sun leaves the clouds some minutes after the land, and reddens on them last.
	float sun_there = smoothstep(-5.0, 9.0, e) * mix(.55, 1.0, smoothstep(2.0, 30.0, e)) * brightness;
	vec3 tint = mix(vec3(1.0, .34, .16), sun_tint, smoothstep(-3.0, 1.5, e));
	vec3 fill = clear_sky(vec3(0.0, 1.0, 0.0), sun, e);
	fill = mix(fill, vec3(dot(fill, vec3(.33))), .55);
	// A low sun colours what it lights deep orange, and what it does not reach has the blue-violet of the sky left.
	float low_sun = 1.0 - smoothstep(6.0, 26.0, e);
	vec3 low_tint = mix(tint, tint * tint * vec3(1.12, .98, .90), low_sun);
	vec3 low_fill = mix(fill, clear_sky(vec3(0.0, 1.0, 0.0), sun, e) * vec3(1.05, .80, .95), low_sun * .85);
	float low_there = max(sun_there, .46 * smoothstep(-5.5, 1.0, e) * brightness);
	vec3 night_add = vec3(.004,.006,.010) * night;
	float day = 1.0 - .55 * night;
	float cells_low = cell_count > 0 ? smoothstep(.06, .30, dir.y) : 1.0;

	// High and thin: fibres of ice, and the sheet that breaks up and closes with the cover.
	vec2 high = (way * sc_reach(t, 9000.0) + sky_cloud_air.xy * 1.0) / CLOUD_TILE;
	vec4 hs = texture(cloud_sheets, high * vec2(1.0, 1.0));
	float ice = smoothstep(.50, 1.10, hs.r * .45 + hs.g * .75) * .30 * smoothstep(.02, .22, dir.y);
	vec2 mid = (way * sc_reach(t, 3200.0) + sky_cloud_air.xy) / CLOUD_TILE;
	float soft = texture(cloud_sheets, mid * 2.0 + vec2(.37, .11)).g;
	float fine = texture(cloud_sheets, mid * 5.0).b;
	float amount = sky_cloud_air.w;
	float body = soft * .82 + fine * .26;
	float thick = smoothstep(.98 - .95 * amount, 1.42 - .95 * amount, body) * smoothstep(0.0, .12, amount);
	float sheet = clamp(thick * 1.6, 0.0, .96) * smoothstep(.0, .10, dir.y) * cells_low;
	vec3 ice_light = (tint * sun_there * (.80 + .7 * pow(mu, 10.0)) + fill * .35) * day + night_add;
	colour = mix(colour, mix(colour * .55 + night_add, ice_light, 1.0 - night), ice * (1.0 - .5 * night));
	vec3 sheet_light = tint * sun_there * mix(.95, .42, thick) * (.85 + .6 * pow(mu, 6.0)) + fill * mix(.55, .40, thick);
	colour = mix(colour, mix(colour * .45 + night_add, sheet_light, 1.0 - night), sheet * mix(.86, .4, night));
	hides = 1.0 - (1.0 - ice * .5) * (1.0 - sheet);

	if (sky_cloud_air.z > .001) {
		float s = sc_reach(t, 1050.0 - sky_cloud_a.w);
		vec4 f = vec4(0.0);
		if (sky_cloud_a.z > .001) f += sky_cloud_a.z * cloud_picture(cloud_sky_a, sky_cloud_a, way, t);
		if (sky_cloud_b.z > .001) f += sky_cloud_b.z * cloud_picture(cloud_sky_b, sky_cloud_b, way, t);
		if (sky_cloud_c.z > .001) f += sky_cloud_c.z * cloud_picture(cloud_sky_c, sky_cloud_c, way, t);
		f *= sky_cloud_air.z * smoothstep(.002, .007, dir.y) * mix(1.0, cells_low, .5);
		if (f.a > .002) {
			// The picture is coarser than the window: its soft edges are broken up again here.
			if (f.a < .995) {
				float n = texture(cloud_sheets, (way * s + sky_cloud_air.xy) / CLOUD_TILE * 26.0).b;
				n = n * .6 + texture(cloud_sheets, (way * s + sky_cloud_air.xy) / CLOUD_TILE * 71.0).b * .4;
				float edge = clamp((f.a - .5 + (n - .5) * 4.2 * f.a * (1.0 - f.a)) * 1.25 + .5, 0.0, 1.0);
				f *= mix(1.0, edge / f.a, 1.0 - smoothstep(6000.0, 14000.0, s));
			}
			// Thin edges let the sun through toward the eye: the bright rim of a cloud before the sun.
			float rim = 1.0 + 1.6 * pow(mu, 9.0) * (1.0 - f.a);
			// (Under a sheet that closes they are grey: the sun is above it.)
			float share = f.r / max(f.a, 1e-4);
			float light = f.a * mix(share, share * share * 1.15, low_sun); // (firmer: lit side and shade part more)
			vec3 c = low_tint * low_there * 1.38 * rim * (1.0 - .75 * smoothstep(.4, 1.0, amount)) * light + low_fill * .80 * f.g;
			c = mix(c, (colour * .45 + night_add) * f.a, night);
			// The haze before it, as for the land: far cloud goes into the colour of the low sky.
			float far = exp(-s / 21000.0);
			colour = colour * (1.0 - f.a) + mix(colour * f.a, c, far);
			hides = 1.0 - (1.0 - hides) * (1.0 - f.a);
		}
	}
	return colour;
}

// The sky without the rain cells: clear sky, clouds, the overcast deck.
// `open`: the deck lighter where no cell's cloud is (a loop over the cells): worked out in the
// half-resolution pass and the cubemap only; the full-resolution sky draws the plain deck and the
// half-resolution pass adds the difference (it changes slowly across the sky).
vec3 background(vec3 dir, vec3 sun, float e, bool with_open, out float hides) {
	vec3 colour = clear_sky(dir, sun, e);

	colour = clouds_over(dir, sun, e, colour, hides);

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
		// Not one even grey: parts of it are thinner than others, and they move with the air.
		vec2 deck_at = vec2(0.0);
		if (dir.y > .003) {
			float hd = max(length(dir.xz), 1e-4);
			deck_at = (dir.xz / hd * sc_reach(dir.y / hd, 1100.0) + sky_cloud_air.xy) / CLOUD_TILE;
			float part = texture(cloud_sheets, deck_at * 3.0).g * .75 + texture(cloud_sheets, deck_at * 11.0).b * .25 - .5;
			deck *= 1.0 + part * .46 * smoothstep(.02, .20, dir.y);
		}
		if (dk_deck > 0.0) {
			// Heavy rain and storms: a dark nimbostratus with low ragged scud under it, darkest
			// overhead and in the scud; towards the horizon the rain itself hangs in paler,
			// uneven shafts.
			float scud = texture(cloud_sheets, deck_at * 5.0 + vec2(.41, .07)).g * .8 + texture(cloud_sheets, deck_at * 17.0).b * .2;
			float rag = smoothstep(.40, .78, scud) * smoothstep(cell_count > 0 ? .12 : .02, .30, dir.y);
			// (Round the horizon on a circle, not by atan's angle: that wrapped from -pi to pi
			// behind the camera's north and drew a hard vertical seam through the shafts.)
			vec2 ring = normalize(dir.xz + vec2(1e-5)) * 7.0;
			float shafts = textureLod(cloud_sheets, (ring + vec2(dir.y * 3.0 + 3.0, 11.0 - dir.y * 2.0)) / 14.0, 0.0).b;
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
	// From high up at night: the haze and the towns' glow at the horizon go on down to the edge of the drawn land,
	// or a dark band lay between them.
	if (!AT_CUBEMAP_PASS && dir.y < 0.0) dir.y *= 1.0 - night * smoothstep(20.0, 120.0, sky_cloud_a.w);
	vec3 sun = normalize(sun_direction);
	float e = degrees(asin(clamp(sun.y, -1.0, 1.0)));
	if (AT_HALF_RES_PASS) {
		// The cells only, premultiplied: what they add over the sky behind them.
		COLOR = vec3(0.0); ALPHA = 0.0;
		if (cell_count > 0 && dir.y > -.06) {
			// (The open-side deck only where it differs from the plain one: the background is worked
			// out twice only low in the sky under a deck heavier than the field's background.)
			bool opens = overcast > open_overcast && dir.y < .45;
			float hid;
			vec3 plain = background(dir, sun, e, false, hid);
			vec3 behind = opens ? background(dir, sun, e, true, hid) : plain;
			vec3 c = behind;
			float a = cells_over(dir, sun, e, c);
			COLOR = c - plain * (1.0 - a);
			ALPHA = a;
		}
	} else {
	float hides = 0.0;
	vec3 colour = background(dir, sun, e, AT_CUBEMAP_PASS, hides);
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
	if (night > .001 && town_light > .001) {
		float deck = clamp(1.0 - (1.0 - overcast) * (1.0 - cells_a), 0.0, 1.0);
		vec3 glow = vec3(.024,.020,.016) * mix(1.25, .8, smoothstep(.0, .5, dir.y));
		colour += glow * town_light * night * deck * deck * smoothstep(-.10, .04, dir.y);
	}
	// Bigger towns, each where it lies. Not in the cubemap: the land gets no more light from it.
	if (!AT_CUBEMAP_PASS && night > .001) colour += town_glow(dir) * night * (1.0 - .8 * cells_a);
	if (AT_CUBEMAP_PASS) {
		vec3 ground = mix(vec3(.0015,.002,.003), ground_colour, daylight);
		colour = mix(colour, ground, 1.0 - smoothstep(-.15, .035, dir.y));
	}
	// From high up one sees past the end of the land that is drawn: more of it, sinking into the haze, up to the
	// true horizon. (In rain the haze has closed before that.)
	else if (dir.y < 0.0 && sky_cloud_a.w > 20.0) {
		float lost = 1.0 - exp(sky_cloud_a.w / (dir.y * 11000.0));
		lost = mix(lost, 1.0, max(clamp(darkness * 2.5, 0.0, 1.0), overcast * .5));
		colour *= mix(vec3(1.0), mix(vec3(.50, .58, .52), vec3(1.0), lost), smoothstep(20.0, 120.0, sky_cloud_a.w));
	}
	float sun_dot = dot(dir, sun);
	float disc = smoothstep(cos(.0050), cos(.0041), sun_dot);
	colour += sun_tint * 24.0 * disc * smoothstep(-.018, .015, sun.y) * (1.0 - overcast) * (1.0 - cells_a) * (1.0 - hides) * (1.0 - hides);
	if (!AT_CUBEMAP_PASS && night > .001 && dir.y > 0.0) {
		vec3 cell = floor(dir * 650.0);
		float stars = step(.9988, hash31(cell)) * pow(max(0.0, 1.0 - length(fract(dir * 650.0) - .5) * 2.0), 3.0);
		// Cloud hides the stars, and in rain the moon too.
		float veil = (1.0 - overcast) * (1.0 - cells_a) * (1.0 - .9 * hides);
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
