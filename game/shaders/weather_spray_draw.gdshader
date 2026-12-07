shader_type spatial;
// One puff of spray mist (game/weather_spray.gd): a soft round card facing the camera, lit
// like the rain (the scene's lights, and the sky's light by day), faded near surfaces it
// would cut through (the depth behind it) and near the camera.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, world_vertex_coords, specular_disabled, ambient_light_disabled;

uniform vec3 sky_light = vec3(0.0);
uniform float ambient_gain = .5;
uniform float opacity = .16;
uniform float light_gain = 2.5;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear;

varying float v_alpha;
varying float v_seed;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec4 cu = INSTANCE_CUSTOM;
	vec3 to_cam = CAMERA_POSITION_WORLD - c;
	float dist = max(length(to_cam), 1e-3);
	vec3 view = to_cam / dist;
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), view) + vec3(1e-4, 0.0, 0.0));
	vec3 up = cross(view, right);
	float size = cu.y;
	if (cu.w <= 0.0) {
		VERTEX = c;
		v_alpha = 0.0;
	} else {
		VERTEX = c + (right * (UV.x - .5) * 1.4 + up * (.5 - UV.y) * .6) * size;
		v_alpha = cu.w * smoothstep(1.0, 4.0, dist);
	}
	v_seed = cu.z;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r = dot(q, q);
	float puff = exp(-r * 3.2) * (1.0 - smoothstep(.75, 1.0, r));
	// Soft where it meets the ground or a coach side.
	float scene = texture(depth_texture, SCREEN_UV).r;
	vec4 world = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene, 1.0);
	float behind = -world.z / world.w;
	float soft = clamp((behind - (-VERTEX.z)) / .6, 0.0, 1.0);
	ALBEDO = vec3(.80, .83, .86);
	ALPHA = clamp(puff * v_alpha * opacity * soft, 0.0, 1.0);
	EMISSION = sky_light * ambient_gain * .8;
	ROUGHNESS = 1.0;
}

void light() {
	float mu = dot(LIGHT, VIEW);
	float phase = .6 + 1.8 * pow(max(-mu, 0.0), 4.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * phase * light_gain / PI;
}
