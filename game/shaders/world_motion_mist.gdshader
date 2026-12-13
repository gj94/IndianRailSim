shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;
// Dawn mist lying on paddy and backwater (agent motion, docs/world-motion.md): a thin white
// layer a metre deep that the trees and bunds stand out of, there from before sunrise until
// the sun has warmed the fields, drifting slowly, gone in wind or rain. One MultiMesh a tile
// (game/world_motion.gd mist): each instance one level sheet about 80 m across, soft at
// the rim; the wisps are drawn in world space, so neighbouring sheets make one layer.
// Unshaded and a single sheet, to keep the overdraw of a whole field of mist cheap: its
// brightness follows the day (`train_night_glow`), the scene's fog still covers it.
//   INSTANCE_CUSTOM  r: seed 0..1, g: how thick here 0..1, b: kind (0 the dawn's ground mist,
//                    1 the evening's smoke haze: the smoke of many kitchens lying in a blue
//                    layer at roof height among the palms when the air is still)
// `mist_on` and `mist_evening` 0..1 (set by world_motion.gd from the hour and the rain). At 0
// the sheets collapse to nothing: no pixels are drawn by day.
global uniform float train_night_glow;
#include "res://game/shaders/world_motion.gdshaderinc"
uniform float mist_on = 0.0;
uniform float mist_evening = 0.0;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear;
varying float haze;
varying vec3 world_at;
varying float thick;
varying float daylight;
void vertex() {
	vec4 w = wm_wind();
	float calm = 1.0 - smoothstep(2.0, 4.5, length(w.xy));
	haze = step(.5, INSTANCE_CUSTOM.b);
	thick = (haze > .5 ? mist_evening : mist_on) * world_motion * calm * INSTANCE_CUSTOM.g;
	daylight = mix(1.0, .07, clamp(train_night_glow / 1.2, 0.0, 1.0));
	if (thick <= .002) VERTEX = vec3(0.0); // nothing to draw: no fill cost by day
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float mist_hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
float mist_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mist_hash(i), mist_hash(i + vec2(1, 0)), f.x), mix(mist_hash(i + vec2(0, 1)), mist_hash(i + vec2(1)), f.x), f.y);
}
void fragment() {
	if (thick <= .002) discard;
	vec2 c = (UV - .5) * 2.0;
	float rim = 1.0 - smoothstep(.45, 1.0, length(c));
	// Slow banks and finer wisps, drifting. The pattern is bent by a slower one and each finer
	// layer is turned, or the noise's own square cells show as blocks with straight edges.
	vec2 q = (world_at.xz + world_motion_origin.xz) * .035 + vec2(TIME * .012, TIME * .007);
	q += (vec2(mist_noise(q * .55 + 3.1), mist_noise(q * .55 + 17.7)) - .5) * 2.4;
	mat2 turn = mat2(vec2(.8, -.6), vec2(.6, .8));
	float banks = mist_noise(q) * .5 + mist_noise(turn * q * 2.3 + 5.0) * .32 + mist_noise(turn * turn * q * 5.1 + 9.0) * .18;
	float a = rim * smoothstep(.22, .82, banks) * thick * .27 * mix(1.0, .55, haze);
	// Thin when looked down into, thick along the level; clear right at the eye, gone far off.
	float eye = length(VERTEX);
	vec3 view = normalize(VERTEX);
	float level = 1.0 - abs((INV_VIEW_MATRIX * vec4(view, 0.0)).y);
	a *= mix(.35, 1.0, level * level) * smoothstep(6.0, 30.0, eye) * (1.0 - smoothstep(260.0, 480.0, eye));
	// Soft where a sheet meets a bank, a wall or a trunk (no line drawn across them).
	float scene = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	a *= clamp((-behind.z / behind.w - (-VERTEX.z)) / 1.5, 0.0, 1.0);
	ALBEDO = mix(vec3(.80, .83, .86), vec3(.56, .61, .70), haze) * daylight;
	ALPHA = a;
}
