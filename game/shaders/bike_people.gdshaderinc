// Who rides a two-wheeler of the roads (game/road_life.gd riders()): drawn with the machine's own instance data (road_vehicle.gdshader:
// rgb its paint, a its accent and 64 times its speed in sixteenths of a metre a second), on whose seat they are and with which they run on
// between the traffic's steps. In place of line_people.gdshaderinc, whose names it has.
uniform float run_age = 0.0;
uniform vec3 bike_seat = vec3(0.0);           // where on the machine the floor under their seat would be
uniform vec2 bike_share = vec2(0.0, 1.0);     // which riders look like this one, by their number
global uniform float line_life_clock;

struct LineDoes { vec4 custom; vec4 line; vec2 more; float ahead; float gone; float dusk; float vest; };

float bike_seed(vec4 machine) { return fract(dot(machine.rgb, vec3(12.989, 78.233, 37.719)) * 43.758 + mod(machine.a, 16.0) * 0.381966); }

LineDoes line_person(float told, vec4 machine, mat4 at) {
	LineDoes d;
	float seed = bike_seed(machine), speed = floor(machine.a / 64.0) * 0.0625;
	d.custom = vec4(seed, -1.0, 0.0, 129.0);
	d.line = vec4(48.0, 49.0, 1.0 - smoothstep(0.2, 1.6, speed), 0.0);
	d.more = vec2(0.0);
	d.ahead = speed * run_age; d.gone = seed >= bike_share.x && seed < bike_share.y ? 0.0 : 1.0; d.dusk = 1.0; d.vest = 0.0;
	return d;
}
vec3 line_turn(vec3 n, LineDoes d) { return n; }
vec3 line_place(vec3 v, LineDoes d) { return d.gone > 0.5 ? vec3(0.0) : v + bike_seat - vec3(0.0, 0.0, d.ahead); }
