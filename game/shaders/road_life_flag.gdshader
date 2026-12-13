shader_type spatial;
// The level-crossing gateman's hand flag (game/road_life.gd flag_mesh(), one MultiMesh):
// INSTANCE_CUSTOM.rgb is the cloth's colour (green: the line is clear), vertex colour the
// stick's. The cloth (UV.x 0 at the stick .. 1 at the fly) flutters in the vertex shader;
// nothing is computed on the CPU. At night the cloth does not show (the lamp does).
render_mode cull_disabled, diffuse_burley, specular_disabled, shadows_disabled;

varying vec3 tone;

void vertex() {
	float cloth = step(.001, UV.x);
	float phase = TIME * 7.0 + INSTANCE_CUSTOM.a * 6.283 - UV.x * 5.0;
	// The fly end swings most; a slow droop and lift with the wind's gusts.
	VERTEX.z += cloth * UV.x * (.07 * sin(phase) + .03 * sin(phase * 1.7 + 1.3));
	VERTEX.y -= cloth * UV.x * UV.x * (.06 + .04 * sin(TIME * 1.3 + INSTANCE_CUSTOM.a * 9.0));
	tone = mix(COLOR.rgb, INSTANCE_CUSTOM.rgb, cloth);
}

void fragment() {
	ALBEDO = tone;
	ROUGHNESS = .9;
}
