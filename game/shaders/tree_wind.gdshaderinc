// The wind in a palm's crown (docs/weather.md, "Wind in the vegetation"): the same function as in
// scenery_frond.gdshader and scenery_palette.gdshader. Needs the global weather_wind.
#ifndef TREE_WIND_INC
#define TREE_WIND_INC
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
#endif
