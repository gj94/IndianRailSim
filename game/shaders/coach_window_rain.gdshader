shader_type spatial;
// Rain on a coach's side windows, seen from your seat (game/coach_window_rain.gd). Drawn over the window glass from
// inside. The water itself is coach_window_common.gdshaderinc: beads, runners and streams. Here each of them is a lens on
// the view outside (screen texture), upside down and soft, dark at the rim; lamps outside bloom in the wet glass.
// Presentation only.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
#include "res://game/shaders/glass_holes.gdshaderinc"
uniform float night = 0.0;
uniform float light_threshold = 1.1;
uniform float inside = 0.0;     // the coach's lamps (game/night_mirror.gd lamp_level)

varying vec2 glass_at;
varying flat vec2 glass_mid;

void vertex() {
	glass_at = UV;
	glass_mid = UV2;
}

#include "res://game/shaders/coach_window_common.gdshaderinc"

void fragment() {
	vec4 m = window_drops(glass_at, glass_mid);
	vec2 gx = dFdx(glass_at);
	vec2 gy = dFdy(glass_at);
	float det = gx.x * gy.y - gx.y * gy.x;
	mat2 to_px = abs(det) > 1e-12 ? mat2(vec2(gy.y, -gx.y), vec2(-gy.x, gx.x)) / det : mat2(1.0);
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec3 col;
	float alpha = 0.0;
	if (m.z > 0.0) {
		// Lens: the view through the drop is upside down and wide (the bright sky at its foot),
		// soft, with a dark rim; the slope (m.xy, in radii) turns into a screen direction.
		vec2 dir_px = normalize(to_px * m.xy + vec2(1e-7)) * length(m.xy);
		vec2 o = -dir_px * (1.0 + 0.8 * m.w * m.w) * VIEWPORT_SIZE.y * 0.22;
		vec2 uv = clamp(SCREEN_UV + o * px, vec2(0.001), vec2(0.999));
		// Leaves are not in the copy (glass_holes.gdshaderinc): there the picture shows through.
		float hole = GLASS_HOLE(screen_tex, uv, px * 3.0);
		// (A thread is flatter than a drop: a paler rim, and the light lies along its upper edge as a line.)
		bool thread = m.z < 0.95;
		float shade = mix(1.0, thread ? 0.55 : 0.3, smoothstep(0.55, 1.0, m.w));
		col = textureLod(screen_tex, uv, 1.6).rgb;
		col = GLASS_CLEAN(col) / max(1.0 - hole, 0.4) * shade;
		// The sky from above the picture gathers in its foot: a drop before dark trees is lighter than they are.
		vec3 sky = textureLod(screen_tex, vec2(SCREEN_UV.x, max(SCREEN_UV.y - 0.35, 0.002)), 6.0).rgb;
		vec3 all_sky = textureLod(screen_tex, vec2(SCREEN_UV.x, max(SCREEN_UV.y - 0.35, 0.002)), 8.0).rgb;
		sky = min(GLASS_CLEAN(sky), GLASS_CLEAN(all_sky) * 2.5 + vec3(0.02)); // (not a bad patch of the copy: glass_holes.gdshaderinc)
		col = mix(col, max(col, sky * 0.9), smoothstep(0.0, 0.75, -m.y) * (1.0 - smoothstep(0.75, 1.0, m.w)) * mix(0.75, 0.3, night));
		col += (vec3(0.25) * (1.0 - 0.6 * night) + sky * mix(0.4, 2.0, night)) 
			* (thread ? 0.5 * (1.0 - smoothstep(0.0, 0.32, abs(m.w * sign(m.y - 0.75 * m.x) - 0.5))) : 1.0 - smoothstep(0.0, 0.25, length(m.xy - vec2(-0.3, 0.4))));
		// The lamps inside, thrown back from the drop's far face: a point high in it (they hang from the ceiling), a paler
		// one low, and a trace of the lit inside all over.
		float lamp = thread ? 0.0 : 1.0 - smoothstep(0.0, 0.30, length((m.xy - vec2(0.08, 0.56)) * vec2(0.8, 1.6)));
		float low = thread ? 0.0 : 1.0 - smoothstep(0.0, 0.42, length((m.xy - vec2(-0.05, -0.62)) * vec2(0.7, 1.5)));
		col += vec3(1.0, 0.97, 0.90) * inside * (0.55 * lamp + 0.13 * low + 0.012);
		alpha = m.z * (1.0 - smoothstep(0.85, 1.0, m.w)) * mix(1.0, clamp(max(1.0 - shade, 0.25) + lamp * inside, 0.0, 1.0), hole);
	} else {
		col = textureLod(screen_tex, SCREEN_UV, 0.6 * wet).rgb;
		col = GLASS_CLEAN(col);
		alpha = wet * 0.12 * (1.0 - GLASS_HOLE_AT(screen_tex, SCREEN_UV));
	}
	// Lights outside bloom in the wet glass.
	float threshold = light_threshold * mix(5.0, 1.0, night);
	// Lamps outside (small and far brighter than around them) bloom; lit areas do not.
	vec3 near_light = textureLod(screen_tex, SCREEN_UV, 4.0).rgb;
	vec3 wide_light = textureLod(screen_tex, SCREEN_UV, 6.5).rgb;
	vec3 halo = min(max(GLASS_CLEAN(near_light) - max(wide_light, vec3(0.0)) * 2.0 - vec3(threshold * 0.05), vec3(0.0)) * 2.0, vec3(mix(0.3, 20.0, night)));
	col += halo * 0.35 * wet;
	ALBEDO = col;
	ALPHA = clamp(max(alpha, dot(halo, vec3(0.3)) * wet), 0.0, 1.0);
}
