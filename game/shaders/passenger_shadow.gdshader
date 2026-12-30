shader_type spatial;
// The new passengers as they stand in the sun's and the lamps' way (docs/people.md): a few hundred triangles, let in by IN metres. At the
// skin's own place so coarse a figure threw steps of 3 cm on the very shirt it stands for; an arm still shades the body, a head the chest.
render_mode cull_disabled, unshaded;
uniform float has_share[16];
float has_thing(int k, float seed) { return fract(seed * (311.7 + 97.31 * float(k)) + 0.37 * float(k)) < has_share[k] ? 1.0 : 0.0; }
#include "res://game/shaders/passenger_motion.gdshaderinc"
const float IN = 0.025;
void vertex() {
	float shows, roofed, open_sky, holds; vec4 head; vec3 v = VERTEX - NORMAL * IN, n = NORMAL, along = TANGENT;
	person_pose(INSTANCE_CUSTOM.r, INSTANCE_CUSTOM, passenger_clock, BONE_INDICES, BONE_WEIGHTS, COLOR.a, v, n, along, shows, roofed, open_sky, holds, head);
	VERTEX = shows < 0.5 ? vec3(0.0, 1.0, 0.0) : v; NORMAL = n;
}
void fragment() { ALBEDO = vec3(0.0); }
