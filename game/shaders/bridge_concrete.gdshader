shader_type spatial;
// Concrete of road bridges, flyovers and their ramps (game/road_bridge_works.gd, docs/road-bridges.md): grey, with the
// black runs a few monsoons leave on every upright face. The mesh colour is the part's own tone (sRGB).
#include "res://game/shaders/weather_wet.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
global uniform float train_night_glow; // 0 by day .. 1.8 at night (game/day_night.gd)
uniform float metres = 2.0;
varying vec3 at;
varying vec3 facing;
void vertex() {
	at = (MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	facing = normalize((MODEL_MATRIX*vec4(NORMAL,0.0)).xyz);
}
void fragment() {
	vec3 n = abs(facing);
	// The face's own two axes: along it and up, or the plan on a level face.
	bool level = n.y>.7;
	vec2 cells = wet_cells(at.xz,1.0);
	float along = n.x>n.z ? cells.y : cells.x;
	vec2 uv = level ? cells/metres : vec2(along,at.y)/metres;
	vec3 grain = texture(albedo_tex,uv).rgb/vec3(.145,.125,.098);
	float big = wet_noise(vec2(along*.5,at.y*.5)+(level ? cells*.4 : vec2(0.0)));
	vec3 tone = pow(COLOR.rgb,vec3(2.2));
	vec3 c = tone*vec3(.52,.49,.425)*mix(vec3(1.0),grain,.55)*mix(.80,1.12,big);
	if(!level) {
		// Runs of black algae: broad ones and fine ones, long down the face, never two alike.
		float broad = wet_noise(vec2(along*1.0,at.y*.125+7.0));
		float fine = wet_noise(vec2(along*4.0+31.0,at.y*.25));
		float run = smoothstep(.52,.86,broad*.62+fine*.46);
		c = mix(c,vec3(.050,.050,.044),run*.62);
		// The line where one day's concrete ended and the next began.
		float lift = abs(fract(at.y/1.2)-.5);
		c *= 1.0-.10*smoothstep(.485,.497,lift);
	} else if(facing.y>0.0) {
		c *= .86; // trodden and dusty on top
	}
	ALBEDO = c;
	NORMAL_MAP = texture(normal_tex,uv).rgb;
	NORMAL_MAP_DEPTH = .45;
	ROUGHNESS = .92;
	SPECULAR = .25;
	if(weather_ground_any()>0.0) {
		vec4 gw = clamp(weather_ground(at.xz),vec4(0.0),vec4(1.0));
		float open_sky = clamp(.62+facing.y*.7,0.0,1.0);
		float wet = smoothstep(0.0,.5,ground_wetness_lit(at.xz,(big-.5)*.8,facing))*open_sky;
		ALBEDO *= mix(1.0,mix(.62,.50,big),wet);
		ROUGHNESS = mix(ROUGHNESS,mix(.62,.42,smoothstep(.05,.5,gw.a)),wet);
	}
	if(COLOR.a<.5) { // the lens of a street lamp
		ALBEDO = COLOR.rgb*.6;
		ROUGHNESS = .3;
		EMISSION = pow(COLOR.rgb,vec3(2.2))*train_night_glow*7.0;
	}
}
