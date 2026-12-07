shader_type spatial;
// The red lens of a train's tail lamp, lit: the battery LED flasher hung on the last
// coach (flashing, in step with its glare in train_lamp_glare.gdshader) or a cab's own
// red tail lamps (steady). Unshaded so it reads as a lit LED by day as well; at night
// the glare quad beside it gives the halo. One material per kind, shared
// (game/coach_ends.gd).
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
uniform bool flashing = false;
// Deep red: with more green the tonemapped lens read orange by day.
uniform vec4 lit : source_color = vec4(1.0, .018, .012, 1.0);
uniform vec4 dark : source_color = vec4(.16, .018, .014, 1.0);
uniform float energy = 1.4;   // brighter clips towards orange-white under the tonemapper
void fragment() {
	// A round lens on a square quad.
	float r = length(UV - vec2(.5)) * 2.0;
	if (r > 1.0) discard;
	float on = flashing ? step(.5, fract(TIME * .85)) : 1.0;
	// LEDs are brightest at the middle of the lens.
	ALBEDO = mix(dark.rgb, lit.rgb * energy * (1.15 - .35 * r * r), on);
}
