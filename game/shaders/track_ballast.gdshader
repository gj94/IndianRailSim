shader_type spatial;
global uniform float extreme_detail;
#include "res://game/shaders/extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
#include "res://game/shaders/track_wear.gdshaderinc"
uniform sampler2D wear_noise_tex : filter_linear_mipmap, repeat_enable;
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
	float weed = 0.0;
	float wear_dark = 0.0;
	if(track_wear>0.0) {
		// Track wear (docs/track-wear.md). COLOR = (use, standing, switch grease),
		// UV2 = (chainage, road seed): fixed to the road, never to the floating origin.
		float use = COLOR.r;
		float stand = COLOR.g;
		float grease = COLOR.b;
		float stretch = wear_noise(UV2.x/53.0+UV2.y*977.0);       // lengths of 50-150 m
		float patchy = wear_noise(UV.y/6.5+UV.x*.23+UV2.y*61.0);  // patches of metres
		float blot = texture(rough_tex,UV*vec2(.31,.083)).r;       // +1 lookup: stains along the bed
		// Fresh lengths after deep screening on the running lines: pale grey-white granite.
		float fresh = (1.0-smoothstep(.10,.30,stretch))*use*(1.0-stand);
		// Fouled lengths: fines and laterite dust work up through the stones; loops,
		// sidings and station roads are fouled all through.
		float fouled = clamp(smoothstep(.55,.95,stretch)*.7+(1.0-use)*.55+stand*.35,0.0,1.0)*mix(.65,1.0,patchy);
		col = mix(col,col*vec3(1.34,1.36,1.40)+vec3(.012),fresh*.85);
		col = mix(col,col*vec3(.82,.72,.60),fouled*.85); // darker and browner, never paler
		// The four-foot: brake dust and oil, in drips, strongest where trains stand.
		float four = 1.0-smoothstep(.52,.86,across);
		float drip = smoothstep(.38,.78,blot+patchy*.3);
		wear_dark = four*(.24+stand*.66)*(.45+.55*drip);
		col = mix(col,vec3(.016,.014,.012)*(.8+grey),wear_dark*.88);
		// Slide chairs: grease dripped round the rails of a switch.
		float seat = exp(-pow((across-.874)/.25,2.0));
		col = mix(col,vec3(.022,.019,.016),grease*seat*(.4+.6*drip)*.85);
		// The toe: stones sink into the cess dust along a ragged edge, not a ruled line.
		// (Alpha is 0 where the bed runs on into a neighbouring track's: no toe there.)
		float toe = smoothstep(2.0,2.55,across+(patchy-.5)*.5+(blot-.5)*.4)*smoothstep(.9,1.0,COLOR.a);
		col = mix(col,col*vec3(.92,.62,.45),toe*.75);
		// Weeds through the stones: small scattered tufts on loops and sidings, thickest on
		// the shoulder and thinning towards the rails; only in the cribs (never where a
		// sleeper lies: UV.y is the road's s, sleepers sit at (i+.5) pitches), never on the
		// rail feet, never in a running line's crib, hardly any where trains stand all day.
		float pitch = 1000.0/1660.0;
		float from_sleeper = abs(fract(UV.y/pitch)-.5)*pitch;
		float crib = max(smoothstep(.17,.24,from_sleeper),smoothstep(1.40,1.50,across));
		float feet = smoothstep(.10,.17,abs(across-.874));
		float place = mix(.2,1.0,smoothstep(1.0,2.2,across));
		float weedy = (1.0-use)*(.35+.50*stretch)*(1.0-stand*.8)*place+toe*.15*(1.0-use*.65);
		float tuft = texture(wear_noise_tex,UV*vec2(4.6,3.3)+vec2(UV2.y*7.0,0.0)).r; // +1 lookup
		weed = smoothstep(.64-weedy*.26,.76-weedy*.26,tuft+(blot-.5)*.35)*crib*feet*step(.02,weedy);
		// Dull olive and dry brown (hue 76-90, saturation about .4, value about .35, as the
		// verge's graded greens), a little darker in the hollows between the stones.
		vec3 green = mix(vec3(.072,.100,.036),vec3(.085,.082,.040),patchy)*(.75+grey*.5);
		col = mix(col,green,weed*.9);
	}
	ALBEDO = col*(1.0+macro*.10);
	NORMAL_MAP = texture(normal_tex,p).rgb;
	NORMAL_MAP_DEPTH = 1.2;
	ROUGHNESS = max(.88,texture(rough_tex,p).r);
	SPECULAR = .18;
	if(track_wear>0.0) {
		// Oil in the four-foot takes a dull sheen; weed leaves are flat, not stone.
		ROUGHNESS = mix(ROUGHNESS,.6,wear_dark*.4);
		NORMAL_MAP = mix(NORMAL_MAP,vec3(.5,.5,1.0),weed*.7);
	}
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
