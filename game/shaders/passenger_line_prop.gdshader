shader_type spatial;
// What the new people beside the line carry (a flag, a bar, an umbrella, a load on the head; game/line_life.gd): a small mesh hung on the
// bone of the hand or the head that bears it, with its bearer's instance data. UV.y says when it is there: < .25 always, < .5 while an umbrella
// is up, < .75 at night only (a lamp; its upper half shines), else while no umbrella is.
render_mode cull_disabled;
#define LINE
#include "res://game/shaders/weather_ground.gdshaderinc"
global uniform float train_night_glow;
float has_thing(int k, float seed) { return 0.0; }
#include "res://game/shaders/passenger_motion.gdshaderinc"
#include "res://game/shaders/line_people.gdshaderinc"
uniform sampler2D colour_tex : source_color, filter_nearest;
varying flat float shines;
varying float fade;
varying flat float dusk;
void vertex() {
	LineDoes does = line_person(INSTANCE_CUSTOM.r, INSTANCE_CUSTOM, MODEL_MATRIX);
	float when = floor(UV.y * 4.0), up = step(0.5, does.umbrella);
	float there = when < 0.5 ? 1.0 : (when < 1.5 ? up : (when < 2.5 ? step(0.45, does.night) : 1.0 - up));
	float shows, roofed, open_sky, holds; vec4 head; vec3 v = VERTEX, n = NORMAL, along = vec3(1.0, 0.0, 0.0);
	person_pose(INSTANCE_CUSTOM.r, does.custom, line_life_clock, BONE_INDICES, BONE_WEIGHTS, 0.0, v, n, along, shows, roofed, open_sky, holds, head, does.line, does.more);
	VERTEX = there > 0.5 ? line_place(v, does) : vec3(0.0); NORMAL = normalize(line_turn(n, does)); fade = shows;
	shines = step(1.5, when) * step(when, 2.5) * step(0.5, fract(UV.y * 4.0)); dusk = does.dusk;
}
void fragment() {
	if (fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) > fade) { discard; }
	vec3 ink = texture(colour_tex, UV).rgb;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	ALBEDO = ink * dusk; ROUGHNESS = 0.75; SPECULAR = 0.3;
	if (shines > 0.5) { EMISSION = ink * 5.0 * clamp(train_night_glow, 0.0, 1.8); }
}
