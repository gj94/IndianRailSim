shader_type spatial;
// Station information TV. Near the live station it shows the rendered board
// (left half of the atlas departures, right half arrivals, one row of pages
// for each platform surface: board_group picks the screen's own); elsewhere, and far away, it
// shows an idle LCD with faint amber rows so distant screens still read as
// boards. The board texture has no mipmaps, so it is box-filtered over the
// pixel footprint to keep small text from sparkling.
render_mode cull_back, shadows_disabled;
global uniform float train_night_glow;
uniform sampler2D board_tex : source_color, filter_linear, repeat_disable;
uniform float page_offset = 0.0;
uniform float group_count = 1.0;
instance uniform float board_group = 0.0;
uniform vec3 live_centre = vec3(0.0);
uniform float live_radius = 0.0;
varying vec3 wpos;
varying float centre_d;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	vec3 o = (MODEL_MATRIX * vec4(0.0,0.0,0.0,1.0)).xyz;
	centre_d = length(o - live_centre);
}

vec3 idle(vec2 uv) {
	vec3 c = vec3(.012,.016,.024);
	if (uv.y < .15) return vec3(.04,.12,.30);
	float row = fract((uv.y - .225) / .0861);
	float line = step(.3, row) * step(row, .62) * step(.015, uv.x) * step(uv.x, .97);
	return c + vec3(1.0,.70,.16) * line * .22;
}

void fragment() {
	vec2 uv = vec2(UV.x, UV.y);
	vec3 col;
	float d = length(VERTEX);
	float live = (live_radius > 0.0 && centre_d < live_radius) ? 1.0 - smoothstep(60.0, 110.0, d) : 0.0;
	if (live > 0.0) {
		vec2 tuv = vec2(page_offset + uv.x * .5, (min(board_group, group_count - 1.0) + uv.y) / group_count);
		vec2 dx = dFdx(tuv) * .5, dy = dFdy(tuv) * .5;
		vec3 acc = vec3(0.0);
		for (int i = -1; i <= 1; i++)
			for (int j = -1; j <= 1; j++)
				acc += texture(board_tex, tuv + dx * float(i) * .66 + dy * float(j) * .66).rgb;
		col = mix(idle(uv), acc / 9.0, live);
	} else {
		col = idle(uv);
	}
	float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
	ALBEDO = vec3(.01);
	ROUGHNESS = .18;
	SPECULAR = .5;
	EMISSION = col * mix(2.2, 1.1, night);
}
