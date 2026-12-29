shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Kerala station buildings (game/kerala_station_building.gd): one draw surface per
// station. The finish lives in vertex alpha (category = round(alpha * 15)), the paint
// in vertex RGB, 6/255 more alpha says "under the platform's roof", and UV is metres on the face (walls: along, up; roofs: along the
// eave, down the slope), so tiles and plaster keep their size on every building.
//  0 plain paint     1 lime-plastered wall   2 Mangalore tiles   3 dark metal
//  4 glazing / grille opening (lit at night)  5 smooth trim paint (plinth band, surrounds)
//  6 dressed granite ashlar   7 timber   8 floor / steps   9 signboard
global uniform float train_night_glow;
#include "res://game/shaders/weather_wet.gdshaderinc"
#include "res://game/shaders/roof_bounce.gdshaderinc"
uniform sampler2D wall_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_pos;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + .5)) + ivec2(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h) * (1.0 / 4294967295.0);
}
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}
float luminance(vec3 c) { return dot(c, vec3(.299, .587, .114)); }

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1)).xyz;
}

void fragment() {
	int category = int(floor(COLOR.a * 15.0 + .5));
	vec2 uv = UV;
	vec3 paint = COLOR.rgb;
	vec3 albedo = paint;
	float rough = .82, metal = 0.0, bump_depth = 0.0;
	vec3 bump = vec3(.5, .5, 1);
	vec3 emission = vec3(0);
	float dirt = 0.0;
	if (category == 1) {
		// Lime plaster: the photographed plaster's grain only, the paint's colour.
		vec3 t = texture(wall_albedo, uv / 2.4).rgb;
		albedo = paint * mix(.78, 1.12, luminance(t) / .55);
		bump = texture(wall_normal, uv / 2.4).rgb; bump_depth = .55;
		// Monsoon mould: dark streaks running down from under the eaves and a
		// splash band above the plinth.
		float streak = noise(vec2(world_pos.x * 1.7 + world_pos.z * 1.3, uv.y * .25));
		float drip = smoothstep(.55, .9, streak) * smoothstep(.3, 1.0, noise(vec2(world_pos.x + world_pos.z, 7.0) * .35));
		dirt = drip * .55 + noise(uv * .7) * .12;
		// Repainted by the piece (docs/station-life.md): a rectangle here and there in a fresher or
		// a yellower mix of the same paint, and hands' and shoulders' grime in broad faint clouds.
		vec2 bay = vec2(uv.x / 2.7, uv.y / 1.35 + hash(vec2(floor(uv.x / 2.7), 3.0)) * .8);
		vec2 cell = floor(bay), in_cell = fract(bay);
		float mended = step(.80, hash(cell * 1.7 + floor(world_pos.zx * .02) + 9.0));
		vec2 rim = smoothstep(vec2(.06), vec2(.08), in_cell) * smoothstep(vec2(.06), vec2(.08), 1.0 - in_cell - vec2(.3, .2) * hash(cell + 21.0));
		albedo *= mix(vec3(1.0), mix(vec3(1.09, 1.08, 1.05), vec3(.94, .90, .80), step(.5, hash(cell + 40.0))), mended * rim.x * rim.y);
		dirt += smoothstep(.55, .85, noise(vec2(world_pos.x + world_pos.z, uv.y) * .9)) * .10;
		rough = .9;
	} else if (category == 2) {
		vec2 tile_uv = uv / vec2(4.6, 4.2);
		vec3 t = texture(roof_albedo, tile_uv).rgb;
		// Kerala tiles weather from orange to a dark rust-brown with black lichen.
		float age = noise(world_pos.xz * .23) * .6 + noise(world_pos.xz * 1.9) * .4;
		albedo = mix(t * vec3(.86, .58, .44), t * vec3(.52, .34, .27), smoothstep(.3, .8, age)) * paint;
		bump = texture(roof_normal, tile_uv).rgb; bump_depth = 1.0;
		rough = texture(roof_rough, tile_uv).r;
	} else if (category == 3) {
		metal = .45; rough = .5;
		albedo = paint * mix(.75, 1.05, noise(uv * vec2(4, .3)));
	} else if (category == 4) {
		// Dark interior behind glass or a grille; some rooms lit after dusk.
		float room = hash(floor(world_pos.xz / 3.1) + floor(world_pos.y / 3.0) * 17.0);
		albedo = paint * mix(.55, 1.0, room);
		rough = .22; metal = .1;
		float lit = smoothstep(.2, 1.2, train_night_glow) * step(.4, room);
		emission = vec3(1.0, .64, .32) * lit * (.45 + room * .65);
	} else if (category == 5) {
		vec3 t = texture(wall_albedo, uv / 1.6).rgb;
		albedo = paint * mix(.9, 1.05, luminance(t) / .55);
		bump = texture(wall_normal, uv / 1.6).rgb; bump_depth = .2;
		rough = .6;
	} else if (category == 6) {
		// Coursed granite ashlar, 0.45 m courses, blocks staggered by half.
		float course = floor(uv.y / .45);
		float along = uv.x / .95 + course * .5;
		vec2 block = vec2(floor(along), course);
		float shade = hash(block * 3.7 + 11.0);
		vec2 f = vec2(fract(along) * .95, fract(uv.y / .45) * .45);
		float joint = 1.0 - smoothstep(.0, .025, min(min(f.x, .95 - f.x), min(f.y, .45 - f.y)));
		vec3 t = texture(wall_albedo, uv / 1.3 + shade * 3.0).rgb;
		// Each block its own warmth and tone; broad weathering patches so the
		// coursing never reads as a repeated tile.
		vec3 hue = mix(vec3(1.04, .97, .88), vec3(.93, .95, 1.0), hash(block * 1.9 + 5.0));
		float stain = noise(world_pos.xz * .06 + world_pos.y * .09) * .6 + noise(world_pos.xz * .23 + world_pos.y * .3) * .4;
		albedo = paint * hue * mix(.80, 1.08, shade) * mix(.90, 1.02, luminance(t) / .75) * mix(.74, 1.06, stain);
		albedo = mix(albedo, paint * vec3(.62, .58, .52), joint);
		bump = mix(texture(wall_normal, uv / 1.3).rgb, vec3(.5, .5, 1), .3); bump_depth = .9;
		dirt = noise(world_pos.xz * .4 + uv.y * .2) * .25;
		rough = .86;
	} else if (category == 7) {
		float grain = noise(vec2(uv.x * 2.0, uv.y * 40.0)) * .5 + noise(uv * vec2(9, 90)) * .5;
		albedo = paint * mix(.7, 1.1, grain);
		rough = .7;
	} else if (category == 8) {
		vec3 t = texture(wall_albedo, uv / 1.8).rgb;
		albedo = paint * mix(.8, 1.08, luminance(t) / .55);
		rough = .92;
	} else if (category == 9) {
		rough = .45;
		emission = paint * .12 * clamp(train_night_glow, 0.0, 1.8);
	}
	ALBEDO = albedo * mix(vec3(1), vec3(.30, .31, .27), clamp(dirt, 0.0, .6));
	if (bump_depth > 0.0) {
		vec3 n = bump * 2.0 - 1.0; n.xy *= bump_depth;
		NORMAL_MAP = normalize(n) * .5 + .5;
	}
	ROUGHNESS = clamp(rough + dirt * .1, .15, 1.0);
	METALLIC = metal;
	SPECULAR = .4;
	EMISSION = emission;
	// Daylight thrown in under the platform's roof; a tall wall comes out above it. Not while the engine takes
	// the walls into its bounced light (it looks straight down an axis then, with no perspective): what it
	// takes there it keeps, and the wall would glow on after sunset.
	float covered = step(3.0, COLOR.a * 255.0 - float(category) * 17.0) * (1.0 - smoothstep(5.0, 6.4, UV.y)) * (1.0 - step(.5, PROJECTION_MATRIX[3][3]));
	if (covered > 0.0) EMISSION += roof_bounce(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y) * covered;
	if (weather_ground_any() > 0.0 && category != 4 && category != 9) {
		// Rain (docs/wet-weather.md "Station buildings"): from the ground water map here (the
		// film, how long it has been soaking in, the rain now). Lime plaster drinks the rain and
		// darkens in runs below the eaves and sills, more and longer runs the longer it rains,
		// and in a splash band at the foot while it pours; Mangalore tiles go a deep wet
		// red-brown and shine; granite, timber and floors darken and gloss. A wall under deep
		// eaves stays drier than one in the open; it dries back in patches.
		vec4 gw = weather_ground(world_pos.xz);
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float top = clamp(wn.y, 0.0, 1.0);
		float underside = 1.0 - smoothstep(-.6, -.2, wn.y);
		float porosity = category == 1 ? .85 : (category == 2 ? .55 : (category == 6 ? .35 : (category == 7 ? .6 : (category == 8 ? .5 : .1))));
		float soaked = weather_ground_patchy(world_pos.xz, max(gw.r, gw.g * .55), 0.0);
		// Runs: narrow, wandering, hanging from the top; an hour of rain lengthens and widens them.
		float column = noise(vec2(world_pos.x * 2.3 + world_pos.z * 1.9, world_pos.y * .12)) * .7 + noise(vec2(world_pos.x * 7.1 + world_pos.z * 6.3, world_pos.y * .4)) * .3;
		float runs = smoothstep(mix(.72, .38, gw.g), mix(.86, .62, gw.g), column);
		float sheltered = category == 1 || category == 6 ? mix(.35, 1.0, runs) : 1.0;
		float wet = soaked * (1.0 - underside) * mix(sheltered, 1.0, top);
		// The splash band: rain bouncing off the ground wets the wall's foot while it pours.
		if (top < .3) wet = max(wet, (1.0 - smoothstep(.15, .75, uv.y)) * max(gw.a * 1.2, gw.r * .6) * (1.0 - underside));
		wet = clamp(wet, 0.0, 1.0);
		// The runs are the last to go: the plaster under them drank most (dark, no shine).
		float held = category == 1 ? wall_held(gw, runs) * (1.0 - underside) * (1.0 - top) : 0.0;
		ALBEDO *= mix(1.0, wet_darkening(porosity), max(wet, held));
		ROUGHNESS = mix(ROUGHNESS, mix(.08, .34, porosity), wet);
		SPECULAR = mix(SPECULAR, .5, wet);
	}
}
