shader_type spatial;
// The water film on a windscreen (game/windshield_view.gd): drawn over the glass from inside,
// it bends and blurs the view behind through what game/shaders/windshield_state.gdshader keeps:
//   R mist: micro-droplets that build up between wipes (a fine field of tiny lenses),
//   G smear: the thin film a wiper blade leaves, streaked along its arcs,
//   B sheet: running water in a downpour (rivulets flowing with gravity or the air),
//   A seed:  changes at every wipe, so the micro-droplets come back in new places.
// Bright lights behind the glass bloom into halos in the mist and sheet and smear into streaks
// across the wiper's arcs (radially, from the wiper pivot) -- the look of night rain from a cab.
// The big drops are drawn on top (glass_drop.gdshader). Presentation only.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
#include "res://game/shaders/glass_holes.gdshaderinc"
uniform sampler2D state_tex : filter_linear, repeat_disable;
uniform vec2 glass_size = vec2(2.4, 0.9);
// The air over the glass for the micro-droplets: direction, stretch of the streaks, distance run.
uniform vec2 mist_flow = vec2(0.0, 1.0);
uniform float mist_stretch = 1.0;
uniform float mist_shift = 0.0;
uniform float time = 0.0;
uniform vec2 sheet_flow = vec2(0.0, -0.1);
// Metres the running sheet has travelled along its flow.
uniform float sheet_run = 0.0;
uniform float night = 0.0;
uniform float rain = 0.0;
uniform int wiper_count = 0;
uniform vec2 wiper_pivot[2];
// Linear HDR brightness above which a light streaks and blooms (night; raised by day).
uniform float light_threshold = 1.1;
uniform float streak_gain = 0.8;
uniform float halo_gain = 0.85;
uniform int streak_taps = 10;
// The train's headlight (and cab light) scattered back by the water on the glass, 0..1.
uniform float spill = 0.0;
uniform vec3 spill_color : source_color = vec3(1.0, 0.93, 0.8);
// 1: show the film state itself (R mist, G smear, B sheet), for checking.
uniform int debug_state = 0;

varying vec2 g;

void vertex() {
	g = UV * glass_size;
}

#include "res://game/shaders/windshield_common.gdshaderinc"

vec3 bright(vec3 c, float threshold) {
	return max(c - vec3(threshold), vec3(0.0));
}

void fragment() {
	vec2 suv = vec2(g.x / glass_size.x, 1.0 - g.y / glass_size.y);
	vec4 s = texture(state_tex, suv);
	float mist = clamp(s.r, 0.0, 1.0);
	float smear = clamp(s.g, 0.0, 1.0);
	float sheet = clamp(s.b, 0.0, 1.0);
	float seed = s.a;
	// Glass metres per screen pixel, to turn glass-space offsets into screen offsets.
	vec2 gx = dFdx(g);
	vec2 gy = dFdy(g);
	float det = gx.x * gy.y - gx.y * gy.x;
	mat2 to_px = abs(det) > 1e-12 ? mat2(vec2(gy.y, -gx.y), vec2(-gy.x, gx.x)) / det : mat2(1.0);
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 offset_px = vec2(0.0);
	float cover = 0.0;
	float rimdark = 0.0;
	// Micro-droplets: two sizes; denser mist reveals more of them.
	float mpp = max(length(gx), length(gy));
	float flow_speed = length(sheet_flow);
	vec2 along = flow_speed > 0.001 ? sheet_flow / flow_speed : vec2(0.0, -1.0);
	vec2 across = vec2(-along.y, along.x);
	// Rivulets: as the rain gets heavier the beads run together into lines of water. Each lane
	// of glass has a path that wanders a little (fixed to the glass: water keeps its channel)
	// and water comes down it in pulses; more lanes run, wider and for longer, the more water
	// there is (the sheet), until the glass is all lines. A line is a lens across its width;
	// from the driver's seat it is a pixel wide, so it is never drawn thinner than that.
	float streams = clamp(sheet * 1.35, 0.0, 1.0);
	float line_d = 2.0;
	float line_on = 0.0;
	float line_w = 0.0;
	if (streams > 0.02) {
		float u = dot(g, across);
		float v = dot(g, along);
		// How far along the flow this point is, 0 where the water comes from .. 1 where it leaves.
		float v0 = min(0.0, along.x * glass_size.x) + min(0.0, along.y * glass_size.y);
		float v1 = max(0.0, along.x * glass_size.x) + max(0.0, along.y * glass_size.y);
		float way = (v - v0) / max(v1 - v0, 0.01);
		// Driven up by the air (the flow points up the glass) nothing starts at the foot of the
		// glass: the air is slow there, and a line begins where a drop lets go, higher up.
		float foot = smoothstep(0.2, 0.7, along.y) * 0.14;
		const float LANE = 0.03;
		for (int k = -1; k <= 1; k++) {
			float lane = floor(u / LANE) + float(k);
			float h = hash12(vec2(lane, 3.7));
			if (hash12(vec2(lane, 5.1)) > 0.2 + 0.8 * streams) continue;
			float cx = (lane + 0.5 + 0.34 * sin(v * 8.0 + h * 40.0) + 0.15 * sin(v * 21.0 + h * 90.0)) * LANE;
			// A line starts where a drop let go, somewhere on the glass (lower down the flow the
			// less water there is; the place drifts as drops come and go), and from there it runs
			// all the way to the edge: more lines, the further along.
			float start = foot + hash12(vec2(lane, 11.3)) * (0.85 - 0.5 * streams) * (0.8 + 0.2 * sin(sheet_run * 0.6 + h * 50.0));
			float on = smoothstep(start, start + 0.02, way);
			// Thicker and thinner along its length, the lumps running with the water; widening
			// from its head.
			float lumps = 0.55 + 0.9 * vnoise(vec2(lane * 3.1, (v - sheet_run) * 26.0));
			float w = max((0.0016 + 0.0030 * streams) * lumps * (0.6 + 0.4 * smoothstep(start, start + 0.25, way)), 0.75 * mpp);
			float d = (u - cx) / w;
			if (on > 0.0 && abs(d) < abs(line_d)) { line_d = d; line_on = on; line_w = w; }
		}
	}
	float fine = 1.0;
	// (Fewer beads the more of the water runs in lines.)
	vec4 m = abs(line_d) < 1.0 ? vec4(0.0) : micro_drops_at(g, mist * (1.0 - 0.7 * streams), seed, mist_flow, mist_stretch, mist_shift, mpp, fine);
	float line_dark = 0.0;
	if (abs(line_d) < 1.0) {
		float resolved = smoothstep(0.8, 2.5, line_w / mpp);
		float big = smoothstep(2.0, 7.0, line_w / mpp);
		vec2 dir_px = normalize(to_px * across + vec2(1e-7));
		offset_px = -dir_px * line_d * (1.0 + line_d * line_d) * VIEWPORT_SIZE.y * 0.03 * resolved * line_on;
		cover = (1.0 - smoothstep(mix(0.3, 0.7, big), 1.0, abs(line_d))) * 0.85 * line_on;
		rimdark = smoothstep(0.55, 1.0, abs(line_d)) * 0.4 * big * line_on;
		// Its steep edges turn the light away whatever is behind it: against a plain sky a line
		// of water is two dark edges (bending the view alone shows nothing there). Too thin to
		// see through, a faint darker thread.
		line_dark = (mix(1.0 - abs(line_d), smoothstep(0.35, 0.95, abs(line_d)) * 0.8, resolved)) * 0.16 * line_on;
	}
	if (m.z > 0.0) {
		// Inverted view inside each micro-lens: flatter caps than the big drops, so a
		// narrower cone (about 6 degrees), whatever their size on screen. A bead only a few
		// pixels across is a soft blob to the eye: a softer edge and no black rim.
		float big = smoothstep(2.0, 7.0, m.z / mpp);
		vec2 dir_px = normalize(to_px * m.xy + vec2(1e-7)) * m.w;
		offset_px = -dir_px * (1.0 + m.w * m.w) * VIEWPORT_SIZE.y * 0.035 * fine;
		cover = (1.0 - smoothstep(mix(0.3, 0.75, big), 1.0, m.w)) * 0.85 * fine;
		rimdark = smoothstep(0.6, 1.0, m.w) * 0.45 * big;
	}
	// Droplets too small to draw from here: a haze over what is behind.
	float haze = mist * (1.0 - fine) * (m.z > 0.0 ? 1.0 : 0.6);
	// Running sheet: rivulets drawn out along the flow, moving with it.
	vec2 fp = vec2(dot(g, across), dot(g, along) - sheet_run);
	float n1 = vnoise(fp * vec2(55.0, 9.0));
	float n2 = vnoise(fp * vec2(130.0, 22.0) + 7.3);
	float riv = smoothstep(0.35, 0.95, n1 * 0.65 + n2 * 0.35);
	vec2 sheet_shift = (across * (n1 - 0.5) * 0.010 + along * (n2 - 0.5) * 0.006) * sheet * (0.4 + riv);
	offset_px += to_px * sheet_shift;
	float lod = 1.4 * mist * mist + 3.2 * sheet * (0.5 + riv) + 1.6 * smear + 1.2 * cover + 1.0 * haze;
	vec2 uv = clamp(SCREEN_UV + offset_px * px, vec2(0.001), vec2(0.999));
	vec3 col = textureLod(screen_tex, uv, lod).rgb;
	// Leaves are not in the copy (glass_holes.gdshaderinc): there the picture shows through.
	float hole = GLASS_HOLE(screen_tex, uv, px * exp2(lod));
	col /= max(1.0 - hole, 0.4);
	float shade = mix(1.0, 0.45, rimdark * cover) * (1.0 - line_dark);
	col *= shade;
	// Lights: halos in the mist and running water, streaks across the wiper arcs. A lamp is a
	// small bright thing against its surroundings: a fine mip level less a coarse one finds it
	// (and its spread light) at night and by day alike, where a fixed threshold would either
	// miss a signal's lens at night or bloom the whole sky by day.
	float threshold = light_threshold * mix(5.0, 1.0, night);
	// A wet screen is never clear: even just wiped, a thin film scatters light round lamps.
	float wet = clamp(mist * 0.8 + sheet + smear * 0.5 + rain * 0.35, 0.0, 1.0);
	vec3 l3 = textureLod(screen_tex, SCREEN_UV, 3.0).rgb;
	vec3 l5 = textureLod(screen_tex, SCREEN_UV, 5.0).rgb;
	vec3 l7 = textureLod(screen_tex, SCREEN_UV, 7.0).rgb;
	// A lamp stands far above its surroundings (twice the coarser level); a large lit area (the
	// headlight's pool on the track, a floodlit yard) does not, and gets no halo of its own.
	// (7 December 2026, the user of a night cab: "white blooms ... the headlight reflecting off
	// catenary posts" and "the signals are pulsing ... most light sources". At five times the
	// band a mast lit by the train's own headlight bloomed into a white ball as a lamp does,
	// and the halo's strength followed the film's state, which every pass of a wiper resets:
	// all the lights breathed with the wipers. Less than half the gain, a floor a lit surface
	// does not clear, a cap, and a strength that follows the rain with only a little of the film.)
	vec3 halo = max(l5 - l7 * 2.0 - vec3(0.03), vec3(0.0)) * 2.2 + max(l3 - l5 * 2.0 - vec3(0.03), vec3(0.0)) * 0.9;
	halo = max(halo - vec3(0.02 * (1.0 + 20.0 * (1.0 - night))), vec3(0.0));
	// A coloured lamp (a signal) blooms; a white or grey thing does so far less: a mast or a
	// board lit by the train's own headlight is as bright as a lamp in the picture, and only its
	// colour tells them apart (8 December 2026: through a wet screen the masts showed and the
	// green beside them did not).
	float halo_max = max(halo.r, max(halo.g, halo.b));
	float halo_sat = halo_max > 1e-4 ? (halo_max - min(halo.r, min(halo.g, halo.b))) / halo_max : 0.0;
	halo *= 0.35 + 2.8 * halo_sat;
	halo = min(halo, vec3(0.4 + 1.0 * halo_sat));
	col += halo * halo_gain * clamp(rain * 0.55 + wet * 0.3, 0.0, 1.0);
	vec3 streak = vec3(0.0);
	// Only near a lamp: a coarse band-pass (a 64-pixel mip less a 256-pixel one) says whether
	// anything bright lies within a streak's reach; most of the screen at night is dark and
	// skips the taps.
	vec3 near_lamp = textureLod(screen_tex, SCREEN_UV, 6.0).rgb - l7 * 1.5;
	bool lamp_near = max(near_lamp.r, max(near_lamp.g, near_lamp.b)) > 0.004 * (1.0 + 30.0 * (1.0 - night));
	if (smear > 0.03 && wiper_count > 0 && lamp_near) {
		vec2 pivot = wiper_pivot[0];
		if (wiper_count > 1 && distance(g, wiper_pivot[1]) < distance(g, wiper_pivot[0])) pivot = wiper_pivot[1];
		vec2 radial = normalize(g - pivot + vec2(1e-5));
		vec2 dir = normalize(to_px * radial + vec2(1e-6)) * px;
		// Streak length grows with the film: up to about 6 % of the screen height. The taps
		// are jittered per pixel (a fixed pattern, so TAA has nothing to chase) so the streak is
		// a smooth line, not a row of dashes.
		float reach = VIEWPORT_SIZE.y * (0.015 + 0.045 * smear);
		float jitter = hash12(floor(FRAGCOORD.xy)) - 0.5;
		float total = 0.0;
		for (int k = 0; k < streak_taps; k++) {
			float t = (float(k) + 0.5 + 0.9 * jitter) / float(streak_taps);
			float w = (1.0 - t) * (1.0 - t) * (1.0 - t);
			vec2 o = dir * reach * t;
			streak += (max(textureLod(screen_tex, SCREEN_UV + o, 1.5).rgb - l5 * 2.0 - vec3(threshold * 0.35), vec3(0.0))
				+ max(textureLod(screen_tex, SCREEN_UV - o, 1.5).rgb - l5 * 2.0 - vec3(threshold * 0.35), vec3(0.0))) * w;
			total += 2.0 * w;
		}
		// The film is streaky, not uniform: brighter and darker lines along the blade's arcs.
		float arcs = 0.45 + 0.55 * vnoise(vec2(distance(g, pivot) * 600.0, seed * 13.0));
		streak = streak / max(total, 1.0) * smear * arcs * 7.0;
	}
	col += streak * streak_gain;
	// At night the headlight below the screen lights the water on it from outside: a faint
	// milky veil, strongest low on the glass and where it is wettest.
	float veil = spill * wet * (0.35 + 0.65 * (1.0 - smoothstep(0.0, 0.8, g.y / glass_size.y))) * 0.035;
	float film = clamp(mist * 0.3 + smear * 0.55 + sheet * 0.85 + haze * 0.25, 0.0, 1.0);
	float glow_alpha = clamp(dot(halo + streak, vec3(0.33)) * 2.0 + veil * 6.0, 0.0, 1.0);
	float water = max(max(cover * 0.95, line_dark * 5.0), film);
	float alpha = clamp(max(mix(water, 1.0 - shade, hole), glow_alpha), 0.0, 1.0);
	// The veil lies on the glass, so over leaves too, where the glass is otherwise let clear (hole):
	// without its share made up there, shrubs beside a lit track were black shapes in the milky
	// night glass (24 December 2026).
	col += spill_color * veil * clamp(max(water, glow_alpha), 0.0, 1.0) / max(alpha, 0.01);
	ALBEDO = col;
	ALPHA = alpha;
	if (debug_state == 1) { ALBEDO = vec3(mist, smear, sheet); ALPHA = 1.0; }
}
