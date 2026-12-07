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
	if (weather_wetness > 0.0) {
		// Rain (docs/wet-weather.md): painted steel and boards glossy and a little darker.
		// Under a shed most of it stays dry; the roofed side of the column line cannot be
		// told here, so the film is half strength.
		ALBEDO *= mix(1.0, .86, weather_wetness * .6);
		ROUGHNESS = mix(ROUGHNESS, .22, weather_wetness * .6);
	}
}
