shader_type spatial;
// Road vehicles (game/road_vehicles.gd, game/geographic_road_traffic.gd), one MultiMesh per
// kind and detail level. Vertex colour alpha is the surface class (road_vehicles.gd CLASS
// consts / 15); INSTANCE_CUSTOM.rgb is the vehicle's paint, .a its accent index (0-15)
// plus 16 while it brakes. Lamps glow from the material's `night` (0 day .. 1 night):
// emissive surfaces only, no lights.
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform float night : hint_range(0.0, 1.0) = 0.0;
// Reads only the camera's wetness, never a place's: no ground or land map sampler bound.
#ifndef WEATHER_GROUND_NO_MAPS
#define WEATHER_GROUND_NO_MAPS
#endif
#include "res://game/shaders/weather_wet.gdshaderinc"

const vec3 ACCENTS[16] = vec3[16](vec3(.035,.035,.035), vec3(.93,.72,.07), vec3(.10,.42,.20), vec3(.90,.89,.84),
	vec3(.70,.07,.05), vec3(.09,.22,.62), vec3(.42,.06,.10), vec3(.86,.80,.62),
	vec3(.55,.12,.40), vec3(.95,.45,.06), vec3(.25,.55,.70), vec3(.45,.40,.32),
	vec3(.62,.64,.62), vec3(.80,.18,.25), vec3(.20,.30,.20), vec3(.60,.30,.15));

varying flat float surface;
varying flat float braking;
varying vec3 tone;

void vertex() {
	surface = floor(COLOR.a * 15.0 + .5);
	float code = INSTANCE_CUSTOM.a;
	braking = step(15.5, code);
	int accent = int(mod(floor(code + .5), 16.0));
	vec3 colour = COLOR.rgb;
	if (surface == 1.0) {
		colour *= INSTANCE_CUSTOM.rgb;
	} else if (surface == 2.0) {
		colour *= ACCENTS[accent];
	}
	tone = colour;
}

void fragment() {
	vec3 albedo = tone;
	float rough = .78;
	float metal = 0.;
	float spec = .45;
	vec3 glow = vec3(0.);
	if (surface == 1. || surface == 2.) {
		// Painted panels: glossy, a little dulled by road dust.
		rough = .36;
		spec = .55;
	} else if (surface == 3.) {
		albedo = vec3(.018, .024, .028);
		rough = .05;
		spec = .9;
	} else if (surface == 4.) {
		albedo = vec3(.82);
		rough = .15;
		spec = .8;
		glow = vec3(1., .92, .76) * night * 6.;
	} else if (surface == 5.) {
		rough = .25;
		glow = vec3(1., .05, .02) * (night * 1.8 + braking * (1.2 + night * 2.));
	} else if (surface == 6.) {
		rough = .93;
		spec = .2;
	} else if (surface == 7.) {
		metal = .75;
		rough = .32;
	} else if (surface == 8.) {
		rough = .62;
		spec = .35;
	} else if (surface == 9.) {
		rough = .3;
		glow = vec3(1., .45, .05) * night * .5;
	} else if (surface == 10.) {
		// A bus's windows: tube lights inside at night.
		albedo = vec3(.02, .026, .03);
		rough = .08;
		spec = .8;
		glow = vec3(.75, .88, .80) * night * .55;
	}
	if (weather_wetness > 0.0 && surface != 4. && surface != 5.) {
		// Rain (docs/wet-weather.md): wet paint and glass glossier, tyres and grime darker.
		float porous = surface == 6. || surface == 8. ? 1.0 : 0.0;
		albedo *= mix(1.0, mix(.86, .6, porous), weather_wetness);
		rough = mix(rough, mix(.08, .35, porous), weather_wetness);
		spec = mix(spec, .6, weather_wetness);
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = glow;
}
