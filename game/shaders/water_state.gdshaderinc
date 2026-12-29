// How high each kind of open water stands in the weather, for the water itself (geographic_water.gdshaderinc) and for
// what floats on it (water_mat.gdshader). Include after weather_ground.gdshaderinc and `uniform vec4 water_force`.
// game/weather_water.gd water_state() has the same sums (keep them in step).
#ifndef WATER_STATE_INC
#define WATER_STATE_INC
// Kinds (game/geographic_water_surface.gd KIND_*).
const float POND=0.0, BACKWATER=1.0, CANAL=2.0, RIVER=3.0, STREAM=4.0, RIVER_LINE=5.0, CANAL_LINE=6.0, SEA=7.0;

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
#endif
