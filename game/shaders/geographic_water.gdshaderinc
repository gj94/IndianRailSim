// The water's whole shader (game/shaders/geographic_water.gdshader for the water itself,
// geographic_water_margin.gdshader for the flood margins round the shores, which define
// WATER_MARGIN: they discard where the ground is above the water).
#ifndef GEOGRAPHIC_WATER_INC
#define GEOGRAPHIC_WATER_INC
// Open water: ponds, backwaters, canals, rivers, streams and the sea (game/geographic_water_surface.gd
// builds it; docs/wet-weather.md "Rivers, backwaters and the sea"). Presentation only.
// In the weather (9 Dec 2026) the water answers the rain over time, place by place, from the
// ground water map (game/shaders/weather_ground.gdshaderinc):
// - rivers rise, run faster and turn laterite-brown from the rain on the land upstream (the
//   Ghats are east: the map's standing water and soaked soil a few to twenty km east), small
//   streams and drains from the rain where they are; they fall back and clear over hours as the
//   soil drains; foam lines, boils and drifting water hyacinth and debris on the flood;
// - the rising water creeps up its banks (the flood margins round each shore);
// - rain rings and the matte grey of a downpour by the rain falling at each place, so a
//   shower's edge is seen crossing a backwater; gusts darken and roughen the water in moving
//   patches; the sea heaves grey and white-capped in a storm.
// Clear weather costs nothing new: every weather block sits behind weather_ground_any() > 0.
global uniform float extreme_detail;
global uniform vec4 weather_wind;
uniform vec3 route_origin=vec3(0.0);
// Development and pictures (game/weather_water.gd, TRAIN_GAME_WATER): x >= 0 forces the
// ground's standing water (x) and soil saturation (y) here and upstream, and the rain on the
// water (z, < 0: the map's own); each kind of water answers them in its own way.
uniform vec4 water_force=vec4(-1.0);
// The bridge piers nearest the camera (game/weather_water.gd): scene x, z, half the pier across
// and along its axis; pier_axes xy the axis (the track's way over it).
uniform vec4 piers[12];
uniform vec4 pier_axes[12];
uniform int pier_count=0;
// Development (TRAIN_GAME_WATER_OFF, game/weather_water.gd): layers off, bits 1 the running water
// (flow map: boils, foam, debris), 2 the piers, 4 wind (gusts, caps, rows), 8 rain on the water,
// 16 every slope the weather adds (colours kept), 32 the base ripples.
uniform int water_off=0;
#include "res://game/shaders/extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
varying vec3 position_m;
varying vec3 extreme_local_position_m;
varying vec3 local_m;
varying flat float kind;
varying vec2 flow_dir;
varying float across;
varying float margin;
varying float above; // a flood margin: how far the ground it lies on is above the water (> 0: dry land)
varying vec2 flood_silt; // x the flood 0..1, y the silt 0..1 (both at the vertex)

// Kinds (game/geographic_water_surface.gd KIND_*).
const float POND=0.0, BACKWATER=1.0, CANAL=2.0, RIVER=3.0, STREAM=4.0, RIVER_LINE=5.0, CANAL_LINE=6.0, SEA=7.0;
bool ribbon_kind(float k){ return k>=3.5 && k<=6.5; }

// The flood and the silt at a place for a kind of water: rivers from the land upstream, small
// streams from where they are, backwaters and ponds slowly and a little.
vec2 water_state(vec2 xz, float k){
	vec4 here=weather_ground(xz);
	// The land upstream only for running water (four more map reads a vertex: the backwaters'
	// long flood margins have many vertices, and a backwater answers its own place).
	bool running=k==RIVER || k==RIVER_LINE || k==CANAL || k==CANAL_LINE;
	vec4 up=running ? (weather_ground(xz+vec2(3000.0,0.0))+weather_ground(xz+vec2(9000.0,-3500.0))
		+weather_ground(xz+vec2(9000.0,3500.0))+weather_ground(xz+vec2(18000.0,0.0)))*.25 : here;
	if(water_force.x>=0.0){ here=vec4(0.0,water_force.y,water_force.x,0.0); up=here; }
	up=max(up,here*.8);
	// A river answers hours of rain over its catchment (runoff b, and soil soaked past what it
	// can hold), not damp soil after a passing shower.
	float soaked=max(up.g-.4,0.0)/.6;
	float river=clamp(.5*up.b+.6*soaked,0.0,1.0);
	float river_silt=clamp(1.3*max(up.b,here.b*.5)+.9*soaked,0.0,1.0);
	float stream=clamp(1.15*here.b+.35*here.g*here.g,0.0,1.0);
	float stream_silt=clamp(1.7*here.b+.45*here.g,0.0,1.0);
	if(k==RIVER || k==RIVER_LINE) return vec2(river,river_silt);
	// A stream with more land draining through it (the ground's flow accumulation) runs higher.
	if(k==STREAM) return vec2(clamp(stream*mix(.6,1.4,land_flow(xz)),0.0,1.0),stream_silt);
	if(k==CANAL || k==CANAL_LINE) return vec2(river*.6,river_silt*.75);
	if(k==BACKWATER) return vec2(river*.35,river_silt*.35);
	if(k==SEA) return vec2(0.0,up.b*.25);
	return vec2(here.b*.8,here.b*.3);
}
// How far each kind rises in a full flood (metres).
// (A Kerala river in a monsoon spate rises metres at a bridge; under a metre did not read
// against piers 6 m tall.)
float rise_of(float k){
	if(k==RIVER) return 2.6;
	if(k==CANAL) return 1.0;
	if(k==BACKWATER) return .6;
	if(k==SEA) return .0;
	return .35;
}
// How fast it runs (m/s), from its usual pace to a spate's.
vec2 pace_of(float k){
	if(k==RIVER || k==RIVER_LINE) return vec2(.35,2.8);
	if(k==STREAM) return vec2(.25,2.6);
	if(k==CANAL || k==CANAL_LINE) return vec2(.05,.7);
	return vec2(0.0);
}

void vertex(){
	kind=floor(COLOR.a*15.0+.5);
	flow_dir=COLOR.rg*2.0-1.0;
	across=COLOR.b;
	vec2 offset=UV2;
	bool ribbon=ribbon_kind(kind);
	margin=(!ribbon && COLOR.b>.002) ? 1.0 : 0.0;
	above=-1.0;
	flood_silt=vec2(0.0);
	vec3 scene=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	if(weather_ground_any()>0.0 || water_force.x>=0.0) flood_silt=water_state(scene.xz,kind);
	float flood=flood_silt.x;
	if(ribbon){
		// A stream in spate spreads over the ground beside it (the margins open with the flood).
		VERTEX.xz-=offset*(1.0-smoothstep(.05,.9,flood));
		VERTEX.y+=.03*flood;
	} else {
		// (Never onto the railway: UV.x is the most this water may rise, game/geographic_water_surface.gd.)
		float rise=min(flood*rise_of(kind),UV.x);
		if(margin>0.0){
			// The margin opens once the water is up, each vertex at the level or under the
			// ground it was draped on, whichever is lower: the waterline climbs the real bank.
			VERTEX.xz-=offset*(1.0-smoothstep(.0,.03,rise));
			float datum=VERTEX.y+.05-(COLOR.b*4.0-.5);
			// Linear over the triangle, both planes: the waterline is exact against the ground.
			above=VERTEX.y+.05-(datum+.06+rise);
			VERTEX.y=min(datum+.06+rise,VERTEX.y);
		} else VERTEX.y+=rise;
	}
	local_m=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	position_m=local_m+route_origin;
	if(extreme_detail>0.0) {
		extreme_local_position_m=local_m;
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

// Running water, worked out in the water's own frame (along, across the flow) and carried
// downstream: two copies half a cycle apart, each reset every PERIOD seconds and faded in and
// out, so a bend never shears the pattern (a flow map).
const float PERIOD=7.0;
struct Flow { vec2 slope; float foam; float debris; float boil; float lanes; };
Flow flow_layer(vec2 lp, vec2 dir, float speed, float flood, float phase, float bank){
	Flow f;
	vec2 side=vec2(-dir.y,dir.x);
	vec2 p=lp-dir*speed*phase*PERIOD;
	vec2 q=vec2(dot(p,dir),dot(p,side));
	// Boils and standing waves: the surface heaves in lumps a few metres across.
	f.slope=noise_slope(p,.19,vec2(0.0),.05+.20*flood)+noise_slope(p,.62,vec2(0.0),.03+.12*flood)
		// and the small waves riding on it, which break the sky's image into glints
		+noise_slope(p,1.7,vec2(0.0),.035+.05*flood);
	f.boil=value_noise(cells(p,.13));
	// Lanes of smoother and rougher water drawn out along the current (where it converges and
	// shears): the smooth ones carry the sky's bright, the rough ones go dull. Long and narrow,
	// carried downstream, -1 smooth .. 1 rough.
	vec2 lq=vec2(dot(p,dir),dot(p,side));
	f.lanes=value_noise(lq*vec2(.012,.11)+vec2(5.0,9.0))*2.0-1.0;
	// Foam lines: long streaks along the current, more on a spate and near the banks.
	vec2 sq=q*vec2(.045,.55)+vec2(lattice_hash(vec2(3.0,7.0)),0.0);
	float streak=value_noise(sq+mod(route_origin.xz*.0,vec2(1.0)))*.65+value_noise(sq*vec2(2.1,2.3)+vec2(5.0,1.0))*.35;
	// Foam gathers in a few lines where the current converges, broken into flecks: most of a
	// river in spate is bare brown water.
	float lines=smoothstep(.80-.06*flood-.10*bank,.86-.04*flood-.08*bank,streak);
	float broken=smoothstep(.40,.70,value_noise(cells(p,.9)));
	// (Flecks of foam from Epic up: weather_detail.)
	float flecks=weather_detail>=1.5 ? smoothstep(.72,.86,value_noise(cells(p,1.3)))*smoothstep(.55,.75,value_noise(cells(p,.21))) : 0.0;
	f.foam=clamp(lines*broken*.55+flecks*.35,0.0,1.0)*smoothstep(.30,.80,flood+.25*bank);
	// Water hyacinth (African payal) and wrack on a flood: clumps a metre or two, sparse.
	float clumps=smoothstep(.78,.86,value_noise(cells(p,.33))*.7+value_noise(cells(p,1.1))*.3)*smoothstep(.45,.65,value_noise(cells(p,.04)));
	f.debris=clumps*smoothstep(.25,.6,flood);
	return f;
}
Flow running(vec2 lp, vec2 dir, float speed, float flood, float bank){
	float t=TIME/PERIOD;
	float a=fract(t),b=fract(t+.5);
	Flow f0=flow_layer(lp,dir,speed,flood,a,bank);
	float w=1.0-abs(2.0*a-1.0);
	// Below Epic one copy only (half the cost of the running water): its pattern fades out and
	// in again as each cycle resets, a gentle pulse where the two copies would hide it.
	if(weather_detail<1.5){
		Flow g=f0;
		float k=smoothstep(0.0,.35,w);
		g.slope*=k; g.foam*=k; g.debris*=k; g.lanes*=k;
		return g;
	}
	Flow f1=flow_layer(lp+vec2(37.0,11.0),dir,speed,flood,b,bank);
	Flow f;
	f.slope=mix(f1.slope,f0.slope,w);
	f.foam=mix(f1.foam,f0.foam,w);
	f.debris=mix(f1.debris,f0.debris,w);
	f.boil=mix(f1.boil,f0.boil,w);
	f.lanes=mix(f1.lanes,f0.lanes,w);
	return f;
}

// Round each pier in running water: the cushion piled against its upstream face, foam off its
// sides, and the wake behind it, eddies shed from alternate sides drifting downstream (a
// vortex street). xy slope, z foam.
vec3 pier_flow(vec2 lp, vec2 dir, float speed, float flood){
	vec3 sum=vec3(0.0);
	vec2 side=vec2(-dir.y,dir.x);
	for(int i=0;i<12;i++){
		if(i>=pier_count) break;
		vec2 d=lp-piers[i].xy;
		if(dot(d,d)>4900.0) continue;
		vec2 ax=pier_axes[i].xy, cr=vec2(-ax.y,ax.x);
		float w=abs(dot(cr,side))*piers[i].z+abs(dot(ax,side))*piers[i].w; // half its width to the flow
		float l=abs(dot(cr,dir))*piers[i].z+abs(dot(ax,dir))*piers[i].w;   // half its depth along it
		float u=dot(d,dir), v=dot(d,side);
		float strength=smoothstep(.1,1.0,speed)*(.35+.65*flood);
		// The cushion: water heaped against the upstream face, a foam collar round it.
		// (Only upstream of the face: -u-l is the distance ahead of it. Written as step(-u,...) it
		// held everywhere downstream too and drew a band from every pier to the edge of sight.)
		float ahead=-u-l;
		float front=step(-.5,ahead)*(1.0-smoothstep(0.0,2.5+2.0*flood,ahead))*(1.0-smoothstep(w,w+1.2,abs(v)));
		float collar=(1.0-smoothstep(0.0,.4+.5*flood,abs(abs(v)-w)))*step(-l-1.5,u)*(1.0-smoothstep(l,l+2.0+3.0*flood,u));
		sum.xy+=-dir*front*.25*strength;
		sum.z=max(sum.z,max(front*.8,collar*.7)*strength);
		// The wake: widening behind it, eddies shed alternately left and right.
		float behind=u-l;
		if(behind>0.0){
			float spread=w+behind*.18;
			float inside=1.0-smoothstep(spread*.7,spread*1.2,abs(v));
			float spacing=2.6*w+1.5;
			float t=TIME*speed*.6;
			float k=floor((behind-t)/spacing);
			float near=exp(-behind/(4.0*w+6.0+10.0*flood)); // the eddies die away a few pier widths on
			for(int j=0;j<2;j++){
				float kk=k+float(j);
				float alt=mod(kk,2.0)<1.0 ? 1.0 : -1.0;
				vec2 c=vec2(kk*spacing+spacing*.5+t, alt*w*.55);
				vec2 q=vec2(behind,v)-c;
				float r=length(q);
				float core=exp(-r*r/(w*w*.9+.5));
				vec2 swirl=vec2(-q.y,q.x)*alt*core/(w+.5);
				sum.xy+=(dir*swirl.x+side*swirl.y)*.35*strength*near;
				sum.z=max(sum.z,smoothstep(.25,.7,core)*(1.0-smoothstep(.2,.6,core))*1.6*strength*near*flood);
			}
			// Broken foam in the wake, a few pier widths long, in streaks along the current.
			vec2 wq=vec2(behind,v)-vec2(t*1.2,0.0);
			float streaks=value_noise(cells(dir*wq.x*.25+side*wq.y*1.6,1.0));
			float near_wake=near;
			sum.z=max(sum.z,inside*near_wake*smoothstep(.62,.85,streaks)*.45*strength);
		}
	}
	return sum;
}

void fragment(){
#ifdef WATER_MARGIN
	// (Only the flood margins' material discards: the open water keeps its early depth test.)
	if(margin>.5 && above>0.0) discard;
#endif
	vec2 p=position_m.xz;
	vec2 lp=local_m.xz;
	float patch=value_noise(cells(lp,.011))*.65+value_noise(cells(lp,.037))*.35;
	// Calm, tannin- and silt-dark water: green-brown, never teal.
	vec3 body=mix(vec3(.030,.040,.022),vec3(.048,.046,.026),patch);
	// Gentle, irregular wind ripples (no parallel sine corrugation).
	vec2 slope=(water_off&32)!=0 ? vec2(0.0) : noise_slope(lp,.21,vec2(.045,.028),.030);
	slope+=noise_slope(lp,.73,vec2(-.07,.11),.018);
	if(weather_detail>=1.5) slope+=noise_slope(lp,2.3,vec2(.16,-.09),.010);
	// Glassy cat's-paw patches: soft and only a little calmer (at .35 of the ripples, 40 m round
	// patches of mirror among rippled water read as camouflage blotches near the bridges).
	float calm=smoothstep(.20,.90,value_noise(cells(lp,.023)+vec2(TIME*.004,0.0)));
	slope*=mix(1.0,.70,calm);
	// Floating water hyacinth mats drift near the margins of backwaters.
	float mats=smoothstep(.80,.86,value_noise(cells(lp,.045))*.62+value_noise(cells(lp,.29))*.38)*smoothstep(.55,.75,value_noise(cells(lp,.007)));
	// Rain (docs/wet-weather.md): rings near the eye, a matte grey dimpled sheet further off.
	// Taken before any branch (it differentiates); nothing at all in dry weather.
	vec4 rain=vec4(0.0);
	float matte=0.0;
	float foam=0.0;
	float debris=0.0;
	float silt=0.0;
	float rough_add=0.0;
	float gust_dark=0.0;
	float lanes=0.0; // running water's smooth (-) and rough (+) lanes
	float rain_here=0.0; // the rain falling here now (the map's, or forced)
	float downpour=0.0; // rain over about .7: the surface beaten flat, grey-white, no mirror // a gust's patch: the water darker and rougher where it runs
	float night=0.0;
	vec2 extra=vec2(0.0); // the weather's slopes, for the detailed spectrum too
	bool weather=weather_ground_any()>0.0 || water_force.x>=0.0;
	float footprint_m=length(fwidth(lp));
	if(weather) {
		night=wet_night();
		vec4 g=weather_ground(lp);
		float rain_now=water_force.z>=0.0 ? water_force.z : g.a;
		float flood=clamp(flood_silt.x,0.0,1.0);
		silt=clamp(flood_silt.y,0.0,1.0);
		// The rain falling here now: rings and the matte grey of a downpour, place by place.
		rain=(water_off&8)!=0 ? vec4(0.0) : wet_rain_on_water(lp,rain_now,TIME);
		// Even light rain dimples open water enough to kill its far mirror: the matte comes in
		// over the first third of the rain, so a shower's sharp leading edge crosses a
		// backwater as a line (glassy ahead, grey behind), as soft as the map's 64 m.
		matte=smoothstep(.03,.35,rain_now);
		downpour=smoothstep(.45,.85,rain_now);
		rain_here=rain_now;
		// Under rain no glassy patch survives: the calm patches' blotches go with the matte.
		slope*=mix(1.0,.70,calm*(1.0-matte))/mix(1.0,.70,calm);
		extra+=rain.xy;
		// Wind on open water: gusts darken and roughen it in patches that run downwind;
		// streaks along the wind in a gale.
		vec2 wind=weather_wind.xy;
		float speed=length(wind);
		// Open water under a downpour has the squall's wind on it, whatever the gauge says.
		if(kind==SEA || kind==BACKWATER) {
			float squall=rain_now*(kind==SEA?15.0:10.0);
			if(squall>speed) { wind=(speed>.5 ? wind/speed : vec2(.94,-.34))*squall; speed=squall; }
		}
		if(speed>.5 && kind!=STREAM && kind!=RIVER_LINE && (water_off&4)==0) {
			vec2 wd=wind/speed;
			// Cat's paws: patches drawn out downwind with soft, streaky edges, running with the
			// wind (they read as stains when round and sharp-edged).
			vec2 wl=lp-wd*speed*.8*TIME;
			vec2 gq=vec2(dot(wl,wd),dot(wl,vec2(-wd.y,wd.x)));
			float gn=value_noise(gq*vec2(.010,.035)+vec2(3.0,7.0))*.6+value_noise(gq*vec2(.03,.16)+vec2(9.0,1.0))*.4;
			float gust=smoothstep(.40,.95,gn)*clamp(.3+weather_wind.z,0.0,1.0);
			float strength=smoothstep(2.0,12.0,speed)*(.35+.65*gust);
			// (The wind's own ripples from Epic up: the gust patches' darkening and roughness carry it
			// at High.)
			if(weather_detail>=1.5) extra+=noise_slope(lp,.9,wd*1.1,.05*strength)+noise_slope(lp,2.7,wd*2.4,.035*strength);
			rough_add+=.20*strength;
			gust_dark=gust*smoothstep(4.0,14.0,speed);
			if((kind==SEA || kind==BACKWATER) && weather_detail>=1.5) {
				// Whitecaps from about 8 m/s; spindrift lines along the wind in a gale.
				// Whitecaps: small broken crests drawn out along the wind, many and short-lived
				// (as round patches 6 m across they read as stains on the water).
				vec2 cq=vec2(dot(lp,wd),dot(lp,vec2(-wd.y,wd.x)))-vec2(TIME*1.6,0.0);
				float caps=smoothstep(.86-.12*smoothstep(8.0,18.0,speed),.93,value_noise(cq*vec2(.35,.9)+vec2(2.0,5.0))*.6+value_noise(cq*vec2(1.1,2.6))*.4);
				foam=max(foam,caps*smoothstep(7.0,13.0,speed)*(kind==SEA?1.0:.45));
				// Wind rows: in a gale the foam is drawn out into streaks along the wind.
				vec2 wp=vec2(dot(lp,wd),dot(lp,vec2(-wd.y,wd.x)))-vec2(TIME*1.2,0.0);
				float rows=smoothstep(.70,.86,value_noise(wp*vec2(.03,.30)+vec2(11.0,3.0))*.7+value_noise(wp*vec2(.09,.9))*.3);
				if(weather_detail>=1.5) foam=max(foam,rows*smoothstep(11.0,18.0,speed)*.40*(1.0-smoothstep(.3,1.5,footprint_m)));
			}
		}
		if(kind==SEA) {
			// Swell: long grey-green heaves running in from the west, steeper in a storm.
			float storm=clamp(max(speed/16.0,rain_now*.6),0.0,1.0);
			vec2 sw=vec2(-.94,.34);
			extra+=sw*(cos(dot(lp,sw)*.13+TIME*1.1)*(.04+.16*storm)+cos(dot(lp,vec2(-.80,.60))*.21+TIME*1.45)*(.02+.08*storm))
				*(1.0-smoothstep(.6,3.0,length(fwidth(lp))*.13));
			// Surf on the margin: swash running up the sand when the sea is up.
			foam=max(foam,margin*smoothstep(.2,.8,storm)*smoothstep(.45,.75,value_noise(cells(lp,.3)+vec2(TIME*.25,0.0))));
			rough_add+=.15*storm;
		}
		vec2 pace=pace_of(kind);
		if(pace.y>0.0 && dot(flow_dir,flow_dir)>.25 && (water_off&1)==0 && footprint_m<1.6) {
			vec2 dir=normalize(flow_dir);
			float speed_now=mix(pace.x,pace.y,flood);
			// Ribbons: faster mid-channel, foam gathers along the banks.
			float bank=ribbon_kind(kind) ? smoothstep(.55,.95,abs(across*2.0-1.0)) : .0;
			Flow f=running(lp,dir,speed_now*(1.0-.5*bank),flood,bank);
			// Far off the foam's lines are finer than a pixel: their average, a faint paling.
			float far=smoothstep(.25,1.2,footprint_m);
			f.foam=mix(f.foam,.10*smoothstep(.3,.9,flood),far);
			f.debris*=1.0-far;
			extra+=f.slope*(1.0-smoothstep(.5,2.5,length(fwidth(lp))*.62));
			foam=max(foam,f.foam);
			debris=f.debris;
			// (The piers' eddies from High up: weather_detail, the graphics preset.)
			if(pier_count>0 && weather_detail>=1.5 && (water_off&2)==0){
				vec3 pf=pier_flow(lp,dir,speed_now,flood);
				extra+=pf.xy*(1.0-smoothstep(.5,2.5,length(fwidth(lp))*.62));
				foam=max(foam,pf.z*(1.0-.7*far));
			}
			rough_add+=.10*flood*(.5+.5*f.boil);
			lanes=f.lanes*(.35+.65*smoothstep(.0,.6,flood))*smoothstep(.1,.8,speed_now);
		} else if(pace.y>0.0 && footprint_m>=1.6) {
			// Running water far off (a pixel over 1.6 m): what the layers above average to.
			foam=max(foam,.10*smoothstep(.3,.9,flood));
			rough_add+=.07*flood;
		} else if(flood>0.0) {
			// Still water in a flood: hyacinth and wrack wash in from the rivers.
			mats=max(mats,mats*0.0+smoothstep(.82,.88,value_noise(cells(lp,.33))*.7+value_noise(cells(lp,1.1))*.3)*smoothstep(.5,.7,value_noise(cells(lp,.04)))*smoothstep(.3,.8,flood)*.8);
		}
		if((water_off&16)!=0) extra=vec2(0.0);
		slope+=extra;
	}
	vec3 n_world=normalize(vec3(-slope.x,1.0,-slope.y));
	vec3 incident=normalize(local_m-CAMERA_POSITION_WORLD);
	vec3 r=reflect(incident,n_world);
	// In rain the banks' image smears into the grey of the sky (the dimples scatter it).
	float scatter=clamp(matte+rough_add*1.5,0.0,1.0);
	float bank_soft=.010+.10*scatter;
	// (Open sea has no far bank: the horizon is sky.)
	float bank=kind==SEA ? 0.0 : (1.0-smoothstep(-bank_soft,bank_soft,r.y-treeline(atan(r.z,r.x))))*(1.0-.55*scatter*(1.0-.5*clamp(-lanes,0.0,1.0)));
	vec3 trees=mix(vec3(.018,.034,.014),vec3(.030,.044,.020),value_noise(vec2(atan(r.z,r.x)*40.0,r.y*90.0)));
	// Silt: Kerala's rivers in spate run the colour of the laterite they carry (milky
	// ochre-brown, opaque), the backwaters a duller khaki where the rivers come in.
	// (Muddy water still has a low albedo: the brown is in what light comes back up out of it,
	// seen most looking down near the bank; at a glance the river is the sky's mirror.)
	vec3 mud=mix(vec3(.034,.025,.015),vec3(.042,.031,.018),patch);
	body=mix(body,mud,silt*.80);
	// Shallows over the flooded margin: paler, the bed and the silt showing.
	body=mix(body,mud*1.35+vec3(.006,.008,.004),.45*margin);
	body*=1.0-.15*gust_dark;
	// (The far bank's dark band stays in a brown flood: the image is on the surface, not in it.)
	vec3 albedo=mix(body,trees,bank*(1.0-.25*silt));
	albedo=wet_rain_pale(albedo,rain.w*.5*(1.0-.6*silt));
	// A downpour beats open water flat and white with impacts and the spray hanging over it:
	// grey-white towards the sky, whatever lay on it half hidden.
	mats*=1.0-.6*downpour;
	albedo=mix(albedo,vec3(.17,.18,.18)*mix(1.0,.35,night),.6*downpour);
	albedo=mix(albedo,mix(vec3(.030,.065,.016),vec3(.060,.105,.026),value_noise(cells(lp,1.7))),mats);
	// Debris on a flood: green hyacinth rafts and brown wrack.
	albedo=mix(albedo,mix(vec3(.028,.050,.014),vec3(.060,.045,.025),value_noise(cells(lp,2.3))),debris);
	// Foam: off-white, never a lamp: a headlight at night finds it grey.
	// (Flood foam is never clean: dirty cream, darker where the silt is.)
	vec3 foam_colour=mix(vec3(.36,.34,.30),vec3(.27,.23,.18),silt)*mix(1.0,.45,night);
	albedo=mix(albedo,foam_colour,foam*(1.0-debris));
	ALBEDO=albedo;
	NORMAL=normalize((VIEW_MATRIX*vec4(n_world,0.0)).xyz);
	NORMAL_MAP=vec3(.5,.5,1.0);
	NORMAL_MAP_DEPTH=0.0;
	// A mirror for the sky above the treeline; the bank itself is matte in the reflection.
	float solid=max(mats,max(debris,foam));
	// (A sharper mirror than R119's .25: at .25 the sun's glint spread into one smooth sheen
	// over the whole river and the piers' shadows striped it like a ploughed field. The small
	// waves above break the image instead.)
	ROUGHNESS=mix(min(mix(.13,.17,patch)+rough_add+.04*silt,.34),.75,solid);
	METALLIC=0.0;
	SPECULAR=mix(mix(.36,.0,bank),.1,solid);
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
		spectrum.xy+=extra;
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
		float base_roughness=.10+patch*.025+rough_add*.6;
		float water_rough=pow(pow(base_roughness,4.0)+spectrum.z,.25);
		ROUGHNESS=mix(ROUGHNESS,mix(water_rough,.75,solid),strength);
	}
	if(weather) {
		// The dimples beyond the rings roughen the water: the sky's light spread, no sharp image.
		ROUGHNESS=max(ROUGHNESS,mix(rain.z,.75,max(mats,solid)));
		// The roughened sheet still mirrors the grey sky strongly at a glance (GGX alone would
		// dim it at grazing angles, which a real pond in rain does not).
		// (Silt-laden water keeps its own colour: a rough brown flood reflects little.)
		SPECULAR=mix(SPECULAR,.75,clamp(max(matte,rough_add*2.0),0.0,1.0)*(1.0-solid));
		// The sky's light by direction stays the water's colour under rain: rough enough to lose
		// the banks' image, never so rough that the storm's dark and the open sky's bright band
		// average into one grey (or the body's tan shows through).
		// (Up to .32 under light rain; rough as the rain grows: the rain-struck water stops being a
		// mirror, which is what draws the rain's edge on open water, from the cab too.)
		ROUGHNESS=min(ROUGHNESS,mix(mix(.32,.5,smoothstep(.2,.6,rain_here)),.75,max(mats,solid)));
		// The current's lanes: smoother water a sharper, brighter mirror, rougher water duller.
		ROUGHNESS=mix(clamp(ROUGHNESS*(1.0+.6*lanes),.05,.45),ROUGHNESS,max(mats,solid));
		// A downpour: no mirror left, the sky's light spread evenly over a beaten surface.
		ROUGHNESS=mix(ROUGHNESS,.62,downpour*(1.0-solid));
		// Night: dark water with the lamps in it; the ambient a rough sheet picks up stays low.
		AO=1.0-.5*night*clamp(rough_add+silt*.5,0.0,1.0);
		// (Only while the surface still keeps an image: on a rough, broken sheet a lamp's lobe
		// spreads into a coloured cloud no real river shows.)
		EMISSION+=wet_light_reflections(VERTEX,NORMAL,VIEW_MATRIX,ROUGHNESS)*(1.0-smoothstep(.28,.55,ROUGHNESS));
	}
}

#endif
