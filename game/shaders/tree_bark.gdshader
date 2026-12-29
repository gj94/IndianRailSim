shader_type spatial;
render_mode diffuse_burley;
// Trunks and boughs of the trees built by tools/blender/trees: one tiling bark map, vertex tint and light.
uniform sampler2D bark_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 bark_tint = vec3(1.0);
uniform float roughness = .9;
global uniform vec4 weather_wind;
uniform bool palm = false;          // a palm's trunk nods with its crown (wm_palm)
uniform vec3 frond_crown = vec3(.99, 11.74, 0.0);
uniform float frond_reach = 4.5;
#include "res://game/shaders/land_plant.gdshaderinc"
#include "res://game/shaders/crown_wet.gdshaderinc"
varying vec2 plant_wet;
varying vec2 trunk; // how high on the tree, 0..1; a number of the tree's own
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc"
#include "res://game/shaders/tree_crown.gdshaderinc"
#include "res://game/shaders/weed.gdshaderinc"
uniform bool weed = false;          // a wild plant beside the line: its stems are drawn in with its leaves
void vertex() {
 if(weed) VERTEX=weed_shape(VERTEX,INSTANCE_CUSTOM.x);
 plant_wet=land_plant_wet((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz);
 trunk=vec2(VERTEX.y/(palm ? frond_crown.y : crown_top*.45),INSTANCE_CUSTOM.x*40.0);
 if(palm) VERTEX+=wm_palm(VERTEX,MODEL_MATRIX,frond_crown,frond_reach,false,wm_tree_near(MODEL_MATRIX,CAMERA_POSITION_WORLD));
 else VERTEX+=tree_crown_wind(VERTEX,MODEL_MATRIX,CAMERA_POSITION_WORLD);
}
void fragment() {
 ALBEDO=texture(bark_albedo,UV).rgb*bark_tint*COLOR.rgb*2.0*mix(.45,1.0,COLOR.a);
 NORMAL_MAP=texture(bark_normal,UV).rgb;
 AO=mix(.4,1.0,COLOR.a);
 ROUGHNESS=roughness;
 SPECULAR=.25;
 if(plant_wet.x>0.0 && crown_weather.w>0.0){
  // The rain runs down the trunk from the crown in streaks, which widen till it is all wet; above it dries last.
  float turn=UV.x*6.283;
  float streak=.5+.25*sin(turn*3.0+trunk.y)+.25*sin(turn*7.0+trunk.y*1.7+trunk.x*2.0);
  float wet=smoothstep(-.10,.10,crown_weather.w*2.0-(1.0-min(trunk.x,1.0))-streak*.85)*smoothstep(0.0,.05,plant_wet.x); // (the soil stays wet for hours: so may the trunk)
  ALBEDO*=mix(1.0,.52,wet);
  ROUGHNESS=mix(ROUGHNESS,.42,wet);
  SPECULAR=mix(SPECULAR,.4,wet);
 }
}
