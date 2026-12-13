shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;
// The TF3 banana clumps and jackfruit trees (game/scenery_library.gd _sway): their
// StandardMaterial3D drawn the same way (albedo colour x texture, roughness, specular,
// normal map), plus a sway in the wind (docs/weather.md, "Wind in the vegetation").
// plant_sway() is a smooth field over the model (weight (height / sway_height)^2), the
// same on every surface of the plant and in scenery_palette.gdshader, so leaves, stalks
// and fruit move together. A breeze sways the top by sway_amp; by 10 m/s about twice
// that, leaning sway_lean downwind and flapping with the gusts.
global uniform vec4 weather_wind;   // x, z: wind m/s (world, towards); gust 0..1; phase
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D texture_albedo : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform bool use_albedo_texture = false;
uniform float roughness = 1.0;
uniform float specular = .5;
uniform sampler2D texture_normal : hint_roughness_normal, filter_linear_mipmap_anisotropic;
uniform bool use_normal_map = false;
uniform float normal_scale = 1.0;
uniform float sway_height = 4.7;
uniform float sway_amp = .06;
uniform float sway_lean = .1;
uniform float sway_flap = .05;
#include "res://game/shaders/land_plant.gdshaderinc"
varying vec2 plant_wet; // the film on the leaves, the rain now (land_wet.gdshaderinc)
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc" // agent motion (docs/world-motion.md): nothing unless the material opts in
vec3 plant_sway(vec3 v, mat4 model, float height, float amp, float lean, float flap_m) {
 vec3 p=(model*vec4(v,1.0)).xyz;
 float weight=clamp(v.y/height,0.0,1.0);weight*=weight;
 if(weight<=0.0) return v;
 float ph=dot(weather_wind,weather_wind)==0.0 ? TIME : weather_wind.w;
 float speed=length(weather_wind.xy);
 float more=1.0+smoothstep(2.5,11.0,speed);
 vec3 d=vec3(sin(ph*1.2+p.x*.4+p.z*.3),0.0,.6*cos(ph*.9+p.x*.3))*amp*more;
 if(speed>.05) {
  float s=min(speed*.1,1.15);
  float flap=flap_m*s*(.4+.6*weather_wind.z)*sin(ph*2.1+p.x*.5+p.z*.4);
  vec3 push=vec3(weather_wind.x,0.0,weather_wind.y)/speed*(lean*s*s+flap);
  mat3 m=mat3(model);
  d+=(transpose(m)*push)/vec3(dot(m[0],m[0]),dot(m[1],m[1]),dot(m[2],m[2]));
 }
 return v+d*weight;
}
void vertex() {
 plant_wet=land_plant_wet((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz);
 VERTEX+=land_rain_knock(VERTEX,plant_wet,TIME,clamp(VERTEX.y/sway_height,0.0,1.0));
 VERTEX=plant_sway(VERTEX,MODEL_MATRIX,sway_height,sway_amp,sway_lean,sway_flap)+wm_plant(VERTEX,MODEL_MATRIX,sway_height,sway_amp*.6,wm_tree_near(MODEL_MATRIX,CAMERA_POSITION_WORLD));
}
void fragment() {
 vec4 tex=use_albedo_texture ? texture(texture_albedo,UV) : vec4(1.0);
 ALBEDO=albedo.rgb*tex.rgb;
 METALLIC=0.0;
 ROUGHNESS=roughness;
 SPECULAR=specular;
 if(use_normal_map) {
  NORMAL_MAP=texture(texture_normal,UV).rgb;
  NORMAL_MAP_DEPTH=normal_scale;
 }
 if(plant_wet.x>0.0){
  // Wet leaves (docs/wet-weather.md "The land in the rain"): darker, glossier.
  ALBEDO=land_leaf_albedo(ALBEDO,plant_wet.x);
  ROUGHNESS=land_leaf_roughness(ROUGHNESS,plant_wet.x);
  SPECULAR=land_leaf_specular(SPECULAR,plant_wet.x);
 }
}
