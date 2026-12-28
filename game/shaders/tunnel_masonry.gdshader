shader_type spatial;
// Coursed block masonry for tunnel portals: per-block tint, recessed mortar and
// pitted laterite/stone detail so headwalls read as built stone even in shadow.
render_mode cull_disabled;

uniform sampler2D detail_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(.82, .52, .38);
uniform vec2 block = vec2(.6, .3);      // block length, course height (m)
uniform float mortar = .022;            // joint half-width (m)
uniform float variation = .22;
uniform vec3 mortar_colour : source_color = vec3(.55, .52, .48);

#include "res://game/shaders/weather_ground.gdshaderinc"

varying vec3 wpos;
varying vec3 wnormal;

// Integer lattice hash: bit-identical for shared cell corners at any
// coordinate size (sin-based hashes lose precision far from the origin).
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + .5)) + ivec2(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h) * (1.0 / 4294967295.0);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnormal);
	bool flat_face = abs(n.y) > .7;
	vec3 along = flat_face ? vec3(1, 0, 0) : normalize(cross(vec3(0, 1, 0), n));
	vec2 p = flat_face ? wpos.xz : vec2(dot(wpos, along), wpos.y);
	float course = floor(p.y / block.y);
	float run = p.x / block.x + .5 * mod(course, 2.0);
	vec2 cell = vec2(floor(run), course);
	vec2 inside = vec2(fract(run) * block.x, fract(p.y / block.y) * block.y);
	float edge = min(min(inside.x, block.x - inside.x), min(inside.y, block.y - inside.y));
	float joint = 1.0 - smoothstep(mortar * .6, mortar * 1.6, edge);
	float h = hash(cell);
	vec3 d = texture(detail_albedo, p * .35 + h).rgb;
	vec3 stone = tint * mix(1.0 - variation, 1.0 + variation, h) * (.55 + .7 * d);
	stone *= mix(.85, 1.0, smoothstep(0.0, mortar * 5.0, edge)); // weathered arrises
	ALBEDO = mix(stone, mortar_colour * (.7 + .4 * d), joint);
	ROUGHNESS = mix(.9, .97, joint);
	if (weather_ground_any() > 0.0) {
		vec4 gw = weather_ground(wpos.xz);
		float held = smoothstep(.40, .95, gw.g) * .8; // what long rain has put into the bricks outlasts the film
		float film = max(smoothstep(0.0, .6, gw.r), held);
		// Rain runs down the blocks from the coping: they soak dark in runs, a film shines on the wettest.
		float runs = texture(detail_albedo, vec2(p.x * .11, p.y * .012)).r;
		float soaked = film * (flat_face ? 1.0 : smoothstep(.10, .55, runs + film * .3)) * (FRONT_FACING ? 1.0 : .0);
		ALBEDO *= mix(1.0, .5, soaked);
		ROUGHNESS = mix(ROUGHNESS, .42, soaked * (1.0 - joint) * smoothstep(0.0, .5, gw.r));
	}
	// Joint grooves: bend the normal toward the nearest block edge.
	vec2 to_edge = vec2(inside.x < block.x * .5 ? -1.0 : 1.0, inside.y < block.y * .5 ? -1.0 : 1.0);
	vec2 tilt = vec2(abs(inside.x - block.x * .5) > abs(inside.y - block.y * .5) ? to_edge.x : 0.0,
		abs(inside.x - block.x * .5) > abs(inside.y - block.y * .5) ? 0.0 : to_edge.y);
	float slope = smoothstep(mortar * 3.0, mortar, edge) * (1.0 - joint * .5);
	vec3 tex_n = texture(detail_normal, p * .35 + h).xyz * 2.0 - 1.0;
	// Perturb in world space (procedural meshes carry no tangents).
	vec3 up_axis = flat_face ? vec3(0, 0, 1) : vec3(0, 1, 0);
	vec2 bend = tilt * slope * .7 + tex_n.xy * .35;
	vec3 wn = normalize(n + along * bend.x + up_axis * bend.y);
	if (!FRONT_FACING) wn = -wn;
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	AO = 1.0 - joint * .55;
	AO_LIGHT_AFFECT = .35;
}
