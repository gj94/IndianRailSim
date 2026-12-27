// Wet stock (docs/wet-weather.md, night of 7-8 Dec 2026): the outside of every coach and
// locomotive drawn by the generated ported shaders (ICF, LHB, Vande Bharat, WAP-7) darkens,
// turns glossy, carries water running down its sides and beads of rain. Presentation only.
// train_occlusion.gdshaderinc routes each shader's closing AO line through
// train_wet_visibility(), which also gets the PBR values written so far.
// Outside only: the baked sky visibility (COLOR.g, low inside the shell, under the frame
// and in the bogies) masks it, so seats, cabs and saloons never get wet.
// Glass and polished metal (roughness under ~.15) are left to the windows' own shaders.
// Reads only the camera's wetness, never a place's: no ground or land map sampler bound.
#ifndef WEATHER_GROUND_NO_MAPS
#define WEATHER_GROUND_NO_MAPS
#endif
#include "res://game/shaders/weather_wet.gdshaderinc"
// Service wear (brake dust, streaks, soot, dusty glass: docs/stock-weathering.md), drawn
// first so the rain wets the grime as it wets the paint.
#include "res://game/shaders/stock_wear.gdshaderinc"
// The vehicle's own water: film, threads, sheet and roof (23 December 2026).
#include "res://game/shaders/train_streams.gdshaderinc"

// False for a vehicle's inside finishes (game/train_material_finish.gd outside()).
uniform bool train_wet_outside = true;

// The air moving past this car (world space, m/s: the wind less its own motion), w 1 when
// set: game/weather_train_water.gd writes it for your train and the trains near the camera.
// (w is 1 when set, plus 2 on a car that carries the simulated drops of game/train_body_water.gd:
// the running drops drawn here are then left out.)
// Zero (far trains): still air, the water runs straight down.
instance uniform vec4 train_air : instance_index(14);

float train_wet_visibility(vec2 visibility, inout vec3 albedo, inout float roughness, inout float specular, inout float metallic, inout vec3 normal,
		inout vec3 emission, vec3 author_pos, vec3 author_n, vec3 view_pos, mat4 view_matrix, mat3 author_from_world, bool onboard) {
 float ao=train_sky_visibility(visibility);
 if(stock_age>0.0 && stock_part!=0 && train_wet_outside) {
  // Only what sees the sky (the baked visibility): never the saloon behind the shell.
  // The running gear sits in the bogies' shade and is worn all over.
  vec3 a0=albedo; float r0=roughness, s0=specular, m0=metallic;
  float spx=max(length(dFdx(view_pos)),length(dFdy(view_pos)));
  vec3 sp=(stock_frame*vec4(author_pos,1.0)).xyz, sn=normalize(mat3(stock_frame)*author_n);
  stock_wear_apply(albedo,roughness,specular,metallic,sp,sn,spx,onboard,train_sky.w>0.0 ? train_wash(sp.x) : vec2(0.0));
  float shown=(stock_part==1 || stock_part==5 || stock_part==6) ? stock_wear_outside(sp,sn) : 1.0;
  albedo=mix(a0,albedo,shown); roughness=mix(r0,roughness,shown); specular=mix(s0,specular,shown); metallic=mix(m0,metallic,shown);
 }
 // (weather_wetness<=0.0 with no wet train near: train_sky.w is 0 and nothing below runs.)
 if(!train_is_wet() || !train_wet_outside) return ao;
 float exposed=smoothstep(.50,.85,visibility.g);
 // (The outermost sheet of a side, seen from outside, is out in the rain whatever the bake says:
 // a Vande Bharat's side sheets were inside out and read as indoors (since turned), and part of a WAP-7's
 // side is baked as in shade. Both stood dry in a downpour, 23 December 2026.)
 bool inside_out=false;
 if(stock_part==1 && exposed<1.0) {
  float side_x=(stock_frame*vec4(author_pos,1.0)).x;
  float look_x=(mat3(stock_frame)*(author_from_world*(transpose(mat3(view_matrix))*view_pos))).x;
  float face_x=normalize(mat3(stock_frame)*author_n).x;
  if(abs(side_x)>stock_box.x-.25 && look_x*side_x<0.0 && abs(face_x)>.5) {
   exposed=1.0;
   inside_out=face_x*side_x<0.0;
  }
 }
 if(exposed<=.001) return ao;
 // (Glass and polished metal keep their own finish, but water runs down them as down the paint.)
 float body=smoothstep(.13,.24,roughness);
 // Which way is up and which way the side runs, from the world (8 December 2026: the Vande
 // Bharat's authoring frame is not z-up, so its water once ran sideways along the body).
 vec3 up_dir=normalize(author_from_world*vec3(0.0,1.0,0.0));
 vec3 vp,vn; float air_z,hl;
 float gale=length(train_air.xyz);
 vec3 air=gale>.01 ? normalize(author_from_world*train_air.xyz)*gale : vec3(0.0);
 if(stock_part!=0) {
  // The vehicle's frame (stock_wear.gd): x across, y up from the rail, z along.
  vp=(stock_frame*vec4(author_pos,1.0)).xyz; vn=normalize(mat3(stock_frame)*author_n);
  if(inside_out) vn=-vn;
  air_z=gale>.01 ? normalize(mat3(stock_frame)*air).z*gale : 0.0;
  hl=stock_box.z;
 } else {
  // A small part with no frame of its own (lamps, handles): along its surface, up from the rail.
  vec3 level=cross(up_dir,author_n);
  vec3 run_dir=dot(level,level)>.02 ? normalize(level) : normalize(author_from_world*vec3(1.0,0.0,0.0));
  float up=dot(author_n,up_dir);
  vp=vec3(1.6,dot(author_pos,up_dir),dot(author_pos,run_dir));
  vn=vec3(sqrt(max(1.0-up*up,0.0)),up,0.0);
  air_z=dot(air,run_dir); hl=99.0;
 }
 float tilt;
 float wet=train_wet_surface(albedo,roughness,specular,metallic,emission,tilt,vp,vn,view_pos,exposed,body,air_z,hl);
 float side=1.0-abs(vn.y);
 bool ends=abs(vn.z)>abs(vn.x);
 float along=ends ? vp.x : vp.z;
 float height=vp.y;
 vec3 flow=train_flow_now();
 float run=ends ? max(flow.x,flow.y) : (vn.x>0.0 ? flow.x : flow.y);
 float near=1.0-smoothstep(4.0,14.0,length(view_pos));
 // Beads of rain on the sides close by: a few millimetres each, scattered, drawn out a little
 // downwards. They belong to light rain and a standing train (a film covers them in a downpour,
 // the air strips them from about 40 km/h) and stay on for a while after the rain. Not where the
 // simulated drops are (train_air.w>1.5: game/train_body_water.gd draws its own).
 if(near>0.0) {
  vec2 cell=vec2(along*64.0,height*52.0);
  vec2 id=floor(cell);
  float r1=wet_hash(id+vec2(7.0,3.0)),r2=wet_hash(id+vec2(1.0,17.0)),r3=wet_hash(id+vec2(29.0,5.0));
  vec2 f=fract(cell)-(vec2(.25)+.5*vec2(r2,r3));
  f.y*=1.6;
  float size=mix(.03,.10,r2*r2);
  float bead=step(.66,r1)*max(0.0,1.0-dot(f,f)/size)*side*near*(1.0-smoothstep(.12,.35,length(fwidth(cell))));
  bead*=(1.0-smoothstep(11.0,25.0,gale))*mix(1.0,.35,smoothstep(.2,.8,run))*wet*(train_air.w>1.5 ? 0.0 : 1.0);
  tilt+=bead*.0012;
  roughness=mix(roughness,.03,bead);
 }
 if(wet>0.0 || run>0.0) normal=train_bump(normal,view_pos,tilt);
 // The platform lamps, signals and street lights in the wet paint (weather_reflections.gd):
 // soft sheens on the film, sharp sparks in the beads and along the threads.
 emission+=wet*wet_light_reflections(view_pos,normal,view_matrix,roughness);
 return ao;
}
