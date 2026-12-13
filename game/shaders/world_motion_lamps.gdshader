shader_type spatial;
render_mode blend_add, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// Small lights that live (agent motion, docs/world-motion.md): the oil lamps of a wayside
// shrine and a temple's lamp tower, the candles before a cross chapel, a string of coloured
// bulbs chasing along a shop's board. One MultiMesh a tile (game/world_motion.gd lamps), one
// quad a light, turned to the eye; nothing here lights the scene, it is the flame you see.
//   INSTANCE_CUSTOM  r: seed 0..1
//                    g: kind (0 an oil flame, 1 a candle, 2 a bulb in a string)
//                    b: a bulb's place along its string 0..1
//                    a: a bulb's colour 0..1 (five colours)
//   the instance's scale: the flame's or bulb's size in metres
// `lamps_flames` and `lamps_bulbs` (0..1, set by world_motion.gd): the evening's lamps and
// the night's bulbs. Both show with the night (`train_night_glow`), flames from dusk.
global uniform float train_night_glow;
#include "res://game/shaders/world_motion.gdshaderinc"
uniform float lamps_flames = 1.0;
uniform float lamps_bulbs = 1.0;
varying vec3 light;
varying float core;
void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	float seed = INSTANCE_CUSTOM.r;
	float kind = INSTANCE_CUSTOM.g;
	float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
	float bright;
	vec3 colour;
	vec2 corner = UV - .5;
	vec3 lean = vec3(0.0);
	if (kind < 1.5) {
		// A flame: it wavers all the time, ducks in a gust and leans with the wind.
		vec4 w = wm_wind();
		float t = TIME * (kind < .5 ? 1.0 : 1.3);
		float waver = sin(t * 11.0 + seed * 40.0) * sin(t * 7.3 + seed * 17.0);
		float duck = 1.0 - .45 * w.z * (.5 + .5 * sin(t * 3.1 + seed * 9.0));
		bright = (.78 + .22 * waver) * duck * lamps_flames * smoothstep(.12, .55, night);
		colour = kind < .5 ? vec3(1.0, .60, .20) : vec3(1.0, .74, .36);
		size *= .85 + .15 * waver;
		// Taller than wide; the tip moves with the air.
		corner.x *= .62;
		float tip = UV.y < .5 ? 1.0 : 0.0; // the quad's top (UV.y runs down)
		lean = vec3(w.x, 0.0, w.y) * (.012 * tip) + vec3(sin(t * 9.0 + seed * 30.0), 0.0, cos(t * 6.1 + seed * 12.0)) * (.25 * size * tip);
		core = 1.0;
	} else {
		// A bulb in a string: the light runs along the string; some strings wink instead.
		float place = INSTANCE_CUSTOM.b;
		float way = seed < .7 ? fract(TIME * .9 - place * 2.5) : fract(TIME * .55 + floor(place * 14.0 + .5) * .5);
		bright = mix(.12, 1.0, step(.5, way)) * lamps_bulbs * smoothstep(.35, .8, night);
		float pick = floor(INSTANCE_CUSTOM.a * 4.999);
		colour = pick < .5 ? vec3(1.0, .16, .10) : (pick < 1.5 ? vec3(1.0, .78, .14) : (pick < 2.5 ? vec3(.15, 1.0, .30) : (pick < 3.5 ? vec3(.20, .45, 1.0) : vec3(1.0, .95, .85))));
		core = .6;
	}
	// Never smaller than about two pixels: a far light dims instead of flickering away.
	vec3 at = (VIEW_MATRIX * vec4(origin, 1.0)).xyz;
	float depth = max(-at.z, .1);
	float pixel = 2.0 * depth / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float radius = size * 2.2;
	float shown = max(radius, pixel * 2.0);
	bright *= (radius * radius) / (shown * shown);
	bright *= (1.0 - smoothstep(320.0, 420.0, depth)) * world_motion;
	light = colour * bright;
	if (bright <= .002) shown = 0.0; // unlit: no pixels drawn
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(origin + lean, 1.0));
	VERTEX = vec3(corner.x * 2.0 * shown, -corner.y * 2.0 * shown + (kind < 1.5 ? shown * .55 : 0.0), 0.0);
}
void fragment() {
	vec2 c = (UV - .5) * 2.0;
	float r = length(c);
	// A hot core and a soft halo.
	float glow = pow(max(1.0 - r, 0.0), 2.2) * 1.5 + smoothstep(.34 * core + .08, 0.0, r) * 3.6;
	ALBEDO = light * glow;
	ALPHA = 1.0;
}
