shader_type canvas_item;
// Fair-weather cumulus with bodies, drawn into a picture of the whole sky a strip at a time
// (game/sky_clouds.gd, docs/day-night.md "Clouds with bodies"). Every view ray is walked through a slab of
// air in which the map says where a cloud stands and how high, and lumps of noise eat its edges. The
// picture holds no colours, so the light can change without a new one:
//   r sunlight the cloud sends to the eye, g light of the sky, b height over the base (km), all times a,
//   a how much of the sky behind is hidden.
// Across: the way round the horizon; down: the square root of the sine of the height, so half of the
// picture is the lowest 15 degrees, where clouds are seen from a train.
render_mode unshaded, blend_disabled;
#include "res://game/shaders/sky_cloud_shape.gdshaderinc"
uniform sampler2D cloud_map : filter_linear, repeat_enable;
uniform sampler3D cloud_noise : filter_linear, repeat_enable;
uniform vec2 size = vec2(4096.0, 512.0);
uniform vec2 map_at;          // the eye's place on the map of clouds, m
uniform float eye_height = 5.0; // over the land
uniform float life;
uniform float cover;
uniform float grow = 1.0;
uniform float tower = 0.0;
uniform vec3 sun = vec3(0.0, 1.0, 0.0);
const float EARTH = 8.5e6;
const float FAR = 62000.0;
const float DENSE = .022;     // 1/m in the middle of a cloud

float reach(float t, float h) { return 2.0 * h / (t + sqrt(t * t + 2.0 * h / EARTH)); }

// Solid cloud 0..1 before the noise; `h` over the base; `top` the cloud's height there.
float shape_at(vec2 at, float h, out float top, out vec4 m) {
	m = textureLod(cloud_map, (map_at + at) / CLOUD_TILE, 0.0);
	float b = cloud_body(m, life, cover);
	top = cloud_height(m, b, grow, tower);
	return b <= 0.0 ? 0.0 : clamp(min(min((top - h) / (50.0 + .55 * top), b / 1.05), (h + 15.0) / 60.0), 0.0, 1.0);
}

// What the lumps leave of it. A cloud that is dying is eaten deeper: it goes in shreds. The base is flat.
float eaten(vec2 at, float h, float solid, float old, bool near, out float lumps) {
	vec3 q = vec3(map_at.x + at.x, h - life * 900.0, map_at.y + at.y);
	lumps = smoothstep(.15, .85, textureLod(cloud_noise, q / 950.0, 0.0).r);
	float fine = textureLod(cloud_noise, q / 400.0, 0.0).r;
	if (near) fine = mix(fine, textureLod(cloud_noise, q.zxy / 170.0, 0.0).r, .50);
	float eat = (1.0 - lumps) * mix(.90, 1.0, old) + (1.0 - fine) * .80;
	eat *= mix(.70, 1.0, smoothstep(0.0, 140.0, h));
	return smoothstep(0.0, near ? .30 : .20, solid * 2.0 - .06 - eat);
}

void fragment() {
	vec2 px = FRAGCOORD.xy / size;
	float round_it = px.x * TAU, up = px.y * px.y;
	vec3 dir = vec3(sin(round_it) * sqrt(max(1.0 - up * up, 0.0)), up, cos(round_it) * sqrt(max(1.0 - up * up, 0.0)));
	float flat_len = max(length(dir.xz), 1e-4);
	vec2 way = dir.xz / flat_len;
	float t = up / flat_len;
	float most = grow * 1050.0 * (1.0 + tower * 1.3);
	float s0 = reach(t, CLOUD_FLOOR - eye_height), s1 = min(reach(t, CLOUD_FLOOR - eye_height + most), FAR);
	vec4 sum = vec4(0.0);
	if (s0 < FAR && cover > .001) {
		// Long steps through clear air, six short ones for each inside a cloud (and one long step back on
		// the way in, so that its near side is not cut in slices).
		const int STEPS = 72;
		const float SHORT = 5.0;
		float ds = (s1 - s0) / float(STEPS);
		float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(.06711056, .00583715)))) - .5;
		float s = s0 + ds * (.5 + .3 * jitter);
		bool inside = false; int empty = 0;
		float clear = 1.0;
		vec2 sun_flat = sun.xz; float sun_up = sun.y - .02; // (a sun on the horizon shines on their undersides)
		for (int i = 0; i < 200 && clear > .03 && s < s1; i++) {
			float step_now = inside ? ds / SHORT : ds;
			vec2 at = way * s;
			float h = eye_height + t * s + s * s / (2.0 * EARTH) - CLOUD_FLOOR;
			float top; vec4 m;
			float solid = shape_at(at, h, top, m);
			if (!inside && solid > 0.0) { inside = true; empty = 0; s -= ds * (1.0 - 1.0 / SHORT); s = max(s, s0); continue; }
			s += step_now;
			if (solid <= 0.0) { if (inside && ++empty > 6) inside = false; continue; }
			empty = 0;
			float old = smoothstep(.5, .95, fract(life + m.g));
			float lumps;
			float dens = eaten(at, h, solid, old, s < 7000.0, lumps);
			if (dens <= .003) continue;
			float a = 1.0 - exp(-DENSE * dens * step_now / flat_len);
			// How much cloud lies between here and the sun.
			float tau = 0.0, last = 0.0;
			for (int k = 0; k < 6; k++) {
				float d = float[](35.0, 90.0, 170.0, 290.0, 460.0, 700.0)[k] * (1.0 + .2 * jitter);
				float t2; vec4 m2; vec2 at2 = at + sun_flat * d; float h2 = h + sun_up * d;
				float there = shape_at(at2, h2, t2, m2), l2;
				if (k < 2 && there > 0.0) there = eaten(at2, h2, there, old, false, l2);
				tau += there * (d - last); last = d;
			}
			tau *= DENSE * .62;
			// Light that is scattered on and on inside gets further than straight light.
			float lit = exp(-tau) * .78 + exp(-tau * .20) * .30;
			float high = clamp(h / max(top, 200.0), 0.0, 1.0);
			float sky = mix(.30, 1.0, sqrt(high)) * mix(.70, 1.0, lumps);
			sum += clear * a * vec4(lit, sky, max(h, 0.0) * .001, 1.0);
			clear *= 1.0 - a;
		}
		// Far off, the whole slab goes into the haze before it is cut.
		sum *= 1.0 - smoothstep(.60, 1.0, s0 / FAR);
	}
	COLOR = sum;
}
