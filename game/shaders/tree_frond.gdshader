shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// The palms' fronds, midribs, nuts and crown parts, all from one map (tools/blender/trees/palm_maps.py):
// cards of leaflets with a hard edge. No alpha_to_coverage on purpose: such leaves are drawn after the picture
// the wet windscreen bends is copied, and stand in it as black holes (docs/windshield-rain.md). TAA and MSAA
// smooth the edge.
uniform sampler2D leaf_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D leaf_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float edge = .5;
// A leaflet is thinner than a pixel from about 50 m. The mip levels then hold less and less cover and a crown
// would thin out and vanish; its cover is raised by this much a level instead.
uniform float cover_gain = .14;
uniform float crown_share = .35;  // how far a leaflet is lit as part of the crown rather than by its own face
uniform float through = .5;      // light that comes through a leaflet
uniform vec3 leaf_tint = vec3(.67, .76, .66);
uniform float roughness = .62;
uniform float specular = .24;
global uniform vec4 weather_wind;   // x, z: wind m/s (world, towards); gust 0..1; phase
uniform vec3 frond_crown = vec3(.99, 11.74, 0.0);
uniform float frond_reach = 4.5;
#include "res://game/shaders/land_plant.gdshaderinc"
#include "res://game/shaders/crown_wet.gdshaderinc"
varying vec2 plant_wet; // the film on the leaflets, the rain now (land_wet.gdshaderinc)
varying vec2 crown_sky; // how much lighter or darker cloud and rain make the leaf, how clouded over it is (crown_wet.gdshaderinc)
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc" // docs/world-motion.md: nothing unless the material opts in
#include "res://game/shaders/tree_wind.gdshaderinc"
#include "res://game/shaders/leaf_light.gdshaderinc"
varying vec3 crown_normal;
varying flat vec3 own_tone; // each tree a little lighter or darker, yellower or bluer, as its billboard (scenery_impostor.gdshader)
void vertex() {
 leaf_open=COLOR.a;
 own_tone=mix(.86,1.1,INSTANCE_CUSTOM.x)*mix(vec3(1.04,1.0,.9),vec3(.94,1.0,1.06),fract(INSTANCE_CUSTOM.x*7.31));
 crown_normal=(MODELVIEW_MATRIX*vec4(normalize(VERTEX-frond_crown+vec3(0.0,1.6,0.0)),0.0)).xyz;
 vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 plant_wet=land_plant_wet(world);
 plant_wet.x=crown_leaf_wet(plant_wet,COLOR.a,crown_chance(VERTEX),length(world-CAMERA_POSITION_WORLD));
 float out_of_crown=length(VERTEX.xz-frond_crown.xz)/frond_reach;
 crown_sky.y=crown_weather.x;crown_sky.x=crown_shade(plant_wet.x,crown_sky.y);
 VERTEX=frond_wind(VERTEX,MODEL_MATRIX,frond_crown,frond_reach)+wm_palm(VERTEX,MODEL_MATRIX,frond_crown,frond_reach,true,wm_tree_near(MODEL_MATRIX,CAMERA_POSITION_WORLD));
 VERTEX.y-=crown_weather.z*.28*out_of_crown*out_of_crown; // (a frond full of water hangs lower)
}
void fragment() {
 vec4 leaf=texture(leaf_albedo,UV);
 vec2 at=UV*vec2(textureSize(leaf_albedo,0));
 vec2 dx=dFdx(at);vec2 dy=dFdy(at);
 float level=max(.5*log2(max(dot(dx,dx),dot(dy,dy))),0.0);
 ALPHA=leaf.a*(1.0+level*cover_gain);
 ALPHA_SCISSOR_THRESHOLD=edge;
 vec3 colour=leaf.rgb*leaf_tint*COLOR.rgb*2.0*own_tone;
 ALBEDO=colour*mix(.42,1.0,COLOR.a);
 NORMAL=normalize(mix(NORMAL,normalize(crown_normal),crown_share));
 NORMAL_MAP=texture(leaf_normal,UV).rgb;
 NORMAL_MAP_DEPTH=1.0;
 ROUGHNESS=roughness;
 SPECULAR=specular*COLOR.a;
 AO=mix(.35,1.0,COLOR.a);
 BACKLIGHT=LEAF_THROUGH*(through*COLOR.a);
 ALBEDO*=crown_sky.x;
 AO=mix(AO,1.0,.7*crown_sky.y);
 if(plant_wet.x>0.0){
  // Wet leaves (docs/wet-weather.md "The land in the rain"): darker, glossier.
  ROUGHNESS=land_leaf_roughness(ROUGHNESS,plant_wet.x);
  SPECULAR=crown_wet_specular(SPECULAR,plant_wet.x,crown_sky.y,leaf_open,dot(NORMAL,VIEW_MATRIX[1].xyz));
 }
}
