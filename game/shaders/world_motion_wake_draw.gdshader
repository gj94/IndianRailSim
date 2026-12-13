shader_type spatial;
// One dry leaf or scrap in the train's wake (game/shaders/world_motion_wake.gdshader): a
// small card that tumbles about its own axis as it flies, lit by the scene, near the eye
// only (a leaf is smaller than a pixel beyond about 40 m).
render_mode blend_mix, depth_draw_opaque, cull_disabled, shadows_disabled, world_vertex_coords, specular_disabled;
varying float v_alpha;
varying float v_seed;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec4 cu = INSTANCE_CUSTOM;
	float dist = distance(c, CAMERA_POSITION_WORLD);
	v_seed = cu.z;
	float life = cu.x;
	v_alpha = cu.w * smoothstep(0.0, .1, life) * (1.0 - smoothstep(2.0, 2.6, life)) * smoothstep(1.6, 3.6, dist) * (1.0 - smoothstep(32.0, 50.0, dist));
	if (v_alpha <= 0.0) {
		VERTEX = c;
	} else {
		// Its own axis and its own spin; lying still once it has landed (spin 0).
		vec3 axis = normalize(vec3(sin(cu.z * 91.0), cos(cu.z * 57.0) * .6, cos(cu.z * 33.0)));
		float angle = cu.z * 60.0 + life * cu.y;
		vec3 right = normalize(cross(axis, vec3(.3, 1.0, .2)));
		vec3 other = cross(axis, right);
		vec3 across = right * cos(angle) + other * sin(angle);
		float size = mix(.055, .13, fract(cu.z * 7.3));
		VERTEX = c + axis * ((UV.x - .5) * size * 1.7) + across * ((UV.y - .5) * size);
		NORMAL = normalize(cross(axis, across));
	}
}
void fragment() {
	if (v_alpha <= 0.0) discard;
	// A leaf: pointed at both ends.
	vec2 q = UV * 2.0 - 1.0;
	float leaf = 1.0 - smoothstep(.7, 1.0, abs(q.y) / max(1.0 - q.x * q.x, .05));
	// Dry browns and yellows, a few still green, a few paper scraps.
	float k = fract(v_seed * 13.7);
	vec3 colour = k < .5 ? vec3(.13, .09, .05) : (k < .8 ? vec3(.22, .17, .07) : (k < .95 ? vec3(.10, .14, .05) : vec3(.42, .40, .36)));
	ALBEDO = colour * mix(.8, 1.15, fract(v_seed * 31.1));
	ROUGHNESS = .9;
	ALPHA = leaf * v_alpha;
}
