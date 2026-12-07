shader_type canvas_item;
// The wet track a running drop leaves on the windscreen film (game/windshield_view.gd): a soft
// dot added to the mist (micro-droplets) and a little to the sheet; alpha 0 with premultiplied
// blending adds to RGB and leaves the wipe seed in A untouched.
render_mode blend_premul_alpha, unshaded;

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float a = (1.0 - smoothstep(0.4, 1.0, d)) * COLOR.a;
	COLOR = vec4(a * 0.55, 0.0, a * 0.08, 0.0);
}
