shader_type spatial;
// Ground mist (game/ground_mist.gd, docs/ground-mist.md): one pass over the screen after the opaque world and before the
// glass. For each pixel it finds the stretch of the view ray that lies in the layer, from the depth buffer and the small map
// of its levels, and adds up the mist along it in STEPS places. The driver looks over it, dives into it and comes out.
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled, specular_disabled, ambient_light_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D mist_map : filter_linear, repeat_disable;   // level, amount, highest top; heights from `base`
uniform sampler2D noise_map : filter_linear, repeat_enable;
uniform vec2 map_from;             // the map's corner in the drawn world
uniform float base = 0.0;
uniform float thick = 0.0;
uniform float deep = 0.0;
uniform float broken = 0.0;
uniform float thick_most = .045;
uniform float veil = .0008;
uniform vec2 drift;
uniform vec3 sky_light = vec3(.5);
uniform vec3 sun_light = vec3(0.0);
uniform vec3 sun_way = vec3(0.0, 1.0, 0.0);
uniform vec4 lamp_a = vec4(0.0);   // a burning headlight: where, how strong
uniform vec4 lamp_b = vec4(0.0);
uniform vec3 way_a = vec3(0.0, 0.0, -1.0);
uniform vec3 way_b = vec3(0.0, 0.0, -1.0);
uniform bool warm = false;
global uniform vec4 detail_hand_over; // w below nought: a temporal anti-aliasing is on
const int STEPS = 5;               // at most: a short way through it is added up in two
const float MAP = 4608.0;          // m a side: ground_mist.gd TILES * 512
const float REACH = 1900.0;
const float CLEAR_TO = 5.0, FULL_FROM = 48.0; // m from the eye: what is close by stays clear, all of it alike

void vertex() { POSITION = vec4(VERTEX.xy * 2.0, .5, 1.0); }

vec3 lie(vec2 p) { return textureLod(mist_map, (p - map_from) / MAP, 0.0).xyz; }
float top_of(vec3 f) { return min(f.x + deep * (.45 + .55 * f.y), f.z) + base; }
// What a headlight throws towards the eye from a place: a narrow beam, weaker with the square of the way.
float beam(vec4 lamp, vec3 way, vec3 p, vec3 look) {
	if (lamp.w <= 0.0) return 0.0;
	vec3 to = p - lamp.xyz;float d2 = dot(to, to);float d = sqrt(d2);vec3 n = to / max(d, .01);
	float off = dot(n, way);
	if (off < .90) return 0.0;
	float shape = exp((off - 1.0) * 900.0) + .035 * smoothstep(.90, 1.0, off);
	float ahead = dot(n, -look);   // 1: the light comes straight at the eye
	return lamp.w * shape / (d2 + 90.0) * exp(-d * .006) * (.05 + .95 * pow(max(ahead * .5 + .5, 0.0), 8.0));
}

void fragment() {
	if (warm) discard;
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, max(depth, 1e-7), 1.0);
	vec3 ray = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 0.0)).xyz;
	float reach = length(ray);
	vec3 look = ray / reach;
	reach = min(depth <= 0.0 ? REACH : reach, REACH);
	vec3 eye = CAMERA_POSITION_WORLD;
	if (reach < 10.0) discard;      // the cab round the driver, and what is still all but clear
	// From where to where the ray is in it: judged by the level at the eye and at the ray's far end.
	float own = top_of(lie(eye.xz)) + 2.5, far = top_of(lie(eye.xz + look.xz * reach)) + 2.5;
	float t0 = 3.0, t1 = reach;
	float high = max(own, far);
	if (eye.y > high) {
		if (look.y >= 0.0) discard;
		t0 = max((eye.y - high) / -look.y, t0);
	} else if (look.y > 0.0) t1 = min(t1, (high - eye.y) / look.y + 1.0);
	if (t0 >= t1) discard;
	float shift = fract(52.9829189 * fract(dot(FRAGCOORD.xy + (detail_hand_over.w < 0.0 ? 5.588238 * mod(floor(TIME * 60.0), 64.0) : 0.0), vec2(.06711056, .00583715))));
	if (detail_hand_over.w >= 0.0) shift = mix(.5, shift, .4); // nothing blends the frames: a fainter pattern
	// Closer together near the eye when the ray is long.
	float ratio = clamp(t1 / max(t0, 8.0), 1.0, 40.0);
	float tau = 0.0, lamps = 0.0, before = t0;
	int steps = clamp(int((t1 - t0) * .04) + 2, 2, STEPS);
	for (int i = 0; i < steps; i++) {
		float f = float(i + 1) / float(steps);
		float next = t0 + (t1 - t0) * (ratio > 1.5 ? (pow(ratio, f) - 1.0) / (ratio - 1.0) : f);
		float t = mix(before, next, shift);
		vec3 p = eye + look * t;
		vec3 f3 = lie(p.xz);
		float over = p.y - top_of(f3);
		if (f3.y > .01 && over > .4) { // over it: the veil alone
			float part = thick * f3.y * veil * exp(-over / 3.0) * (next - before) * smoothstep(CLEAR_TO, FULL_FROM, t);
			tau += part;
		} else if (f3.y > .01) {
			vec2 q = p.xz - map_from + drift;
			vec2 banks = textureLod(noise_map, q * .00021, 0.0).rg;
			float wisp = textureLod(noise_map, q * .0013 + banks.x, 0.0).g;
			float bank = banks.r * .5 + wisp * .5;
			float top = top_of(f3) - (1.0 - bank) * deep * .55;
			float body = 1.0 - smoothstep(-.9, .35, p.y - top);
			body *= smoothstep(broken * .62, broken * .62 + .30, bank + .12);
			float sigma = thick * f3.y * (thick_most * body + veil * exp(-max(p.y - top, 0.0) / 3.0)) * (1.0 - smoothstep(REACH * .6, REACH, t)) * smoothstep(CLEAR_TO, FULL_FROM, t);
			float part = sigma * (next - before);
			float left = exp(-tau);
			lamps += left * part * (beam(lamp_a, way_a, p, look) + beam(lamp_b, way_b, p, look));
			tau += part;
			if (tau > 5.0) break;
		}
		before = next;
	}
	float a = 1.0 - exp(-tau);
	if (a < .002 && lamps < .0005) discard;
	// The low sun: a white glow all round, far brighter towards it.
	float to_sun = max(dot(look, sun_way), 0.0);
	vec3 light = sky_light + sun_light * (.14 + .50 * pow(to_sun, 3.0) + .80 * pow(to_sun, 24.0));
	float cover = max(a, min(lamps * .5, .9));
	ALBEDO = (light * a + vec3(1.0, .93, .82) * lamps) / max(cover, .001);
	ALPHA = cover;
}
