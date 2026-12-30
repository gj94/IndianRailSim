shader_type spatial;
// The helmets of the riders (game/road_life.gd helmet_mesh()), on the bone of the head.
render_mode cull_back;
#define LINE
#include "res://game/shaders/weather_ground.gdshaderinc"
float has_thing(int k, float seed) { return 0.0; }
#include "res://game/shaders/passenger_motion.gdshaderinc"
#include "res://game/shaders/bike_people.gdshaderinc"
varying flat vec3 shell;
varying float lining;
void vertex() {
	LineDoes does = line_person(0.0, INSTANCE_CUSTOM, MODEL_MATRIX);
	float shows, roofed, open_sky, holds; vec4 head; vec3 v = VERTEX, n = NORMAL, along = vec3(1.0, 0.0, 0.0);
	person_pose(does.custom.r, does.custom, line_life_clock, BONE_INDICES, BONE_WEIGHTS, 0.0, v, n, along, shows, roofed, open_sky, holds, head, does.line, does.more);
	VERTEX = line_place(v, does); NORMAL = normalize(n); lining = UV.x;
	float own = fract(does.custom.r * 7.7);
	shell = own < 0.45 ? vec3(0.012) : (own < 0.6 ? vec3(0.55) : (own < 0.7 ? vec3(0.30, 0.012, 0.012) : INSTANCE_CUSTOM.rgb * 0.8));
}
void fragment() {
	ALBEDO = mix(shell, vec3(0.012), step(0.5, lining)); ROUGHNESS = mix(0.22, 0.8, step(0.5, lining)); SPECULAR = 0.5;
}
