// THE GROUND WATER MAP (9 Dec 2026, docs/wet-weather.md "The ground water map"). Presentation only.
// game/weather_ground.gd keeps, on a worker, how wet the land is place by place from the rain that
// fell there (the weather field's showers crossing the map), and writes these globals:
//
//   vec4 weather_ground(vec2 scene_xz)    the four values at a place (scene = rebased coordinates,
//                                          world_position.xz / the vertex's world xz):
//     .r  surface film 0..1    a minute or two of rain wets it; dries in a quarter of an hour
//                               (slower on soaked soil and where water stands, slower at night)
//     .g  soil saturation 0..1 soaks in over tens of minutes of rain; lasts hours (darker soil,
//                               mud, fields that hold water, ground that stays dark after the film)
//     .b  standing water 0..1  the supply of water to stand or run: the rain that cannot soak in,
//                               over about an hour, less drainage. A short sharp shower about .2,
//                               an hour of steady rain about .6, three hours of downpour about .95;
//                               an hour after the steady hour about .2. Feed it to wet_puddle's
//                               amount, to drains, runoff, flooding.
//     .a  rain now 0..1        at that place (rings, splashes, sheeting water: in proportion)
//   Outside the near map (about 8 km) it comes from the far map (about 65 km), outside that from
//   weather_ground_here (the values at the camera); with a fixed weather level every place has
//   weather_ground_here, which is (weather_wetness, soil, puddles, rain) as R119 showed them.
//
//   float weather_ground_any()   0 when nothing anywhere in view is wet or rained on: test it
//                                 first (a uniform branch) so clear weather costs nothing:
//                                 if(weather_ground_any()>0.0){ vec4 g=weather_ground(xz); ... }
//   float ground_wetness(vec2 scene_xz, float gather)
//                                 drop-in for weather_wetness at a place: the film, or the soaked
//                                 soil under it (.6 of saturation), drying in world-stable patches
//                                 (hollows and `gather` > 0 last; 0..1).
//   float ground_wetness_lit(vec2 scene_xz, float gather, vec3 world_normal)
//                                 as ground_wetness, drying sun-side first (weather_sun below)
//   float weather_sunlit(vec3 world_normal)  direct sun on a face 0..1 (weather_sun.w x cosine)
//   vec4 weather_sun              xyz unit direction towards the sun (world, y up), w the direct
//                                 sun at the camera 0..1 (0 at night and under a storm); for
//                                 drying, steam off hot wet surfaces, the rainbow
//   float ground_water(vec2 scene_xz)   drop-in for weather_water.x at a place (.b)
//   float ground_rain(vec2 scene_xz)    drop-in for weather_water.y at a place (.a)
//   float weather_ground_patchy(vec2 scene_xz, float v, float gather)
//                                 a value part-way between dry and wet, broken into world-stable
//                                 patches of 4-30 m (0 and 1 unchanged); for drying and first drops.
//
// THE SHAPE OF THE LAND (topology, from the terrain as drawn: game/weather_ground_land.gd; a
// near map of 2 km at 8 m with the railway's earthworks, a far one of 16 km at 64 m; neutral 0
// beyond, and until the first maps are in):
//   vec4 weather_land(vec2 scene_xz)  x gather -1..1 (+ hollows at 16 m-1.3 km, flats, valley
//                                      floors, a cutting's side drains, an embankment's toe, under
//                                      bridges: water stands; - crowns, slopes, the formation: it
//                                      runs off), y slope 0..1 (tan, 1 = 45 degrees or more),
//                                      zw downhill direction (unit, scene x z; 0 on the level)
//   vec4 weather_land_raw(vec2 scene_xz) one sample: x gather, y flow, zw downhill x slope
//   float land_gather(vec2 scene_xz)   -1..1
//   float land_slope(vec2 scene_xz)    0..1
//   vec2  land_flow_dir(vec2 scene_xz) unit downhill (0 on the level)
//   float land_flow(vec2 scene_xz)     0..1: how much land drains through (log area 200 m^2 ..
//                                      1 km^2): rills on slopes, gullies, streams in spate. Running
//                                      water = flow x slope x weather_ground().b.
//   Per-surface `gather` in each shader stays the fine detail on top: add land_gather to it.
//   Each call is one or two texture samples; call weather_land_raw once and reuse it.
//
// Including: this file declares weather_wetness and weather_water too (game/shaders/
// weather_wet.gdshaderinc includes it), so include one or both, and do not declare those two
// globals yourself.
#ifndef WEATHER_GROUND_INC
#define WEATHER_GROUND_INC
global uniform float weather_wetness;
global uniform vec4 weather_water;
// The near and far maps (RGBA as above) in one atlas (near 128 x 128 at x 0, far 64 x 64 at x 128:
// one sampler, so a material binds one texture for both), their frames (x, z: the map's centre in
// scene coordinates; z: 1 / its size in metres, 0 when there is no map; w: 1 when anything is wet
// or rained on anywhere, 0 dry everywhere), and the values at the camera.
// A shader that never reads a place's values (a train's, which takes the camera's) defines
// WEATHER_GROUND_NO_MAPS before including this: no sampler is declared and every place has the
// camera's values (weather_ground_here), the land neutral.
#ifndef WEATHER_GROUND_NO_MAPS
global uniform sampler2D weather_ground_atlas : filter_linear, repeat_disable, hint_default_black;
global uniform sampler2D weather_land_atlas : filter_linear, repeat_disable, hint_default_black;
// One tile of an atlas at `uv` (0..1 over the tile), clamped half a texel inside it so the
// bilinear filter never reads the neighbouring tile.
vec4 wg_tile(sampler2D atlas, vec2 atlas_size, float x0, float n, vec2 uv) {
 vec2 p=clamp(uv*n,vec2(.5),vec2(n-.5))+vec2(x0,0.0);
 return textureLod(atlas,p/atlas_size,0.0);
}
#endif
global uniform vec4 weather_ground_frame;
global uniform vec4 weather_ground_far_frame;
global uniform vec4 weather_ground_here;
// The sun (game/weather_ground.gd): xyz the unit direction towards it (world, y up), w the direct
// sun at the camera 0..1 (its height and the cloud: 0 at night and under a storm, 1 in the open
// at midday). The map's film already dries faster in sun and slower under cloud.
global uniform vec4 weather_sun;
// The graphics preset for the weather's dear parts: 0 Performance, .5 Balanced, 1 High, 1.5 Epic
// (game/weather_ground.gd, from the options' mesh detail). `if(weather_detail>=1.0)` for High and up.
global uniform float weather_detail;

float weather_ground_any() { return max(weather_ground_frame.w, step(.0001, weather_wetness)); }

// One level of the map at a place: `inside` 1 well within it, falling to 0 over its outer 8 %.
#ifndef WEATHER_GROUND_NO_MAPS
vec4 weather_ground_level_far(vec2 xz, out float inside) {
 vec2 uv=(xz-weather_ground_far_frame.xy)*weather_ground_far_frame.z+.5;
 vec2 e=min(uv,1.0-uv);
 inside=weather_ground_far_frame.z>0.0 ? smoothstep(0.0,.08,min(e.x,e.y)) : 0.0;
 return wg_tile(weather_ground_atlas,vec2(192.0,128.0),128.0,64.0,uv);
}
vec4 weather_ground_level_near(vec2 xz, out float inside) {
 vec2 uv=(xz-weather_ground_frame.xy)*weather_ground_frame.z+.5;
 vec2 e=min(uv,1.0-uv);
 inside=weather_ground_frame.z>0.0 ? smoothstep(0.0,.08,min(e.x,e.y)) : 0.0;
 return wg_tile(weather_ground_atlas,vec2(192.0,128.0),0.0,128.0,uv);
}
#endif

vec4 weather_ground(vec2 xz) {
#ifdef WEATHER_GROUND_NO_MAPS
 return weather_ground_here;
#else
 float inside;
 vec4 near=weather_ground_level_near(xz,inside);
 if(inside>=1.0) return near; // well inside the near map (most pixels): one sample
 float far_in;
 vec4 far=weather_ground_level_far(xz,far_in);
 return mix(mix(weather_ground_here,far,far_in),near,inside);
#endif
}

// World-stable value noise for the patches (cells of `per_metre` a metre; per_metre * 1024 must be
// a whole number so the floating origin's phase, weather_water.zw, is exact).
float wg_hash(vec2 cell) {
 vec3 p=fract(vec3(mod(cell,vec2(4096.0)).xyx)*.1031);
 p+=dot(p,p.yzx+33.33);
 return fract((p.x+p.y)*p.z);
}
float wg_noise(vec2 local_xz, float per_metre) {
 vec2 p=local_xz*per_metre+mod(weather_water.zw*per_metre,vec2(4096.0));
 vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(wg_hash(i),wg_hash(i+vec2(1,0)),f.x),mix(wg_hash(i+vec2(0,1)),wg_hash(i+vec2(1)),f.x),f.y);
}

float weather_ground_patchy(vec2 xz, float v, float gather) {
 if(v<=0.0 || v>=1.0) return v;
 float n=wg_noise(xz,.03125)*.55+wg_noise(xz,.125)*.30+wg_noise(xz,.25)*.15;
 float mid=4.0*v*(1.0-v);
 return clamp(v+((n-.5)*1.1+gather*.35)*mid,0.0,1.0);
}

// The shape of the land: game/weather_ground_land.gd's near map (256 x 8 m: the terrain as drawn,
// with the railway's earthworks) and far map (256 x 64 m, the DEM). Stored r .5 + .5 gather,
// g flow, ba .5 + .5 (downhill direction x sqrt(slope)).
// (In weather_land_atlas, declared above: near 256 x 256 at x 0, far 256 x 256 at x 256.)
global uniform vec4 weather_land_frame;
global uniform vec4 weather_land_far_frame;
// Raw: x gather -1..1, y flow 0..1, zw downhill direction times slope (tan, at most 1). Neutral
// (0) where no map reaches.
vec4 weather_land_raw(vec2 xz) {
#ifdef WEATHER_GROUND_NO_MAPS
 return vec4(0.0);
#else
 vec4 v=vec4(.5,0.0,.5,.5);
 float inside=0.0;
 vec4 near=v;
 if(weather_land_frame.z>0.0){
  vec2 uv=(xz-weather_land_frame.xy)*weather_land_frame.z+.5;
  vec2 e=min(uv,1.0-uv);
  inside=smoothstep(0.0,.1,min(e.x,e.y));
  near=wg_tile(weather_land_atlas,vec2(512.0,256.0),0.0,256.0,uv);
 }
 if(inside<1.0 && weather_land_far_frame.z>0.0){
  vec2 uv=(xz-weather_land_far_frame.xy)*weather_land_far_frame.z+.5;
  vec2 e=min(uv,1.0-uv);
  v=mix(v,wg_tile(weather_land_atlas,vec2(512.0,256.0),256.0,256.0,uv),smoothstep(0.0,.06,min(e.x,e.y)));
 }
 v=mix(v,near,inside);
 vec2 d=v.ba*2.0-1.0; // direction x sqrt(slope)
 return vec4(v.r*2.0-1.0,v.g,d*length(d));
#endif
}
vec4 weather_land(vec2 xz) {
 vec4 r=weather_land_raw(xz);
 float s=length(r.zw);
 return vec4(r.x,s,s>.001 ? r.zw/s : vec2(0.0));
}
float land_gather(vec2 xz) { return weather_land_raw(xz).x; }
float land_slope(vec2 xz) { return length(weather_land_raw(xz).zw); }
vec2 land_flow_dir(vec2 xz) { return weather_land(xz).zw; }
float land_flow(vec2 xz) { return weather_land_raw(xz).y; }

float ground_wetness(vec2 xz, float gather) {
 vec4 g=weather_ground(xz);
 return weather_ground_patchy(xz,max(g.r,g.g*.6),gather+land_gather(xz));
}
// How much direct sun a face takes (0..1): weather_sun.w x the cosine to the sun.
float weather_sunlit(vec3 face_normal) { return weather_sun.w*max(dot(face_normal,weather_sun.xyz),0.0); }
// ground_wetness drying sun-side first: once the rain has stopped there, a face in full sun is
// drier by up to half its film (shaded and north faces keep theirs); soaked soil keeps its share.
// (As a power of the film: a full film stays full as the last drops fall and a thin one goes sooner. As a
// plain share, half the film vanished in the sun within the last seconds of the rain; `data` saw it.)
float ground_wetness_lit(vec2 xz, float gather, vec3 face_normal) {
 vec4 g=weather_ground(xz);
 float dry=.5*weather_sunlit(face_normal)*(1.0-smoothstep(0.0,.05,g.a));
 return weather_ground_patchy(xz,max(pow(g.r,1.0+2.0*dry),g.g*.6*(1.0-.5*dry)),gather+land_gather(xz)-dry*.6);
}
// THE STAGES (23 Dec 2026, docs/wet-weather.md "Stages"): what a player tells apart as rain goes on
// is how much of the ground is under water, so the amount to stand (.b) maps to coverage here, once,
// for every surface. A puddle pattern's `level` is value noise in octaves (mean .5, deviation about
// .13) plus the place's own readiness; water stands where it passes this line:
//   .b .07 (2 min of heavy rain) .89   nothing yet but in drains
//   .b .17 (5 min)   .80               first small puddles
//   .b .30 (10 min)  .71               one spot in ten
//   .b .52 (20 min)  .58               a quarter of level ground, puddles joining
//   .b .78 (40 min)  .45               more than half: sheets
//   .b .91 (90 min)  .40               all but the crowns
// (Till then the line was 1.12 - .62 sqrt(b): nothing stood on level ground before forty minutes,
// so two minutes and ninety of heavy rain could not be told apart.)
float puddle_line(float amount) { return mix(1.02,.36,pow(clamp(amount,0.0,1.0),.62)); }
// How far the film has become a sheet of water, 0 (the first minutes: soaked, dark, dull) .. 1
// (a quarter of an hour of heavy rain on: glossy all over).
float film_sheet(vec4 g) { return smoothstep(.03,.34,g.b)*smoothstep(.1,.6,g.r); }
// Tar and stone take in next to nothing: a steady light rain closes to a film on them, and lies in their
// hollows, long before the ground beside them stops drinking. Both go with the film, within the quarter hour;
// a drizzle's film never closes. For hard floors, in place of film_sheet(g) and g.b.
float hard_film(vec4 g) { return max(film_sheet(g),.60*smoothstep(.55,.85,g.r)*smoothstep(.02,.20,g.g)); }
float hard_water(vec4 g) { return max(g.b,.16*smoothstep(.60,.85,g.r)*smoothstep(.05,.35,g.g)); }
// The runs on a wall that long rain has soaked: they outlast the film by an hour or two (0..1, the darkening).
float wall_held(vec4 g, float runs) { return runs*smoothstep(.15,.75,g.g)*.85; }
// The mark long rain leaves while its water goes down, at a puddle pattern's `level`: x the silt
// where water stood and stands no more, y the tide lines (the highest, and the fainter ones each
// pause left inside it). The soaked soil (.g, which outlasts the water by hours) remembers how high
// it stood. Nothing while it rains: rain rinses it.
vec2 tide_mark(float level, vec4 g) {
 float peak=min(g.g*1.05,1.0);
 // (Light rain soaks the soil and leaves no water to speak of, so no mark either: only while some of
 // the water is still about, two to three hours after an hour of heavy rain.)
 float gone=smoothstep(.04,.22,peak-g.b)*(1.0-smoothstep(0.0,.06,g.a))*smoothstep(.02,.08,g.b);
 if(gone<=0.0) return vec2(0.0);
 float was=puddle_line(peak),now=puddle_line(g.b);
 float silt=smoothstep(was-.004,was+.03,level)*(1.0-smoothstep(now-.05,now,level));
 float d=(level-was)/.012;
 float step_=fract((level-was)/.055)-.5;
 float lines=exp(-d*d)+.18*silt*exp(-step_*step_*90.0);
 return vec2(silt,clamp(lines,0.0,1.0))*gone;
}
float ground_water(vec2 xz) { return weather_ground(xz).b; }
float ground_rain(vec2 xz) { return weather_ground(xz).a; }
#endif
