shader_type canvas_item;
// Drops on the "lens" head out (game/lens_drops.gd): each a large, out-of-focus water lens over
// part of the view: inside it the scene is shifted, flipped a little and blurred, with a brighter
// crescent where it catches the light and a faint dark edge. Presentation only.
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// x, y (screen uv), radius (fraction of the screen height), opacity.
uniform vec4 drops[6];
uniform int count = 0;

void fragment() {
	vec2 uv = SCREEN_UV;
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec3 base = texture(screen_tex, uv).rgb;
	vec3 col = base;
	float alpha = 0.0;
	for (int i = 0; i < count; i++) {
		vec4 d = drops[i];
		vec2 rel = (uv - d.xy) * vec2(aspect, 1.0) / max(d.z, 0.001);
		float r = length(rel);
		if (r >= 1.0) continue;
		// Soft edge: far out of focus.
		float body = 1.0 - smoothstep(0.55, 1.0, r);
		vec2 bend = -rel * d.z * 0.55 * (1.0 + r * r) / vec2(aspect, 1.0);
		vec3 seen = textureLod(screen_tex, clamp(d.xy + bend, vec2(0.001), vec2(0.999)), 3.0).rgb;
		seen *= mix(1.0, 0.72, smoothstep(0.7, 1.0, r));
		float crescent = smoothstep(0.55, 0.85, r) * (1.0 - smoothstep(0.85, 1.0, r)) * (1.0 - smoothstep(-0.6, 0.0, rel.y));
		seen += vec3(0.08) * crescent;
		col = mix(col, seen, body * d.w);
		alpha = max(alpha, body * d.w);
	}
	COLOR = vec4(col, alpha);
}
