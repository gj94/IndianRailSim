shader_type spatial;
// The TAA mark of the drops on the window bars (as coach_window_mark.gdshader for the glass).
render_mode unshaded, blend_sub, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;
#include "res://game/shaders/window_bar_drops.gdshaderinc"
#include "res://game/shaders/window_bar_place.gdshaderinc"

void fragment() {
	vec2 lens;
	if (drop_rim(lens) >= 1.0) discard;
	ALBEDO = vec3(0.0);
	ALPHA = 0.2;
}
