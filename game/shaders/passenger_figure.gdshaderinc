// The new passengers (docs/people.md "The new people").
// A person is two pieces, a head and an outfit, each a skinned mesh in a batch of its own with the same instance data;
// passenger_motion.gdshaderinc bends them, this file is what they look like. Three shaders are made of it. Only passenger_figure.gdshader
// (CUTS: loose hair, lenses, and whoever is fading out) leaves pixels out; passenger_head.gdshader (HAIR) and passenger_cloth.gdshader
// do not, so that the card can sort out what is hidden before it is painted (.6 ms of a full coach at 4K). Their maps need no alpha.
// Vertex colour: R what it is (x 255: 0 skin, 40 eye, 80 hair, 120 cloth, 160 fixed, 200 metal, 240 glass),
//   G which fabric (80 A, 160 B, 240 C), B had by some only (k x 16: passenger_people.gd WORN), A how loosely it hangs.
// Maps: colour; normal (xy); orm (occlusion, roughness, thinness of skin / root to tip of hair, fabric shows / grey of a hair card).
#include "res://game/shaders/weather_ground.gdshaderinc"
#include "res://game/shaders/roof_bounce.gdshaderinc"
uniform float has_share[16];                  // how many of these people have each of the things only some have
// Whether this person has thing `k` (vertex blue / 16): the arm that lifts a watch asks as the watch does.
float has_thing(int k, float seed) { return fract(seed * (311.7 + 97.31 * float(k)) + 0.37 * float(k)) < has_share[k] ? 1.0 : 0.0; }
#include "res://game/shaders/passenger_motion.gdshaderinc"
uniform sampler2D colour_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray fabrics : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray weaves : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 fabric_place[40];                // tiles a metre along u and v, where it starts
uniform vec4 fabric_kind[40];                 // sheen, roughness, weave, how much light passes
uniform vec4 set_a[16];                       // colour (linear), fabric: what people of this outfit wear together
uniform vec4 set_b[16];
uniform vec4 set_c[16];
uniform int set_count = 1;
uniform vec3 skin_reference = vec3(0.332, 0.156, 0.089);   // sRGB 156,110,84, the one tone all skin is painted at
uniform float fabric_reference = 0.791;       // sRGB 230, what tinted cloth is painted at
uniform vec4 greying = vec4(0.1, 0.5, 0.0, 0.0);   // share going grey, how far, and white-haired outright
global uniform vec4 detail_hand_over;         // w below nought: a temporal anti-aliasing is on
global uniform float train_night_glow;
uniform float night_scatter = 0.055;
uniform float fill_light = 0.14;
// What this vertex is, the same all over a triangle.
varying flat vec3 what;                       // kind 0..6 (and .25: the reverse of cloth), fabric 0..3 (0 none), person seed
varying flat vec4 tone;                       // the person's skin or hair colour, or the tint of the cloth; w the fabric's layer
varying flat vec4 ball;                       // the head in view space, and how big: what it keeps the lamps from
varying float fade;
varying float roofed;
varying float wet;
varying vec3 strand_way;                      // (fragment to light) along the hair; of cloth the colour of its shine, of skin its strength in x
varying vec4 lay;                             // (fragment to light) occlusion, thinness or strand, how much light passes, down on the cloth
varying vec4 once;                            // (fragment to light) what of a lamp comes back, NdotV, shine's a squared, what the own head keeps from it of a lamp overhead

float grain(vec2 p) {
	// With a temporal anti-aliasing the pattern moves on every frame, and the frames together are a soft edge.
	float frame = detail_hand_over.w < 0.0 ? mod(floor(TIME * 60.0), 64.0) : 0.0;
	return fract(52.9829189 * fract(dot(p + 5.588238 * frame, vec2(0.06711056, 0.00583715))));
}

#ifdef LINE
#ifdef BIKE
#include "res://game/shaders/bike_people.gdshaderinc"
#else
#include "res://game/shaders/line_people.gdshaderinc"
#endif
varying flat float dusk;
varying vec2 vest;                            // on a hi-visibility vest: height, how far out on the shoulder; -1 elsewhere
#endif
#ifdef ROAD
uniform float road_age = 0.0;                 // seconds since the traffic's last step
uniform float road_short = 1.0;               // how much shorter the steps of these people are (a mundu, a sari)
#endif
void vertex() {
	float seed = INSTANCE_CUSTOM.r, clock = passenger_clock; vec4 custom = INSTANCE_CUSTOM;
#ifdef ROAD
	// Carried on by their pace, which their step's length tells (passenger_figures.gd step_length()), and their feet with them.
	float pace = max(0.0, (custom.g / ((0.92 + 0.16 * fract(seed * 7.31)) * road_short) - 0.30) / 0.30);
	custom.b += pace * road_age / max(2.0 * custom.g, 0.1);
	mat4 carried = MODEL_MATRIX; carried[3].xyz -= normalize(carried[2].xyz) * pace * road_age; MODELVIEW_MATRIX = VIEW_MATRIX * carried;
#endif
	vec4 rnd = fract(seed * vec4(13.37, 71.13, 151.7, 313.3) + vec4(0.11, 0.37, 0.71, 0.5));
	vec4 rnd2 = fract(seed * vec4(29.9, 47.3, 97.1, 211.7) + vec4(0.3, 0.6, 0.2, 0.9));
	float kind = floor(COLOR.r * 255.0 / 40.0 + 0.5);
	float part = floor(COLOR.g * 255.0 / 80.0 + 0.5);
	int some = int(COLOR.b * 255.0 / 16.0 + 0.5);
	if (some > 15) { some = 0; kind = 3.0; part = 0.0; }     // (white: a mesh without vertex colours is plain cloth)
	float open_sky, holds, shows, under_roof;
	vec3 v = VERTEX, n = NORMAL, along = TANGENT;
	float hand = dot(BINORMAL, cross(NORMAL, TANGENT)) < 0.0 ? -1.0 : 1.0;
	vec4 head;
#ifdef LINE
	LineDoes does = line_person(seed, INSTANCE_CUSTOM, MODEL_MATRIX); custom = does.custom; clock = line_life_clock; dusk = does.dusk;
	person_pose(seed, custom, clock, BONE_INDICES, BONE_WEIGHTS, COLOR.a, v, n, along, shows, under_roof, open_sky, holds, head, does.line, does.more);
	float line_high = v.y, line_out = VERTEX.x;
	v = line_place(v, does); n = line_turn(n, does); along = line_turn(along, does); head.xyz = line_place(head.xyz, does);
#else
	person_pose(seed, custom, clock, BONE_INDICES, BONE_WEIGHTS, COLOR.a, v, n, along, shows, under_roof, open_sky, holds, head);
#endif
	fade = shows; roofed = under_roof;
	// What this person has not is folded away to a point.
	if (some > 0 && has_thing(some, seed) < 0.5) { v = vec3(0.0, 1.0, 0.0); }
	VERTEX = v; NORMAL = normalize(n); TANGENT = normalize(along); BINORMAL = cross(NORMAL, TANGENT) * hand;
	ball = vec4((MODELVIEW_MATRIX * vec4(head.xyz, 1.0)).xyz, head.w);

	tone = vec4(1.0, 1.0, 1.0, -1.0);
	if (kind < 0.5) {
		// Light brown to very dark, most in between: Kerala's own.
		vec3 deep = vec3(0.125, 0.066, 0.042), brown = vec3(0.260, 0.142, 0.088), light = vec3(0.42, 0.256, 0.166);
		float x = rnd.z;
		tone.rgb = x < 0.45 ? mix(deep, brown, smoothstep(-0.1, 0.45, x)) : mix(brown, light, smoothstep(0.45, 1.1, x));
	} else if (kind > 1.5 && kind < 2.5) {
		vec3 black = mix(vec3(0.012, 0.0105, 0.0105), vec3(0.017, 0.0135, 0.012), rnd2.x * rnd2.x);
		// Salt and pepper: some locks have gone and others not (the grey of the card says which), in fragment().
		tone = vec4(black, max(step(1.0 - greying.x, rnd2.w) * greying.y, greying.z));
	} else if (part > 0.5) {
		int k = clamp(int(rnd.x * float(set_count)), 0, set_count - 1);
		tone = part < 1.5 ? set_a[k] : (part < 2.5 ? set_b[k] : set_c[k]);
		tone.rgb *= 0.9 + 0.2 * rnd2.z;
	}
#ifdef LINE
	vest = does.vest > 0.5 && kind > 2.5 && part == 1.0 && !pose_seated ? vec2(line_high, abs(line_out)) : vec2(-1.0);
#endif
	// (Cloth of red 130 is the reverse of a hanging end: triangles of their own, for backs are not drawn.)
	what = vec3(kind + (kind == 3.0 && COLOR.r > 0.49 && COLOR.r < 0.55 ? 0.25 : 0.0), part, seed);
	wet = 0.0;
	if (open_sky > 0.5 && weather_ground_any() > 0.0) {
		vec4 gw = weather_ground(MODEL_MATRIX[3].xz);
		float film = clamp(max(gw.r, gw.a * 1.2), 0.0, 1.0);
		if (film > 0.002) {
			float up_face = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y / max(length((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz), 1e-4);
			float exposed = mix(0.45, 1.0, max(clamp(up_face, 0.0, 1.0), smoothstep(0.95, 1.45, v.y) * 0.85)) * mix(0.35, 1.0, smoothstep(-0.6, 0.0, up_face));
			// Under an umbrella the head, shoulders and chest stay dry.
			exposed *= 1.0 - holds * 0.9 * smoothstep(0.75, 1.2, v.y);
			wet = clamp(film * exposed, 0.0, 1.0);
		}
	}
}

void fragment() {
	int kind = int(what.x + 0.5);
	vec4 t = texture(colour_tex, UV);
	vec3 N = NORMAL;
#ifdef CUTS
	// (Differences across the picture first: they come from four pixels together.)
	float g = grain(FRAGCOORD.xy), small = kind == 2 ? max(0.0, textureQueryLod(colour_tex, UV).y) : 0.0;
#endif
#ifdef CUTS
	if (g > fade) { discard; }
	if (kind == 2) {
		// A card of hair: its soft edge is single strands. Small in the picture a card would thin out to nothing: it is
		// drawn fuller the smaller it is.
		float a = clamp((t.a - 0.12) * (1.15 + 0.35 * small), 0.0, 1.0);
		if (a < 0.04 + 0.92 * g) { discard; }
		if (!FRONT_FACING) { N = -N; }        // (a card's normal is that of the head under it, from both sides)
	} else if (kind == 6) {
		if (g > 0.10 + 0.5 * pow(1.0 - abs(dot(N, VIEW)), 3.0)) { discard; }
	} else if (t.a < 0.5) { discard; }
#endif
	vec4 orm = texture(orm_tex, UV);
	// ---- the shape between the vertices
	vec2 bump = texture(normal_tex, UV).rg * 2.0 - 1.0;
	if (fract(what.x) > 0.1) { bump = -bump; orm.r = orm.b; }     // (what is a ridge on the right side is a hollow on the reverse)
	N = normalize(TANGENT * bump.x + BINORMAL * bump.y + N * sqrt(max(0.0, 1.0 - dot(bump, bump))));
#ifdef CUTS
	if (kind == 3 && !FRONT_FACING) { orm.r = orm.b; }     // (how open the cloth's reverse lies)
#endif
	AO = orm.r;
	ROUGHNESS = orm.g; SPECULAR = 0.35;
	lay = vec4(orm.r, orm.b, 0.0, 0.0);
	strand_way = BINORMAL;
	vec3 colour = t.rgb;
	float sheen = 0.0;
	if (kind == 0) {
		// The painted skin over the one tone it is painted at is what differs there: lips, brows, knuckles.
		vec3 differs = clamp(t.rgb / skin_reference, vec3(0.0), vec3(1.7));
		colour = tone.rgb * differs;
		// (Sun and evening lamps are warm themselves: brown skin under them goes to orange.)
		colour = mix(vec3(dot(colour, vec3(0.2126, 0.7152, 0.0722))), colour, 0.84);
		// The sky fills a face's shaded side with its blue; the warm part comes back from the ground, in light().
		AO *= 0.92;
		SPECULAR = 0.14;     // (of the sky only, whose sheen is blue-grey on brown skin; the lamps' shine is light()'s own)
	} else if (kind == 1) {
		ROUGHNESS = 0.08; SPECULAR = 0.5;
#ifdef HAIR
	} else if (kind == 2) {
		float lock = orm.a;
		float gone = tone.a < 0.01 ? 0.0 : smoothstep(1.0 - tone.a * 1.15, 1.02 - tone.a * 0.95, lock);
		// (Between the strands the picture is white, and a strand's edge takes some of it: no more than half as light again.)
		colour = mix(tone.rgb, vec3(0.30, 0.295, 0.285), gone * 0.85) * (0.4 + 0.6 * min(dot(t.rgb, vec3(0.3, 0.5, 0.2)) / 0.216, 1.6));
		lay.y = lock;
		ROUGHNESS = 0.55; SPECULAR = 0.12;
#endif
	} else if (what.y > 0.5) {
		int layer = int(tone.a + 0.5);
		vec4 place = fabric_place[layer], how = fabric_kind[layer];
		// (UV2 is metres of cloth; glTF counts from the top, so the hem, 0 m, has come in as 1. A picture's bottom row is the hem.)
		vec2 metres = vec2(UV2.x, 1.0 - UV2.y);
		vec4 f = texture(fabrics, vec3(vec2(metres.x, -metres.y) * place.xy + place.zw, float(layer)));
		vec3 cloth = f.rgb * mix(vec3(1.0), tone.rgb / fabric_reference, f.a);
		colour = t.rgb * mix(vec3(1.0), cloth, orm.a);
		ROUGHNESS = mix(orm.g, clamp(how.y + (orm.g - 0.8) * 0.5, 0.2, 1.0), orm.a);
		// (Cotton is matt whatever its folds do: only silk and satin keep a shine, or the coach's lamps glint on it as on vinyl.)
		ROUGHNESS = max(ROUGHNESS, mix(0.86, 0.35, smoothstep(0.14, 0.5, how.x)) * orm.a);
		sheen = how.x * orm.a; lay.z = how.w * orm.a; lay.w = (0.10 + 0.35 * sheen) * orm.r;
		SPECULAR = 0.25;
		float close_by = (1.0 - smoothstep(1.0, 2.0, -VERTEX.z)) * orm.a;
		if (close_by > 0.01) {
			// The threads themselves, as light and dark: a slope of their own cost .25 ms and stood as streaks across a shirt.
			colour *= mix(1.0, texture(weaves, vec3(UV2 * 6.0, how.z)).b * 2.0, close_by);     // (a scan is 11 cm of cloth, laid on half as large again)
		}
	} else if (kind == 5) {
		ROUGHNESS = clamp(orm.g, 0.2, 0.6); SPECULAR = 0.9; colour *= 0.55;     // (gold and steel, mostly shine)
	} else if (kind == 6) {
		colour = vec3(0.02); ROUGHNESS = 0.06; SPECULAR = 0.6;
	}
	if (wet > 0.0) {
		// Cotton darkens most; hair darker and glossy; skin keeps its colour and shines.
		colour *= mix(1.0, kind < 2 ? 0.92 : (kind == 2 ? 0.6 : 0.45), wet);
		ROUGHNESS = mix(ROUGHNESS, kind == 0 ? 0.28 : 0.4, wet);
	}
#ifdef LINE
	if (grain(FRAGCOORD.xy) > fade) { discard; }
	if (vest.x > 0.0) {
		// A trackman's vest is his shirt as far as the shoulders, plain orange with two pale bands.
		vec3 orange = mix(vec3(0.95, 0.13, 0.008), vec3(0.6, 0.62, 0.6), max(1.0 - smoothstep(0.018, 0.026, abs(vest.x - 1.24)), 1.0 - smoothstep(0.018, 0.026, abs(vest.x - 1.08))));
		colour = mix(orange * min(dot(t.rgb, vec3(0.3, 0.5, 0.2)) * 1.5, 1.0), colour, smoothstep(0.172, 0.176, vest.y));
	}
	colour *= dusk;
#endif
	NORMAL = N;
	ALBEDO = clamp(colour, vec3(0.0), vec3(1.0));
	// What walls, floor and people under a station's lamps scatter onto a face the lamps are behind, at night.
	if (kind == 0) { EMISSION = ALBEDO * vec3(1.0, 0.9, 0.78) * (night_scatter * min(train_night_glow, 1.0) * orm.r * (0.4 + 0.6 * clamp(dot(N, VIEW), 0.0, 1.0))); }
	float up = dot(N, VIEW_MATRIX[1].xyz);
	if (roofed > 0.0) { EMISSION += roof_bounce(ALBEDO, up) * roofed * orm.r; }
	// ---- for light(), which runs for every lamp that reaches the pixel: in a coach a dozen
	float a = max(ROUGHNESS * ROUGHNESS, 0.01), ndv = max(dot(N, VIEW), 0.02);
	// The person's own head stands in the light of what is under it: chin on throat, head on shoulders and lap. The lamps of a
	// coach know nothing of people's shadows, and a platform's shadow is a rough one. Lamps hang overhead and so, mostly, does
	// the sun: one look upwards does for all of them.
	vec3 to = (ball.xyz - VERTEX) / ball.w;
	float run = dot(to, VIEW_MATRIX[1].xyz), far = dot(to, to), beside = far - run * run;
	float own = 0.72 * clamp((1.32 - beside) * 0.93, 0.0, 1.0) * clamp(run * 2.5, 0.0, 1.0) * clamp((64.0 - far) * 0.0167, 0.0, 1.0);
	once = vec4(fill_light * (1.0 - 0.45 * up) * lay.x, ndv, a * a, own);
	float graze = 1.0 - ndv; graze *= graze; graze *= graze;
	if (kind > 2) {
		// Silk shines in its own colour. (Cloth and the rest have no use for the way of a strand.)
		strand_way = mix((kind == 5 ? ALBEDO * 1.6 : vec3(kind == 3 ? 0.012 : 0.04)), ALBEDO * 0.35 + 0.05, smoothstep(0.4, 1.0, sheen)) * (1.0 - ROUGHNESS * 0.4) * lay.x + 0.3 * graze * lay.x * (1.0 - ROUGHNESS);
	}
	else if (kind == 0) { strand_way.x = (0.028 + 0.5 * graze) * lay.x * (1.0 + 2.0 * wet); }
#ifdef HAIR
	else if (kind == 2) { strand_way = normalize(strand_way - N * dot(strand_way, N) * 0.6); }
#endif
}

// What a surface throws back of a lamp towards the eye: how its small faces lie, and how they hide each other.
float shine_of(float ndh, float ndl, float ndv, float aa) {
	float d = ndh * ndh * (aa - 1.0) + 1.0;
	return aa * 0.1591549 / (d * d * max(mix(2.0 * ndl * ndv, ndl + ndv, 0.6), 0.02));
}

void light() {
	int kind = int(what.x + 0.5);
	float ndl = dot(NORMAL, LIGHT), front = max(ndl, 0.0);
	vec3 h = normalize(VIEW + LIGHT);
	float ndh = max(dot(NORMAL, h), 0.0);
	vec3 lamp = LIGHT_COLOR * ATTENUATION, direct = lamp * (1.0 - once.w * clamp(dot(LIGHT, VIEW_MATRIX[1].xyz) * 1.6, 0.0, 1.0));
	// (The coach's ceiling lamps have no shine of their own: a glass partition mirrored them. A forehead, an eye and
	// silk without a highlight are wax and chalk.)
	float shine = max(SPECULAR_AMOUNT, 0.55);
	float back = LIGHT_IS_DIRECTIONAL ? once.x : once.x * 1.35;
	if (kind == 0) {
		// Light goes into skin and comes out again round the corner, the red of it furthest.
		vec3 x = clamp(vec3(ndl * 0.7143 + 0.2857, ndl * 0.8 + 0.2, ndl * 0.8333 + 0.1667), 0.0, 1.0);
		vec3 lit = 0.9 * x * (vec3(1.0) - vec3(0.484, 0.318, 0.260) * (1.0 - x)) + vec3(0.42, 0.10, 0.05) * (lay.y * max(0.0, 0.35 - 0.65 * ndl));
		DIFFUSE_LIGHT += (direct * lit + lamp * vec3(1.06, 1.0, 0.9) * (back * 1.9)) * 0.3183099;
		SPECULAR_LIGHT += direct * (front * shine * strand_way.x * shine_of(ndh, front, once.y, once.z));
	} else if (kind == 1) {
		DIFFUSE_LIGHT += (direct * max(0.0, ndl * 0.5102 + 0.2041) + lamp * back) * (lay.x * 0.3183099);
		float d = ndh * ndh * -0.9996 + 1.0;
		SPECULAR_LIGHT += direct * (shine * min(0.00000255 / (d * d), 3.0) * step(0.0, ndl));
#ifdef HAIR
	} else if (kind == 2) {
		// Light runs along hair: a pale band and, further down, a broader one, both nearly without colour: the hair here is black.
		float lock = lay.y - 0.5;
		float c1 = dot(strand_way + NORMAL * (-0.12 + 0.24 * lock), h), c2 = dot(strand_way + NORMAL * (0.18 + 0.3 * lock), h), cl = dot(strand_way, LIGHT);
		float facing = clamp(ndl * 1.05 + 0.37, 0.0, 1.0) * lay.x;
		DIFFUSE_LIGHT += (direct * ((1.0 - 0.5 * cl * cl) * max(0.0, ndl * 0.479 + 0.2635)) + lamp * back) * 0.3183099;
		SPECULAR_LIGHT += direct * (facing * shine * (0.030 * exp(c1 * c1 * mix(-45.0, -110.0, wet)) * (1.0 + 4.0 * wet) + 0.0165 * exp(c2 * c2 * -11.0)) * (0.5 + lay.y) * 0.3183099);
#endif
	} else {
		float lit = max(0.0, ndl * 0.7182 + 0.1293), down = 1.0 - ndh * ndh;
		// The down on cotton catches the light at its edge.
		DIFFUSE_LIGHT += (direct * (lit + lay.z * max(0.0, -ndl) * 0.5 + front * down * lay.w) + lamp * (back * 1.1)) * 0.3183099;
		SPECULAR_LIGHT += direct * strand_way * (front * shine * min(shine_of(ndh, front, once.y, once.z), 8.0));
	}
}
