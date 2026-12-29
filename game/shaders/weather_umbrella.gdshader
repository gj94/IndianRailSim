shader_type spatial;
// An umbrella or a towel over the head in the rain (game/weather_umbrellas.gd): the instance's
// origin is the hand. The wind's gusts and the air of a passing train (weather_passing.gdshaderinc)
// push it over about the hand and set its rim shaking; it comes back up when the air has gone.
render_mode cull_disabled, world_vertex_coords;
#include "res://game/shaders/weather_passing.gdshaderinc"
global uniform vec4 weather_wind;
uniform float rough = .5;
// The time by way of a function: read in fragment() or vertex() itself, the engine takes everything drawn with this for
// moving, and every lamp with a shadow in whose reach it lies draws that shadow anew in every frame (docs/performance.md).
float clock_now() { return TIME; }
void vertex() {
	vec3 hand = MODEL_MATRIX[3].xyz;
	vec3 air = vec3(weather_wind.x, 0.0, weather_wind.y) * (.25 + .5 * weather_wind.z);
	if (passing_any()) air += passing_air(hand + vec3(0.0, .9, 0.0));
	float gale = length(air);
	if (gale > .2) {
		float seed = fract(sin(dot(floor(hand.xz * 2.0), vec2(12.9898, 78.233))) * 43758.5453);
		float beat = sin(clock_now() * 9.0 + seed * 40.0) * .6 + sin(clock_now() * 15.7 + seed * 17.0) * .4;
		// Up to about 25 degrees over, its holder fighting it.
		float angle = .44 * (1.0 - exp(-gale * .13)) * (1.0 + .28 * beat);
		vec3 axis = normalize(cross(vec3(0.0, 1.0, 0.0), air));
		vec3 d = VERTEX - hand;
		float c = cos(angle), s = sin(angle);
		d = d * c + cross(axis, d) * s + axis * dot(axis, d) * (1.0 - c);
		NORMAL = NORMAL * c + cross(axis, NORMAL) * s + axis * dot(axis, NORMAL) * (1.0 - c);
		// The rim flaps.
		float rim = smoothstep(.15, .5, length(d.xz));
		d.y += rim * sin(clock_now() * 23.0 + atan(d.z, d.x) * 3.0 + seed * 9.0) * .035 * min(gale * .12, 1.0);
		VERTEX = hand + d;
	}
}
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = rough;
}
