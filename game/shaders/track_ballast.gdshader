shader_type spatial;
global uniform float extreme_detail;
#include "res://game/shaders/extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_pos;
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz; }
void fragment() {
	vec2 p = UV / 6.0; // captured aggregate resolves to roughly 30–60 mm stones
	vec3 gravel = texture(albedo_tex,p).rgb;
	float macro = sin(world_pos.x*.075+sin(world_pos.z*.33))*sin(world_pos.z*.11+world_pos.x*.024);
	if(extreme_detail>0.0) {
		// Track UVs are lateral/longitudinal metres, retained across chunks and
		// floating-origin shifts. Do not move the photographed aggregate scale.
		macro = sin(UV.x*.075+sin(UV.y*.33))*sin(UV.y*.11+UV.x*.024);
	}
	float grey = dot(gravel,vec3(.3,.59,.11));
	// Weathered Indian granite ballast: dark grey-brown, well below the pale
	// PSC sleepers. The photographed aggregate keeps its stone-to-stone range.
	gravel = mix(vec3(grey),gravel,.25)*vec3(.20,.188,.172);
	float across = abs(UV.x);
	// Brake/wheel rust settles under the rails and fastenings ...
	float rust = exp(-pow((across-.874)/.30,2.0))*(.75+.25*sin(UV.y*.9+sin(UV.y*.23)*3.0));
	// ... the four-foot is dirtier (droppings, brake dust) ...
	float oil = (1.0-smoothstep(.55,.95,across))*(.65+.35*sin(UV.y*.15)); // never reversed edges (Direct3D 12)
	// ... and the shoulders and slopes carry laterite dust from the cess.
	float dust = smoothstep(1.75,2.6,across)*(.55+.45*sin(world_pos.x*.21+sin(world_pos.z*.17)*2.0));
	vec3 col = mix(gravel,gravel*vec3(.95,.60,.38),rust*.70);
	col *= 1.0-oil*.22;
	col = mix(col,vec3(.17,.135,.105)*(.8+grey*.6),dust*.30);
	ALBEDO = col*(1.0+macro*.10);
	NORMAL_MAP = texture(normal_tex,p).rgb;
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = max(.88,texture(rough_tex,p).r);
	SPECULAR = .18;
	if(extreme_detail>0.0) {
		float strength = clamp(extreme_detail,0.0,1.0);
		float resolved = extreme_detail_filter(UV*20.0);
		// The dark interstices come from the same photograph as the stone
		// faces, not an unrelated noise layer or fabricated sleeper shadows.
		float interstice = (1.0-smoothstep(.14,.34,grey))*resolved;
		ALBEDO *= 1.0-interstice*.09*strength;
		// The old max(.88, rough) flattened this asset's entire roughness map.
		// Recover a restrained dry-granite range without making gravel wet.
		float stone_roughness = clamp(.72+texture(rough_tex,p).r*.32,.82,.94);
		ROUGHNESS = mix(ROUGHNESS,mix(stone_roughness,.96,interstice),strength);
		// Resolve individual 30–60 mm facets nearby, then flatten their normal
		// energy before they become subpixel. Texture mipmaps remain enabled.
		NORMAL_MAP = mix(NORMAL_MAP,vec3(.5,.5,1.0),strength*(1.0-resolved)*.85);
	}
	if(weather_ground_any()>0.0) {
		// Rain (docs/wet-weather.md "The land in the rain"), from the ground water map here:
		// the dust film soaks dark, the gaps between the stones darkest, every stone face takes
		// a film of water (glossy tops, matte gaps), so the bed glistens under the sky and in a
		// headlight; laterite dust on the shoulders turns to dark red mud, and the cess side of
		// the shoulder, where the bed drains, is darkest. Ballast drains: never standing water.
		vec4 gw = clamp(weather_ground(world_pos.xz), vec4(0.0), vec4(1.0));
		// Drying crown-first (the shoulders, where the bed drains, last) and sun-side first.
		// Half a film already reads plainly wet (the front crossing the bed).
		float wet = smoothstep(0.0, .5, ground_wetness_lit(world_pos.xz, -.25-(1.0-smoothstep(1.2, 2.4, across))*.35, vec3(0.0, 1.0, 0.0)));
		float top = smoothstep(.20, .38, grey);
		float shoulder = smoothstep(1.9, 2.7, across);
		ALBEDO *= mix(1.0, mix(.42, .34, oil)*mix(.75, 1.0, top)*mix(1.0, .80, shoulder), wet);
		ALBEDO = mix(ALBEDO, ALBEDO*vec3(1.12, .86, .70), dust*wet*.5);
		// Dark stones with glints on the faces that catch the light, not a grey sheen of the
		// overcast over the whole bed (it read mid grey, near dry, by day).
		// Not under .26: lower, a crossing lamp turned the bed into a glittering pool at night.
		ROUGHNESS = mix(ROUGHNESS, mix(.62, .26, top), wet);
		SPECULAR = mix(SPECULAR, mix(.22, .5, top), wet);
		NORMAL_MAP_DEPTH = mix(NORMAL_MAP_DEPTH, 1.6, wet);
		// Signals and lamps glint off the wet stones (weather_reflections.gd).
		EMISSION = wet*.5*wet_light_reflections(VERTEX, wet_mapped_normal(NORMAL, TANGENT, BINORMAL, NORMAL_MAP, NORMAL_MAP_DEPTH), VIEW_MATRIX, ROUGHNESS);
	}
}
