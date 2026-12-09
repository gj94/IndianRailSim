shader_type spatial;
// One rain drop as the eye sees it (game/weather_rain.gd): a thin streak along the drop's
// velocity relative to the camera over a short exposure, so a drop seen from a standing
// train is a short slanted dash and from a fast one a long line rushing past.
// Lit, not glowing: the scene's own lights light it (Forward+ clusters every omni and spot
// light into this pass), with a drop's scattering, strongest looking towards the light
// (forward) and again with the light behind you (the glint back down a headlight beam).
// At night only lit rain shows: the headlight's cone, platform lamps, another train's
// lamps, a lightning flash; unlit drops against a black sky add almost nothing. By day the
// sky's ambient light shows them grey against dark trees and almost not against the sky.
// Additive (drops scatter light, they hardly block it), so no sorting. Drawn with
// subtractive blending and negated light: the same as adding, and it lowers the colour
// buffer's alpha, which marks rain pixels for game/weather_rain_taa.gd (temporal AA would
// otherwise wipe out anything that moves every frame and writes no motion). The sky's light
// is therefore passed in (sky_light) instead of Godot's ambient.
// Thin lines without shimmer: a drop is never drawn narrower than about a pixel; when it
// would be, it is drawn a pixel wide and fainter by the same share. A longer streak (a drop
// rushing past) spreads the same light over more pixels and is fainter per pixel.
render_mode blend_sub, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords, specular_disabled, ambient_light_disabled;

uniform vec3 camera_velocity = vec3(0.0);
uniform float exposure = .026;       // seconds of motion in a streak
uniform float drop_width = .0018;    // metres, mean drop
uniform float light_gain = 1.0;
uniform float ambient_gain = .5;     // how much the sky's light shows the rain by day
uniform float taa_gain = 1.0;        // kept for experiments; the TAA pass makes it unneeded
uniform vec3 sky_light = vec3(0.0);  // the sky's light on a drop (game/weather_rain.gd)
uniform float mark_level = .012;     // fragments above this mark their pixel for the TAA pass
uniform vec3 box_centre;
uniform vec3 box_half = vec3(14.0, 10.0, 14.0);
// Drops inside this box are not drawn (the hollow of the layer inside, for the far layer).
uniform vec3 hollow_half = vec3(0.0);
uniform vec3 hollow_centre;
// The vehicle the camera is in (a cab, a coach): no rain inside it.
uniform mat4 shelter_inverse = mat4(1.0);
uniform vec3 shelter_half = vec3(0.0);
uniform vec3 shelter_centre = vec3(0.0);

varying float v_alpha;
varying float v_dist;
// The headlight's beam (9 Dec 2026, the user's rule: nothing floods a night view with white in the
// headlight): drops lit from behind the eye (a light near the eye, mu near 1) fade with their
// distance from the eye beyond a few metres (half at 11 m, a fifth at 18 m), so the near drops
// still cross the light and the track beyond is seen through it. false: the R119 look.
const bool BEAM_FALLOFF = true;

void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	vec4 custom = INSTANCE_CUSTOM;
	float size = custom.w;
	vec3 rb = (centre - box_centre) / box_half;
	float fade = 1.0 - smoothstep(.7, 1.0, max(abs(rb.x), abs(rb.z)));
	fade *= 1.0 - smoothstep(.75, 1.0, rb.y);
	if (hollow_half.x > 0.0) {
		vec3 rh = abs(centre - hollow_centre) / hollow_half;
		fade *= smoothstep(.75, 1.0, max(rh.x, max(rh.y, rh.z)));
	}
	vec3 local = (shelter_inverse * vec4(centre, 1.0)).xyz - shelter_centre;
	if (shelter_half.x > 0.0 && all(lessThan(abs(local), shelter_half))) fade = 0.0;
	vec3 to_cam = CAMERA_POSITION_WORLD - centre;
	float dist = max(length(to_cam), 1e-3);
	vec3 view = to_cam / dist;
	fade *= smoothstep(.25, 1.2, dist); // none in the eye
	if (size <= 0.0 || fade <= 0.0) {
		VERTEX = centre;
		v_alpha = 0.0;
		v_dist = dist;
	} else {
		vec3 rel = custom.xyz - camera_velocity;
		vec3 seg = rel * exposure * mix(.85, 1.15, size - .5);
		float len = max(length(seg), .02);
		vec3 sidev = cross(seg, view);
		float sl = length(sidev);
		vec3 side = sl > 1e-6 ? sidev / sl : normalize(cross(vec3(0.0, 1.0, 0.0), view) + vec3(1e-3, 0.0, 0.0));
		vec3 along = cross(view, side);
		// Size of a pixel at this distance (metres).
		float px = 2.0 * dist / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		float w = drop_width * size;
		float width = max(w, px * 1.2);
		v_alpha = fade * (w / width) * pow(clamp(.2 / len, .06, 1.0), .55) * taa_gain;
		v_dist = dist;
		VERTEX = centre + seg * (UV.y - .5) + along * (UV.y - .5) * px * 1.5 + side * (UV.x - .5) * width;
	}
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float across = 1.0 - abs(UV.x * 2.0 - 1.0);
	float along = smoothstep(0.0, .3, UV.y) * (1.0 - smoothstep(.7, 1.0, UV.y));
	float value = clamp(v_alpha * across * along, 0.0, 1.0);
	// A fragment strong enough to see marks its pixel: alpha 1.5 drives the buffer's alpha
	// below zero (nothing else does), and the colour is scaled down to add the same light.
	float a = value > mark_level ? 1.5 : value;
	float k = value / max(a, 1e-4);
	ALBEDO = vec3(.92, .95, 1.0) * k;
	ALPHA = a;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	EMISSION = -sky_light * ambient_gain * k;
}

void light() {
	float mu = dot(LIGHT, VIEW);
	// mu -1: looking into the light through the drop (forward scatter, strong);
	// mu +1: the light behind the eye (back glint down a beam).
	float phase = .35 + 2.6 * pow(max(-mu, 0.0), 6.0) + 1.1 * pow(max(mu, 0.0), 3.0);
	vec3 lit = LIGHT_COLOR * ATTENUATION * phase * light_gain / PI;
	// A drop a metre from a headlight is not a thousand times brighter than one at 30 m:
	// the eye and the camera saturate.
	vec3 seen = lit / (1.0 + .08 * max(lit.r, max(lit.g, lit.b)));
	if (BEAM_FALLOFF) {
		// (After the saturation: a drop 30 m down the beam is still bright enough to saturate.)
		float beam = smoothstep(.85, .97, mu);
		float far = max(v_dist - 4.0, 0.0) / 7.0;
		seen *= mix(1.0, 1.0 / (1.0 + far * far), beam);
	}
	DIFFUSE_LIGHT -= seen;
}
