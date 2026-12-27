shader_type spatial;
// Rain on a coach's side windows, seen from your seat (game/coach_window_rain.gd). Drawn over the
// window glass from inside; procedural, no simulation. Glass coordinates g in metres: x along
// the coach (towards its rear when `back` is +1), y up.
//  - Standing (and slow), the glass beads: drops of a few millimetres, the odd big one running
//    straight down and leaving a line of tiny droplets.
//  - On the move, the air drives the drops back along the glass and gravity pulls them down:
//    diagonal streaks, flatter the faster the train, each drop's head followed by its trail.
// Each drop is a lens on the view outside (screen texture), inverted and soft, dark at the rim;
// lights outside streak through the trails at night. Presentation only.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
#include "res://game/shaders/glass_holes.gdshaderinc"
uniform float time = 0.0;
uniform float speed = 0.0;      // m/s
uniform float wet = 0.0;        // 0 dry .. 1 soaked (rises with rain, falls slowly)
uniform float rain = 0.0;
uniform float back = 1.0;       // +1: the rear of the coach is +x in g
uniform float night = 0.0;
uniform float light_threshold = 1.1;

varying vec2 g;

void vertex() {
	g = UV;
}

#include "res://game/shaders/coach_window_common.gdshaderinc"

void fragment() {
	vec4 m = window_drops(g);
	vec2 gx = dFdx(g);
	vec2 gy = dFdy(g);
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
		float shade = mix(1.0, 0.3, smoothstep(0.55, 1.0, m.w));
		col = textureLod(screen_tex, uv, 1.6).rgb / max(1.0 - hole, 0.4) * shade;
		col += vec3(0.25) * (1.0 - smoothstep(0.0, 0.25, length(m.xy - vec2(-0.3, 0.4)))) * (1.0 - 0.6 * night);
		alpha = m.z * (1.0 - smoothstep(0.85, 1.0, m.w)) * mix(1.0, max(1.0 - shade, 0.25), hole);
	} else {
		col = textureLod(screen_tex, SCREEN_UV, 0.6 * wet).rgb;
		alpha = wet * 0.12 * (1.0 - GLASS_HOLE_AT(screen_tex, SCREEN_UV));
	}
	// Lights outside bloom in the wet glass.
	float threshold = light_threshold * mix(5.0, 1.0, night);
	// Lamps outside (small and far brighter than around them) bloom; lit areas do not.
	vec3 halo = max(textureLod(screen_tex, SCREEN_UV, 4.0).rgb - textureLod(screen_tex, SCREEN_UV, 6.5).rgb * 2.0 - vec3(threshold * 0.05), vec3(0.0)) * 2.0;
	col += halo * 0.35 * wet;
	ALBEDO = col;
	ALPHA = clamp(max(alpha, dot(halo, vec3(0.3)) * wet), 0.0, 1.0);
}
