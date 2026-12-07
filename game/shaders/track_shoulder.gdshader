shader_type spatial;
global uniform float extreme_detail;
#include "extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
// Cess path and formation edge beside the ballast. UV.x is metres outward of
// the bed's outer track centre (2.3 under the ballast toe, 3.55 at the cess
// edge, 4.45 at the buried foot of the formation slope); UV.y metres along.

render_mode cull_disabled;

uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D gravel_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Trodden murram: laterite, browned and dulled by dust and rain, not the raw
// pink-red of a fresh cut.
vec3 cess_soil(vec3 soil, float n) {
	float g = dot(soil, vec3(.3,.59,.11));
	return mix(vec3(g), soil, .30) * vec3(.62,.53,.44) * (.85 + n * .3);
}

// Spilled granite from the ballast toe, the same mineral and tone as the bed.
vec3 spilled_ballast(vec3 gravel) {
	float g = dot(gravel, vec3(.3,.59,.11));
	return mix(vec3(g), gravel, .25) * vec3(.20,.188,.172);
}

void fragment() {
	float lateral = UV.x;
	float n = texture(noise_tex, wpos.xz / 9.0).r;
	// The outer cess is broken by the field's grass, which grows in to the path.
	if (lateral > 3.0 + n * .9) {
		discard;
	}
	vec2 p = wpos.xz / 3.0;
	float spill = 1.0 - smoothstep(2.5, 2.95, lateral + (n - .5) * .5);
	vec3 soil = cess_soil(texture(soil_albedo, p).rgb, n);
	ALBEDO = mix(soil, spilled_ballast(texture(gravel_albedo, wpos.xz / 6.0).rgb), spill);
	NORMAL_MAP = texture(soil_normal, p).rgb;
	ROUGHNESS = 0.95;
	if(extreme_detail>0.0) {
		float strength = clamp(extreme_detail,0.0,1.0);
		// Metre UVs stay continuous across 64 m chunks and floating origins.
		vec2 metres = vec2(lateral,UV.y);
		vec2 soil_p = metres/3.0;
		vec2 spill_p = metres/6.0;
		float stable_noise = texture(noise_tex,metres/9.0).r;
		float spill_m = 1.0-smoothstep(2.5,2.95,lateral+(stable_noise-.5)*.5);
		vec3 soil_m = cess_soil(texture(soil_albedo,soil_p).rgb,stable_noise);
		vec3 gravel = spilled_ballast(texture(gravel_albedo,spill_p).rgb);
		ALBEDO = mix(ALBEDO,mix(soil_m,gravel,spill_m),strength);
		float resolved = extreme_detail_filter(metres*24.0);
		vec3 soil_bump = texture(soil_normal,soil_p).rgb;
		// No gravel normal is bound to this shader. Do not stamp laterite
		// stone relief onto exposed granite or invent a replacement map.
		soil_bump = mix(soil_bump,vec3(.5,.5,1.0),spill_m*.82+(1.0-spill_m)*(1.0-resolved)*.8);
		NORMAL_MAP = mix(NORMAL_MAP,soil_bump,strength);
		ROUGHNESS = mix(ROUGHNESS,mix(.96,.89,spill_m),strength);
	}
	if(weather_wetness>0.0) {
		// Rain (docs/wet-weather.md): the trodden murram soaks dark red-brown and slick;
		// water stands in the path's hollows along the cess, ringing with the rain.
		float wet = weather_wetness;
		float spill_now = 1.0 - smoothstep(2.5, 2.95, lateral + (n - .5) * .5);
		ALBEDO *= mix(1.0, mix(.52, .62, spill_now), wet);
		ROUGHNESS = mix(ROUGHNESS, mix(.32, .38, spill_now), wet);
		SPECULAR = mix(SPECULAR, .45, wet);
		if(weather_water.x>0.0) {
			float gather = (1.0-smoothstep(.0, .45, abs(lateral-3.05)))*.55 - spill_now*.6;
			vec2 water = wet_puddle(wpos.xz, gather, vec2(1.0));
			vec2 slope = wet_ripples(wpos.xz, weather_water.y, TIME)*water.x;
			ALBEDO *= mix(1.0, .55, water.y*.5+water.x*.5);
			ROUGHNESS = mix(ROUGHNESS, .03+.05*weather_water.y, water.x);
			AO = min(AO, wet_puddle_ambient(water.x));
			NORMAL_MAP = mix(NORMAL_MAP, vec3(.5,.5,1.0), water.x);
			NORMAL = normalize(mix(NORMAL, wet_water_normal(vec2(0.0), VIEW_MATRIX), water.x)+(VIEW_MATRIX*vec4(-slope.x,0.0,-slope.y,0.0)).xyz);
		}
		EMISSION = wet*wet_light_reflections(VERTEX, wet_mapped_normal(NORMAL, TANGENT, BINORMAL, NORMAL_MAP, NORMAL_MAP_DEPTH), VIEW_MATRIX, ROUGHNESS);
	}
}
