shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Painted boards with lettering from assets/textures/tamil_signs.png (white on
// transparent): COLOR.rgb is the board, COLOR.a the ink (upper half dark red, lower cream) and
// whose board it is (game/tamil_towns.gd lettering).
// At night the boards are lit by their tube light (game/night_windows.gd
// drives window_night like the house windows).
uniform sampler2D letters : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float window_night = 0.0;
global uniform float weather_wetness;
uniform float window_occupancy = .7;
float hash(vec2 p) { return fract(sin(dot(floor(p),vec2(127.1,311.7)))*43758.5453); }
void fragment() {
	float ink=texture(letters,UV).a;
	vec3 ink_colour=COLOR.a>=.5 ? vec3(.55,.05,.04) : vec3(.97,.95,.86);
	vec3 board=COLOR.rgb;
	vec3 colour=mix(board,ink_colour,ink);
	ALBEDO=colour;
	// (Painted sheet: a film of rain shines on it and hardly darkens it.)
	ALBEDO*=1.0-.14*weather_wetness;
	ROUGHNESS=mix(.62,.16,weather_wetness);
	SPECULAR=mix(.3,.5,weather_wetness);
	// By name and colour, not by place: a board is lit whole or not at all.
	float own=hash(floor(UV*vec2(4.0,18.0))*7.0+vec2(floor(board.r*130.0),floor(board.b*70.0)));
	// A shop's board is lit while that shop is open (scenery_architecture.gdshader house_shop), most of them.
	float tone=fract(COLOR.a*2.0)*32.0;
	float shop=clamp((tone-3.0)/28.0,0.0,1.0);
	float on=tone<.6 ? step(.45,own) : (tone<2.0 ? 0.0 : step(.22,fract(shop*17.3)));
	float hour=tone<2.0 ? own : shop;
	float lit=window_night*on*smoothstep(hour*.20+.44,hour*.20+.47,window_occupancy);
	EMISSION=colour*lit*.55;
}
