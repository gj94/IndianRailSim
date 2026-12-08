shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D grass_albedo : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_albedo : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
#include "weather_wet.gdshaderinc"
varying vec3 world_pos;
// Integer lattice hash: bit-identical for shared cell corners at any
// coordinate size (sin-based hashes lose precision far from the origin).
// game/kerala_scenery.gd ports hash/noise/parcel exactly, so 3D rice tufts and
// bund palms stand on the same plots and bunds this shader draws.
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + .5)) + ivec2(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h) * (1.0 / 4294967295.0);
}
float noise(vec2 p){
 vec2 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
// Kerala padasekharam: long plots between earth bunds that bend with the old
// field lines, not a ruled 64 x 96 m board. A gentle domain warp (about 5 m)
// bends every bund; each plot is split once at a seeded place.
const vec2 PLOT=vec2(44.0,92.0);
vec2 warped(vec2 p){
 return p+vec2(noise(p*.0109)-.5,noise(p*.0127+vec2(31.0,17.0))-.5)*11.0;
}
// x: distance to the nearest bund (m), y: plot seed, z: main bund (wider)
// weight, w: crop stage (a whole polder is sown together; neighbouring plots
// share a stage, offset a little plot by plot).
vec4 parcel(vec2 p){
 vec2 w=warped(p);
 vec2 cell=floor(w/PLOT);vec2 q=w-cell*PLOT;
 float split=mix(.3,.7,hash(cell+vec2(5.0,9.0)));
 float sub=step(split*PLOT.y,q.y);
 float edge=min(min(q.x,PLOT.x-q.x),min(q.y,PLOT.y-q.y));
 if(hash(cell+vec2(11.0,3.0))>.35) edge=min(edge,abs(q.y-split*PLOT.y));
 else sub=0.0;
 // Every third column line is a main bund, a footpath with palms.
 float main_bund=step(2.5,mod(cell.x,3.0))*step(PLOT.x-q.x,4.0)+step(mod(cell.x,3.0),.5)*step(q.x,4.0);
 float seed=hash(cell*vec2(2.0,1.0)+vec2(sub,0.0));
 float stage=fract(noise((cell+.5)*PLOT*.0021)*1.6+seed*.22);
 return vec4(edge,seed,main_bund,stage);
}
global uniform vec4 weather_wind; // the wind over the crop, below: x, z m/s, gust, phase
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1)).xyz;}
void fragment(){
 // Absolute route UVs survive rebasing and cross 512 m streaming boundaries.
 vec2 p=UV*3.5;
 vec4 plot=parcel(p);
 float edge=plot.x;float seed=plot.y;float stage=plot.w;
 float dist=distance(world_pos,CAMERA_POSITION_WORLD);
 float near_rows=1.0-smoothstep(60.0,260.0,dist);
 float axis=mix(p.x,p.y,step(.5,fract(seed*7.31)));
 float phase=axis*14.0;
 float row_aa=1.0-smoothstep(.8,3.14,fwidth(phase));
 float rows=.5+.5*sin(phase);
 float texture_grass=texture(grass_albedo,p/1.2).g;
 // Lodging, thin patches and wind-combed streaks break each plot's colour.
 float patch=noise(p*.19)*.55+noise(p*.63)*.25+noise(p*.043+vec2(seed*40.0))*.20;
 float streak=noise(vec2(dot(p,vec2(.8,.6))*.09,dot(p,vec2(-.6,.8))*.6));
 vec3 soil=texture(soil_albedo,p/3.5).rgb;
 float soil_grain=dot(soil,vec3(.299,.587,.114));
 vec3 mud=vec3(.085,.075,.050)*mix(.75,1.2,soil_grain*2.0);
 vec3 crop;float rough=.90;float spec=.12;
 float flood=0.0;
 if(stage<.07){
  // Flooded and just transplanted: dark muddy water, seedlings in rows near by.
  vec3 water=mix(vec3(.034,.038,.024),vec3(.052,.050,.030),patch);
  float shoots=smoothstep(.80,.96,rows)*near_rows*row_aa;
  crop=mix(water,vec3(.07,.12,.03),shoots*.7+.18);
  rough=mix(.30,.70,shoots);spec=.18;
  flood=1.0-shoots;
 } else if(stage<.42){
  crop=mix(vec3(.038,.090,.018),vec3(.080,.150,.032),patch*.6+texture_grass*.4);
 } else if(stage<.70){
  crop=mix(vec3(.030,.072,.016),vec3(.064,.120,.026),patch*.6+texture_grass*.4);
 } else if(stage<.90){
  // Ripening: green-gold, never a flat yellow.
  float ripe=smoothstep(.70,.88,stage);
  vec3 green=mix(vec3(.060,.095,.022),vec3(.10,.13,.035),patch);
  vec3 gold=mix(vec3(.15,.135,.045),vec3(.21,.17,.065),patch*.6+texture_grass*.4);
  crop=mix(green,gold,ripe*mix(.6,1.0,patch));
 } else {
  // Harvested: straw stubble over cracked grey-brown soil, a little regrowth.
  vec3 stubble=mix(vec3(.17,.14,.075),vec3(.24,.20,.11),texture_grass);
  crop=mix(mud*1.3,stubble,smoothstep(.35,.65,patch));
  crop=mix(crop,vec3(.07,.11,.03),smoothstep(.65,.85,noise(p*.37))*.35);
 }
 crop*=mix(.86,1.10,streak*.5+patch*.5);
 crop*=mix(.93,1.05,rows*near_rows*row_aa+.5*(1.0-near_rows*row_aa));
 // --- Wind over the standing crop (docs/weather.md, "Wind in the vegetation") ---
 // Gusts comb the rice and show its paler leaf backs: soft bright bands about 10 m
 // apart run downwind in patches, at most +-5% at 10 m/s, nothing in a breeze.
 float wind_speed=length(weather_wind.xy);
 if(wind_speed>.5 && stage>=.07 && stage<.90){
  vec2 down=weather_wind.xy/wind_speed;
  float along=dot(p,down);float across=dot(p,vec2(-down.y,down.x));
  float ph=weather_wind.w; // tenths of the phase only: it wraps at 1000 turns
  float band=sin(along*.6-ph*1.5+noise(vec2(across*.08,along*.02))*4.0);
  float swell=.5+.5*sin(along*.09-ph*.2+2.0*sin(across*.07));
  crop*=1.0+.05*min(wind_speed*.1,1.2)*(.6+.4*weather_wind.z)*(1.0-smoothstep(150.0,450.0,dist))*band*swell;
 }
 // --- end of the wind over the crop ---
 // Bunds: a grassed crown with wet earth flanks. Main bunds are wider footpaths.
 float width=mix(.55,1.6,plot.z)+(noise(p*.31)-.5)*.35;
 float crown=1.0-smoothstep(width*.45,width*.8,edge);
 float flank=(1.0-smoothstep(width*.8,width*1.35,edge))*(1.0-crown);
 vec3 bund_grass=texture(grass_albedo,p/1.6).rgb*vec3(.30,.40,.20)*mix(.8,1.15,noise(p*.9));
 vec3 bund_soil=mix(soil*vec3(.30,.26,.20),vec3(soil_grain*.22),.5);
 vec3 bund=mix(bund_grass,bund_soil,smoothstep(.62,.85,noise(p*.23+vec2(3.0)))*mix(.55,.85,plot.z));
 // Farm edge: the land-cover tint (COLOR.rgb, blurred over 8 m cells) moves
 // away from the farmland tint near other land, and the plot gives way to a
 // grass verge along an uneven line, not a staircase of 8 m cells.
 float margin=smoothstep(.030,.046,distance(COLOR.rgb,vec3(.36,.58,.20))+(noise(p*.09)-.5)*.060+(noise(p*.41)-.5)*.018);
 vec3 verge=texture(grass_albedo,p).rgb*COLOR.rgb*.72;
 verge=mix(verge,vec3(dot(verge,vec3(.299,.587,.114))),.24);
 vec3 albedo=mix(crop,mix(crop,mud,.6),flank);
 albedo=mix(albedo,bund,crown);
 albedo=mix(albedo,verge,margin);
 ALBEDO=albedo;
 ROUGHNESS=mix(mix(rough,.95,max(crown,flank)),.94,margin);
 SPECULAR=mix(mix(spec,.15,max(crown,flank)),.15,margin);
 // Rain on a flooded plot (docs/wet-weather.md): rings near the eye, a matte grey dimpled
 // sheet further off. Outside the crop-stage branches (it differentiates); only in the wet.
 if(weather_wetness>0.0 && weather_water.y>0.0){
  vec4 rain=wet_rain_on_water(world_pos.xz,weather_water.y,TIME);
  float open=flood*(1.0-max(crown,flank))*(1.0-margin);
  NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(-rain.x,0.0,-rain.y,0.0)).xyz*open);
  ROUGHNESS=mix(ROUGHNESS,max(ROUGHNESS,rain.z),open);
  ALBEDO=mix(ALBEDO,wet_rain_pale(ALBEDO,rain.w),open);
  SPECULAR=mix(SPECULAR,.45,open*wet_rain_matte(weather_water.y));
 }
}
