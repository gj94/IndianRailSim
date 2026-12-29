shader_type spatial;
// The leaves standing in a raft adrift (game/water_drift.gd).
render_mode diffuse_burley, cull_disabled, skip_vertex_transform;
#define RAFT
#include "res://game/shaders/water_leaf.gdshaderinc"
