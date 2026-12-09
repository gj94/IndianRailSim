shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Wind (docs/weather.md, "Wind in the vegetation"): x, z wind m/s (world, towards),
// gust 0..1, a phase that runs faster in more wind (TIME when no weather runs).
global uniform vec4 weather_wind;
#include "res://game/shaders/land_plant.gdshaderinc"
varying vec2 plant_wet; // the film on the leaves, the rain now (land_wet.gdshaderinc)
varying vec3 local_pos;
void vertex(){
 local_pos=VERTEX;
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1)).xyz;
 float tip=UV.y*UV.y;
 float ph=dot(weather_wind,weather_wind)==0.0 ? TIME : weather_wind.w;
 float speed=length(weather_wind.xy);
 // A breeze (up to about 2.5 m/s) sways as before; by 10 m/s about twice as far.
 plant_wet=land_plant_wet(p);
 float more=(1.0+smoothstep(2.5,11.0,speed))*(1.0+.4*plant_wet.y);
 VERTEX+=land_rain_knock(VERTEX,plant_wet,TIME,tip)*1.6;
 VERTEX.x+=sin(ph*1.2+p.x*.4+p.z*.3)*.075*tip*more;
 VERTEX.z+=cos(ph*.9+p.x*.3)*.045*tip*more;
 if(speed>.05) {
  // Leaning a little downwind (0.1 m at the tip at 10 m/s), flapping with the gusts.
  float s=min(speed*.1,1.15);
  float flap=.05*s*(.4+.6*weather_wind.z)*sin(ph*2.1+p.x*.5+p.z*.4);
  vec3 push=vec3(weather_wind.x,0.0,weather_wind.y)/speed*(.1*s*s+flap)*tip;
  mat3 m=mat3(MODEL_MATRIX);
  VERTEX+=(transpose(m)*push)/vec3(dot(m[0],m[0]),dot(m[1],m[1]),dot(m[2],m[2]));
 }
}
void fragment(){
 float side=abs(UV.x-.5)*2.0;
 float rib=1.0-smoothstep(.015,.06,side);
 float phase=UV.y*95.0-side*15.0;
 float veins=pow(.5+.5*sin(phase),12.0);
 float fine=.5+.5*sin(phase*4.1);
 float mottling=sin(UV.y*27.0+UV.x*15.0)*sin(UV.y*13.0-UV.x*22.0);
 vec3 leaf=COLOR.rgb*mix(.83,1.10,side)*(.96+mottling*.035);
 ALBEDO=mix(leaf,vec3(.24,.34,.055),rib*.48)*(1.0-veins*.13-fine*.018);
 ROUGHNESS=.62+veins*.10;
 SPECULAR=.25;
 NORMAL_MAP=vec3(.5+cos(phase)*.025,.5+sin(phase)*.035,1.0);
 NORMAL_MAP_DEPTH=.3;
 BACKLIGHT=ALBEDO*.18;
 if(plant_wet.x>0.0){
  // Wet leaves (docs/wet-weather.md "The land in the rain"): darker, glossier.
  ALBEDO=land_leaf_albedo(ALBEDO,plant_wet.x);
  ROUGHNESS=land_leaf_roughness(ROUGHNESS,plant_wet.x);
  SPECULAR=land_leaf_specular(SPECULAR,plant_wet.x);
  // Beads on the blade near the eye, sliding off towards the tip (UV.y runs along it).
  float near_leaf=1.0-smoothstep(6.0,14.0,length(VERTEX));
  if(near_leaf>0.0){
   vec3 bead=land_leaf_beads(vec2(UV.x*26.0,UV.y*70.0),plant_wet.x,TIME,mix(1.5,5.0,1.0-plant_wet.y))*near_leaf;
   NORMAL_MAP=mix(NORMAL_MAP,vec3(.5+bead.y*.45,.5+bead.z*.45,1.0),bead.x);
   ROUGHNESS=mix(ROUGHNESS,.06,bead.x);
   SPECULAR=mix(SPECULAR,.6,bead.x);
  }
 }
}
