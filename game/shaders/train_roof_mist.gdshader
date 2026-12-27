shader_type spatial;
// Rain bursting on a vehicle's roof (docs/wet-weather.md, "A train's water history"): the
// ankle-high haze of thrown droplets that stands along a roof in a downpour, seen where the
// roof's edge is against what is behind it. One ribbon a vehicle (game/weather_train_water.gd),
// set in the vertex stage on the roof's outline as this camera sees it, whatever the angle.
// Presentation only.
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, unshaded, fog_disabled;
#ifndef WEATHER_GROUND_NO_MAPS
#define WEATHER_GROUND_NO_MAPS
#endif
#include "res://game/shaders/weather_wet.gdshaderinc"
global uniform vec4 train_sky;
// The roof: half width, height of its edge, rise to the crown (m), half length (m).
instance uniform vec4 roof_size = vec4(1.55, 3.6, 0.35, 10.5);
// The rain on it 0..1, the air along it (m/s, towards +z).
instance uniform vec2 roof_rain = vec2(0.0);
const float TALL = 0.20;
varying vec2 at;     // along (m), up out of the roof (0..1)
varying float near;

float mist_hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float mist_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mist_hash(i), mist_hash(i + vec2(1, 0)), f.x), mix(mist_hash(i + vec2(0, 1)), mist_hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	// The mesh: x 0 at the roof, 1 at the top; z -1..1 along the vehicle.
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	float along = VERTEX.z * roof_size.w;
	float up = VERTEX.x;
	// The roof's section as half an ellipse: where a line from the eye grazes it.
	float a = eye.x / roof_size.x, b = (eye.y - roof_size.y) / roof_size.z;
	float reach = sqrt(a * a + b * b);
	float t = atan(b, a) + (a > 0.0 ? 1.0 : -1.0) * acos(clamp(1.0 / max(reach, 1.0001), -1.0, 1.0));
	t = clamp(t, 0.05, PI - 0.05);
	vec3 edge = vec3(cos(t) * roof_size.x, roof_size.y + sin(t) * roof_size.z, along);
	vec3 out_dir = normalize(vec3(cos(t) / roof_size.x, sin(t) / roof_size.z, 0.0));
	VERTEX = edge + (out_dir * 0.6 + vec3(0.0, 0.5, 0.0)) * (up * TALL - 0.015);
	at = vec2(along, up);
	near = length((MODELVIEW_MATRIX * vec4(edge, 1.0)).xyz);
}

void fragment() {
	float rain = roof_rain.x;
	if (rain <= 0.02 || train_sky.w <= 0.0) discard;
	float h = at.y;
	// The haze: ragged, always changing, thickest at the roof; the air of a run lays it back.
	float z = at.x - roof_rain.y * TIME;
	float ragged = mist_noise(vec2(z * 5.0, TIME * 7.0)) * 0.6 + mist_noise(vec2(z * 17.0, TIME * 11.0 + 9.0)) * 0.4;
	float tall = (0.30 + 0.70 * ragged) * mix(0.55, 1.0, rain);
	float haze = pow(max(1.0 - h / tall, 0.0), 1.6) * 0.30 * (0.6 + 0.8 * ragged);
	// Close by, the droplets themselves: each thrown up and falling back in a fifth of a second.
	float px = max(fwidth(at.x), 1e-4);
	float specks = 0.0;
	float seen = 1.0 - smoothstep(0.012, 0.035, px);
	if (seen > 0.0) {
		for (int i = 0; i < 2; i++) {
			float cell = i == 0 ? 0.045 : 0.071;
			float id = floor(z / cell);
			float beat = TIME * 4.6 + mist_hash(vec2(id, float(i) + 3.0));
			float k = mist_hash(vec2(id, floor(beat) + float(i) * 17.0));
			float life = fract(beat);
			float y = (0.25 + 0.75 * k) * 4.0 * life * (1.0 - life);
			vec2 d = vec2((fract(z / cell) - 0.5 - (k - 0.5) * 0.6 * life) * cell, (h - y) * TALL);
			float size = max(0.0026, px * 0.6);
			specks = max(specks, step(k, rain) * (1.0 - smoothstep(0.4, 1.0, length(d * vec2(1.0, 0.55)) / size)) * min(1.0, 0.004 / size));
		}
	}
	float ends = 1.0 - smoothstep(roof_size.w - 0.3, roof_size.w, abs(at.x));
	// (Nothing of the ribbon where it is seen edge-on, close by under the eaves.)
	float alpha = (haze + specks * 0.55 * seen) * rain * ends * (1.0 - smoothstep(170.0, 260.0, near)) * smoothstep(0.6, 2.0, near);
	ALBEDO = train_sky.rgb * 0.62;
	ALPHA = clamp(alpha, 0.0, 0.6);
	// The lamps around it light it as they light the rain.
	EMISSION = wet_light_reflections(VERTEX, normalize(VIEW), VIEW_MATRIX, 0.9) * 0.10;
}
