shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Source linear albedo and roughness, baked into vertex colour without new UVs.
// Wind (docs/weather.md, "Wind in the vegetation"), off unless frond_wind_on: a coconut
// palm's midribs, nuts and crown parts move with its leaflets. frond_wind() is the same
// function as scenery_frond.gdshader's (keep the two identical). The trunk (bark,
// roughness .949 in COLOR.a) never moves.
global uniform vec4 weather_wind;   // x, z: wind m/s (world, towards); gust 0..1; phase
uniform bool frond_wind_on = false;
uniform vec3 frond_crown = vec3(.99, 11.74, 0.0);
uniform float frond_reach = 4.5;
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
// The jackfruit's (and any swaying plant's) palette parts: plant_sway() is the same
// function as scenery_sway.gdshader's (keep the two identical). Off unless sway_on.
uniform bool sway_on = false;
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
 plant_wet=(frond_wind_on||sway_on) ? land_plant_wet((MODEL_MATRIX*vec4(VERTEX,1.0)).xyz) : vec2(0.0);
 vec3 palm_life=frond_wind_on ? wm_palm(VERTEX,MODEL_MATRIX,frond_crown,frond_reach,COLOR.a<.9,wm_tree_near(MODEL_MATRIX,CAMERA_POSITION_WORLD)) : vec3(0.0);
 if(frond_wind_on && COLOR.a<.9) VERTEX=frond_wind(VERTEX,MODEL_MATRIX,frond_crown,frond_reach)+palm_life;
 else if(frond_wind_on) VERTEX+=palm_life;
 else if(sway_on) VERTEX=plant_sway(VERTEX,MODEL_MATRIX,sway_height,sway_amp,sway_lean,sway_flap)+wm_plant(VERTEX,MODEL_MATRIX,sway_height,sway_amp*.6,wm_tree_near(MODEL_MATRIX,CAMERA_POSITION_WORLD));
}
void fragment() {
 ALBEDO=COLOR.rgb;
 ROUGHNESS=COLOR.a;
 METALLIC=0.0;
 SPECULAR=.5;
 if(plant_wet.x>0.0){
  // Wet leaves (docs/wet-weather.md "The land in the rain"): darker, glossier.
  ALBEDO=land_leaf_albedo(ALBEDO,plant_wet.x);
  ROUGHNESS=land_leaf_roughness(ROUGHNESS,plant_wet.x);
  SPECULAR=land_leaf_specular(SPECULAR,plant_wet.x);
 }
}
