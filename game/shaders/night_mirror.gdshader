shader_type spatial;
// Windows that mirror the inside (docs/window-mirrors.md, game/night_mirror.gd). What a flat pane mirrors is the coach itself
// turned over in the pane: a second coach outside it, seen through the window. A small picture of that coach is drawn from
// where the eye is; here the pane adds as much of it to the land behind as glass throws back.
// (Added by taking away what is negative: so the same drawing marks the place for temporal anti-aliasing.)
render_mode unshaded, blend_sub, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform sampler2D picture : filter_linear, repeat_disable;
uniform vec3 pane_normal = vec3(1.0, 0.0, 0.0); // in the world
uniform float gap = 0.0;            // metres to a second pane outside this one, 0 for none
uniform float second = 0.0;         // what comes back of its image, against the first's
uniform float first = 1.0;
uniform mat3 turned = mat3(1.0);    // from the view now to the view the picture was drawn in: the head may have turned since
uniform float wider = 1.0;          // the picture's reach against the view's
uniform vec3 tint = vec3(1.0);
uniform float haze = 0.0;           // 0 clean and dry .. 1 wet or fogged: the picture goes soft
uniform float mark = 0.001;         // MARKED: the image stands still while the land runs past behind it (game/weather_rain_taa.gd)

// What a pane throws back of light that meets it at this slant (1 square on): both faces of a sheet of glass, light of
// every polarisation, n = 1.52.
float pane_mirror(float slant) {
	float c = clamp(slant, 0.02, 1.0);
	float t = sqrt(1.0 - (1.0 - c * c) / (1.52 * 1.52));
	float s = (c - 1.52 * t) / (c + 1.52 * t);
	float p = (t - 1.52 * c) / (t + 1.52 * c);
	float r = 0.5 * (s * s + p * p);
	return 2.0 * r / (1.0 + r);
}

vec3 seen(vec2 uv, vec2 screen) {
	vec3 c = texture(picture, uv).rgb;
	if (haze > 0.01) {
		vec2 r = haze * vec2(0.006 * screen.y / screen.x, 0.006);
		c = (c * 2.0 + texture(picture, uv + r).rgb + texture(picture, uv - r).rgb + texture(picture, uv + vec2(r.x, -r.y)).rgb + texture(picture, uv - vec2(r.x, -r.y)).rgb) / 6.0;
	}
	return c;
}

// Where in the picture a place in the view stands. (The projection has y downwards already, as the picture has.)
vec2 drawn_at(vec3 p, mat4 projection) {
	vec4 q = projection * vec4(turned * p, 1.0);
	return q.xy / q.w * 0.5 / wider + 0.5;
}

void fragment() {
	vec3 n = normalize((VIEW_MATRIX * vec4(pane_normal, 0.0)).xyz);
	vec3 ray = normalize(VERTEX);
	vec3 c = seen(drawn_at(VERTEX, PROJECTION_MATRIX), VIEWPORT_SIZE) * first;
	if (gap > 0.0) {
		// The second pane's image stands twice the gap further out; most of what is seen in it is about two metres beyond the pane.
		vec3 p = VERTEX + ray * 2.0;
		vec2 moved = drawn_at(p, PROJECTION_MATRIX) - drawn_at(p + n * sign(dot(n, ray)) * gap * 2.0, PROJECTION_MATRIX);
		c += texture(picture, drawn_at(VERTEX, PROJECTION_MATRIX) + moved).rgb * second;
	}
	c *= tint * pane_mirror(abs(dot(ray, n)));
	// Only where the image is bright enough to be seen smeared: elsewhere the land behind keeps its anti-aliasing.
	float m = max(c.r, max(c.g, c.b)) > 0.02 ? mark : min(mark, 0.001);
	ALBEDO = -c / m;
	ALPHA = m;
}
