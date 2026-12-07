shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
// Faces of the Walayar ghat's boards, plates, solar panels and lamp heads
// (game/ghat_boards.gd, game/elephant_works.gd): one atlas (assets/textures/ghat/
// ghat_boards.png, tools/make_ghat_atlas.gd), one surface per tile.
// Vertex alpha: 1 painted face; 0 a solar lamp's LED head, lit from dusk to dawn
// (the stretch's solar lights burn all night; train_night_glow is 0 by day, 1.8 at night).
global uniform float train_night_glow;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;

void fragment() {
	vec3 face = texture(atlas, UV).rgb * COLOR.rgb;
	ALBEDO = face;
	ROUGHNESS = .62;
	SPECULAR = .4;
	if (COLOR.a < .5) {
		float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
		EMISSION = vec3(1.0, .93, .80) * 3.2 * smoothstep(.15, .6, night);
		ROUGHNESS = .3;
	}
}
