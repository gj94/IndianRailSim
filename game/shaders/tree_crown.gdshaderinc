// The wind in a broad-leaved tree (docs/weather.md, docs/world-motion.md): one function for its boughs and its
// leaves, so that they stay together. `crown_top` is the model's height. Leaves add a flutter of their own.
// Full of water the boughs hang lower, the more the farther out (crown_weather.z, game/crown_water.gd), and swing wider.
// Needs weather_wind, crown_wet.gdshaderinc and world_motion.gdshaderinc.
#ifndef TREE_CROWN_INC
#define TREE_CROWN_INC
uniform float crown_top = 9.0;
uniform float crown_sway = 1.0;
vec3 tree_crown_wind(vec3 v, mat4 model, vec3 eye) {
 float up=clamp((v.y-crown_top*.18)/(crown_top*.82),0.0,1.0);
 if(up<=0.0) return vec3(0.0);
 vec3 p=(model*vec4(v,1.0)).xyz;
 float ph=dot(weather_wind,weather_wind)==0.0 ? TIME : weather_wind.w;
 float speed=length(weather_wind.xy);
 float more=up*(1.0+1.4*smoothstep(2.5,11.0,speed)+.8*crown_weather.z)*crown_sway;
 vec3 d=vec3(sin(p.x*.85+p.z*.6+ph*1.1)*.025,0.0,cos(p.x*.65+p.z*.8+ph*.8)*.018)*more;
 d.y-=crown_weather.z*.035*length(v.xz)*up;
 if(speed>.05) {
  float s=min(speed*.1,1.15);
  vec3 push=vec3(weather_wind.x,0.0,weather_wind.y)/speed*(.09*s*s)*up*crown_sway;
  mat3 m=mat3(model);
  d+=(transpose(m)*push)/vec3(dot(m[0],m[0]),dot(m[1],m[1]),dot(m[2],m[2]));
 }
 if(world_motion>0.0) {
  float near=up*wm_tree_near(model,eye);
  if(near>0.0) d+=wm_model(model,wm_crown(model,up,.07)*near*crown_sway);
 }
 return d;
}
#endif
