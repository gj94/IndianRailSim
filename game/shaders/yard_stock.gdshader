shader_type spatial;
// Stabled stock in the yards (game/yard_stock.gd, docs/yard-scenery.md): a low hull
// wearing the fleet model's own picture, baked from the side, from above and from
// the ends (tools/bake_yard_stock.gd). Atlas alpha: 0 nothing (cut out), about .7
// window glass (glossy, reflects the sky), 1 the vehicle. Back faces are the dark
// inside of the shell, seen through a window or a gangway opening.
render_mode cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// At night, the yard's high-mast floodlights on the stock: a share of its own colour
// as emission (game/yard_scenery.gd sets it with the night; no light source).
uniform float flood = 0.0;
global uniform float weather_wetness;

void fragment() {
	vec4 t = texture(atlas, UV);
	if (FRONT_FACING) {
		float glass = 1.0 - smoothstep(.78, .92, t.a);
		ALBEDO = t.rgb;
		ROUGHNESS = mix(.6, .07, glass);
		SPECULAR = mix(.4, .65, glass);
		// Rain: the dusty paint darker and glossy, the roof most.
		ALBEDO *= 1.0 - .24 * weather_wetness * (1.0 - glass);
		ROUGHNESS = mix(ROUGHNESS, .14, weather_wetness * (1.0 - glass));
		EMISSION = t.rgb * vec3(1.0, .93, .8) * flood * (1.0 - glass * .8);
		ALPHA = t.a;
	} else {
		// Vertex colour 1: the inside of the hull. 0: a card (couplers, pantographs),
		// cut out from behind as from the front.
		ALBEDO = mix(t.rgb * .5, vec3(.018, .02, .022), COLOR.r);
		ROUGHNESS = 1.0;
		NORMAL = -NORMAL;
		ALPHA = mix(t.a, 1.0, COLOR.r);
	}
	ALPHA_SCISSOR_THRESHOLD = .35;
}
