// Boats under way on the backwaters and rivers, and moored ones rocking (agent skywater,
// 13 Dec 2026, docs/sky-water-life.md). The boat's beat is worked out here from its
// instance data and a clock (sky_water_boat.gdshaderinc); the man's stroke swings the mesh
// between its two poses (VERTEX and CUSTOM0.xyz).
shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
#include "sky_water_boat.gdshaderinc"
uniform float night = 0.0;

varying float lamp;

void vertex() {
	float clock = TIME + clock_shift;
	vec4 ic = INSTANCE_CUSTOM;
	vec3 v = VERTEX;
	if (stroke > 0.0) {
		// Under way: a long push and a quick recovery. Lying to (a fisherman at his lines): the
		// same movement, slow.
		float ph = clock * 6.2831853 / stroke * (ic.b > 0.0 ? 1.0 : .22) + ic.r * 40.0;
		float push = smoothstep(-.9, .9, sin(ph));
		v = mix(VERTEX, CUSTOM0.xyz, push);
	}
	// Not out (the water is up): drawn as nothing.
	v *= step(boat_h1(ic.r * 91.0) * .98, active - .01);
	VERTEX = boat_vertex(v, ic, clock);
	NORMAL = boat_turn(NORMAL, boat_place(ic, clock).w);
	// (A flame, not a bulb: it wavers.)
	lamp = (1.0 - step(.5, COLOR.a)) * night * step(.35, boat_h1(ic.r * 13.0)) * (.80 + .14 * sin(clock * 7.0 + ic.r * 60.0) + .06 * sin(clock * 17.0 + ic.r * 20.0));
	if (COLOR.a > .1 && COLOR.a < .4) {
		// The lamp's light from far: a disc turned to the eye, a few pixels wide; nothing by day.
		vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		view.xy += UV * max(.10, -view.z * .0026) * step(.5, lamp);
		VERTEX = (inverse(MODELVIEW_MATRIX) * view).xyz;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * (1.0 - lamp * .5);
	ROUGHNESS = .8;
	EMISSION = vec3(1.0, .62, .25) * lamp * 5.0;
}
