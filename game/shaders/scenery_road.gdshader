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
#include "extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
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
 if(weather_wetness>0.0) {
  // Monsoon (docs/wet-weather.md): dark wet asphalt whose aggregate breaks lamps up into
  // long streaks; dusty verges and earth lanes darker and less glossy. Water stands along
  // the edges, in the wheel ruts and potholes of a village lane and in a forecourt's dips.
  float loose=loose_surface ? 1.0 : 0.0;
  ALBEDO*=mix(1.0,mix(mix(.55,.72,dust),.58,loose),weather_wetness);
  ROUGHNESS=mix(ROUGHNESS,mix(mix(.13,.45,dust),.38,loose),weather_wetness);
  SPECULAR=mix(SPECULAR,.5,weather_wetness);
  NORMAL_MAP_DEPTH*=mix(1.0,.75,weather_wetness);
  if(weather_water.x>0.0) {
   vec2 xz=extreme_local_position_m.xz;
   float verge=road_surface ? 1.0-smoothstep(.04,.20,edge) : 0.0;
   // Ruts: two wheel tracks a quarter of the way in from each edge.
   float rut=road_surface ? (1.0-smoothstep(.04,.10,abs(edge-.27)))*loose : 0.0;
   float gather=verge*.50+rut*.40+loose*.22-(road_surface ? .10 : 0.0);
   float level=smoothstep(.97,.99,(INV_VIEW_MATRIX*vec4(NORMAL,0.0)).y);
   vec2 water=wet_puddle(xz,gather,vec2(1.0))*level;
   if(loose_surface) {
    // Potholes: small, deep and many on an earth or gravel lane.
    float pot=wet_noise(wet_cells(xz,1.5))*.7+wet_noise(wet_cells(xz,6.0))*.3;
    water.x=max(water.x,smoothstep(.80,.83,pot+weather_water.x*.12)*level);
   }
   vec2 slope=wet_ripples(xz,weather_water.y,TIME)*(water.x+(1.0-water.x)*.15*weather_wetness);
   ALBEDO*=mix(1.0,mix(.62,.45,loose),water.y*.5+water.x*.5);
   ROUGHNESS=mix(ROUGHNESS,.025+.05*weather_water.y,water.x);
   AO=min(AO,wet_puddle_ambient(water.x));
   NORMAL_MAP=mix(NORMAL_MAP,vec3(.5,.5,1.0),water.x);
   NORMAL=normalize(mix(NORMAL,wet_water_normal(vec2(0.0),VIEW_MATRIX),water.x)+(VIEW_MATRIX*vec4(-slope.x,0.0,-slope.y,0.0)).xyz);
  }
  // Lamps, signals and headlights in the wet: the asphalt's grain breaks them into streaks.
  EMISSION=weather_wetness*wet_light_reflections(VERTEX,wet_mapped_normal(NORMAL,TANGENT,BINORMAL,NORMAL_MAP,NORMAL_MAP_DEPTH),VIEW_MATRIX,ROUGHNESS);
 }
}
