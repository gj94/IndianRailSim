// The leaves of the broad-leaved trees and bushes built by tools/blender/trees/broadleaf.py: cards with a picture of
// a twig (twig_maps.py), a hard edge as tree_frond.gdshader and for the same reason. The mesh's normals look
// out of the clump the card is part of, on both of its faces, so that a crown is lit as rounded masses.
uniform sampler2D leaf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float edge = .5;
uniform float cover_gain = .10;   // a level of the mip chain: keeps the crown as full far off as near by
uniform float through = .6;       // light that comes through a leaf, against what it throws back
uniform vec3 leaf_tint = vec3(1.0);
uniform float pale_back = 0.0;    // how much paler and greyer a leaf is underneath (taro)
uniform float roughness = .58;
uniform float specular = .16;
global uniform vec4 weather_wind;   // x, z: wind m/s (world, towards); gust 0..1; phase
#include "res://game/shaders/land_plant.gdshaderinc"
#include "res://game/shaders/crown_wet.gdshaderinc"
varying vec2 plant_wet; // the film on the leaves, the rain now (land_wet.gdshaderinc)
uniform float crown_inner = .6;     // how much more light among the leaves under cloud, seen close
varying float crown_inside; // the sky's light that gets in among the leaves, seen close (crown_wet.gdshaderinc)
varying vec2 crown_sky; // how much lighter or darker cloud and rain make the leaf, how clouded over it is (crown_wet.gdshaderinc)
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc" // docs/world-motion.md: nothing unless the material opts in
#include "res://game/shaders/tree_crown.gdshaderinc"
#include "res://game/shaders/leaf_light.gdshaderinc"
varying flat vec3 own_tone; // each tree a little lighter or darker, yellower or bluer, as its billboard (scenery_impostor.gdshader)
#ifdef WEED
#include "res://game/shaders/weed.gdshaderinc"
uniform int weed_mode = 0;         // 0 slots of weed_maps.py's map, 1 the grasses of edge_maps.py's, 2 a map of its own
uniform vec4 weed_dress[8];        // row, share in flower (grass: heads that show), share dead, 1: flowers in the dry season only
uniform vec3 weed_tint[8];
uniform float weed_season = 1.0;   // 1 in the dry, fair months (game/tree_models.gd season)
varying flat float weed_solid;     // the closed dark inside: no edge to cut out
varying flat float weed_turned;    // a picture seen in a mirror
varying float weed_dry;            // of the leaves here, how many are dry
void weed_wear(inout vec3 v,inout vec2 uv,vec3 card,float own,mat4 model,inout vec3 tone,out float solid,out float turned,out float dry) {
 int d=weed_dress_of(model);vec4 wear=weed_dress[d];
 solid=0.0;turned=1.0;dry=0.0;
 vec2 roll=fract(sin(vec2(dot(card,vec3(127.1,311.7,74.7)),dot(card,vec3(269.5,183.3,246.1)))+own*91.0)*43758.5453);
 // Not every plant of a dress is as far gone or as full in flower as the next.
 float dead=clamp(wear.z*mix(.35,1.65,fract(own*5.37))*(wear.z>.8 ? 1.4 : 1.0),0.0,1.0);
 float bloom=wear.y*mix(.25,1.6,fract(own*9.71))*(wear.w>.5 ? weed_season : 1.0);
 if(weed_mode==0) {
  float slot=floor(uv.x);float u=uv.x-slot;
  if(slot>6.5) { solid=1.0;slot=0.0; }
  else {
   if(roll.y<.5) { u=1.0-u;turned=-1.0; }
   bool withered=roll.x>1.0-dead;
   // A creeper does not die by the armful: dry leaves among the green, more towards the middle of a patch, none with an edge.
   if(wear.z<.8 && (wear.x<3.5 || wear.x>14.5)) {
    withered=false;
    float n=.5+.22*(sin(v.x*4.3+own*41.0)+sin(v.z*4.9+v.y*2.7+own*67.0)+.6*sin(v.x*9.1-v.z*7.3+own*23.0));
    dry=min(dead*mix(.1,1.1,smoothstep(.3,.9,n)),.26);
   }
   if(slot<.5) slot=withered ? 3.0 : (roll.x<bloom ? 1.0 : 0.0);
   else if(slot>3.5) slot=withered ? 3.0 : 0.0;
   else if(slot>1.5 && slot<2.5 && wear.z>0.0) slot=withered ? 3.0 : 2.0;
  }
  float right=step(7.5,wear.x);
  uv=vec2(slot+u+right*4.0,wear.x-right*8.0+uv.y)/8.0;
 } else if(weed_mode==1 && uv.y>.499) {
  if(uv.x>.625 && uv.x<.6876) { if(roll.x>bloom) v=vec3(0.0); }
  else if(roll.x>1.0-dead) uv.x+=uv.x<.25 ? .25 : .0625;
 }
 tone*=weed_tint[d];
}
#endif
void vertex() {
 leaf_open=COLOR.a;
 own_tone=mix(.86,1.1,INSTANCE_CUSTOM.x)*mix(vec3(1.04,1.0,.9),vec3(.94,1.0,1.06),fract(INSTANCE_CUSTOM.x*7.31));
#ifdef WEED
 vec3 worn=vec3(1.0);float solid;float turned;float dry;
 weed_wear(VERTEX,UV,COLOR.rgb,INSTANCE_CUSTOM.x,MODEL_MATRIX,worn,solid,turned,dry);weed_dry=dry;
 own_tone*=worn;weed_solid=solid;weed_turned=turned;
 VERTEX=weed_shape(VERTEX,INSTANCE_CUSTOM.x);
#endif
 vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;float away=length(world-CAMERA_POSITION_WORLD);
 plant_wet=land_plant_wet(world);
 plant_wet.x=crown_leaf_wet(plant_wet,COLOR.a,crown_chance(VERTEX),away);
 crown_sky.y=crown_weather.x;crown_sky.x=crown_shade(plant_wet.x,crown_sky.y);
 crown_inside=crown_inner_light(crown_inner,COLOR.a,crown_sky.y,away);crown_sky.x*=1.0+crown_inside;
 vec3 knocked=away<45.0 ? land_rain_knock(VERTEX,plant_wet,TIME,2.0) : vec3(0.0);
 VERTEX+=tree_crown_wind(VERTEX,MODEL_MATRIX,CAMERA_POSITION_WORLD)+knocked;
}
void fragment() {
 vec4 leaf=texture(leaf_albedo,UV);
 vec2 at=UV*vec2(textureSize(leaf_albedo,0));
 vec2 dx=dFdx(at);vec2 dy=dFdy(at);
 float level=max(.5*log2(max(dot(dx,dx),dot(dy,dy))),0.0);
 ALPHA=leaf.a*(1.0+level*cover_gain);
#ifdef WEED
 ALPHA=max(ALPHA,weed_solid);
#endif
 ALPHA_SCISSOR_THRESHOLD=edge;
 vec3 colour=leaf.rgb*leaf_tint*COLOR.rgb*2.0*own_tone;
#ifdef WEED
 if(weed_dry>.004) { // which leaf: by cells of a leaf's size in the picture; far off all of them a little
  vec2 q=floor(UV*92.0);float h=fract(sin(dot(q,vec2(12.9898,78.233)))*43758.5453);
  float brown=mix(smoothstep(h-.05,h+.12,weed_dry)*mix(.55,1.0,fract(h*17.0)),weed_dry*.8,smoothstep(2.5,4.5,level));
  colour=mix(colour,dot(colour,vec3(.30,.59,.11))*vec3(1.34,.92,.44),brown*.8);
 }
 colour*=mix(1.0,.45,weed_solid); // (deep in the plant)
#endif
 ALBEDO=colour*mix(.80,1.08,COLOR.a); // (leaves inside are older and dustier; how dark it is there is for AO and the shadow map)
 if(!FRONT_FACING) ALBEDO=mix(ALBEDO,vec3(dot(ALBEDO,vec3(.3,.6,.1)))*vec3(1.25,1.45,1.2),pale_back);
 if(!FRONT_FACING) { NORMAL=-NORMAL; TANGENT=-TANGENT; BINORMAL=-BINORMAL; }
 // Under cloud a leaf also has the light of the sky above it that comes through: from below a crown is green, not black.
 NORMAL=normalize(NORMAL+VIEW_MATRIX[1].xyz*(.6*crown_sky.y));
 NORMAL_MAP=texture(leaf_normal,UV).rgb;
#ifdef WEED
 NORMAL_MAP.x=.5+(NORMAL_MAP.x-.5)*weed_turned;
#endif
 NORMAL_MAP_DEPTH=1.3;
 ROUGHNESS=roughness;
 SPECULAR=specular*COLOR.a;
 AO=mix(.62,1.0,COLOR.a);
 BACKLIGHT=LEAF_THROUGH*through;
 ALBEDO*=crown_sky.x;
 AO=mix(AO,1.0,min(.7*crown_sky.y+crown_inside,1.0));
 if(plant_wet.x>0.0){
  // Wet leaves (docs/wet-weather.md "The land in the rain"): darker, glossier.
  ROUGHNESS=land_leaf_roughness(ROUGHNESS,plant_wet.x);
  SPECULAR=crown_wet_specular(SPECULAR,plant_wet.x,crown_sky.y,leaf_open,dot(NORMAL,VIEW_MATRIX[1].xyz));
 }
}
