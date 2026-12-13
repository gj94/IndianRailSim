shader_type spatial;
render_mode unshaded, cull_disabled;
// A coconut palm's shadow caster (game/trackside_assets.gd: a position-only mesh drawn for
// shadows alone) moving as the palm does (agent motion, docs/world-motion.md): the same
// wm_palm() as its fronds and trunk, so the shadow of a frond rides on the ground with it.
// Nothing of it is ever seen but its shadow.
#include "res://game/shaders/world_motion.gdshaderinc"
uniform vec3 frond_crown = vec3(.99, 11.74, 0.0);
uniform float frond_reach = 4.5;
void vertex() {
	// No fade with distance here: in a shadow pass the camera is the light's, not the eye's, and
	// beyond the 52 m where the palm itself stops moving a shadow's few centimetres cannot be seen.
	VERTEX += wm_palm(VERTEX, MODEL_MATRIX, frond_crown, frond_reach, true, 1.0);
}
void fragment() {
	ALBEDO = vec3(0.0);
}
