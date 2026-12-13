shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Coconut fronds (scenery_library.gd tune_mesh): the source material, plus leaflets
// that never get thinner on screen than about a pixel. Each leaflet is a strip a few
// centimetres wide whose UV.x runs across it (the tangent points across it too).
// Beyond about 40 m at 1600x900 (80 m at 4K) a leaflet is narrower than a pixel, so
// it lands on some samples and frames and not others: with TAA the crown read as
// half transparent and smeared against the sky as the cab moved. Widening each strip
// to `min_pixels` on screen keeps its coverage solid; near trees are unchanged.
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap_anisotropic;
uniform vec3 albedo_tint = vec3(1.0);
uniform float roughness = .72;
uniform float specular = .2;
uniform float normal_depth = .33;
uniform float leaflet_width = .06;  // metres, a typical source leaflet
uniform float min_pixels = 1.0;     // narrowest a leaflet may be drawn, in pixels
uniform float max_widen = .35;      // metres added at most (keeps far crowns from turning into blobs)
// Wind (docs/weather.md, "Wind in the vegetation"): the fronds bend downwind by
// (distance from the trunk axis / frond_reach)^2 x (wind / 10 m/s)^2, about 0.4 m at a
// 4.5 m frond's tip at 10 m/s (capped at 11.5 m/s), with a slow flutter that rises with
// the gusts. frond_crown is the trunk top in the model's own space (Tall_A's by default;
// Leaning_B 3.05,8.70,0; Juvenile_C 0.11,2.28,0, set per palm by scenery_library.gd);
// nothing more than 4.2 m below it moves (every frond hangs above 3.3 m below it).
// The frond midribs are drawn by scenery_palette.gdshader: frond_wind() must be the same
// function there, or the leaflets slide off their midribs at the tips.
global uniform vec4 weather_wind;   // x, z: wind m/s (world, towards); gust 0..1; phase
uniform vec3 frond_crown = vec3(.99, 11.74, 0.0);
uniform float frond_reach = 4.5;
#include "res://game/shaders/land_plant.gdshaderinc"
varying vec2 plant_wet; // the film on the leaflets, the rain now (land_wet.gdshaderinc)
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc" // agent motion (docs/world-motion.md): nothing unless the material opts in
vec3 frond_wind(vec3 v, mat4 model, vec3 crown, float reach_m) {
 vec2 wind=weather_wind.xy;
 float speed=length(wind);
 vec2 off=v.xz-crown.xz;
 float reach=min(dot(off,off)/(reach_m*reach_m),1.2)*smoothstep(crown.y-4.2,crown.y-3.3,v.y);
 if(speed<.05 || reach<=0.0) return v;
 float s=min(speed*.1,1.15);
 // Tenths of the phase: the driver wraps it at 1000 turns without a jump.
 float ph=weather_wind.w;
 float around=atan(off.y,off.x);   // each frond its own timing; 3x and 2x keep it seamless
 float flutter=(.025+.045*weather_wind.z)*min(s,1.0)*(sin(ph*2.3+3.0*around)+.4*sin(ph*3.7+2.0*around+v.y*.5));
 vec3 push=vec3(wind.x/speed,0.0,wind.y/speed)*(.4*s*s+flutter)+vec3(0.0,flutter*.5,0.0);
 mat3 m=mat3(model);               // world to model for a rotated, scaled instance
 return v+(transpose(m)*push)/vec3(dot(m[0],m[0]),dot(m[1],m[1]),dot(m[2],m[2]))*reach;
}
void vertex() {
 plant_wet=land_plant_wet((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz);
 VERTEX=frond_wind(VERTEX,MODEL_MATRIX,frond_crown,frond_reach)+wm_palm(VERTEX,MODEL_MATRIX,frond_crown,frond_reach,true,wm_tree_near(MODEL_MATRIX,CAMERA_POSITION_WORLD));
 // Widened across the leaflet as it shows on screen (across its length and the
 // view ray), not across its own surface: the hanging leaflets of a drooping
 // frond are often seen edge-on, where widening the surface adds nothing.
 vec3 at=(MODELVIEW_MATRIX*vec4(VERTEX,1.0)).xyz;
 float depth=max(-at.z,.1);
 // abs(): the projection's y scale is negative on Direct3D 12 (the renderer since R112),
 // which made `pixel` negative and switched the far-frond widening off.
 float pixel=2.0*depth/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y);
 float extra=min(max(min_pixels*pixel-leaflet_width*length(MODEL_MATRIX[0].xyz),0.0),max_widen);
 if(extra>0.0) {
  vec3 along=(MODELVIEW_MATRIX*vec4(BINORMAL,0.0)).xyz;
  vec3 across=cross(along,at);
  float size=length(across);
  if(size>1e-6) {
   across/=size;
   // Keep the side each edge already lies on, so the two edges never cross.
   if(dot(across,(MODELVIEW_MATRIX*vec4(TANGENT,0.0)).xyz)<0.0) across=-across;
   VERTEX+=inverse(mat3(MODELVIEW_MATRIX))*(across*(UV.x-.5)*extra);
  }
 }
}
void fragment() {
 ALBEDO=texture(albedo_texture,UV).rgb*albedo_tint;
 NORMAL_MAP=texture(normal_texture,UV).rgb;
 NORMAL_MAP_DEPTH=normal_depth;
 ROUGHNESS=roughness;
 SPECULAR=specular;
 if(plant_wet.x>0.0){
  // Wet leaves (docs/wet-weather.md "The land in the rain"): darker, glossier.
  ALBEDO=land_leaf_albedo(ALBEDO,plant_wet.x);
  ROUGHNESS=land_leaf_roughness(ROUGHNESS,plant_wet.x);
  SPECULAR=land_leaf_specular(SPECULAR,plant_wet.x);
 }
}
