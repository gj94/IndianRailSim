// Where a vehicle's side is open (an open doorway, a grille, an open window): no water is
// drawn there (game/train_body_profiles.gd `holes` and `doors`, set by
// game/train_body_water.gd). In the vehicle model's frame: rail top y = 0, length along z, the
// side by the sign of x. Shared by train_body_drop.gdshader and train_body_fall.gdshader.
// Presentation only.
#ifndef TRAIN_BODY_HOLES
#define TRAIN_BODY_HOLES
// The body frame comes from each node itself, so one material serves any number of cars and
// both orientations (in the game one simulation's MultiMeshes are drawn under every car of a
// train): the shader works out the world-to-model transform (body_frame, a mat4) in the
// vertex stage from MODEL_MATRIX and the instance's own local position (body_frame_from: in a
// MultiMesh NODE_POSITION_WORLD is the instance's position here); what the node cannot tell is set per
// node: body_place = (side, z): the node's mirror (+1, or -1 for the -x side's copies) and where
// along the model its origin is (the tile's start). Copies of the layer under other cars take
// the same value as the node they copy.
instance uniform vec2 body_place = vec2(1.0, 0.0);
// How much of the simulated water this side of this car has (0..1, game/weather_body_water.gd
// from the car's own history): a side in the lee, under a platform roof or only just caught by
// the rain shows fewer of the shared drops, the same ones each time.
instance uniform float body_keep = 1.0;
// Each hole: z0, z1, y0, y1; its side (+1 the +x side, -1 the -x side, 0 both).
uniform vec4 holes[24];
uniform float hole_side[24];
uniform int hole_count = 0;

// The world-to-model transform of a node whose world axes (unit, the node's own x, y, z) and
// origin are given: the node's local frame, then its mirror and offset along the model.
mat4 body_frame_of(vec3 x, vec3 y, vec3 z, vec3 origin, vec2 place) {
	mat3 a = mat3(vec3(place.x, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0)) * transpose(mat3(x, y, z));
	vec3 t = -(a * origin) + vec3(0.0, 0.0, place.y);
	return mat4(vec4(a[0], 0.0), vec4(a[1], 0.0), vec4(a[2], 0.0), vec4(t, 1.0));
}
// The same from one of the node's instances: where it is in the world and in the node's own
// frame. (NODE_POSITION_WORLD inside a MultiMesh is the instance's own position on this
// renderer, not the node's, so each instance carries its local position:
// game/train_body_pack.gd.)
mat4 body_frame_from(vec3 x, vec3 y, vec3 z, vec3 inst_world, vec3 inst_local, vec2 place) {
	mat3 a = mat3(vec3(place.x, 0.0, 0.0), vec3(0.0, 1.0, 0.0), vec3(0.0, 0.0, 1.0)) * transpose(mat3(x, y, z));
	vec3 t = vec3(place.x * inst_local.x, inst_local.y, inst_local.z + place.y) - a * inst_world;
	return mat4(vec4(a[0], 0.0), vec4(a[1], 0.0), vec4(a[2], 0.0), vec4(t, 1.0));
}
vec3 body_point(mat4 frame, vec3 world) { return (frame * vec4(world, 1.0)).xyz; }
vec3 body_dir(mat4 frame, vec3 world_dir) { return mat3(frame) * world_dir; }
// The same from the frame's rows (as passed on to the fragment stage).
vec3 frame_point(vec4 x, vec4 y, vec4 z, vec3 world) { return vec3(dot(x.xyz, world) + x.w, dot(y.xyz, world) + y.w, dot(z.xyz, world) + z.w); }

bool hole_on_side(int i, float x) { return hole_side[i] == 0.0 || hole_side[i] * x > 0.0; }

// Is the model-frame point inside a hole (grown by `margin` metres)?
bool in_body_hole(vec3 m, float margin) {
	for (int i = 0; i < hole_count; i++) {
		vec4 h = holes[i];
		if (!hole_on_side(i, m.x)) continue;
		if (m.z > h.x - margin && m.z < h.y + margin && m.y > h.z - margin && m.y < h.w + margin) return true;
	}
	return false;
}

// Water running at m (model frame) along `dir` (model frame, unit), having run `run` metres
// since it formed: did it come down through a hole? Then it never was: the water reaching a
// hole's top edge leaves the body there. A run that formed below the hole's foot (the rain on
// the side under an open window) goes on: only one that has run further than its distance
// below the foot came through.
bool below_body_hole(vec3 m, vec3 dir, float run) {
	if (dir.y > -0.05) return false;
	for (int i = 0; i < hole_count; i++) {
		vec4 h = holes[i];
		if (!hole_on_side(i, m.x) || m.y >= h.z) continue;
		float back = (h.z - m.y) / -dir.y;
		if (run < back) continue;
		float z = m.z - dir.z * back;
		if (z > h.x && z < h.y) return true;
	}
	return false;
}

// How much of the lip's water falls under a hole that reaches down near the lip (0..1).
float lip_under_hole(vec3 m, float lip) {
	for (int i = 0; i < hole_count; i++) {
		vec4 h = holes[i];
		if (!hole_on_side(i, m.x)) continue;
		if (m.z > h.x && m.z < h.y && h.z < lip + 0.3) return 0.25;
	}
	return 1.0;
}
#endif
