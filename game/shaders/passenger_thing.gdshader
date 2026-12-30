shader_type spatial;
// What the new people hold (game/passenger_things.gd): the thing's own vertex colour, moved with the hand of its holder.
float has_thing(int k, float seed) { return 0.0; }
#include "res://game/shaders/passenger_motion.gdshaderinc"
void vertex() {
	float shows, roofed, open_sky, holds; vec4 head; vec3 v = VERTEX, n = NORMAL, along = TANGENT;
	person_pose(INSTANCE_CUSTOM.r, INSTANCE_CUSTOM, passenger_clock, BONE_INDICES, BONE_WEIGHTS, 0.0, v, n, along, shows, roofed, open_sky, holds, head);
	VERTEX = shows < 0.5 ? vec3(0.0, 1.0, 0.0) : v; NORMAL = normalize(n);
	COLOR.rgb = pow(COLOR.rgb, vec3(2.2));
}
void fragment() { ALBEDO = COLOR.rgb; ROUGHNESS = 0.6; SPECULAR = 0.35; }
