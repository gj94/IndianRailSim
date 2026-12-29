shader_type spatial;
// The coach windows' rain mark for temporal anti-aliasing (game/weather_rain_taa.gd): the drops
// of coach_window_rain.gdshader again, black and subtractive, lowering the colour buffer's alpha
// there so TAA keeps them crisp while the scenery runs past behind them.
render_mode unshaded, blend_sub, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://game/shaders/coach_window_common.gdshaderinc"

varying vec2 glass_at;
varying flat vec2 glass_mid;

void vertex() {
	glass_at = UV;
	glass_mid = UV2;
}

void fragment() {
	if (window_drops(glass_at, glass_mid).z <= 0.0) discard;
	ALBEDO = vec3(0.0);
	ALPHA = 0.2;
}
