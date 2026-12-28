shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// The leaves of the broad-leaved trees and bushes built by tools/blender/trees/broadleaf.py: cards with a picture of
// a twig (twig_maps.py), a hard edge as tree_frond.gdshader and for the same reason. The mesh's normals look
// out of the clump the card is part of, on both of its faces, so that a crown is lit as rounded masses.
uniform sampler2D leaf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float edge = .5;
uniform float cover_gain = .10;   // a level of the mip chain: keeps the crown as full far off as near by
uniform float through = .6;       // light that comes through a leaf, against what it throws back
uniform vec3 leaf_tint = vec3(1.0);
uniform float roughness = .58;
uniform float specular = .16;
global uniform vec4 weather_wind;   // x, z: wind m/s (world, towards); gust 0..1; phase
#include "res://game/shaders/land_plant.gdshaderinc"
#include "res://game/shaders/crown_wet.gdshaderinc"
varying vec2 plant_wet; // the film on the leaves, the rain now (land_wet.gdshaderinc)
varying vec2 crown_sky; // how much lighter or darker cloud and rain make the leaf, how clouded over it is (crown_wet.gdshaderinc)
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc" // docs/world-motion.md: nothing unless the material opts in
#include "res://game/shaders/tree_crown.gdshaderinc"
#include "res://game/shaders/leaf_light.gdshaderinc"
varying flat vec3 own_tone; // each tree a little lighter or darker, yellower or bluer, as its billboard (scenery_impostor.gdshader)
void vertex() {
 leaf_open=COLOR.a;
 own_tone=mix(.86,1.1,INSTANCE_CUSTOM.x)*mix(vec3(1.04,1.0,.9),vec3(.94,1.0,1.06),fract(INSTANCE_CUSTOM.x*7.31));
 vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;float away=length(world-CAMERA_POSITION_WORLD);
 plant_wet=land_plant_wet(world);
 plant_wet.x=crown_leaf_wet(plant_wet,COLOR.a,crown_chance(VERTEX),away);
 crown_sky.y=crown_weather.x;crown_sky.x=crown_shade(plant_wet.x,crown_sky.y);
 vec3 knocked=away<45.0 ? land_rain_knock(VERTEX,plant_wet,TIME,2.0) : vec3(0.0);
 VERTEX+=tree_crown_wind(VERTEX,MODEL_MATRIX,CAMERA_POSITION_WORLD)+knocked;
}
void fragment() {
 vec4 leaf=texture(leaf_albedo,UV);
 vec2 at=UV*vec2(textureSize(leaf_albedo,0));
 vec2 dx=dFdx(at);vec2 dy=dFdy(at);
 float level=max(.5*log2(max(dot(dx,dx),dot(dy,dy))),0.0);
 ALPHA=leaf.a*(1.0+level*cover_gain);
 ALPHA_SCISSOR_THRESHOLD=edge;
 vec3 colour=leaf.rgb*leaf_tint*COLOR.rgb*2.0*own_tone;
 ALBEDO=colour*mix(.80,1.08,COLOR.a); // (leaves inside are older and dustier; how dark it is there is for AO and the shadow map)
 if(!FRONT_FACING) { NORMAL=-NORMAL; TANGENT=-TANGENT; BINORMAL=-BINORMAL; }
 // Under cloud a leaf also has the light of the sky above it that comes through: from below a crown is green, not black.
 NORMAL=normalize(NORMAL+VIEW_MATRIX[1].xyz*(.6*crown_sky.y));
 NORMAL_MAP=texture(leaf_normal,UV).rgb;
 NORMAL_MAP_DEPTH=1.3;
 ROUGHNESS=roughness;
 SPECULAR=specular*COLOR.a;
 AO=mix(.62,1.0,COLOR.a);
 BACKLIGHT=LEAF_THROUGH*through;
 ALBEDO*=crown_sky.x;
 AO=mix(AO,1.0,.7*crown_sky.y);
 if(plant_wet.x>0.0){
  // Wet leaves (docs/wet-weather.md "The land in the rain"): darker, glossier.
  ROUGHNESS=land_leaf_roughness(ROUGHNESS,plant_wet.x);
  SPECULAR=crown_wet_specular(SPECULAR,plant_wet.x,crown_sky.y,leaf_open,dot(NORMAL,VIEW_MATRIX[1].xyz));
 }
}
