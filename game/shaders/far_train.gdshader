shader_type spatial;
// The far form of a vehicle (game/far_train.gd, docs/other-trains.md): the full model's own colour, metal,
// shade, roughness and lit windows, drawn once by tools/bake_far_trains.gd, on one closed skin.
uniform sampler2D colour : source_color, filter_linear_mipmap_anisotropic, repeat_disable; // paint; a: metal
uniform sampler2D finish : filter_linear_mipmap_anisotropic, repeat_disable; // r shade, g lit window (twice its share of the glow), b roughness
global uniform float weather_wetness;  // game/weather_wet.gd
global uniform float train_night_glow; // 0 by day .. 1.8 at night (game/day_night.gd)
void fragment() {
	vec4 c = texture(colour, UV);
	vec3 f = texture(finish, UV).rgb;
	float wet = weather_wetness * smoothstep(.13, .24, f.b);
	ALBEDO = c.rgb * mix(1.0, .86, wet);
	METALLIC = c.a;
	ROUGHNESS = mix(f.b, f.b * .35, wet);
	AO = f.r;
	EMISSION = vec3(1.0, .95, .84) * train_night_glow * f.g * .5;
}
