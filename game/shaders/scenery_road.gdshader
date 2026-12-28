shader_type spatial;
global uniform float extreme_detail;
uniform vec3 extreme_route_origin = vec3(0.0);
uniform sampler2D surface_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(.65,.66,.63);
uniform float metres = 12.0;
uniform bool road_surface = true;
uniform bool paving = false;
uniform bool loose_surface = false;
uniform vec3 route_origin = vec3(0.0);
#include "res://game/shaders/extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
#define PASSING_WASH
#include "res://game/shaders/weather_passing.gdshaderinc"
varying vec3 world_pos;
varying vec3 extreme_local_position_m;
void vertex() {
 extreme_local_position_m=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 world_pos=(MODEL_MATRIX*vec4(VERTEX,1)).xyz+route_origin; }
void fragment() {
 vec2 p=road_surface ? UV : world_pos.xz;
 vec3 base=texture(surface_albedo,p/metres).rgb;
 float variation=.92+.08*sin(p.x*.081+p.y*.062)*sin(p.y*.19);
 float edge=min(UV2.x,1.0-UV2.x);
 float dust=road_surface ? (1.0-smoothstep(.02,.15,edge))*.23 : .0;
 ALBEDO=mix(base*tint*variation,vec3(.22,.17,.105),dust);
 if(paving) {
  // Brick bond with derivative filtering; bounded phase preserves the pattern
  // across tile rebases even at the far end of this 300 km route.
  vec2 cells=extreme_periodic_position(extreme_local_position_m.xz,extreme_route_origin.xz,vec2(2.5,5.0));
  cells.x+=mod(floor(cells.y),2.0)*.5;
  vec2 edge_m=min(fract(cells),1.0-fract(cells))/vec2(2.5,5.0);
  float aa=max(max(fwidth(extreme_local_position_m.x),fwidth(extreme_local_position_m.z)),.0001);
  float joint=(1.0-smoothstep(.002-aa,.006+aa,min(edge_m.x,edge_m.y)))*extreme_detail_filter(cells);
  ALBEDO*=mix(1.0,mix(.87,1.08,extreme_hash(floor(cells))),extreme_detail_filter(cells));
  ALBEDO*=1.0-joint*.60;
 }
 if(loose_surface) {
  // Worn central tread and softer dusty margins, without adding vertices.
  ALBEDO*=mix(.81,1.04,smoothstep(.0,.25,edge));
  // Kerala lane edges: trodden red-brown laterite, dulled by dust, with grass
  // creeping in. Not a painted orange strip.
  float trodden=sin(p.x*.37+sin(p.y*.23)*2.0)*sin(p.y*.41+sin(p.x*.19)*2.0)*.5+.5;
  float creep=smoothstep(.58,.82,sin(p.x*1.3+p.y*.7)*sin(p.y*1.1-p.x*.5)*.5+.5+(trodden-.5)*.5);
  vec3 earth=mix(ALBEDO,vec3(dot(ALBEDO,vec3(.299,.587,.114))),.55)*mix(.70,.92,trodden);
  ALBEDO=mix(earth,vec3(.10,.12,.06)*mix(.8,1.2,base.g*2.0),creep*.30);
 }
 NORMAL_MAP=texture(surface_normal,p/metres).rgb;
 NORMAL_MAP_DEPTH=.45;
 ROUGHNESS=max(.74,texture(surface_rough,p/metres).r);
 SPECULAR=.16;
 if(extreme_detail>0.0) {
  float strength=clamp(extreme_detail,0.0,1.0);
  // R39 road UVs are absolute metre coordinates; UV2 owns the dust mask.
  // Preserve that base finish while using local coordinates for fine detail.
  // Fine cells use rebased positions plus a bounded phase, not absolute p:
  // at the route's far end a 300 km float cannot represent a 3 cm aggregate.
  vec3 aggregate=extreme_noise_gradient(extreme_periodic_position(
   extreme_local_position_m.xz,extreme_route_origin.xz,vec2(12.0)));
  vec3 fines=extreme_noise_gradient(extreme_periodic_position(
   extreme_local_position_m.xz,extreme_route_origin.xz,vec2(31.0))+vec2(7.7,3.1));
  float grain=(aggregate.x-.5)*.12+(fines.x-.5)*.055;
  ALBEDO*=1.0+grain*strength*(1.0-dust);
  vec3 bump=texture(surface_normal,p/metres).rgb*2.0-1.0;
  bump.xy*=mix(.45,.62,strength);
  bump.xy-=(aggregate.yz*.085+fines.yz*.035)*strength;
  // The imported normal is world-projected too, rather than rotating with
  // each road segment's tangent frame. No geometry or road markings change.
  vec3 detailed_normal=extreme_mapped_normal(NORMAL,VERTEX,extreme_local_position_m.xz/metres,normalize(bump));
  NORMAL=mix(NORMAL,detailed_normal,strength);
  NORMAL_MAP=mix(NORMAL_MAP,vec3(.5,.5,1.0),strength);
  float dry_rough=clamp(ROUGHNESS+(aggregate.x-.5)*.12
   +(fines.x-.5)*.055+dust*.12,.76,.98);
  ROUGHNESS=mix(ROUGHNESS,dry_rough,strength);
 }
 if(weather_ground_any()>0.0) {
  // Monsoon (docs/wet-weather.md "Roads"), place by place from the ground water map: the film
  // comes with the rain falling here and dries in patches; water stands along the edges, in
  // the wheel ruts and potholes of a village lane and in a forecourt's dips as the supply of
  // standing water grows; in heavy rain it runs along the edges and every drop bounces off the
  // film; low spots pond right across in long heavy rain.
  vec2 xz=extreme_local_position_m.xz;
  float footprint=length(fwidth(xz));
  vec4 g=weather_ground(xz);
  float loose=loose_surface ? 1.0 : 0.0;
  float verge=road_surface ? 1.0-smoothstep(.04,.20,edge) : 0.0;
  // Ruts: two wheel tracks a quarter of the way in from each edge.
  float rut=road_surface ? (1.0-smoothstep(.04,.10,abs(edge-.27)))*loose : 0.0;
  float low=land_gather(xz);
  float gather=verge*.50+rut*.40+loose*.22-(road_surface ? .10 : 0.0)+low*.6;
  // The first minute: drops dark on the dust, blotches joining. Then soaked; drying in patches.
  // Tar holds little: only its edges and hollows stay damp from the soaked ground beside them. The wheels dry
  // their tracks first.
  float damp=max(g.r,g.g*.6*max(loose,clamp(gather*1.6,0.0,1.0)));
  float tracks=road_surface ? (1.0-loose)*(1.0-smoothstep(.03,.07,min(abs(edge-.16),abs(edge-.36)))) : 0.0;
  float wet=wet_hard_floor(xz,damp,damp,clamp(gather*1.3+.12-tracks*.22,0.0,1.0),g.a,footprint);
  float sheet=mix(hard_film(g),film_sheet(g),loose); // the film joined into a sheet: gloss comes with minutes of rain
  // At a level crossing: what a train has just thrown over the road stands as a ragged sheet for a
  // quarter of a minute, then runs off to the edges (game/weather_spray.gd).
  float thrown=0.0;
  if(passing_state.z>.5) {
   float w0=passing_wash(xz)*(1.0-smoothstep(48.0,58.0,length(VERTEX)));
   if(w0>.01) {
    float ragged=wet_noise(wet_cells(xz,2.0))*.6+wet_noise(wet_cells(xz,8.0))*.4;
    float wash=smoothstep(ragged*.62,ragged*.62+.22,w0);
    thrown=smoothstep(.45,.9,w0)*wash;
    wet=max(wet,wash);sheet=max(sheet,thrown);
   }
  }
  float supply=mix(hard_water(g),g.b,loose);
  float rain_now=g.a;
  ALBEDO*=mix(1.0,mix(mix(.55,.72,dust),.58,loose)*mix(1.0,.82,sheet),wet);
  // Soaked asphalt is dark with a broken sheen (its grain stands through the film); the
  // puddles on it are the mirrors, and that contrast is what reads in daylight.
  ROUGHNESS=mix(ROUGHNESS,mix(mix(.50,.62,dust),.55,loose),wet);
  ROUGHNESS=mix(ROUGHNESS,mix(mix(.20,.30,dust),.28,loose),wet*sheet);
  SPECULAR=mix(SPECULAR,.44,wet);
  NORMAL_MAP_DEPTH*=mix(1.0,.75,wet);
  // The way along the road (across is UV2.x): for water running along the edges.
  vec2 dx=dFdx(xz),dy=dFdy(xz);
  vec2 de=vec2(dFdx(UV2.x),dFdy(UV2.x));
  float det=dx.x*dy.y-dx.y*dy.x;
  vec2 grad=abs(det)>1e-9 ? vec2(de.x*dy.y-de.y*dx.y,de.y*dx.x-de.x*dy.x)/det : vec2(0.0);
  vec2 along=length(grad)>1e-6 ? normalize(vec2(-grad.y,grad.x)) : vec2(1.0,0.0);
  float level=smoothstep(.97,.99,(INV_VIEW_MATRIX*vec4(NORMAL,0.0)).y);
  // Standing water, as wet_puddle with this place's supply.
  float amount=supply;
  vec2 pw=xz;
  float lift=wet_puddle_level(pw,gather);
  float line=puddle_line(amount);
  float soft=max(.018,fwidth(lift)*1.2);
  vec2 water=amount>.002 ? vec2(smoothstep(line,line+soft,lift),smoothstep(line-.10,line,lift))*level : vec2(0.0);
  if(loose_surface) {
   // Potholes: small, deep and many on an earth or gravel lane.
   float pot=wet_noise(wet_cells(xz,1.5))*.7+wet_noise(wet_cells(xz,6.0))*.3;
   water.x=max(water.x,smoothstep(.80,.83,pot+amount*.12)*level*step(.002,amount));
  }
  // Running water along the edges and the ruts in heavy rain: a moving sheet, rippled.
  float run=clamp((verge+rut*.6)*smoothstep(.25,.65,supply)*smoothstep(.15,.5,rain_now+supply*.3),0.0,1.0)*level;
  vec2 rp=vec2(dot(xz,along),dot(xz,vec2(-along.y,along.x)));
  float stream=wet_noise(wet_cells(rp*vec2(.5,3.0)-vec2(TIME*.9,0.0),1.0));
  vec2 run_slope=vec2(0.0);
  if(run>0.0) {
   float fade=1.0-smoothstep(.04,.2,footprint);
   run_slope=along*(stream-.5)*.18*fade+vec2(-along.y,along.x)*(wet_noise(wet_cells(rp*vec2(1.2,6.0)-vec2(TIME*1.4,0.0),1.0))-.5)*.10*fade;
  }
  water.x=max(water.x,run*.85);
  water.x=max(water.x,thrown*.75*level);
  vec2 slope=wet_ripples_at(xz,rain_now,TIME,footprint)*(water.x+(1.0-water.x)*.15*wet);
  // Drops bouncing off the film in heavy rain (the shimmer of a road in a downpour).
  slope+=wet_splash_craters(xz,rain_now*smoothstep(.45,.9,rain_now)*wet,TIME,footprint)*.6+run_slope;
  // A train going by: its air drives the water on the road before it and away from the rails.
  if(passing_any()) {
   float push=passing_push(xz);
   float near_eye=1.0-smoothstep(.04,.16,footprint);
   // (what has just landed is still running out from the rails, in ragged tongues)
   if(thrown>.02) slope+=(vec2(wet_noise(wet_cells(xz+vec2(TIME*.7,TIME*.4),2.0)),wet_noise(wet_cells(xz-vec2(TIME*.5,TIME*.8)+7.3,2.0)))-.5)*.34*thrown*near_eye;
   slope+=passing_water_slope(xz)*(water.x+(1.0-water.x)*.45*wet)*mix(.12,1.0,near_eye);
   ROUGHNESS=mix(ROUGHNESS,min(ROUGHNESS+.10,.3),push*water.x);
  }
  // A dark soaked rim round each puddle, and its dark bed under the mirror.
  ALBEDO*=mix(1.0,mix(.42,.40,loose),water.y*.7+water.x*.3);
  // Laterite washed off an earth lane turns its puddles and runnels brown.
  // After an hour of it every road's water is brown with what the verges shed.
  ALBEDO=mix(ALBEDO,vec3(.085,.055,.030),water.x*max(loose*.6,smoothstep(.55,.95,supply)*.45));
  // Going down: silt and tide lines where the water stood.
  vec2 tide=tide_mark(lift,g)*level*(1.0-water.x);
  if(tide.x+tide.y>0.0) {
   float dried=1.0-.45*wet;
   ALBEDO=mix(ALBEDO,vec3(.20,.155,.105)*dried,tide.x*.38);
   ALBEDO=mix(ALBEDO,vec3(.26,.205,.14)*dried,tide.y*.45);
   ROUGHNESS=mix(ROUGHNESS,mix(.85,.5,wet),tide.x*.7);
  }
  ROUGHNESS=mix(ROUGHNESS,.015+.05*rain_now,water.x);
  SPECULAR=mix(SPECULAR,.9,water.x);
  AO=min(AO,wet_puddle_ambient(water.x));
  NORMAL_MAP=mix(NORMAL_MAP,vec3(.5,.5,1.0),water.x);
  NORMAL=normalize(mix(NORMAL,wet_water_normal(vec2(0.0),VIEW_MATRIX),water.x)+(VIEW_MATRIX*vec4(-slope.x,0.0,-slope.y,0.0)).xyz);
  // What stands on the road or beside it is in the way of the sky it mirrors.
  if(wet*sheet+water.x>.02) {
   vec3 ray=reflect(normalize((INV_VIEW_MATRIX*vec4(VERTEX,0.0)).xyz),normalize(vec3(-slope.x*.5,1.0,-slope.y*.5)));
   ray.y=max(ray.y,.004);
   SPECULAR=mix(SPECULAR,wet_mirror_specular(SPECULAR,mix(1.0,wet_standing(extreme_local_position_m,ray,mix(.16,.02,water.x)),mix(.6,1.0,water.x))),clamp(wet*sheet+water.x,0.0,1.0));
  }
  // Lamps, signals and headlights in the wet: the asphalt's grain breaks them into streaks.
  EMISSION=wet*wet_light_reflections(VERTEX,wet_mapped_normal(NORMAL,TANGENT,BINORMAL,NORMAL_MAP,NORMAL_MAP_DEPTH),VIEW_MATRIX,ROUGHNESS);
  // The splash haze of a downpour on the hard road.
  float haze=loose_surface ? 0.0 : wet_splash_haze(xz,rain_now,dot((VIEW_MATRIX*vec4(0.0,1.0,0.0,0.0)).xyz,VIEW),TIME)*level;
  ALBEDO=mix(ALBEDO,WET_HAZE_ALBEDO,haze);
  ROUGHNESS=mix(ROUGHNESS,1.0,haze);
  EMISSION*=1.0-haze;
 }
}
