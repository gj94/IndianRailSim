shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords, diffuse_lambert_wrap, specular_disabled;
// Water off a train's wheels at walking pace through the flood (game/chaos/flood.gd): one instance a bogie near the
// eye; its quads are short throws of brown water off the treads, up and out, gone within a metre or two.
// Basis: x the way the train runs, y up, z right; origin the bogie's middle on the water. INSTANCE_CUSTOM: seed, how hard.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying float strength;
varying float seed_at;
float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
void vertex() {
	float quad = UV2.x, seed = INSTANCE_CUSTOM.x, hard = INSTANCE_CUSTOM.y;
	float side = mod(quad, 2.0) < .5 ? -1.0 : 1.0, axle = mod(floor(quad * .5), 2.0) < .5 ? 1.4 : -1.4;
	float period = .42, t = TIME / period + quad * .173 + hash(seed + quad);
	float n = mod(floor(t), 977.0), u = fract(t), r1 = hash(seed + quad * 1.7 + n * 2.3), r2 = hash(seed * 1.9 + quad * 3.1 + n * 1.1);
	float age = u * period;
	vec3 c = vec3(axle - .35 - age * mix(.6, 2.0, r1), age * mix(.7, 2.1, r2) * hard - 3.9 * age * age, side * (.92 + age * mix(.5, 2.4, r1)));
	float size = mix(.07, .30, sqrt(u)) * mix(.7, 1.3, r2) * (.5 + .5 * hard);
	vec3 world = (MODEL_MATRIX * vec4(c, 1.0)).xyz;
	vec3 look = normalize(CAMERA_POSITION_WORLD - world);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), look)), up = cross(look, right);
	VERTEX = world + right * (UV.x - .5) * 3.0 * size + up * (UV.y - .1) * size * 1.5;
	NORMAL = vec3(0.0, 1.0, 0.0);
	strength = smoothstep(0.0, .1, u) * (1.0 - smoothstep(.45, 1.0, u)) * clamp(hard, 0.0, 1.0);
	seed_at = r1 + quad * .37;
}
void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float round_edge = 1.0 - smoothstep(.35, 1.0, dot(d, d));
	float drops = texture(noise_tex, UV * .55 + vec2(seed_at, seed_at * 1.7)).a;
	float a = round_edge * strength * smoothstep(.44, .66, drops);
	if (a < .01) discard;
	ALPHA = a * .8;
	ALBEDO = vec3(.42, .34, .25);
	ROUGHNESS = .5;
}
