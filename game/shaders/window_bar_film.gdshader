shader_type spatial;
// The wet on the bars and the sill of an open coach window: a clear film with beads on it, each dark along its upper edge,
// gathering the light low inside it and with a glint on its shoulder (game/window_bars_rain.gd). A bar is a tube round the
// edge's line; the sill a flat strip (kind 1). Not lit by the renderer: what is lit is under it, and shows through.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform float wet = 0.0;
uniform float flow = 0.0;
uniform float drips = 0.0;
uniform float inside = 0.1;    // the saloon's lamps on it
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
varying vec2 on;            // metres on the surface
varying flat float kind;
varying flat float seed;
varying float up;           // which way on.x goes round: +1 upwards on the side you see

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	kind = c.w; seed = c.z;
	if (kind > 0.5) {
		// (The mesh's first two columns make the strip; the rest of the tube falls together.)
		float in_ = UV.x < 0.05 ? 0.0 : 1.0;
		on = vec2(in_ * abs(COLOR.y), VERTEX.z * c.x);
		VERTEX = vec3(in_ * COLOR.y, 0.0015, VERTEX.z * c.x);
		up = 0.0;
	} else {
		on = vec2(UV.x * 6.2832 * c.y, VERTEX.z * c.x);
		// (A pane's rail is square, a bar round.)
		vec2 ring = VERTEX.xy * (c.y > 0.0085 ? 1.0 / max(abs(VERTEX.x), abs(VERTEX.y)) : 1.0);
		VERTEX = vec3(ring * (c.y + 0.0004) + vec2(0.0, c.y), VERTEX.z * c.x);
		up = NORMAL.x;
	}
}

void fragment() {
	float cell = kind > 0.5 ? 0.011 : 0.0052;
	vec2 at = on + vec2(0.0, cell) * hash12(vec2(floor(on.x / cell), seed));
	at.x += 0.6 * cell * (hash12(vec2(floor(at.y / cell), seed + 7.0)) - 0.5);
	vec2 c = floor(at / cell);
	float h = hash12(c + seed * 3.0), k = hash12(c * 1.7 + seed + 31.0);
	vec2 rel = fract(at / cell) - vec2(0.35) - 0.3 * vec2(h, k);
	float r = mix(0.12, 0.34, k * k);
	float d = length(rel) / r;
	float bead = d < 1.0 && h < wet * 0.7 ? wet : 0.0;
	vec3 light = vec3(0.0);
	float dark = wet * (kind > 0.5 ? 0.26 : 0.18);
	if (bead > 0.0) {
		vec3 sky = vec3(inside) + textureLod(screen_tex, vec2(SCREEN_UV.x, max(SCREEN_UV.y - 0.3, 0.002)), 6.0).rgb;
		vec2 to = rel / r * vec2(sign(up + 0.001), 1.0);
		float glint = 1.0 - smoothstep(0.0, 0.32, length(to - vec2(0.42, -0.2)));
		float low = smoothstep(0.1, -0.75, to.x) * (1.0 - smoothstep(0.75, 1.0, d));
		light = bead * (sky * glint * 0.9 + textureLod(screen_tex, SCREEN_UV, 2.0).rgb * low * 0.8);
		dark += (0.45 * smoothstep(0.5, 1.0, d) * (1.0 - low) + 0.08) * bead;
	}
	if (kind > 0.5) {
		// A drop lands here and there: a small ring that is gone in a tenth of a second.
		vec2 g = floor(on / 0.026);
		float p = drips * 3.0 * floor(mix(10.0, 23.0, hash12(g + 5.0))) / 16.0 + hash12(g + 71.0) * 7.0;
		float t = fract(p) / 0.13;
		if (t < 1.0) {
			vec2 to = fract(on / 0.026) - vec2(0.35) - 0.3 * vec2(hash12(g + mod(floor(p), 64.0)), hash12(g * 2.1 + mod(floor(p), 64.0)));
			float off = (length(to) - 0.05 - t * 0.2) / 0.05;
			float ring = max(1.0 - abs(off), 0.0) * flow * (1.0 - t);
			light += (inside + 0.1) * 0.28 * ring;
			dark += 0.15 * max(1.0 - abs(off + 1.2), 0.0) * flow * (1.0 - t);
		}
	}
	ALBEDO = light;
	ALPHA = min(dark, 1.0);
	PREMUL_ALPHA_FACTOR = smoothstep(0.0, 0.3, wet);
}
