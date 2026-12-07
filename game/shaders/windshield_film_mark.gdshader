shader_type spatial;
// The windscreen film's mark for temporal anti-aliasing (game/weather_rain_taa.gd): drawn after
// the film on the same triangles, it changes no colour (black, subtractive) but lowers the colour
// buffer's alpha where the film has detail (micro-droplets, the wiper's smear, running water),
// so TAA takes this frame's colour there instead of smearing it with the scene moving behind.
render_mode unshaded, blend_sub, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

#include "res://game/shaders/windshield_common.gdshaderinc"

uniform sampler2D state_tex : filter_linear, repeat_disable;
uniform vec2 glass_size = vec2(2.4, 0.9);
// The air over the glass for the micro-droplets: direction, stretch of the streaks, distance run.
uniform vec2 mist_flow = vec2(0.0, 1.0);
uniform float mist_stretch = 1.0;
uniform float mist_shift = 0.0;

varying vec2 g;

void vertex() {
	g = UV * glass_size;
}

void fragment() {
	vec4 s = texture(state_tex, vec2(g.x / glass_size.x, 1.0 - g.y / glass_size.y));
	vec4 m = micro_drops(g, clamp(s.r, 0.0, 1.0), s.a, mist_flow, mist_stretch, mist_shift);
	float detail = max(m.z, max(step(0.12, s.g), step(0.15, s.b)));
	if (detail < 0.5) discard;
	ALBEDO = vec3(0.0);
	ALPHA = 0.2;
}
