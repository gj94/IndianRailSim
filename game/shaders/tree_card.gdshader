shader_type spatial;
// The billboards of game/tree_models.gd. As scenery_impostor.gdshader, but the sun leaves no gloss on them: their normals lean
// to the sky, and a low sun lay on them as tan patches like bare rock. The sky's sheen stays: it is what makes leaves pale at noon.
render_mode cull_disabled, diffuse_burley, alpha_to_coverage, shadows_disabled, specular_disabled;
#include "res://game/shaders/scenery_impostor.gdshaderinc"
