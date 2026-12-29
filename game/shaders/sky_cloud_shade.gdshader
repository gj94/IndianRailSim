shader_type spatial;
// The shadows of fair-weather clouds on the land (game/sky_clouds.gd, docs/day-night.md "Clouds with
// bodies"): one pass over the picture after the solid world. The sun itself is dimmed by what stands before
// it at the camera, so everything near is right in the ordinary way; this pass only makes land elsewhere
// lighter or darker than here, by the light there over the light here. At the camera that is 1.
// Signals are left out by their stencil mark (signal_lens.gdshader). Hidden with no sun or no cloud.
render_mode unshaded, blend_mul, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled, specular_disabled, ambient_light_disabled;
stencil_mode read, compare_not_equal, 1;
#include "res://game/shaders/sky_cloud_shape.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D cloud_map : filter_linear, repeat_enable;
uniform vec4 where = vec4(0.0);     // the eye's place on the map of clouds (x, z), the clouds' clock, their cover
uniform vec4 light = vec4(0.0);     // the way from the land up to the cloud toward the sun (x, z), the sun's share of the light, light here
uniform vec4 haze_range = vec4(1000.0, 40000.0, 1.0, 1.0);
uniform bool warm = false;

void vertex() { POSITION = vec4(VERTEX.xy * 2.0, .5, 1.0); }

void fragment() {
	if (warm) discard;
	float depth = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	if (depth <= 0.0) discard;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	v.xyz /= v.w;
	vec3 away = mat3(INV_VIEW_MATRIX) * v.xyz;
	vec2 at = where.xy + away.xz + light.xy;
	float there = cloud_shadow(cloud_map, at, where.z, where.w);
	float ratio = (1.0 - light.z + light.z * there) / light.w;
	// The haze before the land is not in the cloud's shadow.
	float x = clamp((length(v.xyz) - haze_range.x) / max(haze_range.y - haze_range.x, 1.0), 0.0, 1.0);
	ALBEDO = vec3(mix(ratio, 1.0, pow(x, haze_range.z) * haze_range.w));
}
