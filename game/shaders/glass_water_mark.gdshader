shader_type spatial;
// The water's mark for temporal anti-aliasing (game/weather_rain_taa.gd), as windshield_film_mark:
// changes no colour (black, subtractive) but lowers the colour buffer's alpha where there is water,
// so TAA takes this frame's colour there instead of smearing it with the scene moving behind.
render_mode unshaded, blend_sub, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D water : filter_linear, repeat_disable;

void fragment() {
	vec4 w = textureLod(water, vec2(UV.x, 1.0 - UV.y), 0.0);
	if (w.r < -0.036 && w.g < 0.0015) discard;
	ALBEDO = vec3(0.0);
	ALPHA = 0.2;
}
