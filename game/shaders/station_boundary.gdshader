shader_type spatial;
render_mode diffuse_burley;
global uniform float extreme_detail;
#include "res://game/shaders/extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
uniform sampler2D concrete_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
// Painted station masonry: platform rear parapets and the track-facing platform
// face. Vertex colour = the paint; UV2.x = height over the wall's foot, where
// rain splashes red laterite soil and grime (vertex colour alpha is 8-bit, so
// it cannot carry a height).
varying vec3 local_position;
varying vec2 world_xz;
varying vec3 local_normal;
varying float above_foot;
// Integer lattice hash: bit-identical for shared cell corners at any
// coordinate size (sin-based hashes lose precision far from the origin).
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + .5)) + ivec2(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h) * (1.0 / 4294967295.0);
}
float noise(vec2 p) {
 vec2 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
void vertex() {
 local_position=VERTEX;local_normal=NORMAL;world_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;
 above_foot=UV2.x;
}
void fragment() {
 vec3 n=abs(normalize(local_normal));
 vec2 uv=n.y>n.x && n.y>n.z ? local_position.xz : (n.x>n.z ? local_position.zy : local_position.xy);
 float streak=noise(vec2((local_position.x+local_position.z)*8.0,above_foot*.37));
 float low=1.0-smoothstep(.05,.75+noise(local_position.xz*1.3)*.5,above_foot);
 float age=noise(local_position.xz*.5)*.10+smoothstep(.55,.90,streak)*.16;
 vec3 concrete=texture(concrete_albedo,uv*.85).rgb;
 vec3 paint=COLOR.rgb*mix(vec3(.84),vec3(1.06),concrete);
 // Laterite splash at the foot, a little grey grime in rain streaks above.
 paint=mix(paint,paint*vec3(.62,.42,.32),low*.65);
 ALBEDO=paint*mix(vec3(1),vec3(.55,.55,.50),clamp(age,0.0,.5));
 NORMAL_MAP=texture(concrete_normal,uv*.85).rgb;
 NORMAL_MAP_DEPTH=.30;
 ROUGHNESS=.94;
 SPECULAR=.18;
 if(extreme_detail>0.0) {
  float strength=clamp(extreme_detail,0.0,1.0);
  // The batched fence's local metre coordinates survive floating-origin
  // rebases. Its mesh UV tangents do not match this dominant-axis projection,
  // so align the photographed concrete normal to the projection explicitly.
  vec2 photographed_xy=texture(concrete_normal,uv*.85).rg*2.0-1.0;
  float photographed_z=sqrt(max(1.0-dot(photographed_xy,photographed_xy),.0));
  vec3 pores=extreme_noise_gradient(uv*32.0);
  vec3 finish=normalize(vec3(photographed_xy*.38+pores.yz*.035,
   max(photographed_z,.25)));
  vec3 mapped=extreme_mapped_normal(normalize(NORMAL),VERTEX,uv*.85,finish);
  NORMAL=normalize(mix(NORMAL,mapped,strength));
  NORMAL_MAP=vec3(.5,.5,1.0);
  NORMAL_MAP_DEPTH=0.0;
  // Dry painted concrete, not glossy plastic: fine pigment variation and
  // slightly less chalk-flat highlights, without changing the painted scheme.
  ALBEDO*=mix(1.0,.96+pores.x*.08,strength);
  ROUGHNESS=mix(ROUGHNESS,clamp(.84+age*.10+low*.05,.84,.97),strength);
  SPECULAR=mix(SPECULAR,.32,strength);
 }
 if(weather_ground_any()>0.0) {
  // Rain (docs/wet-weather.md): painted masonry soaks in uneven runs from the top
  // down, more of them the longer it rains (the ground water map's soaking here), the
  // splash zone at the foot darkest while it pours; the copings shine; dries in patches.
  vec4 gw=weather_ground(world_xz);
  float top=clamp(normalize(local_normal).y,0.0,1.0);
  float runs=smoothstep(mix(.6,.3,gw.g),mix(.8,.6,gw.g),noise(vec2((local_position.x+local_position.z)*3.0,above_foot*.6-TIME*.05)));
  float soaked=weather_ground_patchy(world_xz,max(gw.r,gw.g*.5),0.0);
  float wet=soaked*mix(mix(.4,1.0,runs),1.0,max(top,low*max(gw.a*1.3,.5)));
  ALBEDO*=mix(1.0,mix(.70,.55,low),wet);
  ROUGHNESS=mix(ROUGHNESS,mix(.38,.18,top),wet);
  // In heavy rain water streams down the face in a moving film from the copings above.
  float stream=smoothstep(.35,.8,gw.a)*(1.0-top)*soaked;
  if(stream>0.0){
   float run=noise(vec2((local_position.x+local_position.z)*6.0,above_foot*1.5+TIME*1.6))*.6+noise(vec2((local_position.x+local_position.z)*17.0,above_foot*3.0+TIME*2.7))*.4;
   float sheet=smoothstep(.45,.75,run)*stream;
   ROUGHNESS=mix(ROUGHNESS,.05,sheet);
   ALBEDO*=1.0-sheet*.18;
   SPECULAR=mix(SPECULAR,.6,sheet);
  }
  SPECULAR=mix(SPECULAR,.45,wet);
 }
}
