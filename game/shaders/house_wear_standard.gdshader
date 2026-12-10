shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
// The textured kit buildings (assets/models/trackside/BLD_*, StandardMaterial3D in their
// glTF) drawn as their own material was (albedo x colour, normal map, roughness and
// metallic from the ORM texture's G and B), with the monsoon wear of
// house_wear.gdshaderinc on top. game/house_wear.gd standard() makes one per source
// material, so a kit house keeps its surfaces and draw calls.
uniform vec4 albedo_colour : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_albedo_texture = false;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal_texture = false;
uniform float normal_scale = 1.0;
uniform sampler2D orm_texture : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_orm_texture = false;
uniform float roughness_value = 1.0;
uniform float metallic_value = 0.0;
uniform float specular_value = .5;
uniform vec3 uv_scale = vec3(1.0);
uniform vec3 uv_offset = vec3(0.0);
// scenery_architecture.gdshader's categories: 1 plaster, 2 clay tile, 3 metal, 9 timber.
uniform int wear_category = 1;
varying vec3 world_pos;
varying vec3 world_normal;
varying float floor_height;
varying flat float building_seed;
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + .5)) + ivec2(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h) * (1.0 / 4294967295.0);
}
float noise(vec2 p) {
	vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
#include "res://game/shaders/house_wear.gdshaderinc"
void vertex() {
	UV=UV*uv_scale.xy+uv_offset.xy;
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1)).xyz;
	world_normal=normalize((MODEL_MATRIX*vec4(NORMAL,0)).xyz);
	floor_height=VERTEX.y;
	// A standing house never moves: its own place is its seed.
	building_seed=hash(floor(MODEL_MATRIX[3].xz*.5));
}
void fragment() {
	vec4 colour=albedo_colour;
	if(has_albedo_texture) colour*=texture(albedo_texture,UV);
	vec3 albedo=colour.rgb;
	float rough=roughness_value;
	float metal=metallic_value;
	if(has_orm_texture) {
		vec4 orm=texture(orm_texture,UV);
		rough*=orm.g; metal*=orm.b;
	}
	if(has_normal_texture) {
		NORMAL_MAP=texture(normal_texture,UV).rgb;
		NORMAL_MAP_DEPTH=normal_scale;
	}
	vec3 n=FRONT_FACING ? world_normal : -world_normal;
	house_weather(wear_category,world_pos,n,floor_height,building_seed,3.15,house_mpp(world_pos),albedo,rough);
	ALBEDO=house_wear>1.5 ? vec3(0.0,1.0,1.0) : albedo; // debug: the kit buildings in cyan
	ROUGHNESS=clamp(rough,.05,1.0);
	METALLIC=metal;
	SPECULAR=specular_value;
}
