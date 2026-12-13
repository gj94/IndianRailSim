shader_type spatial;
render_mode cull_disabled, diffuse_burley, alpha_to_coverage, shadows_disabled;
// No sun shadows on the leaves (the trees still cast them on the ground): the crown's
// level, layered leaf cards shadowed each other through a shadow map far coarser than
// a leaf, which drew dark horizontal streaks across the crowns from about 40 m out.
// Their billboards (scenery_impostor.gdshader) take no shadows either, so the two match.
uniform sampler2D leaf_albedo : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap_anisotropic;
uniform bool use_vertex_tint = false;
// Leaves are lit partly as the crown they make up: each normal leans towards the
// direction out of the crown's middle (a sphere about crown_height). Lit by their
// own normals alone, the many level leaf cards turned the crown into bright tops
// and black undersides, layer over layer: horizontal streaks seen from the cab.
uniform float crown_height = 4.5;
uniform float crown_share = .6;
varying float canopy_shade;
varying vec3 crown_normal;
// Wind (docs/weather.md, "Wind in the vegetation"): x, z wind m/s (world, towards),
// gust 0..1, a phase that runs faster in more wind (TIME when no weather runs).
global uniform vec4 weather_wind;
#include "res://game/shaders/land_plant.gdshaderinc"
varying vec2 plant_wet; // the film on the leaves, the rain now (land_wet.gdshaderinc)
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc" // agent motion (docs/world-motion.md): nothing unless the material opts in
void vertex() {
 crown_normal=(MODELVIEW_MATRIX*vec4(normalize(VERTEX-vec3(0.0,crown_height,0.0)+vec3(0.0,.001,0.0)),0.0)).xyz;
 canopy_shade=mix(.70,1.0,smoothstep(2.0,8.0,VERTEX.y));
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 float height=clamp((VERTEX.y-1.4)*.4,0.0,1.0);
 float ph=dot(weather_wind,weather_wind)==0.0 ? TIME : weather_wind.w;
 float speed=length(weather_wind.xy);
 // A breeze stirs the leaves as before; by 10 m/s about 2.4 times as far, plus a
 // flicker with the gusts and a lean of a few centimetres downwind.
 plant_wet=land_plant_wet(p);
 float more=height*(1.0+1.4*smoothstep(2.5,11.0,speed))*(1.0+.3*plant_wet.y);
 VERTEX+=land_rain_knock(VERTEX,plant_wet,TIME,height);
 VERTEX.x+=sin(p.x*.85+p.z*.6+ph*1.1)*more*.025;
 VERTEX.z+=cos(p.x*.65+p.z*.8+ph*.8)*more*.018;
 if(speed>.05) {
  float s=min(speed*.1,1.15);
  float flicker=.02*s*weather_wind.z*sin(ph*2.9+p.x*1.3+p.y*1.1+p.z*1.7);
  vec3 push=vec3(weather_wind.x,0.0,weather_wind.y)/speed*(.06*s*s+flicker)*height+vec3(0.0,flicker*.6*height,0.0);
  mat3 m=mat3(MODEL_MATRIX);
  VERTEX+=(transpose(m)*push)/vec3(dot(m[0],m[0]),dot(m[1],m[1]),dot(m[2],m[2]));
 }
 if(world_motion>0.0) {
  // The boughs riding in the air and wind fronts passing through the crown (docs/world-motion.md).
  float wm_k=height*wm_tree_near(MODEL_MATRIX,CAMERA_POSITION_WORLD);
  if(wm_k>0.0) VERTEX+=wm_model(MODEL_MATRIX,wm_crown(MODEL_MATRIX,clamp(VERTEX.y/(crown_height*2.0),0.0,1.0),.07)*wm_k+wm_wave(p,.06*wm_k));
 }
}
void fragment() {
 vec4 leaf=texture(leaf_albedo,UV);
 // The scanned leaves read blue-grey beside the Kerala species: warmer, deeper green.
 ALBEDO=leaf.rgb*(use_vertex_tint ? COLOR.rgb*canopy_shade : vec3(1))*vec3(.86,.96,.66);
 ALPHA=leaf.a;
 ALPHA_SCISSOR_THRESHOLD=.12;
 ALPHA_ANTIALIASING_EDGE=.08;
 ALPHA_TEXTURE_COORDINATE=UV*vec2(textureSize(leaf_albedo,0));
 NORMAL=normalize(mix(NORMAL,normalize(crown_normal),crown_share));
 NORMAL_MAP=texture(leaf_normal,UV).rgb;
 NORMAL_MAP_DEPTH=.35;
 ROUGHNESS=.88;
 SPECULAR=.18;
 BACKLIGHT=ALBEDO*.26;
 if(plant_wet.x>0.0){
  // Wet leaves (docs/wet-weather.md "The land in the rain"): darker, glossier.
  ALBEDO=land_leaf_albedo(ALBEDO,plant_wet.x);
  ROUGHNESS=land_leaf_roughness(ROUGHNESS,plant_wet.x);
  SPECULAR=land_leaf_specular(SPECULAR,plant_wet.x);
 }
}