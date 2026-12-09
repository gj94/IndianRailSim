shader_type spatial;
// Rain falling on the land far off (game/weather_air.gd, docs/weather.md "The air over the
// land"): one full-screen pass after the opaque world, before the near rain and the glass. For
// each pixel of land it works out, from the depth buffer and the rain cells round the eye (the
// sky's own data, game/weather_sky_cells.gd), how much rain the view ray crosses between the
// near rain (the particles and the curtain, out to NEAR_START) and the land, and lays that rain
// over the land as a grey veil: a shower kilometres off is a soft grey column from its cloud
// base to the ground hiding the land behind it; under a storm the horizon is lost. The rain the
// camera stands in is already the depth haze's (it closes to the rain's visibility), so only
// the rain beyond that is added. Lit by the light under the deck, by the sun where it reaches
// the rain (a silver shaft at a storm's sunlit edge, a rainbow with the sun behind), and by a
// lightning flash in its cell. Sky pixels are left to the sky, which draws the same rain.
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled, specular_disabled, ambient_light_disabled;

#include "res://game/shaders/weather_sky_cells.gdshaderinc"
#include "res://game/shaders/weather_air.gdshaderinc"
#include "res://game/shaders/weather_ground.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D storm_cells : filter_nearest, repeat_disable;
uniform int cell_count = 0;
uniform vec3 sun_direction = vec3(.5, .7, .2);
uniform vec3 sun_tint = vec3(1.0);
// The light under the deck (the clear zenith's brightness, less the deck) and how much sun
// gets through the deck where the camera is (0 under a full deck).
uniform float deck_light = .4;
uniform float sunny = 0.0;
// The camera's own rain: its extinction (1/m), already in the depth haze.
uniform float camera_sigma = 0.0;
// The engine's depth haze (begin, end, curve, density) and its colour: the veil far off fades
// into it as the land does.
uniform vec4 haze_range = vec4(1000.0, 40000.0, 1.0, 1.0);
uniform vec3 haze_colour : source_color = vec3(.5);
// The sky just over the horizon (game/weather_air.gd horizon_sky), linear.
uniform vec3 horizon_colour = vec3(.4);
// A lightning flash: (x, z of the strike from the eye, m; brightness now; -).
uniform vec4 strike = vec4(0.0);
uniform vec3 strike_colour = vec3(.70, .77, .95);
// The near rain's reach: the particles and the curtain cover the first stretch.
uniform float near_start = 140.0;
// How much of the depth haze counts as rain already hidden (0 none .. 1 all of it).
uniform float haze_depth = 1.0;
// Beyond this the rain along a ray comes from the cells, nearer from the ground water map.
const float NEAR_MAP = 3000.0;
uniform float strength = 1.0;
// At night lamps carry through rain further than the dark land shows (as the depth haze, which
// opens half again at night): the veil thins by this.
uniform float night_reach = 1.0;
// After rain (the ground water map, game/weather_ground.gd): mist over the wet land and cloud
// hanging on the hills. `mist_strength` 0 turns both off; the camera's height over the ground.
uniform float mist_strength = 1.0;
uniform float eye_above_ground = 4.0;
// Cloud shadows on sunlit land in broken weather (how much of the light is the sun's).
uniform float shadow_strength = .55;
// How far the camera's own light is already a storm's (day_night.gd gloom).
uniform float camera_gloom = 0.0;
uniform int debug = 0;
// Drawn (discarding everything) for the first frames of a run so its pipeline exists before
// the first rain shows: its first real draw then costs nothing (game/weather_air.gd).
uniform bool warm = false; // development: 1 the veil's opacity in red over the land

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, .5, 1.0);
}

float haze_at(float d) {
	float x = clamp((d - haze_range.x) / max(haze_range.y - haze_range.x, 1.0), 0.0, 1.0);
	return pow(x, haze_range.z) * haze_range.w;
}

void fragment() {
	if (warm) discard;
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	if (debug == 2 && depth <= 0.0) { ALBEDO = vec3(0.0, 0.0, 1.0); ALPHA = 1.0; }
	else {
	if (depth <= 0.0) discard;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	v.xyz /= v.w;
	vec3 world = (INV_VIEW_MATRIX * vec4(v.xyz, 1.0)).xyz;
	vec3 rel = world - CAMERA_POSITION_WORLD;
	float dist = length(rel.xz);
	// (Nearer than near_start only mist and steam: the rain there is the particles'.)
	vec2 hn = rel.xz / dist;
	vec3 vd = normalize(rel);
	vec3 sun = normalize(sun_direction);
	// The rain along the ray: near the camera from the ground water map's rain now (the
	// field's own shape of it, place by place: one side of the view washed out at a storm's
	// edge, the other clear), beyond NEAR_MAP from the cells as the sky draws them.
	vec4 rain = vec4(0.0);
	float near_end = near_start;
	if (weather_ground_any() > 0.0 && dist > near_start) {
		near_end = min(dist, NEAR_MAP);
		// (Four samples from Epic, two below.)
		int steps = weather_detail >= 1.25 ? 4 : 2;
		float seg = (near_end - near_start) / float(steps);
		for (int k = 0; k < steps; k++) {
			float s = near_start + seg * (float(k) + .5);
			float a = weather_ground(CAMERA_POSITION_WORLD.xz + hn * s).a;
			float tk = .0033 * pow(a, 1.6) * 1.1 * seg;
			rain += vec4(tk, tk * s, tk * .5, tk * a);
		}
	}
	float dark_over = 0.0;
	// (In a downpour the land beyond the first kilometres is already lost: the cells are not
	// worked out once the near rain alone hides 99 % of it.)
	if (rain.x < 4.6) rain += air_rain_along(hn, near_end, max(dist, near_end), cell_count, storm_cells, rel.xz, dark_over);
	vec4 shared_texel = texelFetch(storm_cells, ivec2(cell_count, 0), 0);
	vec3 col = vec3(0.0);
	float alpha = 0.0;
	if (rain.x > .0005) {
		float s_r = rain.y / rain.x;
		float dk = rain.z / rain.x;
		// What the engine's depth haze already hides (it closes in with the camera's own rain)
		// is not hidden again: the veil adds the rest of the rain's optical depth.
		// (Only the camera's own rain's share of it: the dry distance haze is not rain.)
		float tau_haze = min(camera_sigma * (dist - near_start), -log(1.0 - min(haze_at(dist), .98)));
		float tau = max(rain.x - haze_depth * tau_haze, 0.0) * night_reach;
		// Rain hangs under the base: a ray over a hill above it is in the cloud, not the rain.
		float h_r = CAMERA_POSITION_WORLD.y + rel.y * (s_r / dist);
		tau *= 1.0 - smoothstep(SKY_CELL_BASE - 150.0, SKY_CELL_BASE + 100.0, h_r);
		// Shafts: denser and thinner columns leaning downwind with height, fixed to the drifting
		// air (as the sky's curtains), with finer falling streaks when they are near.
		vec2 at = hn * s_r + shared_texel.xy + shared_texel.zw * max(h_r, 0.0) * .35;
		// (No texture where the rain is so thick it hides everything: the core of a downpour.)
		float streak = tau > 6.0 ? .5 : sc_noise3(vec3(at.x / 700.0, h_r / 1800.0, at.y / 700.0));
		if (s_r < 5000.0 && tau <= 6.0) {
			float fine = sc_noise3(vec3(at.x / 90.0, (h_r + TIME * 7.0) / 600.0, at.y / 90.0));
			streak = mix(streak, fine, .35 * (1.0 - smoothstep(1500.0, 5000.0, s_r)));
		}
		alpha = 1.0 - exp(-tau * (.40 + 1.2 * streak) * strength);
		// Sun on the rain: none under its own cloud; a shaft at the sunlit edge of a storm, or
		// rain falling in open sun with the sun low, catches it.
		float sunlit = 0.0;
		if (sunny > .05 && sun.y > .02) {
			vec2 to_base = sun.xz / sun.y * max(SKY_CELL_BASE - h_r, 0.0);
			to_base *= min(1.0, 20000.0 / max(length(to_base), 1.0));
			sunlit = sunny * (1.0 - air_cloud_over(hn * s_r + to_base, cell_count, storm_cells));
		}
		col = air_rain_light(deck_light, dk, sunlit, sun_tint, vd, sun, streak);
		// A flash lights the rain round its strike.
		if (strike.z > .001) col += strike_colour * strike.z * 2.5 * exp(-length(hn * s_r - strike.xy) / 2500.0) * (.6 + .4 * streak);
		// Far rain fades into the sky over the horizon, as the sky's own curtains do.
		col = mix(col, horizon_colour, (1.0 - exp(-s_r / 40000.0)) * .85);
		col = mix(col, haze_colour, haze_at(s_r) * .25);
	}
	// After rain: mist lying over wet land, thickest in the low places and where the soil is
	// soaked, lifting as the sun comes back; and low cloud on the hills (over about 300 m) while
	// it rains there and after, in banks that drift with the air.
	float shade = 0.0;
	if ((AIR_GROUND_MIST || AIR_STEAM || AIR_HILL_CLOUD) && mist_strength > 0.0 && weather_ground_any() > 0.0) {
		vec4 gs = weather_ground(world.xz);
		vec4 gm = weather_ground(CAMERA_POSITION_WORLD.xz + rel.xz * .5);
		float soaked = max(gs.g, gm.g);
		float raining = max(gs.a, gm.a);
		float ray_len = length(rel);
		vec2 drift = shared_texel.xy + vec2(TIME * .6, TIME * .25);
		// Ground mist: an exponential layer H thick over the ground, the ray running down from
		// the eye's height over the ground to the surface.
		float H = 14.0;
		float gather = (soaked > .35 && raining < .6) ? land_gather(world.xz) : 0.0;
		H += 20.0 * clamp(-gather, 0.0, 1.0) + 26.0 * clamp(gather, 0.0, 1.0);
		float h0 = max(eye_above_ground + max(CAMERA_POSITION_WORLD.y - world.y, 0.0), 1.0);
		float layer = H * (1.0 - exp(-h0 / H)) / h0;
		float mist_d = AIR_GROUND_MIST ? .0011 * smoothstep(.35, .95, soaked) * (1.0 - smoothstep(.15, .6, raining)) : 0.0;
		// (The banks' noise only where there is mist: none in a downpour.)
		if (mist_d > 0.0) mist_d *= .35 + .65 * smoothstep(.30, .75, sc_noise3(vec3((world.x + drift.x) / 420.0, TIME * .01, (world.z + drift.y) / 420.0)));
		// The sun lifts and thins it: strongest in the low sun and under cloud.
		mist_d *= mix(1.0, .55, sunny * smoothstep(.3, .8, sun.y));
		float tau_m = mist_d * max(ray_len - 25.0, 0.0) * layer * mist_strength;
		// Hill cloud: where the land stands in the layer from about 300 m up, wet hills under or
		// after rain hold cloud in drifting banks.
		float hill = smoothstep(260.0, 480.0, world.y) * max(smoothstep(.4, .9, soaked) * .8, smoothstep(.05, .5, raining));
		if (AIR_HILL_CLOUD && hill > .001) {
			float b3 = sc_noise3(vec3((world.x + drift.x * 3.0) / 1400.0, world.y / 260.0 - TIME * .004, (world.z + drift.y * 3.0) / 1400.0));
			b3 = mix(b3, sc_noise3(vec3(world.x / 380.0, world.y / 90.0, world.z / 380.0)), .3);
			tau_m += hill * smoothstep(.38, .72, b3) * 3.0 * smoothstep(150.0, 900.0, ray_len) * mist_strength;
		}
		// Steam off the hot wet ground when the sun comes back after a shower: a thin layer a
		// couple of metres deep, in wisps rising and drifting on the wind, near the camera only
		// (where the surface is still filmed with water and no rain falls).
		float steam = weather_sun.w * smoothstep(.35, .9, gs.r) * (1.0 - smoothstep(.02, .15, raining)) * (1.0 - smoothstep(120.0, 320.0, ray_len));
		if (AIR_STEAM && steam > .001 && weather_detail >= .75) {
			float Hs = 2.2;
			float layer_s = Hs * (1.0 - exp(-h0 / Hs)) / h0;
			float wisps = sc_noise3(vec3((world.x + drift.x * 4.0) / 6.0, TIME * .35, (world.z + drift.y * 4.0) / 6.0));
			wisps = smoothstep(.45, .85, wisps * .7 + .3 * sc_noise3(vec3(world.x / 23.0, TIME * .12, world.z / 23.0)));
			tau_m += .006 * steam * wisps * max(ray_len - 8.0, 0.0) * layer_s * mist_strength;
		}
		if (tau_m > .001) {
			float a_m = 1.0 - exp(-tau_m);
			vec3 mist_c = deck_light * vec3(.66, .69, .72) + sun_tint * sunny * (.35 + .9 * pow(max(dot(vd, sun), 0.0), 8.0));
			mist_c = mix(mist_c, haze_colour, haze_at(ray_len) * .6);
			// Mist lies over the land and under the rain beyond it: the nearer of the two in front.
			col = col * alpha + mist_c * a_m * (1.0 - alpha);
			alpha = alpha + a_m * (1.0 - alpha);
			col /= max(alpha, 1e-4);
		}
	}
	// Cloud shadows: sunlit land under a cell's cloud loses most of its sunlight.
	// (The dearer parts from High up: weather_detail, game/weather_ground.gd.)
	bool dear = weather_detail >= .75;
	if (dear && sunny > .05 && sun.y > .05 && cell_count > 0) {
		vec2 at = rel.xz + sun.xz / sun.y * max(SKY_CELL_BASE - world.y, 0.0);
		shade = shadow_strength * sunny * air_cloud_over(at, cell_count, storm_cells) * smoothstep(25.0, 80.0, dist);
	}
	// Under a storm's dark body the land lies in its shade (the camera's own light is the
	// camera's: land under a storm a few kilometres off goes dark under it).
	if (dear && cell_count > 0) {
		shade += (1.0 - shade) * .55 * dark_over * (1.0 - camera_gloom) * smoothstep(300.0, 1500.0, dist);
	}
	// The camera's own rain shows its rainbow too (the haze has its grey, not its colours).
	vec3 bow_add = vec3(0.0);
	if (AIR_RAINBOW && sunny > .001 && camera_sigma > 0.0 && dot(vd, sun) < -.4) {
		float a_own = 1.0 - exp(-camera_sigma * min(dist, 3000.0));
		bow_add = sun_tint * sunny * .22 * max(air_bow(vd, sun) - 1.0, vec3(0.0)) * a_own;
	}
	if (debug == 3) {
		ALBEDO = vec3(clamp(rain.x, 0.0, 1.0), float(cell_count) / 12.0, clamp(texelFetch(storm_cells, ivec2(cell_count - 1, 1), 0).w, 0.0, 1.0)); ALPHA = 1.0;
	} else if (debug >= 1) {
		ALBEDO = vec3(alpha, debug == 2 ? dist / 20000.0 : dot(bow_add, vec3(4.0)), 0.0); ALPHA = 1.0;
	} else {
		if (alpha <= .001 && shade <= .001 && dot(bow_add, bow_add) <= 1e-7) discard;
		// (Mixed over the land: the bow's light rides on at least a little opacity.)
		// The land behind darkened by the shadow, then the veil over it:
		// out = col a + land (1 - shade)(1 - a).
		float a_all = alpha + shade * (1.0 - alpha);
		float a_out = max(a_all, .03);
		ALBEDO = col * (alpha / a_out) + bow_add / a_out;
		ALPHA = a_out;
	}
}
}
