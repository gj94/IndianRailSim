shader_type spatial;
// A drop's mark for temporal anti-aliasing (game/weather_rain_taa.gd): the drop's disc again,
// black and subtractive, lowering the colour buffer's alpha so TAA takes this frame's colour
// there and the drops stay crisp while the scene moves behind them. Follows glass_drop.gdshader.
render_mode unshaded, blend_sub, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;

#include "res://game/shaders/glass_drop_place.gdshaderinc"

varying vec2 local;
varying float stretch;
varying float alive;

void vertex() {
	local = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	stretch = max(INSTANCE_CUSTOM.y, 1.0);
	float shown;
	vec2 moved = drop_offset(COLOR, shown);
	alive = shown;
	VERTEX += glass_right_w * moved.x + glass_up_w * moved.y;
}

void fragment() {
	if (alive < 0.5) discard;
	vec2 q = vec2(local.x * stretch, local.y);
	float d = length(q - vec2(stretch - 1.0, 0.0));
	if (stretch > 1.01 && q.x < stretch - 1.0) {
		float half_width = clamp((q.x + stretch) / (2.0 * stretch - 1.0), 0.0, 1.0);
		d = min(d, abs(q.y) / max(half_width, 0.001));
	}
	if (d > 1.0) discard;
	ALBEDO = vec3(0.0);
	ALPHA = 0.2;
}
