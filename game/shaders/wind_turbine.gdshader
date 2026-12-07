shader_type spatial;
// Wind turbines of the Palakkad gap (game/wind_turbines.gd, docs/palakkad-gap-scenery.md).
// One mesh per turbine, in rotor-radius units with the hub at the origin; UV.x says
// which part a vertex is: 0 nacelle, 1 rotor (turns here, about local z), 2 tower
// (stretched down here to the ground: INSTANCE_CUSTOM.b), 3 obstruction lamp.
// INSTANCE_CUSTOM: r rotor speed (rad/s), g phase (0..1), b tower length (radii).
// Far away the tower and blades are widened to about a pixel, as the eye sees an
// unresolved white line rather than nothing; the fog of the scene fades them.
render_mode diffuse_burley, cull_back, shadows_disabled;
uniform vec3 lamp_colour : source_color = vec3(1.0, .06, .03);
uniform float pixel = .0012; // radians a pixel subtends at 1600 x 900 and 60 degrees
global uniform float train_night_glow; // 0 by day .. 1.8 at night (game/day_night.gd)
const float TOWER_AXIS = -.13; // local z of the tower axis
varying float lamp;

void vertex() {
	float part = UV.x;
	lamp = 0.0;
	vec3 base = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float radius = length(MODEL_MATRIX[0].xyz);
	float distance = length(INV_VIEW_MATRIX[3].xyz - base);
	if (part > 1.5 && part < 2.5) {
		// Tower: VERTEX.y is 0 at the top (under the nacelle) and 1 at the foot.
		float widen = clamp(distance * pixel * .55 / (radius * .06), 1.0, 10.0);
		VERTEX.xz = vec2(VERTEX.x * widen, TOWER_AXIS + (VERTEX.z - TOWER_AXIS) * widen);
		VERTEX.y = -.05 - VERTEX.y * INSTANCE_CUSTOM.b;
	} else if (part > .5 && part < 1.5) {
		// Blades: chord and thickness widened about each blade's own axis (UV.y its angle).
		float widen = clamp(distance * pixel * .45 / (radius * .05), 1.0, 8.0);
		vec2 axis = vec2(cos(UV.y), sin(UV.y));
		vec2 along = axis * dot(VERTEX.xy, axis);
		VERTEX.xy = along + (VERTEX.xy - along) * widen;
		VERTEX.z = .03 + (VERTEX.z - .03) * widen;
		float a = TIME * INSTANCE_CUSTOM.r + INSTANCE_CUSTOM.g * 6.2831853;
		mat2 spin = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		VERTEX.xy = spin * VERTEX.xy;
		NORMAL.xy = spin * NORMAL.xy;
	} else if (part > 2.5) {
		lamp = 1.0;
		// At night the lamp stays about two pixels across however far; by day it is
		// only its small red housing.
		float widen = mix(1.0, clamp(distance * pixel * 2.0 / (radius * .02), 1.0, 40.0), clamp(train_night_glow / 1.8, 0.0, 1.0));
		vec3 centre = vec3(0.0, .06, -.26);
		VERTEX = centre + (VERTEX - centre) * widen;
	}
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .5;
	SPECULAR = .45;
	if (lamp > .5) {
		// Medium-intensity obstruction lights, flashing together across the farms.
		float flash = step(fract(TIME * .5), .35);
		EMISSION = lamp_colour * 8.0 * flash * clamp(train_night_glow / 1.8, 0.0, 1.0);
	}
}
