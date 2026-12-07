shader_type spatial;
// Night glow of road vehicles' lamps (game/geographic_road_traffic.gd): additive cards,
// no lights. `pool` false: a flare facing the camera at each lamp, brightest seen from the
// way the lamp points (the instance's -Z), its size the instance's scale. `pool` true: the
// pool a pair of headlights throws on the road ahead, a flat card along the instance's -Z.
// INSTANCE_CUSTOM.rgb is the colour (already scaled by brightness).
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform bool pool = false;

varying vec3 colour;
varying float facing;

void vertex() {
	colour = INSTANCE_CUSTOM.rgb;
	if (!pool) {
		float size = length(MODEL_MATRIX[0].xyz);
		vec3 forward = -normalize(MODEL_MATRIX[2].xyz);
		vec3 to_camera = normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
		facing = clamp(dot(forward, to_camera), 0., 1.);
		mat4 billboard = mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = VIEW_MATRIX * billboard;
		// A little towards the camera, clear of the lamp's own body.
		MODELVIEW_MATRIX[3].z += .35;
	} else {
		facing = 1.;
	}
}

void fragment() {
	vec2 p = UV * 2. - 1.;
	float a;
	if (!pool) {
		float d = length(p);
		a = pow(max(0., 1. - d), 3.) * mix(.12, 1., facing * facing);
	} else {
		// Brightest just ahead of the vehicle (UV.y 1 at the vehicle, 0 far ahead), wide at the far end.
		float along = clamp(UV.y, 0., 1.);
		float spread = mix(.45, 1., 1. - along);
		a = smoothstep(1., .2, abs(p.x) / spread) * smoothstep(0., .55, 1. - along) * smoothstep(1., .82, along) * .55;
	}
	ALBEDO = colour * a * night;
}
