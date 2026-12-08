shader_type canvas_item;
// The track a running drop leaves on the windscreen film (game/windshield_view.gd): it takes
// the beads in its way with it, so behind it is a streak of clear wet glass through the beaded
// field, which beads over again as the rain goes on. A soft dot subtracted from the mist (R);
// the smear, the sheet and the wipe seed in A are left alone.
render_mode blend_sub, unshaded;

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float a = (1.0 - smoothstep(0.35, 1.0, d)) * COLOR.a;
	COLOR = vec4(a * 1.6, 0.0, 0.0, 0.0);
}
