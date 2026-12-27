shader_type spatial;
// Water in a level crossing's flangeways (game/level_crossing_view.gd, 9 Dec 2026,
// docs/wet-weather.md "Roads"): a sheet under the panels, 1.5 cm below the groove's floor
// when dry (hidden), rising with the standing water at the crossing (the ground water map) to a
// few millimetres under the deck in long heavy rain. Only the flangeways and the panel joints
// show it: dark water that keeps the sky and the lamps, rings where the rain falls.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://game/shaders/weather_wet.gdshaderinc"
#include "res://game/shaders/weather_passing.gdshaderinc"
varying float fill;
varying vec3 scene;

void vertex() {
	fill = 0.0;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (weather_ground_any() > 0.0) {
		vec4 g = weather_ground(w.xz);
		// A groove fills from the first real rain (the film runs into it) and brims in a downpour.
		fill = clamp(max(g.b * 1.3, g.r * .45 + g.a * .3), 0.0, 1.0);
	}
	// The flanges of a train on the crossing throw most of it out; it seeps back in some seconds.
	if (passing_any() && fill > .01) fill *= 1.0 - .75 * passing_push(w.xz);
	// 1.5 cm under the floor dry; up to 6 cm deep (the deck is 7 cm above the floor).
	VERTEX.y += fill > .01 ? .015 + fill * .06 : 0.0;
	scene = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = scene.xz;
	float footprint = length(fwidth(xz));
	vec4 g = weather_ground_any() > 0.0 ? weather_ground(xz) : vec4(0.0);
	vec2 slope = wet_ripples_at(xz, g.a, TIME, footprint);
	if (passing_any()) slope += passing_water_slope(xz);
	ALBEDO = vec3(.025, .022, .018);
	ROUGHNESS = .04 + .06 * g.a;
	SPECULAR = .5;
	NORMAL = wet_water_normal(slope, VIEW_MATRIX);
	AO = wet_puddle_ambient(1.0);
	EMISSION = wet_light_reflections(VERTEX, NORMAL, VIEW_MATRIX, ROUGHNESS);
}
