shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform float wind_strength = 0.13;
uniform float height_scale = 10.0;
uniform float translucency = 0.30;
// Wind (docs/weather.md, "Wind in the vegetation"): x, z wind m/s (world, towards),
// gust 0..1, a phase that runs faster in more wind (TIME when no weather runs).
global uniform vec4 weather_wind;
#include "res://game/shaders/land_plant.gdshaderinc"
varying vec2 plant_wet; // the film on the leaves, the rain now (land_wet.gdshaderinc)
varying vec3 position_local;
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc" // agent motion (docs/world-motion.md): nothing unless the material opts in
float grain(vec3 p) { return fract(sin(dot(p,vec3(12.9898,78.233,39.425)))*43758.5453); }
void vertex() {
 position_local=VERTEX;
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 float weight=pow(clamp(VERTEX.y/height_scale,0.0,1.0),1.5);
 float ph=dot(weather_wind,weather_wind)==0.0 ? TIME : weather_wind.w;
 float speed=length(weather_wind.xy);
 // A breeze sways as before; by 10 m/s about 1.8 times as far, leaning downwind.
 plant_wet=land_plant_wet(p);
 float sway=wind_strength*weight*(1.0+.8*smoothstep(2.5,11.0,speed))*(1.0+.3*plant_wet.y);
 VERTEX+=land_rain_knock(VERTEX,plant_wet,TIME,weight);
 VERTEX.x+=sin(ph*1.1+p.x*.33+p.z*.27)*sway;
 VERTEX.z+=cos(ph*.9+p.x*.41-p.z*.19)*sway*.68;
 if(speed>.05) {
  float s=min(speed*.1,1.15);
  vec3 push=vec3(weather_wind.x,0.0,weather_wind.y)/speed*(wind_strength*.9*s*s*weight);
  mat3 m=mat3(MODEL_MATRIX);
  VERTEX+=(transpose(m)*push)/vec3(dot(m[0],m[0]),dot(m[1],m[1]),dot(m[2],m[2]));
 }
 if(world_motion>0.0) {
  // Wind fronts running over grass and rice, and the train's slipstream (docs/world-motion.md).
  // Low growth (grass, rice: height_scale under 3 m) to 140 m; trees' leaves as their trunks do.
  bool low=height_scale<3.0;
  float near=low ? wm_near(p,CAMERA_POSITION_WORLD,90.0,140.0) : wm_tree_near(MODEL_MATRIX,CAMERA_POSITION_WORLD);
  if(near>0.0) VERTEX+=wm_model(MODEL_MATRIX,(wm_wave(p,(low ? .30 : wind_strength*1.2)*weight)+wm_slipstream(p,.32*sqrt(weight)))*near);
 }
}
void fragment() {
 float detail=grain(floor(position_local*170.0));
 ALBEDO=COLOR.rgb*mix(.91,1.07,detail);
 ROUGHNESS=.85;
 SPECULAR=.18;
 BACKLIGHT=COLOR.rgb*translucency;
 if(plant_wet.x>0.0){
  // Wet leaves (docs/wet-weather.md "The land in the rain"): darker, glossier.
  ALBEDO=land_leaf_albedo(ALBEDO,plant_wet.x);
  ROUGHNESS=land_leaf_roughness(ROUGHNESS,plant_wet.x);
  SPECULAR=land_leaf_specular(SPECULAR,plant_wet.x);
 }
}