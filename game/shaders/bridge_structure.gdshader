shader_type spatial;
render_mode diffuse_burley;
#include "res://game/shaders/weather_wet.gdshaderinc"
// The railway's bridges (game/rail_bridge_mass.gd, docs/rail-bridges.md): stone, painted steel and concrete
// in one material, so that a bridge is one draw call. The mesh says:
//   COLOR.rgb  the tint; COLOR.a the finish: 0 stone, .14 earth (then COLOR.r is how dry the country is), .5 painted steel, 1 concrete
//   UV         metres along the face, and up it (the stone's courses lie level)
//   UV2.x      metres below the edge the rain runs from
//   UV2.y      metres over the foot; 1000 more where the foot stands in water (then over the water's level)
uniform sampler2D concrete_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 scene_xz;
varying float level;

void vertex() {
 scene_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
 level=(MODEL_NORMAL_MATRIX*NORMAL).y;
}
void fragment() {
 float stone=1.0-smoothstep(.2,.3,COLOR.a);
 float steel=smoothstep(.2,.3,COLOR.a)*(1.0-smoothstep(.7,.8,COLOR.a));
 float top=smoothstep(.5,.9,level), side=1.0-smoothstep(.25,.7,abs(level)), under=smoothstep(.5,.9,-level);
 vec2 dx=dFdx(UV),dy=dFdy(UV);
 vec3 tone,map;
 // (both photographs are dark, the stone's nearly black: their grain on the brightness such work has in the sun)
 if(stone>.5){tone=min(textureGrad(stone_albedo,UV/2.4,dx/2.4,dy/2.4).rgb/vec3(.0482,.0273,.0130),vec3(2.2));tone=mix(vec3(dot(tone,vec3(.4,.4,.2))),tone,.35)*vec3(.235,.205,.165);map=textureGrad(stone_normal,UV/2.4,dx/2.4,dy/2.4).rgb;}
 else{tone=textureGrad(concrete_albedo,UV*.5,dx*.5,dy*.5).rgb/vec3(.1441,.1248,.0976);tone=mix(vec3(dot(tone,vec3(.4,.4,.2))),tone,.6)*vec3(.315,.300,.268);map=textureGrad(concrete_normal,UV*.5,dx*.5,dy*.5).rgb;}
 vec3 paint=COLOR.rgb;
 float blotch=wet_noise(UV*.31+7.0)*.6+wet_noise(UV*1.3)*.4;
 float run=wet_noise(vec2(UV.x*2.3,UV.y*.16))*.55+wet_noise(vec2(UV.x*7.0,UV.y*.35))*.45;
 float below=UV2.x;
 vec3 colour;
 float rough,metal=0.0;
 if(steel>.5){
  // Aluminium paint gone dull, soot under the deck, rust where water stands and runs.
  colour=paint*mix(.80,1.06,blotch);
  float rust=smoothstep(.60,.78,run+.10*exp(-below*2.0))*side*.55+smoothstep(.66,.8,blotch)*max(top*.6,under*.3);
  colour=mix(colour,vec3(.20,.085,.040),rust);
  rough=mix(.55,.85,rust);metal=.30*(1.0-rust);
  map=vec3(.5,.5,1.0);
 }else{
  colour=tone*paint*mix(.78,1.08,blotch);
  // The monsoon: black-green algae run down from every edge that drips, thinning on the way, and a grey film.
  float runs=smoothstep(.44,.70,run)*exp(-below*mix(.55,.22,run))*side;
  float lip=exp(-below*5.0)*side*.55;
  colour=mix(colour,tone*vec3(.23,.235,.20),clamp(max(runs*.75,lip*.8),0.0,.8));
  // Moss and dust on ledges; the underside is dry and pale but for soot.
  colour=mix(colour,vec3(.115,.120,.062)*mix(.8,1.4,tone.g*3.0),top*smoothstep(.45,.75,blotch)*.6);
  colour=mix(colour,colour*vec3(.74,.72,.70),under);
  rough=.93;
 }
 float earth=step(.1,COLOR.a)*step(COLOR.a,.18);
 if(earth>.5){
  // The bank beside the bridge, as the land round it (geographic_ground.gdshaderinc): laterite where it washes, weeds between.
  // (the grain is a photograph's: made noise shows its square cells at the eye's height)
  float broad=wet_noise(scene_xz*.23+3.0);
  float fine=clamp(textureGrad(concrete_albedo,UV*.27+.4,dx*.27,dy*.27).g/.1248-.5,0.0,1.0),grain=clamp(textureGrad(concrete_albedo,UV.yx*.83,dx.yx*.83,dy.yx*.83).g/.1248*.6,0.0,1.4);
  vec3 soil=mix(vec3(.160,.085,.046),vec3(.225,.110,.050),broad)*mix(.75,1.2,grain);
  // (a second grain, small and strong: grass has dark gaps, and without them the bank shone beside the land)
  float blades=clamp(textureGrad(stone_albedo,scene_xz*.9,dFdx(scene_xz)*.9,dFdy(scene_xz)*.9).g/.0273*.5,0.0,1.3);
  vec3 weeds=mix(vec3(.062,.098,.024),vec3(.165,.130,.066),COLOR.r)*mix(.45,1.25,grain*.35+fine*.25+blades*.4);
  colour=mix(soil,weeds,smoothstep(.40,.56,broad*.45+fine*.55+.10-COLOR.r*.14));
  rough=.97;map=vec3(.5,.5,1.0);
 }
 // The foot: laterite splashed up from the ground, or the river's own marks.
 float foot=UV2.y;
 if(foot>500.0){
  float over=foot-1000.0+(wet_noise(vec2(UV.x*1.7,3.0))-.5)*.22;
  float dark=1.0-smoothstep(.25,.75,over);
  float tide=smoothstep(.35,.7,over)*(1.0-smoothstep(.85,1.35,over));
  colour=mix(colour,colour*1.25+vec3(.05,.047,.040),tide*.55*(1.0-steel));
  colour=mix(colour,vec3(.030,.034,.024)*(.7+tone.g*2.0),dark*.85);
  rough=mix(rough,.42,dark);
 }else{
  float low=1.0-smoothstep(.1,.9+blotch*.8,foot);
  colour=mix(colour,colour*vec3(.72,.50,.36)+vec3(.030,.012,.004),low*side*.6*(1.0-steel));
 }
 ALBEDO=colour;
 NORMAL_MAP=map;
 NORMAL_MAP_DEPTH=mix(.35,.9,stone)*(1.0-earth);
 ROUGHNESS=rough;METALLIC=metal;SPECULAR=mix(.22,.5,steel);
 if(weather_ground_any()>0.0){
  // Rain runs from the edges down in uneven streams; what lies under a deck stays dry the longest.
  vec4 gw=weather_ground(scene_xz);
  float porosity=mix(mix(.65,.60,stone),.1,steel);
  float reached=mix(smoothstep(mix(.62,.28,gw.g),mix(.80,.58,gw.g),run),1.0,top)*(1.0-under*.85);
  float soaked=weather_ground_patchy(scene_xz,max(gw.r,gw.g*.5),0.0)*reached;
  ALBEDO*=mix(1.0,wet_darkening(porosity),soaked);
  ROUGHNESS=mix(ROUGHNESS,mix(.38,.16,max(top,steel)),soaked);
  float stream=smoothstep(.35,.8,gw.a)*side*soaked;
  if(stream>0.0){
   float sheet=smoothstep(.45,.75,wet_noise(vec2(UV.x*6.0,UV.y*1.5+TIME*1.6))*.6+wet_noise(vec2(UV.x*17.0,UV.y*3.0+TIME*2.7))*.4)*stream;
   ROUGHNESS=mix(ROUGHNESS,.06,sheet);ALBEDO*=1.0-sheet*.15;
  }
  SPECULAR=mix(SPECULAR,.5,soaked);
 }
}
