// The wake of a boat of game/sky_water_life.gd (agent skywater, docs/sky-water-life.md):
// thin foam flat on the water, moved with the boat by the same beat. Alpha-blended, a few
// square metres a boat; no depth written.
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_lambert, specular_disabled, shadows_disabled;
#include "sky_water_boat.gdshaderinc"

varying vec2 along;
varying float strength;

void vertex() {
	float clock = TIME + clock_shift;
	vec4 ic = INSTANCE_CUSTOM;
	along = VERTEX.xz;
	// A wake in proportion to the way on the boat (a poled boat barely marks the water; 3.3 m/s: full).
	strength = clamp((ic.b * 10.0 - .5) / 2.8, 0.0, 1.0) * COLOR.a * step(boat_h1(ic.r * 91.0) * .98, active - .01);
	vec4 place = boat_place(ic, clock);
	VERTEX = boat_turn(vec3(VERTEX.x, 0.0, VERTEX.z), place.w) + vec3(place.x, VERTEX.y, place.z);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float ripple = .55 + .45 * sin(along.y * 2.3 - TIME * 3.0 + along.x * 1.7) * sin(along.x * 3.1 + TIME * 1.3);
	ALBEDO = vec3(.78, .82, .82);
	ROUGHNESS = .6;
	ALPHA = clamp(strength * ripple, 0.0, .7);
}
