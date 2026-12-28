shader_type spatial;
render_mode cull_back;
// Retro-reflective sheeting on the lineside speed boards (track_speed_board_view.gd).
// Real Indian Railways boards are retro-reflective: they return a lamp's light back
// towards the lamp, so the driver behind a headlight sees the plate shine from far
// off while the lineside around it stays dark, and nobody else sees it shine. Here
// the return is real lighting (light() below): a lamp near the eye (the viewing
// train's own headlight, seen from its cab) makes the plate bright by its distance
// (the beam's own falloff and reach) and by the angle between lamp and eye (the
// observation angle; close up the lamp sits a few degrees off the eye and the
// return fades). With no lamp on it the plate is a painted sign, dark at night
// like any other. The sun and moon (directional lights) give only the painted look.
// Far off at night the plate is held to a few pixels across, so a lit plate does
// not flicker away between pixels (the signal lens does the same).
global uniform float train_night_glow;
global uniform float weather_wetness;
uniform vec4 plate_color : source_color = vec4(0.918, 0.765, 0.153, 1.0);
uniform float plate_roughness = 0.68;
// The plate is about a metre across; at night hold it to at least this many pixels.
uniform float min_pixels = 5.0;
uniform float max_grow = 3.0;
// Return strength per unit of the lamp's light on the plate, and the most it returns.
uniform float retro_gain = 150.0;
uniform float retro_max = 3.0;
// Observation angle: full return within about 1 degree, none beyond about 5.
uniform float retro_full = 0.99985;
uniform float retro_none = 0.9962;
varying float night_k;

void vertex() {
	night_k = clamp(train_night_glow / 1.8, 0.0, 1.0);
	// UV holds the corner's offset from the plate's centre, in metres on the face.
	vec3 centre = VERTEX - vec3(UV, 0.0);
	float distance_m = length((MODELVIEW_MATRIX * vec4(centre, 1.0)).xyz);
	float pixel = 2.0 * distance_m / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float grow = clamp(pixel * min_pixels, 1.0, max_grow);
	VERTEX = centre + (VERTEX - centre) * mix(1.0, grow, night_k);
}

void fragment() {
	ALBEDO = plate_color.rgb * (1.0 - .14 * weather_wetness);
	ROUGHNESS = mix(plate_roughness, .16, weather_wetness);
}

void light() {
	// The painted plate: plain diffuse.
	float lambert = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += lambert * ATTENUATION * LIGHT_COLOR / PI;
	if (!LIGHT_IS_DIRECTIONAL) {
		// Sheeting returns light within a wide cone about its normal (entrance angles
		// to about 40 degrees), and only back towards the lamp.
		float entrance = smoothstep(0.35, 0.8, dot(NORMAL, LIGHT));
		float observation = smoothstep(retro_none, retro_full, dot(LIGHT, VIEW));
		vec3 falling = ATTENUATION * LIGHT_COLOR * retro_gain;
		vec3 returned = falling / (1.0 + max(max(falling.r, falling.g), falling.b) / retro_max);
		DIFFUSE_LIGHT += returned * entrance * observation;
	}
}
