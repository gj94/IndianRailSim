// The platform kit (game/station_life_kit.gd, docs/station-life.md): seats, stalls, parcels, plants, boards.
// Vertex colour: the square root of the linear colour with its baked shade; alpha * 255 is the paint slot:
//   0 fixed colour, 1.. a colour that changes from piece to piece (paint[slot * 4 + look]),
//   250 words (Malayalam, or Tamil an eighth of the picture lower), 251 a hoarding (one of six pictures).
// UV the shared picture; UV2.x roughness, UV2.y metallic, below zero how strongly it is lit at night.
#include "res://game/shaders/weather_ground.gdshaderinc"
#include "res://game/shaders/roof_bounce.gdshaderinc"
global uniform float train_night_glow;
uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec4 paint[128];
uniform int look = 0;        // 0..5
uniform float tamil = 0.0;
uniform float open_sky = 0.0;
uniform float far_small = 75.0;
uniform float far_big = 170.0;
varying float wet;
varying float roofed;         // 1: under a roof
varying vec3 tone;
varying float facing;       // 1: the thing's back
varying vec4 spot;           // where on the thing (metres), and this one's own chance

float grain(vec3 p) {
	vec3 i = floor(p); vec3 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(0.0, 57.0, 113.0, 170.0) + dot(i, vec3(1.0, 57.0, 113.0))) * 43758.55);
	vec4 g = fract(sin(vec4(1.0, 58.0, 114.0, 171.0) + dot(i, vec3(1.0, 57.0, 113.0))) * 43758.55);
	vec4 x = mix(h, g, f.x);
	return mix(mix(x.x, x.y, f.y), mix(x.z, x.w, f.y), f.z);
}

#ifdef JOINED
// Many things in one mesh (station_life_kit.gd, _join): their tints and words are already in the corners. COLOR.a how far
// the corner faces back; CUSTOM0 the thing's middle and a code: whole part near + 128 open sky + 256 seen from far,
// fraction the middle's height above the thing's own zero / 16. A thing folds up where its near form stands or too far off.
void vertex() {
	int code = int(CUSTOM0.w);
	vec3 middle = (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xyz;
	float off = distance(CAMERA_POSITION_WORLD, middle);
	tone = COLOR.rgb * COLOR.rgb;
	spot = vec4(VERTEX.x, VERTEX.y - CUSTOM0.y + fract(CUSTOM0.w) * 16.0, VERTEX.z, fract(dot(middle.xz, vec2(.713, .391))));
	facing = COLOR.a * 2.0 - 1.0;
	wet = 0.0; roofed = (code & 128) != 0 ? 0.0 : 1.0;
	if ((code & 128) != 0 && weather_ground_any() > 0.0) {
		vec4 gw = weather_ground((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz);
		wet = clamp(max(gw.r, gw.a * 1.2) * mix(.55, 1.0, clamp(NORMAL.y, 0.0, 1.0)) * smoothstep(-.6, -.2, NORMAL.y), 0.0, 1.0);
	}
	if (off < float(code & 127) || off > ((code & 256) != 0 ? far_big : far_small)) VERTEX = CUSTOM0.xyz;
}
#else
void vertex() {
	int slot = int(COLOR.a * 255.0 + .5);
	tone = COLOR.rgb * COLOR.rgb;
	if (slot > 249) {
		if (slot == 250) UV.y += tamil * .125;
		else UV += vec2(float(look % 4) * .25, float(look / 4) * .0625);
	} else if (slot > 0) tone *= paint[slot * 4 + look % 4].rgb * 1.5;
	spot = vec4(VERTEX, fract(dot(MODEL_MATRIX[3].xz, vec2(.713, .391))));
	facing = NORMAL.z;
	wet = 0.0; roofed = open_sky > .5 ? 0.0 : 1.0;
	if (open_sky > .5 && weather_ground_any() > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec4 gw = weather_ground(wp.xz);
		float up = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y;
		wet = clamp(max(gw.r, gw.a * 1.2) * mix(.55, 1.0, clamp(up, 0.0, 1.0)) * smoothstep(-.6, -.2, up), 0.0, 1.0);
	}
}
#endif

void fragment() {
	vec3 seen = texture(picture, UV).rgb * tone;
	float metal = max(UV2.y, 0.0);
	float porosity = mix(.65, .05, metal) * smoothstep(.3, .9, UV2.x);
	// Years of use: paint gone pale in the sun, dust and splashes up from the floor, blotches, runs down the
	// sides, none of it alike.
	float blot = grain(spot.xyz * 5.0 + spot.w * 40.0) * .6 + grain(spot.xyz * 19.0 + spot.w * 90.0) * .4;
	float runs = grain(vec3(spot.x * 26.0, spot.y * 1.6 + spot.w * 30.0, spot.z * 26.0));
	seen = mix(vec3(dot(seen, vec3(.30, .59, .11))) * vec3(1.03, 1.0, .94), seen, .86 + .08 * spot.w);
	// The front is wiped, or people's clothes keep it clean: it is the foot, the corners (baked shade) and the back
	// that are filthy.
	float low = exp(-max(spot.y, 0.0) * 9.0) * (.35 + .65 * blot);
	float back = smoothstep(.3, .9, facing) * (.25 + .5 * runs) * exp(-max(spot.y - .4, 0.0) * .8);
	float grime = clamp(low * .72 + back * .55 + smoothstep(.62, .88, blot) * .14 + smoothstep(.70, .92, runs) * .10, 0.0, .72);
	seen = mix(seen, vec3(.105, .080, .056), grime);
	seen *= .90 + .12 * blot;
	// Nothing out here stays black: dust and wear lift the darkest paint, wood and rubber.
	seen += vec3(.034, .030, .025) * (1.0 - min(seen * 5.0, vec3(1.0)));
	float rough = mix(UV2.x, .92, grime);
	metal *= 1.0 - grime;
	ALBEDO = seen * mix(1.0, mix(.88, .5, porosity), wet);
	ROUGHNESS = mix(rough, mix(.12, .35, porosity), wet);
	METALLIC = metal;
	SPECULAR = mix(.4, .5, wet);
	EMISSION = seen * max(-UV2.y, 0.0) * train_night_glow * 2.2
		+ roof_bounce(seen, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y) * roofed;
}
