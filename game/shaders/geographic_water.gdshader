shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
global uniform float extreme_detail;
uniform vec3 route_origin=vec3(0.0);
#include "extreme_surface_detail.gdshaderinc"
#include "weather_wet.gdshaderinc"
varying vec3 position_m;
varying vec3 extreme_local_position_m;
varying vec3 local_m;
void vertex(){
	local_m=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	position_m=local_m+route_origin;
	if(extreme_detail>0.0) {
		extreme_local_position_m=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	}
}
float wave(vec2 p, vec2 direction,float frequency,float speed){
	float phase=dot(p,direction)*frequency+TIME*speed;
	float footprint=max(length(dFdx(p)),length(dFdy(p)))*frequency;
	return sin(phase)*(1.0-smoothstep(.4,2.5,footprint));
}
// Analytic height derivatives, in world XZ. Binary-rational cycles/m keep the
// snapped route origin exact; never add the large origin to local coordinates.
// The third component carries unresolved slope variance, not height.
vec3 extreme_water_wave(vec2 local_p,vec2 cycles,float speed,float offset,float amplitude){
	float spatial_cycles=dot(local_p,cycles);
	float origin_cycles=fract(dot(route_origin.xz,cycles));
	float phase=6.28318530718*fract(fract(spatial_cycles)+origin_cycles+fract(TIME*speed)+offset);
	// Differentiate the unwrapped local phase. Fract derivatives would invent
	// large footprints at every wave boundary and make a visible moving grid.
	float footprint=abs(dFdx(spatial_cycles))+abs(dFdy(spatial_cycles));
	float resolved=1.0-smoothstep(.18,.45,footprint);
	vec2 slope=normalize(cycles)*cos(phase)*amplitude*resolved;
	float variance=.5*amplitude*amplitude*(1.0-resolved*resolved);
	return vec3(slope,variance);
}
// Integer lattice value noise. Coordinates stay small: local metres plus the
// snapped route origin reduced to a 4096-cell period (see extreme_periodic_position).
float lattice_hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + .5)) + ivec2(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h) * (1.0 / 4294967295.0);
}
float value_noise(vec2 p){
	vec2 i=floor(p),f=fract(p);f=f*f*(3.0-2.0*f);
	return mix(mix(lattice_hash(i),lattice_hash(i+vec2(1,0)),f.x),mix(lattice_hash(i+vec2(0,1)),lattice_hash(i+vec2(1)),f.x),f.y);
}
vec2 cells(vec2 local_p,float frequency){
	return local_p*frequency+mod(route_origin.xz*frequency,vec2(4096.0));
}
// Slope of a drifting noise height field, faded before it turns to subpixel sparkle.
vec2 noise_slope(vec2 local_p,float frequency,vec2 drift,float amplitude){
	vec2 c=cells(local_p,frequency)+drift*TIME;
	float footprint=max(length(dFdx(c)),length(dFdy(c)));
	float resolved=1.0-smoothstep(.35,1.2,footprint);
	if(resolved<=0.0) return vec2(0.0);
	float h=value_noise(c);
	vec2 d=vec2(value_noise(c+vec2(.25,0.0))-h,value_noise(c+vec2(0.0,.25))-h)*4.0;
	return d*amplitude*resolved;
}
// The far bank seen in the water: Kerala backwaters and rivers are lined with
// coconut palms, and from the cab the distant water mirrors that dark treeline,
// not the pale horizon sky. Reflected rays that leave below a ragged treeline
// (palm crowns along the azimuth) read the bank instead of the sky. No screen
// reads, no extra pass: a few noise taps on water pixels only.
float treeline(float azimuth){
	float a=azimuth*9.549; // 60 cells round the horizon
	float base=.040+.022*value_noise(vec2(a*.12,3.0))+.012*value_noise(vec2(a*.5,7.0));
	float crowns=smoothstep(.45,.95,value_noise(vec2(a*2.3,11.0)))*.022;
	return base+crowns;
}
void fragment(){
	vec2 p=position_m.xz;
	vec2 lp=local_m.xz;
	float patch=value_noise(cells(lp,.011))*.65+value_noise(cells(lp,.037))*.35;
	// Calm, tannin- and silt-dark water: green-brown, never teal.
	vec3 body=mix(vec3(.030,.040,.022),vec3(.048,.046,.026),patch);
	// Gentle, irregular wind ripples (no parallel sine corrugation).
	vec2 slope=noise_slope(lp,.21,vec2(.045,.028),.030);
	slope+=noise_slope(lp,.73,vec2(-.07,.11),.018);
	slope+=noise_slope(lp,2.3,vec2(.16,-.09),.010);
	float calm=smoothstep(.30,.75,value_noise(cells(lp,.023)+vec2(TIME*.004,0.0)));
	slope*=mix(1.0,.35,calm); // glassy cat's-paw patches
	// Floating water hyacinth mats drift near the margins of backwaters.
	float mats=smoothstep(.80,.86,value_noise(cells(lp,.045))*.62+value_noise(cells(lp,.29))*.38)*smoothstep(.55,.75,value_noise(cells(lp,.007)));
	// Rain (docs/wet-weather.md): rings near the eye, a matte grey dimpled sheet further off.
	// Taken before any branch (it differentiates); nothing at all in dry weather.
	vec4 rain=vec4(0.0);
	float matte=0.0;
	if(weather_wetness>0.0 && weather_water.y>0.0) {
		rain=wet_rain_on_water(lp,weather_water.y,TIME);
		matte=wet_rain_matte(weather_water.y);
		slope+=rain.xy;
	}
	vec3 n_world=normalize(vec3(-slope.x,1.0,-slope.y));
	vec3 incident=normalize(local_m-CAMERA_POSITION_WORLD);
	vec3 r=reflect(incident,n_world);
	// In rain the banks' image smears into the grey of the sky (the dimples scatter it).
	float bank_soft=.010+.10*matte;
	float bank=(1.0-smoothstep(-bank_soft,bank_soft,r.y-treeline(atan(r.z,r.x))))*(1.0-.55*matte);
	vec3 trees=mix(vec3(.018,.034,.014),vec3(.030,.044,.020),value_noise(vec2(atan(r.z,r.x)*40.0,r.y*90.0)));
	vec3 albedo=mix(body,trees,bank);
	albedo=wet_rain_pale(albedo,rain.w);
	albedo=mix(albedo,mix(vec3(.030,.065,.016),vec3(.060,.105,.026),value_noise(cells(lp,1.7))),mats);
	ALBEDO=albedo;
	NORMAL=normalize((VIEW_MATRIX*vec4(n_world,0.0)).xyz);
	NORMAL_MAP=vec3(.5,.5,1.0);
	NORMAL_MAP_DEPTH=0.0;
	// A mirror for the sky above the treeline; the bank itself is matte in the reflection.
	ROUGHNESS=mix(mix(.25,.30,patch),.75,mats);
	METALLIC=0.0;
	SPECULAR=mix(mix(.36,.0,bank),.1,mats);
	if(extreme_detail>0.0) {
		float strength=clamp(extreme_detail,0.0,1.0);
		vec2 local_p=extreme_local_position_m.xz;
		// A gentle wind spectrum, from 7 m swell to 18 cm ripples. The amplitudes
		// are slopes, so smaller waves do not get unrealistically steep.
		// Cross the medium/short families instead of stacking parallel crests:
		// the same slope energy now breaks into wavelets, not long corrugations.
		// Speeds are integral cycles over the default 3600 s TIME rollover.
		vec3 spectrum=extreme_water_wave(local_p,vec2(.125,.0625),.5,.17,.045);
		spectrum+=extreme_water_wave(local_p,vec2(.375,-.25),.875,.61,.060);
		spectrum+=extreme_water_wave(local_p,vec2(.875,.375),1.25,.43,.065);
		spectrum+=extreme_water_wave(local_p,vec2(1.25,2.0),1.875,.83,.042);
		spectrum+=extreme_water_wave(local_p,vec2(4.75,-2.75),2.875,.29,.028);
		spectrum+=extreme_water_wave(local_p,vec2(-.375,.75),1.125,.73,.018);
		vec3 detailed_normal=normalize((VIEW_MATRIX*vec4(-spectrum.x,1.0,-spectrum.y,0.0)).xyz);
		// Reconstruct the original map only for fractional detail blending.
		// Use an explicit world frame: stream UV tangents can differ from ponds.
		vec3 legacy_bump=vec3(NORMAL_MAP.xy*2.0-1.0,0.0);
		legacy_bump.z=sqrt(max(0.0,1.0-dot(legacy_bump.xy,legacy_bump.xy)));
		vec3 legacy_normal=normalize(mix(NORMAL,TANGENT*legacy_bump.x+BINORMAL*legacy_bump.y+NORMAL*legacy_bump.z,NORMAL_MAP_DEPTH));
		NORMAL=normalize(mix(legacy_normal,detailed_normal,strength));
		NORMAL_MAP=vec3(.5,.5,1.0);
		NORMAL_MAP_DEPTH=0.0;
		// Fold unresolved slope energy into the GGX roughness rather than
		// letting subpixel ripples sparkle. Water stays opaque and dielectric.
		float base_roughness=.10+patch*.025;
		float water_rough=pow(pow(base_roughness,4.0)+spectrum.z,.25);
		ROUGHNESS=mix(ROUGHNESS,water_rough,strength);
	}
	if(weather_wetness>0.0 && weather_water.y>0.0) {
		// The rings tilt the final normal too (the detailed spectrum above rebuilt it), and
		// the dimples beyond them roughen the water: the sky's light spread, no sharp image.
		NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(-rain.x,0.0,-rain.y,0.0)).xyz*clamp(extreme_detail,0.0,1.0));
		ROUGHNESS=max(ROUGHNESS,mix(rain.z,.75,mats));
		// The roughened sheet still mirrors the grey sky strongly at a glance (GGX alone would
		// dim it at grazing angles, which a real pond in rain does not).
		SPECULAR=mix(SPECULAR,.75,matte*(1.0-mats));
		EMISSION+=weather_wetness*wet_light_reflections(VERTEX,NORMAL,VIEW_MATRIX,ROUGHNESS);
	}
}
