shader_type spatial;
// The features of the standard materials on the gj94 bodies (colour, texture,
// normal map, emission, alpha ), as a shader the door cut-outs can be added to
// (game/passenger_portals.gd as_shader_material).
render_mode blend_mix, depth_prepass_alpha, cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_albedo_texture = false;
uniform float roughness = 1.0;
uniform float metallic = 0.0;
uniform float specular = 0.5;
uniform sampler2D texture_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool use_normal = false;
uniform float normal_scale = 1.0;
uniform vec4 emission : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;

void vertex() {
}

void fragment() {
	vec4 c = albedo;
	if (use_albedo_texture) c *= texture(texture_albedo, UV);
	ALBEDO = c.rgb;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	if (use_normal) {
		NORMAL_MAP = texture(texture_normal, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
	EMISSION = emission.rgb * emission_energy; ALPHA = c.a;
}
