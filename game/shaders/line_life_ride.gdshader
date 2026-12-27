shader_type spatial;
// A bicycle ridden along a path beside the line (docs/line-life.md): the mesh of
// tools/blender/scenery_line_life.py (vertex colour = paint), moved along its own -Z by the
// same rule game/shaders/line_life_figure.gdshader moves its rider by, from the same
// instance data (r seed, g metres of path, a 1 + flags): the two stay together with no
// script. Gone at night and in the rain with its rider. A bicycle that stands (g = 0, on
// its stand beside whoever wheeled it there) only goes home when they do.
#include "res://game/shaders/weather_ground.gdshaderinc"
global uniform float train_night_glow;
global uniform vec4 chaos_water;             // a flood on the line (game/chaos/flood.gd): xz its middle, y its surface, w how far it reaches (0: none)
global uniform float line_life_clock;
global uniform float line_life_hour;
varying float fade;

void vertex() {
	float seed = INSTANCE_CUSTOM.r;
	vec4 rnd = fract(seed * vec4(13.37, 71.13, 151.7, 313.3) + vec4(0.11, 0.37, 0.71, 0.5));
	vec4 rnd2 = fract(seed * vec4(29.9, 47.3, 97.1, 211.7) + vec4(0.3, 0.6, 0.2, 0.9));
	float path = INSTANCE_CUSTOM.g;
	float own_scale = max(length(MODEL_MATRIX[0].xyz), 0.01);
	float speed = 3.6 + rnd.y;
	float travel = fract(line_life_clock * speed / max(path, 1.0) + rnd2.y);
	float moves = step(0.5, path);
	fade = mix(1.0, smoothstep(0.0, 0.03, travel) * (1.0 - smoothstep(0.97, 1.0, travel)), moves);
	float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
	float gone = step(0.28 + 0.3 * rnd2.y, night);
	float day_hour = line_life_hour + (rnd2.y - 0.5);
	gone = max(gone, 1.0 - step(6.5, day_hour) * step(day_hour, 18.0));
	if (weather_ground_any() > 0.0) { gone = max(gone, moves * step(0.2, weather_ground(MODEL_MATRIX[3].xz).a)); }
	vec3 v = VERTEX;
	v.z -= (travel - 0.5) * path / own_scale * moves;
	if (chaos_water.w > 0.0 && MODEL_MATRIX[3].y < chaos_water.y - 0.08 && distance(MODEL_MATRIX[3].xz, chaos_water.xz) < chaos_water.w) { gone = 1.0; } // nobody stands in it
	VERTEX = v * (1.0 - gone);
}

void fragment() {
	if (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) > fade) { discard; }
	ALBEDO = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	ROUGHNESS = 0.55;
	METALLIC = 0.3;
}
