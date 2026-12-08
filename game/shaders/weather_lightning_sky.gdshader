shader_type spatial;
// Lightning seen in the sky (game/weather_lightning.gd): an additive dome around the camera,
// just inside the far plane, drawn only for the half second of a strike. Nearer things (the
// land, trees, trains) hide it by depth, so they stand black against the lit cloud.
//  - sheet: the cloud deck lit from inside around the strike's direction, in the cloud's
//    own lumps (fbm), with a faint lift of the whole deck;
//  - bolt: the channel to the ground, a jagged line (piecewise-linear noise at three
//    scales) from the cloud base down past the horizon, with two branches and a glow,
//    never thinner than a pixel and a half.
// Drawn as the rain is (subtractive, negated, alpha 1.5 where it is bright): the same light
// added, and its pixels marked for game/weather_rain_taa.gd, so temporal AA does not smear a
// channel that is there for a few frames.
render_mode unshaded, blend_sub, depth_draw_never, cull_front, fog_disabled, shadows_disabled, specular_disabled;
uniform vec3 strike_dir = vec3(1.0, 0.0, 0.0); // horizontal, from the camera towards the strike
uniform float sheet = 0.0;    // cloud glow now
uniform float spread = 0.5;   // angular size of the lit patch (radians)
uniform float bolt = 0.0;     // channel brightness now (0 = sheet lightning only)
uniform float bolt_top = 0.25; // elevation of the cloud base above the strike (radians)
uniform float seed = 0.0;
// With weather over the map (game/weather_lightning.gd): the strike is in a cell. The glow
// then lights only that cell's cloud (its shape from weather_sky_cells.gdshaderinc, as the sky
// draws it), up to glow_top; the channel runs from the cloud base down to bolt_bottom (the
// ground at that distance: below the horizon far off, behind the curve of the earth).
uniform bool cell_on = false;
uniform vec4 cell_g = vec4(0.0);
uniform vec4 cell_p = vec4(0.0);
uniform vec4 cell_q = vec4(0.0);
uniform vec4 cell_r = vec4(0.0);
uniform vec2 cell_anchor = vec2(0.0); // the sky's noise anchor (its texture's shared texel)
uniform float deck_cover = 0.0; // the overcast deck over the sky now (day_night's weather), 0..1
uniform float bolt_bottom = 0.0;
uniform float glow_top = 0.2;
varying vec3 dir;
#include "res://game/shaders/weather_sky_cells.gdshaderinc"

void vertex() {
	dir = VERTEX; // the dome is centred on the camera: its local position is the view direction
}

float h1(float n) { return fract(sin(n * 127.1 + seed * 31.7) * 43758.5453); }
float h2(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + .5)) + ivec2(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u;
	return float(h) * (1.0 / 4294967295.0);
}
float vnoise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1, 0)), f.x), mix(h2(i + vec2(0, 1)), h2(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0, a = .5;
	for (int i = 0; i < 4; i++) { v += a * vnoise(p); p = p * 2.07 + vec2(5.3, 1.9); a *= .5; }
	return v;
}
// Piecewise-linear noise: straight segments between random kinks, as a lightning channel.
float zig(float x, float s) {
	float i = floor(x), f = fract(x);
	return mix(h1(i + s), h1(i + 1.0 + s), f) - .5;
}
float channel_x(float t, float s) {
	return zig(t * 7.0, s) * .55 + zig(t * 19.0, s + 13.0) * .28 + zig(t * 53.0, s + 29.0) * .12;
}

void fragment() {
	vec3 d = normalize(dir);
	vec2 fl = normalize(d.xz + vec2(1e-5));
	vec2 sd = normalize(strike_dir.xz + vec2(1e-5));
	// Signed azimuth from the strike, and elevation, in radians.
	float az = atan(fl.x * sd.y - fl.y * sd.x, dot(fl, sd));
	float el = asin(clamp(d.y, -1.0, 1.0));
	vec3 colour = vec3(0.0);
	if (sheet > 0.0) {
		vec2 uv = d.xz / (max(d.y, 0.0) + .12);
		float cloud = fbm(uv * 1.6 + seed);
		float lumps = smoothstep(.25, .85, cloud);
		float glow;
		if (cell_on) {
			// The struck cell's cloud lit from inside, brightest; round it, falling off softly,
			// whatever cloud the deck spreads over the sky (`deck_cover`): so the glow has no edge where
			// the cell's cloud ends, and a storm in a clear sky lights only its own.
			float a = sc_mask(d, cell_g, cell_p, cell_q, cell_r, cell_anchor);
			float lit_patch = exp(-(az * az) / (spread * spread * 4.0)) * exp(-pow(max(el - glow_top, 0.0) / (spread * .6 + .02), 2.0));
			float wide = exp(-(az * az) / (spread * spread * 16.0 + .3)) * smoothstep(-.04, .08, el);
			float body = max(a, deck_cover * .55 * wide);
			glow = body * (lit_patch * (.35 + 1.6 * lumps) + .10 * (.5 + lumps)) + deck_cover * wide * .05 * (.5 + lumps);
			colour += vec3(.74, .80, 1.0) * glow * sheet;
		} else {
			float lit_patch = exp(-(az * az) / (spread * spread)) * exp(-pow(max(el - bolt_top * .8, 0.0) / (spread * .9), 2.0));
			float above = smoothstep(-.04, .06, el);
			glow = lit_patch * (.35 + 1.6 * lumps) + .06 * (.5 + lumps);
			colour += vec3(.74, .80, 1.0) * glow * above * sheet;
		}
	}
	if (bolt > 0.0) {
		float t = (el - bolt_bottom) / max(bolt_top - bolt_bottom, .004); // 0 at the ground, 1 at the cloud base
		float width = max(fwidth(az) * 1.3, .00035);
		float scale = .055 * bolt_top / .25 + .012;
		float x = channel_x(t, seed) * scale;
		float line = 0.0;
		if (t < 1.02 && t > -.25) {
			float dist = abs(az - x);
			line = (1.0 - smoothstep(width * .5, width * 1.6, dist)) * 1.0 + exp(-dist / (width * 5.0)) * .35;
			line *= (1.0 - smoothstep(.94, 1.02, t));
			// Branches: from two points on the channel, down and outwards, fading.
			for (int b = 0; b < 2; b++) {
				float fb = float(b);
				float tb = .45 + .35 * h1(fb * 7.0 + 3.0);
				float len = .18 + .25 * h1(fb * 11.0 + 5.0);
				if (t < tb && t > tb - len) {
					float side = h1(fb * 13.0 + 9.0) < .5 ? -1.0 : 1.0;
					float k = (tb - t) / len;
					float xb = channel_x(tb, seed) * scale + side * k * scale * (.6 + .8 * h1(fb + 17.0)) + zig(t * 41.0, seed + fb * 7.0) * scale * .12;
					float db = abs(az - xb);
					line += ((1.0 - smoothstep(width * .4, width * 1.3, db)) * .55 + exp(-db / (width * 4.0)) * .18) * (1.0 - k);
				}
			}
		}
		colour += vec3(.85, .88, 1.0) * line * bolt * 6.0;
		// The cloud base where the channel enters it glows.
		float base = exp(-pow((az - x) / .05, 2.0) - pow((el - bolt_top) / .03, 2.0));
		colour += vec3(.75, .80, 1.0) * base * bolt * 1.5;
	}
	float bright = max(colour.r, max(colour.g, colour.b));
	float a = bright > .02 ? 1.5 : .1;
	ALBEDO = -colour / a;
	ALPHA = a;
}
