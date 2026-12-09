shader_type spatial;
// Platform furniture batched by vertex colour. Alpha marks self-lit faces
// (indicator boards, kiosk interiors) that glow at night through the shared
// train_night_glow global (0 by day, 1.8 at full night).
global uniform float train_night_glow;
#include "res://game/shaders/weather_wet.gdshaderinc"
uniform sampler2D grain : hint_roughness_r, filter_linear_mipmap, repeat_enable;
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment() {
	float lit = 1.0 - COLOR.a;
	float g = texture(grain, wpos.xz * .9 + wpos.y * .37).r;
	ALBEDO = COLOR.rgb * mix(.9, 1.06, g);
	ROUGHNESS = mix(.62, .82, g);
	METALLIC = 0.0;
	EMISSION = COLOR.rgb * lit * (.25 + 2.4 * clamp(train_night_glow / 1.8, 0.0, 1.0));
	if (weather_ground_any() > 0.0) {
		// Rain (docs/wet-weather.md): painted steel and boards glossy and a little darker, from
		// the ground water map here. Under a shed most of it stays dry; the roofed side of the
		// column line cannot be told here, so the film is half strength, upward faces more.
		vec4 gw = weather_ground(wpos.xz);
		float up = clamp(normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz).y, 0.0, 1.0);
		// Upward faces in the open (the yellow strip on the coping) take the full film.
		float wet = weather_ground_patchy(wpos.xz, gw.r, 0.0) * mix(.5, 1.0, up);
		// Paint on the coping (the yellow line) darkens and shines; posts and boards less.
		ALBEDO *= mix(1.0, mix(.86, .68, up), wet);
		ROUGHNESS = mix(ROUGHNESS, mix(.22, .08, up * smoothstep(.4, .9, gw.a)), wet);
	}
}
