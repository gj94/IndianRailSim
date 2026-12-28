// Wet weather on surfaces (docs/wet-weather.md, night of 7-8 Dec 2026). Presentation only.
// game/weather_wet.gd writes both globals each frame from game/weather_state.gd:
//   weather_wetness  how wet surfaces are, 0 dry .. 1 soaked
//   weather_water    x standing water 0..1 (puddles), y rain rate 0..1 (ripples),
//                    zw the floating origin's x and z (metres, a multiple of 1024)
// Callers test weather_wetness > 0 first (a uniform branch), so clear weather costs nothing.
// Every pattern is in world metres plus the origin's phase: puddles stay where they are
// when the origin moves, and no 300 km coordinate ever reaches the GPU.
// weather_wetness and weather_water are declared in weather_ground.gdshaderinc (the ground water
// map: wetness, soil, standing water and rain place by place), included here.
#ifndef WEATHER_WET_INC
#define WEATHER_WET_INC
#include "res://game/shaders/weather_ground.gdshaderinc"

// Cells of `per_metre` a metre at a local (rebased) position. per_metre * 1024 must be a
// whole number, so the origin's phase is exact; the hash repeats every 4096 cells.
vec2 wet_cells(vec2 local_xz, float per_metre) {
 return local_xz*per_metre+mod(weather_water.zw*per_metre,vec2(4096.0));
}
float wet_hash(vec2 cell) {
 vec3 p=fract(vec3(mod(cell,vec2(4096.0)).xyx)*.1031);
 p+=dot(p,p.yzx+33.33);
 return fract((p.x+p.y)*p.z);
}
float wet_noise(vec2 p) {
 vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(wet_hash(i),wet_hash(i+vec2(1,0)),f.x),mix(wet_hash(i+vec2(0,1)),wet_hash(i+vec2(1)),f.x),f.y);
}

// How much darker a soaked finish is: water fills the pores and the light scatters
// inside (porosity 0: paint, metal, glazed tile .. 1: soil, laterite, raw concrete).
float wet_darkening(float porosity) { return mix(.86,.48,porosity); }

// Standing water at a level spot, 0 dry .. 1 under water; .y is the soaked shore round it.
// `gather` (about -1..1) is how readily water stands there: a platform's back edge, a
// road's verge, the cess, a pothole (+); a crown or a slope (-). `stretch` scales the
// pattern along local x (long puddles in ruts and drains: < 1). Puddles grow with
// weather_water.x: none below about .1, the low spots first, wide sheets in a storm.
//
// Since 9 Dec 2026 the amount is the ground water map's standing water AT THAT PLACE
// (weather_ground(xz).b: where a shower has passed, not the camera's), and the shape of the
// land adds to `gather` (land_gather: hollows, drains, flats +; slopes and the formation -; a
// slope steeper than about 1 in 5 holds none): puddles start in the low spots, grow outward with
// the water there, join into sheets in long heavy rain (amount over .8) and shrink back the same
// way. With a fixed level the amount is weather_water.x as before.
vec2 wet_puddle_amount(vec2 xz, float gather, vec2 stretch, float amount) {
 if(amount<=.002) return vec2(0.0);
 vec4 land=weather_land_raw(xz);
 vec2 p=xz*stretch;
 float n=wet_noise(wet_cells(p,.25))*.52+wet_noise(wet_cells(p,1.0))*.32+wet_noise(wet_cells(p,4.0))*.16;
 float slope=length(land.zw);
 float level=n+(gather+land.x*.8)*.42-smoothstep(.06,.25,slope)*.7;
 float line=puddle_line(amount);
 float soft=max(.018,fwidth(level)*1.2);
 // The water: a crisp waterline, but shallow at its edge (the ground shows through, half the
 // mirror) and deepening inward; the shore: soaked darker ground fading out over a wider band.
 float depth=smoothstep(line,line+.09,level);
 return vec2(smoothstep(line,line+soft,level)*mix(.5,1.0,depth),smoothstep(line-.16,line,level));
}
vec2 wet_puddle(vec2 xz, float gather, vec2 stretch) {
 return wet_puddle_amount(xz,gather,stretch,ground_water(xz));
}
// The pattern wet_puddle stands its water by, for a caller that needs the level itself (tide_mark).
float wet_puddle_level(vec2 xz, float gather) {
 return wet_noise(wet_cells(xz,.25))*.52+wet_noise(wet_cells(xz,1.0))*.32+wet_noise(wet_cells(xz,4.0))*.16+gather*.42;
}
// Drying: `v` part-way between, the high spots pale first and the hollows, joints and edges (`holds` 0..1) last,
// in patches of a hand to a few metres (weather_ground_patchy's are 4-30 m).
float wet_drying(vec2 xz, float v, float holds) {
 if(v<=0.0 || v>=1.0) return v;
 float n=wet_noise(wet_cells(xz,.5))*.40+wet_noise(wet_cells(xz,2.0))*.35+wet_noise(wet_cells(xz,.125))*.25;
 return smoothstep(-.10,.10,n*.8+holds*.45-mix(1.18,-.12,v));
}
// The first minute of rain on a hard or dusty surface: single drops dark on the dry finish, more of
// them, blotches joining, the last dry islands, then soaked: `film` 0..1 to wet 0..1 with about
// the same mean. Finer than a pixel it is cloudy patches that join.
float wet_first_drops(vec2 xz, float film, float footprint) {
 if(film<=.002 || film>=.8) return smoothstep(0.0,.5,film);
 // From some metres off, where the drops are finer than a pixel: the darkening gathers in cloudy patches
 // that join, some places taking the water sooner than others.
 float broad=wet_noise(wet_cells(xz,.5))*.45+wet_noise(wet_cells(xz,2.0))*.35+wet_noise(wet_cells(xz,.125))*.20;
 float shown=smoothstep(-.14,.14,broad-mix(.86,.10,smoothstep(0.0,.75,film)));
 float res=1.0-smoothstep(.010,.035,footprint);
 if(res<=0.0) return shown;
 float n=wet_noise(wet_cells(xz,8.0))*.45+wet_noise(wet_cells(xz,32.0))*.40+wet_noise(wet_cells(xz,1.0))*.15;
 float line=mix(.80,.16,smoothstep(0.0,.62,film));
 return mix(shown,smoothstep(line-.03,line+.03,n),res);
}
// The two as one, without a step when the rain begins or ends: `falling` the film while it rains, `after` once it stopped.
float wet_hard_floor(vec2 xz, float falling, float after, float holds, float rain, float footprint) {
 float raining=smoothstep(.005,.06,rain);
 float wet=0.0;
 if(raining>0.0) wet+=wet_first_drops(xz,falling,footprint)*raining;
 if(raining<1.0) wet+=wet_drying(xz,after,holds)*(1.0-raining);
 return wet;
}
// As wet_puddle with its depth: x the water (as wet_puddle), y the soaked shore, z how deep 0..1
// (0 a film at the waterline .. 1 a few centimetres: tint and hide the ground by it).
vec3 wet_puddle_depth(vec2 xz, float gather, vec2 stretch) {
 vec2 w=wet_puddle(xz,gather,stretch);
 return vec3(w,clamp((w.x-.5)*2.0,0.0,1.0));
}

// One raindrop's ring in a layer of cells: the slope at `f` (the pixel's place in `cell`).
// Each cycle the drop falls at a new place in the cell (its middle half, so a ring of up
// to `reach` cells never needs more than the 2 x 2 cells nearest the pixel), and only when
// the rain is heavy enough. A capillary ring: a few short crests running out, dying away.
vec2 wet_drop_ring(vec2 cell, vec2 f, float seed, float rain, float time, float period, float reach) {
 float h=wet_hash(cell+vec2(seed*41.0,seed*7.0));
 float t=time/(period*mix(.85,1.15,fract(h*5.37)))+h*11.0;
 float cycle=floor(t),age=t-cycle;
 vec2 key=cell+vec2(cycle*7.0+seed*17.0,cycle*3.0);
 if(wet_hash(key.yx+vec2(13.0,29.0))>rain*1.15+.08) return vec2(0.0);
 vec2 centre=vec2(.25)+.5*vec2(wet_hash(key),wet_hash(key+vec2(5.0,11.0)));
 vec2 d=f-centre;float r=max(length(d),.0001);
 float x=(r-age*reach)*34.0;
 if(abs(x)>9.0) return vec2(0.0);
 float wave=sin(x*1.7)*exp(-x*x*.18);
 return d/r*wave*(1.0-age)*(1.0-age);
}
// A drop ring layer: the 2 x 2 cells nearest the pixel, so rings cross cell borders whole.
vec2 wet_ring_layer(vec2 q, float seed, float rain, float time, float period, float reach) {
 vec2 cell=floor(q),f=fract(q);
 vec2 o=sign(f-.5);
 return wet_drop_ring(cell,f,seed,rain,time,period,reach)
  +wet_drop_ring(cell+vec2(o.x,0.0),f-vec2(o.x,0.0),seed,rain,time,period,reach)
  +wet_drop_ring(cell+vec2(0.0,o.y),f-vec2(0.0,o.y),seed,rain,time,period,reach)
  +wet_drop_ring(cell+o,f-o,seed,rain,time,period,reach);
}
// Bubbles in heavy rain (from about .7): small domes, 0.8-1.6 cm, where drops trap air;
// each floats 1-3 s, drifting a little, then is gone. Only within a few metres.
vec2 wet_bubbles(vec2 xz, float rain, float time, float footprint) {
 float heavy=smoothstep(.68,1.0,rain);
 if(heavy<=0.0) return vec2(0.0);
 float fade=1.0-smoothstep(.012,.03,footprint*6.0);
 if(fade<=0.0) return vec2(0.0);
 vec2 q=wet_cells(xz,6.0)+vec2(.37,.71);
 vec2 cell=floor(q),f=fract(q);
 float h=wet_hash(cell+vec2(77.0,19.0));
 float period=3.4;
 float t=time/period+h*13.0;
 float cycle=floor(t),age=(t-cycle)*period;
 vec2 key=cell+vec2(cycle*5.0,cycle*11.0+3.0);
 float k=wet_hash(key);
 float life=1.0+2.0*k;
 if(age>life || wet_hash(key.yx+vec2(2.0,9.0))>heavy*.75) return vec2(0.0);
 // Radius in cells (6 a metre): 0.8 .. 1.6 cm; grows from the drop in a tenth of a second.
 float radius=(.008+.008*fract(k*7.7))*6.0*smoothstep(0.0,.12,age);
 vec2 centre=vec2(.15)+.7*vec2(fract(k*3.1),fract(k*5.3))+(vec2(fract(k*9.1),fract(k*2.9))-.5)*.05*age;
 vec2 d=f-centre;float r2=dot(d,d);
 if(r2>=radius*radius) return vec2(0.0);
 // A dome: steep at its rim (limited, it is a few pixels wide), level on top.
 vec2 s=d*inversesqrt(max(radius*radius-r2,radius*radius*.04));
 return s*fade*.6;
}

// Raindrop rings on standing water: the slope (world x, z) to tilt the water's normal by.
// Two staggered layers of cells (3 and 4 a metre), one drop per cell per cycle, each at
// its own place and moment; more cells carry drops as the rain gets heavier (about 45 drops
// a square metre a second at most). Faded out before the rings get thinner than a pixel
// (beyond about 15-20 m the water keeps only roughness). Within about 7 m two finer layers
// (5 and 7 a metre) bring heavy rain to 150-250 drops a square metre a second (real heavy
// rain), and above .7 bubbles float on the water. Rings 5-13 cm across their life of
// 0.35-0.6 s.
// `footprint`: length(fwidth(xz)), a pixel's size in metres, taken by the caller before any
// branch (derivatives in divergent flow are undefined).
// The rain at a place for a caller's `rain` (the camera's weather_water.y, maybe scaled): the
// ground water map's rain there, in the same proportion (9 Dec 2026: rings only where it rains).
float wet_rain_here(vec2 xz, float rain) {
 if(weather_ground_frame.z<=0.0 || rain<=.002) return rain;
 float cam=weather_water.y;
 return weather_ground(xz).a*(cam>.002 ? clamp(rain/cam,0.0,2.0) : 1.0);
}
// As wet_ripples_at, `rain` already the rain at that place.
vec2 wet_ripples_local(vec2 xz, float rain, float time, float footprint) {
 vec2 slope=vec2(0.0);
 if(rain<=.002) return slope;
 for(int layer=0;layer<2;layer++){
  float per_metre=layer==0?3.0:4.0;
  float fade=1.0-smoothstep(.05,.16,footprint*per_metre);
  if(fade<=0.0) return slope;
  vec2 q=wet_cells(xz,per_metre)+(layer==0?vec2(0.0):vec2(.5,.31));
  slope+=wet_ring_layer(q,float(layer),rain,time,mix(1.10,.55,rain),.40)*fade*.34;
 }
 for(int layer=0;layer<2;layer++){
  float per_metre=layer==0?5.0:7.0;
  float fade=1.0-smoothstep(.045,.11,footprint*per_metre);
  if(fade<=0.0) return slope;
  vec2 q=wet_cells(xz,per_metre)+(layer==0?vec2(.21,.67):vec2(.83,.13));
  slope+=wet_ring_layer(q,float(layer+2),rain,time,mix(.60,.38,rain),.42)*fade*.26;
 }
 return slope+wet_bubbles(xz,rain,time,footprint);
}
vec2 wet_ripples_at(vec2 xz, float rain, float time, float footprint) {
 return wet_ripples_local(xz,wet_rain_here(xz,rain),time,footprint);
}
vec2 wet_ripples(vec2 xz, float rain, float time) {
 return wet_ripples_at(xz,rain,time,length(fwidth(xz)));
}

// Splash craters on open water: each drop's first tenth of a second, the crater and its
// low crown (2.5 cm), which tilt the surface steeply enough to catch the bright sky (or the
// dark bank) where the rings are already too fine to see. Cells of 8 a metre, about 120
// drops a square metre a second in a storm; kept while a crater is at least a pixel.
vec2 wet_splash_craters(vec2 xz, float rain, float time, float footprint) {
 float fade=1.0-smoothstep(.12,.40,footprint*8.0);
 if(fade<=0.0) return vec2(0.0);
 vec2 q=wet_cells(xz,8.0)+vec2(.57,.09);
 vec2 cell=floor(q),f=fract(q);
 float h=wet_hash(cell+vec2(23.0,61.0));
 float t=time/.5+h*17.0;
 float cycle=floor(t),age=(t-cycle)*.5;
 if(age>.13) return vec2(0.0);
 vec2 key=cell+vec2(cycle*13.0,cycle*5.0+7.0);
 if(wet_hash(key)>rain) return vec2(0.0);
 vec2 centre=vec2(.25)+.5*vec2(wet_hash(key.yx+vec2(3.0,1.0)),wet_hash(key+vec2(9.0,4.0)));
 // Grows to its full size (a fifth of a cell) and settles: a pit with a raised lip.
 float radius=.20*smoothstep(0.0,.04,age)+.0001;
 vec2 d=f-centre;float r=length(d);
 if(r>=radius) return vec2(0.0);
 float x=r/radius;
 return d/max(r,.0001)*sin(x*6.2832)*(1.0-age/.13)*fade*.8;
}

// Rain on open water (backwaters, ponds, flooded paddy). xy: the slope to tilt the normal
// by (wet_ripples near the eye, splash craters further out); z: the roughness the water
// takes on; w: how much the splashes' spray pales it (0..1, wet_rain_pale()). Where the
// rings are finer than a pixel the surface reads as it does in a real downpour: a matte
// grey dimpled sheet that keeps no sharp image of the banks, in proportion to the rain,
// with slow patches where squalls drive the rain harder. Close by, the rings themselves
// break the reflections and the water stays nearly as glossy as before.
vec4 wet_rain_on_water(vec2 xz, float rain, float time) {
 float footprint=length(fwidth(xz));
 rain=wet_rain_here(xz,rain);
 if(rain<=.002) return vec4(0.0);
 float unresolved=smoothstep(.05,.16,footprint*3.0);
 float squall=wet_noise(wet_cells(xz,.03125)+vec2(time*.021,time*.008))*.6+wet_noise(wet_cells(xz,.125)+vec2(time*.06,-time*.03))*.4;
 float rate=clamp(rain*mix(.80,1.20,squall),0.0,1.0);
 float rough=mix(.08,.30,sqrt(rate))*mix(.45,1.0,unresolved);
 vec2 slope=unresolved<1.0 ? wet_ripples_local(xz,rain,time,footprint)*(1.0-unresolved*.5) : vec2(0.0);
 slope+=wet_splash_craters(xz,rate,time,footprint);
 return vec4(slope,rough,rate*rate*mix(.35,1.0,unresolved));
}
// Spray and broken water from countless splashes pale the surface towards the grey of the
// rain (a level, not marks): a soaked pond in a downpour reads nearly as light as the sky.
vec3 wet_rain_pale(vec3 albedo, float amount) { return mix(albedo,vec3(.068,.073,.064),amount*.30); }
// How much the rain has broken a water surface's sharp reflections (0 glassy .. 1 matte),
// for shaders that draw part of their reflection themselves (the banks in a backwater).
float wet_rain_matte(float rain) { return smoothstep(.05,.9,rain); }

// The splash haze over hard ground in a downpour: the drops burst on stone and asphalt into a layer
// of fine spray a hand's breadth deep. Seen from above it is nothing; along the ground, towards the
// far end of a platform, the eye looks through metres of it and the floor goes pale. The optical
// depth of such a layer is its thickness over the cosine of the view, so the surface itself can draw
// it: no particles, nothing for temporal anti-aliasing to wipe out, and it can only lie where a
// hard-ground shader calls it (never on rails, sleepers or ballast). Returns its cover 0..1; mix the
// surface towards WET_HAZE_ALBEDO, fully rough, by it. It drifts and boils in patches.
const vec3 WET_HAZE_ALBEDO = vec3(.62,.65,.67);
float wet_splash_haze(vec2 xz, float rain, float view_cosine, float time) {
 float hard=smoothstep(.42,1.0,rain);
 if(hard<=0.0) return 0.0;
 float puffs=wet_noise(wet_cells(xz,.35)+vec2(time*.55,time*.21))*wet_noise(wet_cells(xz,.9)-vec2(time*.7,-time*.45))*2.2;
 return 1.0-exp(-.024*hard*mix(.45,1.55,clamp(puffs,0.0,1.0))/max(view_cosine,.035));
}

// A horizontal water surface's normal in view space, tilted by ripple slopes.
vec3 wet_water_normal(vec2 slope, mat4 view_matrix) {
 return normalize((view_matrix*vec4(-slope.x,1.0,-slope.y,0.0)).xyz);
}

// A normal map applied to a view-space normal, as the renderer will (for the reflections
// below, which are worked out before it applies NORMAL_MAP).
vec3 wet_mapped_normal(vec3 n, vec3 tangent, vec3 binormal, vec3 map, float depth) {
 vec2 xy=(map.xy*2.0-1.0)*depth;
 return normalize(n+tangent*xy.x+binormal*xy.y);
}

// The lamps, lit signal lenses and train lamps near the camera (game/weather_reflections.gd),
// most of them without a light of their own, reflected in a wet surface: row 0 of
// weather_lights is each one's position (world, rebased; w = its radius, 0 ends the list),
// row 1 its radiance; row 2 x is how dark the night is (0 day .. 1). A GGX lobe over the source's disc, so a puddle shows a sharp image,
// wet asphalt the long streaks of a night street and ballast a scatter of glints; the
// streaks stretch towards the eye at grazing angles by themselves. Added as emission.
global uniform sampler2D weather_lights : filter_nearest, repeat_disable, hint_default_black;
const int WET_LIGHTS = 16;
float wet_night() { return texelFetch(weather_lights,ivec2(0,2),0).r; }
// Puddles at night: the blurred bounce light (SDFGI) and fog-lit sky a renderer gives a
// mirror read as a grey film on black water. Damp the ambient they reflect, so they stay
// dark and the lamps (wet_light_reflections) show in them.
// What stands beside a wet floor (game/weather_standing.gd: people, the sides of trains), in the way of a mirrored
// ray from `at` (scene position, metres): 1 nothing, down to the share of the sky's light it sends back itself.
// `spread`: how fast the image blurs with the distance (metres a metre: .02 still water, .15 wet tar).
float wet_standing(vec3 at, vec3 ray, float spread) {
 float flat_=max(length(ray.xz),.001);
 vec2 h=ray.xz/flat_;
 float rise=ray.y/flat_;
 float seen=1.0;
 for(int i=0;i<WET_LIGHTS;i++) {
  vec4 p=texelFetch(weather_lights,ivec2(i,5),0);
  if(p.w<=0.0) break;
  vec2 d=p.xz-at.xz;
  float t=dot(d,h);
  if(t<=0.0 || abs(p.y-at.y)>1.0) continue;
  float off=abs(d.x*h.y-d.y*h.x);
  float blur=.03+spread*t;
  if(off>p.w+blur) continue;
  vec4 q=texelFetch(weather_lights,ivec2(i,6),0);
  float y=at.y+rise*t;
  seen=min(seen,mix(1.0,q.y,(1.0-smoothstep(p.w-blur,p.w+blur,off))*(1.0-smoothstep(q.x-.12-blur,q.x+blur,y))));
 }
 for(int i=0;i<WET_LIGHTS;i++) {
  vec4 q=texelFetch(weather_lights,ivec2(i,8),0);
  if(q.w<=0.0) break;
  vec4 e=texelFetch(weather_lights,ivec2(i,7),0);
  vec2 along=e.zw-e.xy,d=e.xy-at.xz;
  float turn=h.x*along.y-h.y*along.x;
  if(abs(turn)<.0001) continue;
  float t=(d.x*along.y-d.y*along.x)/turn;
  float s=(d.x*h.y-d.y*h.x)/turn;
  if(t<=0.0) continue;
  float blur=.05+spread*t;
  float inside=min(s,1.0-s)*length(along);
  if(inside<-blur) continue;
  float y=at.y+rise*t;
  seen=min(seen,mix(1.0,q.z,smoothstep(-blur,blur,inside)*smoothstep(q.x-blur,q.x+blur,y)*(1.0-smoothstep(q.y-blur,q.y+blur,y))));
 }
 return seen;
}
// SPECULAR for a mirror that is to send back only this share of what the renderer would: it takes the sky's
// reflection down with SPECULAR (under about .35), and hardly with AO by day.
float wet_mirror_specular(float specular, float share) {
 return min(specular,mix(.354*sqrt(clamp(share,0.0,1.0)),.5,smoothstep(.8,1.0,share)));
}
float wet_puddle_ambient(float water) { return 1.0-water*.65*wet_night(); }
vec3 wet_light_reflections(vec3 view_pos, vec3 view_normal, mat4 view_matrix, float roughness) {
 vec3 v=normalize(-view_pos);
 float nv=max(dot(view_normal,v),.03);
 float a=max(roughness*roughness,.0016);
 float a2=a*a;
 vec3 sum=vec3(0.0);
 for(int i=0;i<WET_LIGHTS;i++){
  vec4 p=texelFetch(weather_lights,ivec2(i,0),0);
  if(p.w<=0.0) break;
  vec3 l=(view_matrix*vec4(p.xyz,1.0)).xyz-view_pos;
  float d2=max(dot(l,l),.25);
  l*=inversesqrt(d2);
  if(dot(view_normal,l)<=0.0) continue;
  vec3 h=normalize(l+v);
  float nh=max(dot(view_normal,h),0.0);
  float k=nh*nh*(a2-1.0)+1.0;
  float lobe=a2/(PI*k*k);
  float fresnel=.02+.98*pow(1.0-max(dot(h,v),0.0),5.0);
  float disc=PI*p.w*p.w/d2;
  sum+=texelFetch(weather_lights,ivec2(i,1),0).rgb*min(lobe*disc/(4.0*nv),1.0)*fresnel;
 }
 return sum;
}
#endif
