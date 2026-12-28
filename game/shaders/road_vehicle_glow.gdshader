shader_type spatial;
// Night glow of road vehicles' lamps (game/geographic_road_traffic.gd): additive cards,
// no lights. `pool` false: a flare facing the camera at each lamp, brightest seen from the
// way the lamp points (the instance's -Z), its size the instance's scale. `pool` true: the
// pool a pair of headlights throws on the road ahead, a flat card along the instance's -Z.
// `streak` true (9 Dec 2026, docs/wet-weather.md "Roads"): a lamp's reflection in a wet road,
// a long narrow card on the road from under the lamp towards the camera (the instance's origin
// is the lamp's foot on the road, its scale the lamp's), as strong as the road is wet (`wet`).
// INSTANCE_CUSTOM.rgb is the colour (already scaled by brightness), .a the speed (m/s) along
// the instance's -Z: between the traffic's steps (ten a second) the card runs on with its
// vehicle by that speed times `run_age` (seconds of traffic since the step the buffer is of).
// `night` is how strongly the lamps show: the night, a storm's gloom, or heavy rain by day.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform bool pool = false;
uniform bool streak = false;
uniform float run_age = 0.0;
// The road's wetness round the camera (0 dry .. 1 water standing): the pools dim on a wet road
// (water reflects the light away rather than scattering it) and the streaks grow.
uniform float wet : hint_range(0.0, 1.0) = 0.0;

varying vec3 colour;
varying float facing;
varying vec2 on_card; // the pool: metres across, metres ahead

void vertex() {
	colour = INSTANCE_CUSTOM.rgb;
	vec3 run = -normalize(MODEL_MATRIX[2].xyz) * INSTANCE_CUSTOM.a * run_age;
	if (streak) {
		vec3 foot = MODEL_MATRIX[3].xyz + run;
		float size = length(MODEL_MATRIX[0].xyz);
		vec2 to_cam = CAMERA_POSITION_WORLD.xz - foot.xz;
		float dist = max(length(to_cam), .01);
		vec2 dir = to_cam / dist;
		vec2 side = vec2(-dir.y, dir.x);
		// Long towards the eye (grazing: the further, the longer), a lamp's width across.
		float len = clamp(dist * .35, 2.0, 14.0) * (.6 + .4 * wet);
		float halfw = .22 * size + .004 * dist;
		// The quad's x across, y along (0 at the lamp, 1 towards the camera).
		float along = VERTEX.y + .5;
		vec2 xz = foot.xz + side * VERTEX.x * 2.0 * halfw + dir * along * len;
		vec3 world = vec3(xz.x, foot.y, xz.y);
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(1, 0, 0, 0), vec4(0, 1, 0, 0), vec4(0, 0, 1, 0), vec4(world, 1.0));
		VERTEX = vec3(0.0);
		facing = 1.;
	} else if (!pool) {
		float size = length(MODEL_MATRIX[0].xyz);
		vec3 forward = -normalize(MODEL_MATRIX[2].xyz);
		vec3 to_camera = normalize(CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
		facing = clamp(dot(forward, to_camera), 0., 1.);
		mat4 billboard = mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3] + vec4(run, 0.));
		MODELVIEW_MATRIX = VIEW_MATRIX * billboard;
		// A little towards the camera, clear of the lamp's own body.
		MODELVIEW_MATRIX[3].z += .35;
	} else {
		// The pool lies along the instance's own -Z (only its width is scaled).
		on_card = vec2(VERTEX.x, -VERTEX.z);
		VERTEX.z -= INSTANCE_CUSTOM.a * run_age;
		facing = 1.;
	}
}

void fragment() {
	vec2 p = UV * 2. - 1.;
	float a;
	if (streak) {
		// UV.y 1 at the lamp's foot (the quad's -y end), 0 nearest the camera.
		float along = 1. - UV.y;
		float core = 1. - smoothstep(.0, 1., abs(p.x));
		a = core * core * (1. - smoothstep(.05, 1., along)) * smoothstep(0., .08, along) * wet * .5;
		// Broken by the rain on the film: flickering bands along it.
		a *= .88 + .12 * sin(along * 40. + TIME * 9. + p.x * 3.);
	} else if (!pool) {
		float d = length(p);
		a = pow(max(0., 1. - d), 3.) * mix(.12, 1., facing * facing);
	} else {
		// Brightest just ahead of the vehicle, wide at the far end, without an edge at the sides.
		// The light thins out with the distance and ends in nothing before the card does.
		float ahead = clamp((on_card.y - .5) / 12.5, 0., 1.);
		float side = on_card.x / mix(1.6, 3.6, ahead);
		float across = exp(-4.5 * side * side) * max(0., 1. - side * side);
		a = across * smoothstep(0., .14, ahead) * exp(-2.6 * ahead) * (1. - smoothstep(.3, 1., ahead)) * .22;
		// (A wet road mirrors the beam away: the pool on it nearly goes.)
		a *= 1. - .95 * wet;
	}
	ALBEDO = colour * a * night;
}
