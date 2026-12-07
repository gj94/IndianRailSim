shader_type spatial;
// Distant hills beyond the streamed terrain. Lit and fogged by the scene
// environment, so day/night and haze colour follow the rest of the world.
render_mode diffuse_burley, cull_back, shadows_disabled;
uniform float inner_radius = 2450.0;
uniform sampler2D macro_noise : filter_linear, repeat_enable;
uniform vec3 route_origin = vec3(0.0);
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	// The detailed streamed terrain covers the camera's inner circle.
	vec2 offset = world_pos.xz - CAMERA_POSITION_WORLD.xz;
	if (dot(offset, offset) < inner_radius * inner_radius) discard;
	vec2 absolute = world_pos.xz + route_origin.xz;
	float broad = texture(macro_noise, absolute / 5200.0).r;
	float fine = texture(macro_noise, absolute / 900.0 + vec2(.37, .11)).r;
	float clumps = texture(macro_noise, absolute / 260.0 + vec2(.71, .29)).r;
	vec3 colour = COLOR.rgb * mix(.8, 1.15, broad) * mix(.82, 1.12, fine) * mix(.8, 1.12, clumps);
	// Occasional open paddy/clearings: lighter, yellower greens on flat land.
	float open_land = smoothstep(.62, .74, fine * .6 + clumps * .4) * (1.0 - COLOR.a);
	colour = mix(colour, vec3(.14, .2, .07), open_land * .55);
	ALBEDO = colour;
	// Alpha carries the sea flag: smooth water, rough canopy.
	ROUGHNESS = mix(.97, .18, COLOR.a);
	SPECULAR = mix(.12, .5, COLOR.a);
}
