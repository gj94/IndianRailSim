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

// Bump from a height field by screen derivatives (any space; p is the view position).
vec3 train_wet_bump(vec3 n, vec3 p, float h, float strength) {
 vec3 px=dFdx(p), py=dFdy(p);
 vec3 r1=cross(py,n), r2=cross(n,px); float det=dot(px,r1);
 vec3 grad=sign(det)*(dFdx(h)*r1+dFdy(h)*r2);
 return normalize(abs(det)*n-strength*grad+vec3(1e-20));
}

// False for a vehicle's inside finishes (game/train_material_finish.gd outside()).
uniform bool train_wet_outside = true;

// The air moving past this car (world space, m/s: the wind less its own motion), w 1 when
// set: game/weather_train_water.gd writes it for your train and the trains near the camera.
// (w is 1 when set, plus 2 on a car that carries the simulated drops of game/train_body_water.gd:
// the running drops drawn here are then left out.)
// Zero (far trains): still air, the water runs straight down.
instance uniform vec4 train_air : instance_index(14);

// Running water on a body side (game/train_water_model.gd holds the same sums): `along` the
// side and `height` up it in metres, `air` the air along the side (m/s), `rain` the rain rate.
// x: the threads' pattern 0..1 (ridges of water high), y: how much of the side runs with water.
// The air drags the film back as it runs down: 15 degrees from the vertical at 60 km/h, 45 at
// 130. Light rain leaves scattered thin rivulets, a downpour a film with ridges.
vec2 train_water_flow(float along, float height, float air, float rain) {
 float slant=sign(air)*min(pow(abs(air)/36.0,1.7),2.5);
 float run=along+slant*height;
 float threads=wet_noise(vec2(run*9.0,height*.9+TIME*.35))*.6+wet_noise(vec2(run*23.0,height*2.1+TIME*.8))*.4;
 float cover=clamp(.12+.88*smoothstep(.1,.85,rain),0.0,1.0);
 return vec2(threads,cover);
}

// Drops running down a side (8 December 2026, the user: "It should be water droplets moving down
// as water streams if anything", and of a storm: "there's still no water running over the body
// of the train or pax windows"). The side is divided into lanes 3 cm wide; down some of them
// (more, the harder it rains) a drop runs: a round head a few millimetres across with the thin
// wet line it leaves above it, each lane at its own speed and wandering a little as it goes.
// `run` along the side and `height` up it, metres; `px` the size of a pixel there, metres.
// x: the head (0..1, a dome), y: its trail (0..1).
vec2 train_water_drops(float run, float height, float rain, float px) {
 const float LANE=.03;
 vec2 best=vec2(0.0);
 for(int k=-1;k<=1;k++) {
  float lane=floor(run/LANE)+float(k);
  float r=wet_hash(vec2(lane,3.7)),r2=wet_hash(vec2(lane,11.3)),r3=wet_hash(vec2(lane,29.1));
  if(r>.08+.62*rain) continue;
  // One drop every metre and a half to four metres of the lane, at 20-70 cm a second.
  float every=mix(1.5,4.0,r2);
  float speed=mix(.2,.7,r3)*(.6+.8*rain);
  float p=fract((height+TIME*speed)/every+r2*7.0)*every; // metres above the drop's head
  float cx=(lane+.5+.32*sin(height*5.0+r*40.0)+.12*sin(height*17.0+r2*31.0))*LANE;
  float d=abs(run-cx);
  float head_r=mix(.0035,.0065,r3);
  // (Never drawn thinner than a pixel and a half: from a few metres off a drop is a glint.)
  float shown=max(head_r,px*1.5);
  float q=length(vec2(d,(p-head_r)*.8))/shown;
  float head=max(0.0,1.0-q*q)*sqrt(head_r/shown);
  float trail=(1.0-smoothstep(.3,1.0,d/max(head_r*.45,px)))*exp(-p/mix(.25,.7,rain))*step(head_r,p)*min(1.0,head_r*.45/px);
  best=max(best,vec2(head,trail));
 }
 return best;
}

float train_wet_visibility(vec2 visibility, inout vec3 albedo, inout float roughness, inout float specular, inout float metallic, inout vec3 normal,
		inout vec3 emission, vec3 author_pos, vec3 author_n, vec3 view_pos, mat4 view_matrix, mat3 author_from_world, bool onboard) {
 float ao=train_sky_visibility(visibility);
 if(stock_age>0.0 && stock_part!=0 && train_wet_outside) {
  // Only what sees the sky (the baked visibility): never the saloon behind the shell.
  // The running gear sits in the bogies' shade and is worn all over.
  vec3 a0=albedo; float r0=roughness, s0=specular, m0=metallic;
  float spx=max(length(dFdx(view_pos)),length(dFdy(view_pos)));
  vec3 sp=(stock_frame*vec4(author_pos,1.0)).xyz, sn=normalize(mat3(stock_frame)*author_n);
  stock_wear_apply(albedo,roughness,specular,metallic,sp,sn,spx,onboard);
  float shown=(stock_part==1 || stock_part==5 || stock_part==6) ? stock_wear_outside(sp,sn) : 1.0;
  albedo=mix(a0,albedo,shown); roughness=mix(r0,roughness,shown); specular=mix(s0,specular,shown); metallic=mix(m0,metallic,shown);
 }
 if(weather_wetness<=0.0 || !train_wet_outside) return ao;
 float exposed=smoothstep(.50,.85,visibility.g);
 // (Glass and polished metal keep their own finish, but water runs down them as down the paint.)
 float wet_all=weather_wetness*exposed;
 if(wet_all<=.001) return ao;
 float body=smoothstep(.13,.24,roughness);
 float wet=wet_all*body;
 // Which way is up and which way the side runs, from the world (8 December 2026: the Vande
 // Bharat's authoring frame is not z-up as this assumed, so its water ran sideways along the
 // body, "moving under the paint layer horizontally"). Up is the world's up in the authoring
 // frame; the side's run is the level direction lying in the surface.
 vec3 up_dir=normalize(author_from_world*vec3(0.0,1.0,0.0));
 float up=dot(author_n,up_dir);
 vec3 level=cross(up_dir,author_n);
 vec3 run_dir=dot(level,level)>.02 ? normalize(level) : normalize(author_from_world*vec3(1.0,0.0,0.0));
 float along=dot(author_pos,run_dir);
 float height=dot(author_pos,up_dir);
 float near=1.0-smoothstep(4.0,14.0,length(view_pos));
 // The air in the authoring frame, and its part along this side.
 float gale=length(train_air.xyz);
 vec3 air=gale>.01 ? normalize(author_from_world*train_air.xyz)*gale : vec3(0.0);
 float air_along=dot(air,run_dir);
 float rain=weather_water.y;
 // Water running down the sides in threads, sheeting on the roof; the threads move. How
 // much of a side runs follows the rain: a few thin rivulets in light rain (the paint
 // between them wet but still), all of it under a ridged film in a downpour.
 vec2 flow=train_water_flow(along,height,air_along,rain);
 float threads=flow.x;
 float side=1.0-abs(up);
 float ridge=smoothstep(mix(.66,.44,flow.y),mix(.84,.72,flow.y),threads);
 float film=mix(1.0,mix(mix(.30,.62,flow.y),1.0,ridge),side*smoothstep(-.3,.2,-up)+side*.4);
 film=clamp(film,0.0,1.0)*(up<-.5 ? .25 : 1.0);
 // Soaked paint: darker and deeper in colour; a grimy roof darkens most.
 float lum=dot(albedo,vec3(.299,.587,.114));
 albedo=mix(albedo,mix(vec3(lum),albedo,1.18),wet*.8);
 albedo*=mix(1.0,mix(.80,.62,smoothstep(.3,.9,up)*step(.6,roughness)),wet);
 // Clear water over paint (8 December 2026, the user: "water running over the body of train should
 // be transparent just like ... the windshield. Now it looks like the paint is flowing"). The
 // film is an even gloss that does not move; nothing that moves touches the paint's colour or
 // its sheen in bands. What runs is the drops below: clear, seen by the light they catch.
 roughness=mix(roughness,.10,wet);
 specular=mix(specular,.55,wet);
 // Beads of rain on the sides close by: a few millimetres each, scattered (a jittered
 // cell of 15 mm, a third of them filled, each its own size), drawn out a little
 // downwards as they creep; the threads standing proud of the paint.
 vec2 cell=vec2(along*64.0,height*52.0);
 vec2 id=floor(cell);
 float r1=wet_hash(id+vec2(7.0,3.0)),r2=wet_hash(id+vec2(1.0,17.0)),r3=wet_hash(id+vec2(29.0,5.0));
 vec2 f=fract(cell)-(vec2(.25)+.5*vec2(r2,r3));
 f.y*=1.6;
 float size=mix(.03,.10,r2*r2);
 float bead=step(.66,r1)*max(0.0,1.0-dot(f,f)/size)*side*near*(1.0-smoothstep(.12,.35,length(fwidth(cell))));
 // Beads belong to light rain and a standing train: a film covers them in a downpour, and
 // the air strips them from about 40 km/h, all gone by 90.
 bead*=(1.0-smoothstep(11.0,25.0,gale))*mix(1.0,.35,flow.y);
 // The ridges stand a millimetre or two proud and are a shade deeper in colour (more water
 // over the paint): under a flat overcast sky that is all that shows them (7 Dec 2026: with
 // a third of this the running water could not be seen in a picture).
 // (8 December 2026: at .0016-.0032 with the paint darkened 8 % the ridges read, close up at
 // night, as creases pressed into the body, "this weird texture on the VB body". Half that and
 // almost no darkening: water over paint, seen by its sheen.)
 float h=bead*.0012;
 // The running drops, on paint and glass alike, within about 40 m.
 float slant=sign(air_along)*min(pow(abs(air_along)/36.0,1.7),2.5);
 float px=max(length(dFdx(view_pos)),length(dFdy(view_pos)));
 float steep=side*smoothstep(-.2,.3,-up+.3);
 vec2 drops=train_water_drops(along+slant*height,height,rain,px)*steep*(1.0-smoothstep(25.0,45.0,length(view_pos)))*smoothstep(.05,.3,rain)*(train_air.w>1.5 ? 0.0 : 1.0);
 h=h*body+drops.x*.0045+drops.y*.0012;
 normal=train_wet_bump(normal,view_pos,h,wet_all*mix(.4,1.0,near));
 roughness=mix(roughness,.03,max(bead*wet,drops.x*wet_all));
 // The platform lamps, signals and street lights in the wet paint (weather_reflections.gd):
 // soft sheens on the film, sharp sparks in the beads.
 emission+=wet*wet_light_reflections(view_pos,normal,view_matrix,roughness);
 return ao;
}
