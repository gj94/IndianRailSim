shader_type spatial;
// The features of the standard materials on the gj94 bodies (colour, texture,
// normal map, emission ), as a shader the door cut-outs can be added to
// (game/passenger_portals.gd as_shader_material).
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// (The includes come before this shader's own uniforms: their functions have parameters called albedo.)
// Service wear on the gj94 bodies' textured paint (docs/stock-weathering.md, game/fleet_surface.gd):
// stock_frame maps the mesh to the vehicle frame. stock_age 0 (the door code's own copies)
// draws the material as before.
#ifndef WEATHER_GROUND_NO_MAPS
#define WEATHER_GROUND_NO_MAPS
#endif
#include "res://game/shaders/weather_wet.gdshaderinc"
#include "res://game/shaders/stock_wear.gdshaderinc"
// The rain on them (23 December 2026: these bodies stayed dry in any weather).
instance uniform vec4 train_air : instance_index(14);
#include "res://game/shaders/train_streams.gdshaderinc"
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

varying vec3 stock_pos;
varying vec3 stock_normal;

void vertex() {
	stock_pos = (stock_frame * vec4(VERTEX, 1.0)).xyz;
	stock_normal = mat3(stock_frame) * NORMAL;
}

void fragment() {
	vec4 c = albedo;
	if (use_albedo_texture) c *= texture(texture_albedo, UV);
	vec3 a = c.rgb;
	float m = metallic, r = roughness, s = specular;
	if (stock_age > 0.0 && stock_part != 0)
		stock_wear_apply(a, r, s, m, stock_pos, normalize(stock_normal), max(length(dFdx(VERTEX)), length(dFdy(VERTEX))), false, train_sky.w > 0.0 ? train_wash(stock_pos.x) : vec2(0.0));
	vec3 shine = vec3(0.0);
	float wet = 0.0, tilt = 0.0;
	// (Only a body with its vehicle frame, and only its outside faces: weather_wetness > 0.0 or a wet train near.)
	if (train_is_wet() && stock_part != 0 && stock_part != 3) {
		vec3 vn = normalize(stock_normal);
		float shown = stock_wear_outside(stock_pos, vn);
		float gale = length(train_air.xyz);
		vec3 air = gale > 0.01 ? normalize(mat3(stock_frame) * (transpose(mat3(MODEL_MATRIX)) * train_air.xyz)) * gale : vec3(0.0);
		wet = train_wet_surface(a, r, s, m, shine, tilt, stock_pos, vn, VERTEX, shown, 1.0, air.z, stock_box.z);
	}
	ALBEDO = a;
	METALLIC = m;
	ROUGHNESS = r;
	SPECULAR = s;
	if (use_normal) {
		NORMAL_MAP = texture(texture_normal, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
	EMISSION = emission.rgb * emission_energy + shine;
	if (wet > 0.0) {
		vec3 wavy = train_bump(NORMAL, VERTEX, tilt);
		if (!use_normal) NORMAL = wavy;
		EMISSION += wet * wet_light_reflections(VERTEX, wavy, VIEW_MATRIX, r);
	}
}
