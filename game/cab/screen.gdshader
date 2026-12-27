shader_type spatial;
// A screen in a cab: its picture gives its own light. A viewport's texture has no smaller copies
// of itself, so small figures would crawl when it is seen from the seat: every pixel takes the
// mean of sixteen spots of the picture it covers.
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
uniform sampler2D picture : source_color, filter_linear, repeat_disable, hint_default_black;
uniform vec2 picture_size = vec2(512.0, 384.0);
uniform float light = 1.0;

void fragment() {
	vec2 across = dFdx(UV), down = dFdy(UV);
	vec3 sum = vec3(0.0);
	if (length(across * picture_size) < 1.1 && length(down * picture_size) < 1.1) {
		sum = textureLod(picture, UV, 0.0).rgb;
	} else {
		for (int i = 0; i < 4; i++)
			for (int j = 0; j < 4; j++)
				sum += textureLod(picture, UV + across * (float(i) - 1.5) * 0.25 + down * (float(j) - 1.5) * 0.25, 0.0).rgb;
		sum /= 16.0;
	}
	ALBEDO = sum * light;
}
