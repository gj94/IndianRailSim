shader_type spatial;
// Rafts of water hyacinth adrift (game/water_drift.gd): the mat's own leaves on a disc that follows its beat.
render_mode diffuse_burley, cull_back, skip_vertex_transform;
#define RAFT
#include "res://game/shaders/water_mat.gdshaderinc"
