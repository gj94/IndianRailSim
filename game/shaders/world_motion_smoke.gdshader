shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled, diffuse_lambert_wrap;
// Thin smoke that rises and bends with the wind (agent motion, docs/world-motion.md):
// kitchen smoke over a house in the morning and evening, a smouldering heap of husks or
// leaves at a yard's edge, a rubbish heap burning slowly. One MultiMesh a tile
// (game/world_motion.gd smoke), one instance a source; the mesh is a column of puffs (quads,
// UV2.x = the puff's place in the cycle), and all the motion is here: each puff is born at
// the source, rises, grows, drifts downwind at the wind's own speed, wavers and thins away.
//   INSTANCE_CUSTOM  r: seed 0..1, g: kind (0 kitchen, 1 heap, 2 steam off a wet road or
//                    roof when the sun comes out after rain), b: how thick 0..1
//   the instance's scale: the plume's size (1 = a kitchen plume about 7 m tall)
// `smoke_kitchen` and `smoke_heap` (0..1, set a few times a second by world_motion.gd): the
// hour's cooking, the heaps by day; both go out in rain.
global uniform float train_night_glow;
#include "res://game/shaders/world_motion.gdshaderinc"
uniform float smoke_kitchen = 1.0;
uniform float smoke_heap = 1.0;
uniform float smoke_steam = 0.0;
varying float age;
varying float thick;
varying vec2 puff_seed;
varying float eye_distance;
void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[1].xyz);
	float seed = INSTANCE_CUSTOM.r;
	bool heap = INSTANCE_CUSTOM.g > .5 && INSTANCE_CUSTOM.g < 1.5;
	bool steam = INSTANCE_CUSTOM.g > 1.5;
	float life = mix(8.0, 12.0, seed) * (heap ? 1.25 : (steam ? .7 : 1.0));
	float t = fract(TIME / life + UV2.x + seed * 7.0);
	age = t;
	vec4 w = wm_wind();
	float speed = length(w.xy);
	// Rising fast at first (hot), then slowing as it cools and spreads.
	float h = (heap ? 5.0 : (steam ? 1.9 : 7.0)) * size * (t * .55 + .45 * sqrt(t));
	// Carried by the wind from the moment it leaves the source; a strong wind lays it flat.
	vec2 carried = w.xy * min(1.0, 1.5 / max(speed, .01)) * life * t * (.3 + .7 * t);
	h *= 1.0 - .45 * smoothstep(1.5, 5.0, speed);
	float puff = UV2.x * 37.0 + seed * 91.0;
	vec3 waver = vec3(sin(t * 7.0 + puff), .0, cos(t * 5.3 + puff * 1.7)) * (.12 + .5 * t) * size;
	// Steam lifts off a whole stretch of wet road or roof, not from one point.
	if (steam) waver += vec3(sin(puff * 2.3) * 2.6, 0.0, cos(puff * 3.1) * 2.6) * size;
	vec3 centre = origin + vec3(carried.x, h, carried.y) * (steam ? .5 : 1.0) + waver;
	float radius = mix(heap ? .32 : (steam ? .7 : .30), heap ? 1.6 : (steam ? 1.5 : 1.9), t * .5 + .5 * sqrt(t)) * size * (1.0 + .35 * smoothstep(.5, 4.0, speed));
	// Low puffs keep clear of the ground they rise from (a card cut by the road shows its edge).
	if (steam || heap) centre.y = max(centre.y, origin.y + radius * .85);
	// A billboard: the quad faces the eye.
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], vec4(centre, 1.0));
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	VERTEX = vec3((UV - .5) * 2.0 * radius, 0.0);
	NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0) + vec3(0.0, 0.0, .7));
	eye_distance = distance(centre, CAMERA_POSITION_WORLD);
	float on = (heap ? smoke_heap : (steam ? smoke_steam : smoke_kitchen)) * world_motion;
	// Thick and white at the source, a haze by the top; a strong wind tears it thin.
	thick = INSTANCE_CUSTOM.b * on * smoothstep(0.0, .08, t) * pow(1.0 - t, 1.6) * (heap ? .62 : (steam ? .26 : .55)) * (1.0 - .45 * smoothstep(3.0, 9.0, speed));
	if (thick <= .003) VERTEX = vec3(0.0); // out: no pixels drawn
	puff_seed = vec2(puff, seed * 13.0);
	COLOR = heap ? vec4(.72, .72, .70, 1.0) : (steam ? vec4(.90, .91, .92, 1.0) : vec4(.66, .70, .76, 1.0));
	COLOR.rgb *= mix(1.0, .4, clamp(train_night_glow / 1.8, 0.0, 1.0)); // by night a faint grey, not a pale ghost
}
float smoke_hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float smoke_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(smoke_hash(i), smoke_hash(i + vec2(1, 0)), f.x), mix(smoke_hash(i + vec2(0, 1)), smoke_hash(i + vec2(1)), f.x), f.y);
}
void fragment() {
	if (thick <= .003) discard;
	vec2 c = UV - .5;
	float disc = 1.0 - smoothstep(.12, .5, length(c));
	float wisps = smoke_noise(UV * 3.0 + puff_seed + vec2(0.0, -age * 1.5)) * .65 + smoke_noise(UV * 7.0 + puff_seed.yx) * .35;
	float a = disc * smoothstep(.1, .8, wisps + disc * .45) * thick;
	a *= (1.0 - smoothstep(190.0, 260.0, eye_distance)) * smoothstep(1.5, 6.0, eye_distance);
	ALBEDO = COLOR.rgb * mix(1.0, .82, wisps);
	ALPHA = a;
}
