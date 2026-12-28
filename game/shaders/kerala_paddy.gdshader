shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D grass_albedo : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_albedo : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
#include "res://game/shaders/weather_wet.gdshaderinc"
#include "res://game/shaders/land_wet.gdshaderinc"
#include "res://game/shaders/paddy_crop.gdshaderinc"
uniform sampler2D macro_noise : filter_linear,repeat_enable;
#include "res://game/shaders/carpet.gdshaderinc"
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
#define WORLD_MOTION_HAS_WIND
#include "res://game/shaders/world_motion.gdshaderinc" // agent motion (docs/world-motion.md): nothing unless the material opts in
void vertex(){world_pos=(MODEL_MATRIX*vec4(VERTEX,1)).xyz;}
void fragment(){
 // Absolute route UVs survive rebasing and cross 512 m streaming boundaries.
 vec2 p=UV*3.5;
 float footprint=length(fwidth(world_pos.xz));
 vec2 dx_xz=dFdx(world_pos.xz),dy_xz=dFdy(world_pos.xz);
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
 } else if(stage<.90){
  crop=paddy_crop(stage,patch,texture_grass);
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
 // The wind's fronts crossing the field, paler where the crop is bent over (the same fronts
 // that bend the rice drawn beside the line; agent motion, docs/world-motion.md).
 if(world_motion>0.0 && stage>=.07 && stage<.90) crop*=1.0+.065*min(wm_wave_bend(world_pos),1.3)*(1.0-smoothstep(220.0,420.0,dist));
 // --- end of the wind over the crop ---
 // Bunds: a grassed crown with wet earth flanks. Main bunds are wider footpaths.
 float width=mix(.55,1.6,plot.z)+(noise(p*.31)-.5)*.35;
 float crown=1.0-smoothstep(width*.45,width*.8,edge);
 float flank=(1.0-smoothstep(width*.8,width*1.35,edge))*(1.0-crown);
 vec3 bund_soil=mix(soil*vec3(.30,.26,.20),vec3(soil_grain*.22),.5);
 // Farm edge: the land-cover tint (COLOR.rgb, blurred over 8 m cells) moves
 // away from the farmland tint near other land, and the plot gives way to a
 // grass verge along an uneven line, not a staircase of 8 m cells.
 float margin=smoothstep(.030,.046,distance(COLOR.rgb,vec3(.36,.58,.20))+(noise(p*.09)-.5)*.060+(noise(p*.41)-.5)*.018);
 // What grows on the bunds and round the field is what grows everywhere (carpet.gdshaderinc): grass, with
 // creepers in it.
 vec3 grown=vec3(0.0);
 if(crown+margin>0.0){
  vec2 xz=world_pos.xz;vec2 unused;
  float broad=carpet_broad(macro_noise,xz),patches=carpet_patches(macro_noise,xz);
  float detail=textureLod(macro_noise,xz/9.481481,0.0).r,fine=textureLod(macro_noise,xz/3.2+vec2(.61,.07),0.0).r;
  vec4 g=carpet_growth(xz,dx_xz,dy_xz,mix(.18,.52,smoothstep(.35,.6,patches)),unused);
  grown=g.rgb*carpet_tone(broad,patches,carpet_age(macro_noise,xz))*carpet_clump(fine,detail)*mix(.80,1.06,smoothstep(0.0,.8,g.a));
 }
 vec3 bund=mix(grown,bund_soil,smoothstep(.62,.85,noise(p*.23+vec2(3.0)))*mix(.55,.85,plot.z));
 vec3 albedo=mix(crop,mix(crop,mud,.6),flank);
 albedo=mix(albedo,bund,crown);
 albedo=mix(albedo,grown,margin);
 ALBEDO=albedo;
 ROUGHNESS=mix(mix(rough,.95,max(crown,flank)),.94,margin);
 SPECULAR=mix(mix(spec,.15,max(crown,flank)),.15,margin);
 // The fields in the monsoon (docs/wet-weather.md "The land in the rain"): the water in the
 // bunded plots rises with the standing-water supply at the place over an hour of heavy rain,
 // showing first in the low spots and between the rows, then over the stubble and the bund
 // flanks, the verges standing in water; the crop and bunds darken and shine; rain rings on
 // all of it near by, a matte grey dimpled sheet further off.
 if(weather_ground_any()>0.0){
  vec4 gw=land_water(world_pos.xz);
  float wet=gw.x;
  // The bunded plots hold the water: the level follows the standing water and, for hours
  // after, the soaked soil (a kole field stays a sheet of water long after the rain).
  // Each bunded plot its own: its floor a little higher or lower (its seed and the land's
  // gather), so some plots are full, some only glistening mud, on the same afternoon.
  // Most plots lie low and hold their water for hours (bunded paddy does); only a minority of
  // higher plots shows mud within the hour.
  float lift_seed=fract(seed*13.73);
  float plot_lift=(lift_seed*lift_seed*lift_seed-.12)*.6-land_gather(world_pos.xz)*.15;
  // A bunded plot catches all its rain and its banks' runoff: the low corners show water
  // within minutes of heavy rain, the plots fill through the peak (the full sheet by about
  // half an hour), and hold it for hours on the soaked soil.
  float level=clamp(max(gw.z*2.2,gw.y*.75)-.05-plot_lift,0.0,1.0);
  float low=noise(p*.11+vec2(seed*9.0))*.6+noise(p*.37)*.4;
  float rows_near=rows*near_rows*row_aa+.5*(1.0-near_rows*row_aa);
  float water=flood;
  // As the level rises the plot fills from its low spots and the plots join into sheets
  // mirroring the sky, the crop standing out of it in rows near by and as a green haze far off.
  // Each plot has a low side (fixed by its seed): the water appears there first, spreads
  // along the rows and joins into a sheet; it falls back the same way.
  vec2 wq=warped(p);
  vec2 in_plot=(wq-floor(wq/PLOT)*PLOT)/PLOT-.5;
  float tilt=dot(in_plot,vec2(cos(seed*6.2832),sin(seed*6.2832)));
  float sheet=smoothstep(.22,.62,level+tilt*.45+(low-.5)*.25);
  // The plants: hills along each row (about 20 cm apart, gaps where hills failed), not
  // continuous rows (they ruled the flooded field like corduroy); a haze far off.
  float along_row=mix(p.y,p.x,step(.5,fract(seed*7.31)));
  // Hand-planted hills standing out of the water: scattered clumps (one in each 30 cm cell
  // at its own place and size, some missing), not a pegboard grid; only where a clump is
  // more than a few pixels; beyond, the plants are a haze on the water.
  vec2 hq=p*3.3;
  vec2 hc=floor(hq);
  float hh=hash(hc+vec2(seed*97.0,3.0));
  vec2 hoff=vec2(hash(hc+vec2(11.0,seed*31.0)),hash(hc+vec2(seed*17.0,23.0)))*.6+.2;
  // Only within a few metres (beyond, a lattice of clumps read as a printed dot pattern on the
  // water); thinned out and jittered over two cell sizes so no grid shows even close by.
  float hill_aa=(1.0-smoothstep(.12,.35,length(fwidth(hq))))*(1.0-smoothstep(4.0,9.0,dist));
  // A clump is ragged (leaves splaying out), not a disc.
  vec2 hd=fract(hq)-hoff;
  float ragged=noise(hq*5.0+vec2(seed*9.0))-.5;
  float hills=step(.55,hh)*step(.35,hash(floor(p*1.4)+vec2(seed*41.0,7.0)))*(1.0-smoothstep(.06+.08*hh,.16+.10*hh,length(hd)*(1.0+ragged*.9)));
  float plant_near=hill_aa;
  float row_wander=1.0;
  float plants_near=hills*hill_aa;
  if(stage<.07){
   water=max(water,smoothstep(.0,.5,level)*(1.0-smoothstep(.80,.96,rows)*near_rows*row_aa*(1.0-level*.6)));
  } else if(stage<.90){
   // Seedlings show the water between every row first; a ripening crop hides more of it.
   float hide=smoothstep(.07,.75,stage);
   float gap=mix(1.0-rows_near,low,.45+.35*hide);
   float line=mix(1.10,mix(.30,.62,hide),level);
   // Rows of plants out of the water near by, broken (gaps, missing hills) so they do not
   // stripe the sheet; a green haze over it far off.
   float tuft=plants_near*mix(.75,.40,level)+(1.0-hill_aa)*mix(.35,.12,level)*smoothstep(.2,.8,noise(p*.4+vec2(seed*7.0)));
   water=max(water,max(smoothstep(line,line+.08,gap),sheet*(1.0-tuft))*mix(1.0,.6,smoothstep(.42,.85,stage)));
  } else {
   // Stubble: the plot becomes a sheet of water with the straw standing out of it.
   float line=mix(1.15,.10,level);
   water=max(water,max(smoothstep(line,line+.10,low),sheet)*(1.0-smoothstep(.55,.85,texture_grass)*.35));
  }
  water*=1.0-crown;
  // Mud and plants show at the plot's margins, where the floor rises to the bund.
  // Ragged: grass and mud tongues along the bund, water lapping between them.
  water*=smoothstep(.2,1.5,edge+(noise(p*1.1)-.5)*1.2+(noise(p*3.7+vec2(seed*5.0))-.5)*.9-(1.0-level)*1.2);
  // The bund flanks go under from half full; the verges stand in water when it is high.
  water=max(water,flank*smoothstep(.45,.85,level+(noise(p*.8)-.5)*.2));
  float verge_water=margin*smoothstep(.75,.80,low*.6+noise(p*.9)*.4+level*.45-.15)*step(.55,level);
  water=max(water*(1.0-margin),verge_water);
  // Wet crop and bunds: darker, glossier; bund paths to mud.
  float bunds=max(crown,flank);
  ALBEDO*=mix(1.0,mix(.80,.62,bunds),wet);
  ROUGHNESS=mix(ROUGHNESS,mix(.45,.28,bunds),wet);
  SPECULAR=mix(SPECULAR,.42,wet);
  // A plot not yet under water: glistening soaked mud between the plants.
  float mud_gloss=(1.0-water)*(1.0-bunds)*(1.0-margin)*smoothstep(.05,.35,level)*wet;
  ALBEDO*=mix(1.0,.8,mud_gloss);
  ROUGHNESS=mix(ROUGHNESS,.22,mud_gloss*(1.0-plants_near));
  if(water>0.0){
   // Clear and dark where it stands still (the silt settles), browner where it is fresh.
   vec3 murky=mix(vec3(.026,.030,.020),vec3(.060,.048,.030),smoothstep(.5,1.0,gw.z)*gw.a)*mix(.85,1.1,patch);
   // Muddier along the bunds, where the water laps the earth.
   murky=mix(murky,vec3(.095,.072,.045),(1.0-smoothstep(.6,3.5,edge))*.6);
   float fresh=water-flood*(1.0-max(crown,flank))*(1.0-margin); // newly risen water (the flooded stage keeps its own colour)
   ALBEDO=mix(ALBEDO,murky,clamp(fresh,0.0,1.0));
   ROUGHNESS=mix(ROUGHNESS,.04,water);
   SPECULAR=mix(SPECULAR,.42,water);
   AO=min(AO,wet_puddle_ambient(water));
  }
  // The wind's ripples on the open water: short wavelets running downwind in gusty patches.
  float wind_speed2=length(weather_wind.xy);
  if(wind_speed2>.5 && water>0.0 && dist<300.0){
   vec2 down2=weather_wind.xy/wind_speed2;
   float along2=dot(p,down2);
   float patchy=smoothstep(.3,.8,noise(vec2(along2*.05-weather_wind.w*.3,dot(p,vec2(-down2.y,down2.x))*.05)));
   float wave=cos(along2*5.0-weather_wind.w*6.0+noise(p*.5)*4.0);
   vec2 ws=down2*wave*min(wind_speed2*.012,.12)*(.4+.6*patchy)*water*(1.0-smoothstep(150.0,300.0,dist));
   NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(-ws.x,0.0,-ws.y,0.0)).xyz);
  }
  if(gw.w>0.0 && water>0.0){
   vec4 rain=wet_rain_on_water(world_pos.xz,gw.w,TIME);
   NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(-rain.x,0.0,-rain.y,0.0)).xyz*water);
   ROUGHNESS=mix(ROUGHNESS,max(ROUGHNESS,rain.z),water);
   ALBEDO=mix(ALBEDO,wet_rain_pale(ALBEDO,rain.w),water);
   SPECULAR=mix(SPECULAR,.45,water*wet_rain_matte(gw.w));
  }
  if(dist<400.0) EMISSION=max(wet,water)*wet_light_reflections(VERTEX,NORMAL,VIEW_MATRIX,ROUGHNESS);
 }
}
