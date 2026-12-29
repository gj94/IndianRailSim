shader_type spatial;
// Drops hanging in a row under the bars of an open coach window, growing, joining, falling and splashing on the sill
// (game/window_bars_rain.gd, docs/windshield-rain.md "Window bars"). Each is a small lens on what is behind it, as on the glass.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float inside = 0.1;    // the saloon's lamps on it
#include "res://game/shaders/glass_holes.gdshaderinc"
#include "res://game/shaders/window_bar_drops.gdshaderinc"
#include "res://game/shaders/window_bar_place.gdshaderinc"

void fragment() {
	vec2 lens;
	float d = drop_rim(lens);
	if (d >= 1.0) discard;
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 to = clamp(SCREEN_UV + vec2(-lens.x, lens.y) * (1.0 + 1.4 * d * d) * 0.17 * vec2(px.x / px.y, 1.0), vec2(0.001), vec2(0.999));
	float hole = GLASS_HOLE(screen_tex, to, px * 3.0);
	float shade = mix(1.0, 0.35, smoothstep(0.55, 1.0, d));
	vec3 seen = textureLod(screen_tex, to, 1.6).rgb / max(1.0 - hole, 0.4) * shade;
	// It turns the world over: the sky stands bright in its foot, and glints on its shoulder.
	vec3 sky = max(textureLod(screen_tex, vec2(SCREEN_UV.x, max(SCREEN_UV.y - 0.15, 0.002)), 5.0).rgb, textureLod(screen_tex, vec2(SCREEN_UV.x, max(SCREEN_UV.y - 0.45, 0.002)), 6.0).rgb);
	seen = mix(seen, sky * 0.85, smoothstep(-0.05, -0.75, lens.y) * (1.0 - smoothstep(0.7, 1.0, d)) * 0.75);
	seen += (vec3(inside) + sky * 0.9) * (1.0 - smoothstep(0.0, 0.32, length(lens - vec2(-0.3, 0.42))));
	ALBEDO = seen;
	ALPHA = (1.0 - smoothstep(0.82, 1.0, d)) * mix(1.0, max(1.0 - shade, 0.3), hole) * (bursts > 0.0 ? 0.8 * (1.0 - bursts) : 1.0);
}
