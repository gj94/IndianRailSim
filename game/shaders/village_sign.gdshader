shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Printed hoardings and painted boards of the village scenery (game/village_signs.gd):
// full-colour cells of assets/textures/village_signs.png, a little sun-faded and grimy
// toward the bottom. COLOR.a = 1: the face has lamps; at night (window_night, driven
// by game/night_windows.gd like the house windows) most of those are lit.
uniform sampler2D sign_atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float window_night = 0.0;
uniform float window_occupancy = .7;
#include "res://game/shaders/weather_ground.gdshaderinc"
varying vec3 world_pos;
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1)).xyz; }
float hash(vec2 p) { return fract(sin(dot(floor(p), vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}
void fragment() {
	vec3 c = texture(sign_atlas, UV).rgb;
	// Fade toward grey-white in the sun, streaks of monsoon grime.
	float fade = .10 + .12 * noise(world_pos.xz * .3 + world_pos.y);
	c = mix(c, vec3(.78, .77, .72), fade);
	float streak = noise(vec2((world_pos.x + world_pos.z) * 3.0, world_pos.y * .4));
	c *= mix(1.0, .80, smoothstep(.55, .9, streak));
	ALBEDO = c;
	ROUGHNESS = .7;
	SPECULAR = .3;
	if (weather_ground_any() > 0.0) {
		// In the rain (wetqa, 10 Dec 2026): the printed flex and the painted boards go a little
		// darker and glossy with the film at the place, as the walls and ground beside them do.
		vec4 gw = weather_ground(world_pos.xz);
		float wet = clamp(max(gw.r, gw.a * .6), 0.0, 1.0);
		ALBEDO *= mix(1.0, .82, wet);
		ROUGHNESS = mix(ROUGHNESS, .22, wet);
		SPECULAR = mix(SPECULAR, .5, wet);
	}
	float lit = window_night * COLOR.a * step(.3, hash(world_pos.xz * .05));
	EMISSION = c * lit * .6;
}
