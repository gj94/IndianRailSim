shader_type spatial;
global uniform float extreme_detail;
#include "res://game/shaders/extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
#include "res://game/shaders/land_wet.gdshaderinc"
#include "res://game/shaders/track_wear.gdshaderinc"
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
	// The same colours as the path beyond it (geographic_ground.gdshaderinc murram).
	float g = dot(soil, vec3(.299,.587,.114));
	vec3 grit = mix(vec3(g/.071), soil/vec3(.130,.049,.027), .35);
	return min(grit, vec3(2.0)) * vec3(.165,.100,.058) * (.8 + n * .4);
}

// Spilled granite from the ballast toe, the same mineral and tone as the bed.
vec3 spilled_ballast(vec3 gravel) {
	float g = dot(gravel, vec3(.3,.59,.11));
	return mix(vec3(g), gravel, .25) * vec3(.20,.188,.172);
}

// The time by way of a function: read in fragment() or vertex() itself, the engine takes everything drawn with this for
// moving, and every lamp with a shadow in whose reach it lies draws that shadow anew in every frame (docs/performance.md).
float clock_now() { return TIME; }
void fragment() {
	float lateral = UV.x;
	float footprint = length(fwidth(wpos.xz));
	float n = texture(noise_tex, wpos.xz / 9.0).r;
	// The outer cess is broken by the field's grass, which grows in to the path.
	float tuft = texture(noise_tex, wpos.xz / 2.7 + vec2(.27,.51)).r;
	if (lateral > 3.0 + n * .45 + smoothstep(.3, .7, tuft) * .45) {
		discard;
	}
	vec2 p = wpos.xz / 3.0;
	float spill = 1.0 - smoothstep(2.5, 2.95, lateral + (n - .5) * .5);
	vec3 soil = cess_soil(texture(soil_albedo, p).rgb, n);
	float stones = 0.0;
	if (track_wear > 0.0) {
		// Track wear (docs/track-wear.md): the spill frays into the cess in tongues and
		// scattered stones lie out on the path, in metres along the road (never the origin).
		float fray = texture(noise_tex, vec2(lateral, UV.y) / 1.6).r;              // +1 lookup
		spill = 1.0 - smoothstep(2.45, 2.95, lateral + (n - .5) * .5 + (fray - .5) * .7);
		float speck = texture(noise_tex, vec2(lateral * 2.3, UV.y * 1.9) + .37).r;  // +1 lookup
		stones = smoothstep(.71, .75, speck) * (1.0 - smoothstep(2.7, 3.4, lateral)) * (1.0 - spill);
	}
	ALBEDO = mix(soil, spilled_ballast(texture(gravel_albedo, wpos.xz / 6.0).rgb), max(spill, stones * .7));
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
	if(weather_ground_any()>0.0) {
		// Rain (docs/wet-weather.md "The land in the rain"), from the ground water map here:
		// the trodden murram darkens with the first drops in spots, soaks a deep red-brown and
		// goes to slick mud as the soil saturates; water stands in the path's hollows along the
		// cess, ringing with the rain. The spilled ballast only darkens.
		vec4 gw = land_water(wpos.xz);
		float spill_now = 1.0 - smoothstep(2.5, 2.95, lateral + (n - .5) * .5);
		float gather = (1.0-smoothstep(.0, .45, abs(lateral-3.05)))*.55 - spill_now*.6 + land_gather(wpos.xz)*.6;
		float wet = land_wetness(wpos.xz, gw, gather, footprint);
		// (The red earth stays dark for hours by what it has soaked up; the spilled stones by their film.)
		float dark = max(wet, (1.0-spill_now)*.85*smoothstep(.10, .45, gw.y));
		ALBEDO *= mix(1.0, mix(.50, .62, spill_now), dark);
		ALBEDO = mix(ALBEDO, ALBEDO*vec3(1.05,.95,.88), wet*(1.0-spill_now));
		ROUGHNESS = mix(ROUGHNESS, mix(mix(.55, .32, film_sheet(gw)), mix(.55, .34, film_sheet(gw)), spill_now), wet);
		SPECULAR = mix(SPECULAR, .45, wet);
		float mud = (1.0-spill_now)*smoothstep(.35, .85, gw.y)*wet;
		ROUGHNESS = mix(ROUGHNESS, .15, mud*.8);
		ALBEDO *= mix(1.0, .85, mud);
		float water_now = 0.0;
		if(gw.z>.002) {
			vec3 water = land_puddle_depth(wpos.xz, gather+mud*.3, gw.z);
			if(water.x+water.y>0.0) {
				vec2 slope = wet_ripples_at(wpos.xz, gw.w, clock_now(), footprint)*water.x;
				// A soaked darker shore; the mirror only where the water is whole (no pale rim).
				float whole = water.x*mix(.5, 1.0, water.z);
				ALBEDO *= mix(1.0, .52, max(water.y*.75, water.x));
				ALBEDO = mix(ALBEDO, land_muddy_water(0.0)*.8, mix(water.z, 1.0, .4)*water.x*smoothstep(.30,.85,gw.z)*.75);
				ROUGHNESS = mix(mix(ROUGHNESS, .26, water.y), .03+.05*gw.w, whole);
				AO = min(AO, wet_puddle_ambient(water.x));
				NORMAL_MAP = mix(NORMAL_MAP, vec3(.5,.5,1.0), whole);
				NORMAL = normalize(mix(NORMAL, wet_water_normal(vec2(0.0), VIEW_MATRIX), whole)+(VIEW_MATRIX*vec4(-slope.x,0.0,-slope.y,0.0)).xyz);
				water_now = water.x;
			}
		}
		// The water going down leaves silt and tide lines along the path.
		vec2 tide = tide_mark(land_puddle_level(wpos.xz, gather+mud*.3)-.03, gw)*(1.0-water_now)*(1.0-spill_now*.7);
		if(tide.x+tide.y>0.0) {
			ALBEDO = mix(ALBEDO, vec3(.235,.165,.105)*(1.0-.4*wet), clamp(tide.x*.45+tide.y*.4, 0.0, 1.0));
			ROUGHNESS = mix(ROUGHNESS, .8, tide.x*(1.0-wet)*.7);
		}
		EMISSION = max(wet, water_now)*wet_light_reflections(VERTEX, wet_mapped_normal(NORMAL, TANGENT, BINORMAL, NORMAL_MAP, NORMAL_MAP_DEPTH), VIEW_MATRIX, ROUGHNESS);
	}
}
