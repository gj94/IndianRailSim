shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Painted boards with lettering from assets/textures/tamil_signs.png (white on
// transparent): COLOR.rgb is the board, COLOR.a picks the ink (1 dark red, 0 cream).
// At night about half the boards are lit by their tube light (game/night_windows.gd
// drives window_night like the house windows).
uniform sampler2D letters : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float window_night = 0.0;
uniform float window_occupancy = .7;
varying vec3 world_pos;
void vertex() { world_pos=(MODEL_MATRIX*vec4(VERTEX,1)).xyz; }
float hash(vec2 p) { return fract(sin(dot(floor(p),vec2(127.1,311.7)))*43758.5453); }
void fragment() {
	float ink=texture(letters,UV).a;
	vec3 ink_colour=COLOR.a>.5 ? vec3(.55,.05,.04) : vec3(.97,.95,.86);
	vec3 board=COLOR.rgb;
	vec3 colour=mix(board,ink_colour,ink);
	ALBEDO=colour;
	ROUGHNESS=.62;
	SPECULAR=.3;
	float lit=window_night*step(.45,hash(world_pos.xz*.08+vec2(board.r*13.0,board.b*7.0)));
	EMISSION=colour*lit*.55;
}
