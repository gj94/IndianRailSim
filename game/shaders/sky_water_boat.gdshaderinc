// Where a boat of game/sky_water_life.gd is on its beat (agent skywater, docs/sky-water-life.md):
// out along one side of a long narrow loop and back along the other, coming about at each
// end. Instance custom data: r seed, g the straight's length / 1000, b speed / 10 (0: moored),
// a where on the loop it starts (0..1). The instance's -Z is the way the first straight runs.
uniform float clock_shift = 0.0; // tools only: the clock is TIME (so motion vectors are right)
uniform float turn_radius = 5.0;
uniform float stroke = 0.0;   // seconds a stroke of the pole or paddle (0: an engine)
uniform float surge = 0.0;    // how much the boat checks between strokes, 0..1
uniform float rock = 1.0;
uniform float active = 1.0;   // share of the boats that are out (none as the water rises in a flood)

float boat_h1(float n) { return fract(sin(n * 127.1 + 3.7) * 43758.5453); }

// xyz: place on the loop (y the bob), w: heading (radians, turning left from -Z).
vec4 boat_place(vec4 ic, float clock) {
	float len = ic.g * 1000.0;
	float speed = ic.b * 10.0;
	float r = turn_radius;
	float around = 2.0 * len + 6.2831853 * r;
	float run = clock * speed;
	if (stroke > 0.0) run -= surge * speed * stroke / 6.2831853 * sin(clock * 6.2831853 / stroke + ic.r * 40.0);
	float s = mod(run + ic.a * around, around);
	vec3 p; float yaw;
	if (speed <= 0.0) { p = vec3(0.0); yaw = 0.0; }
	else if (s < len) { p = vec3(r, 0.0, len * .5 - s); yaw = 0.0; }
	else if (s < len + 3.14159265 * r) { float a = (s - len) / r; p = vec3(r * cos(a), 0.0, -len * .5 - r * sin(a)); yaw = a; }
	else if (s < 2.0 * len + 3.14159265 * r) { p = vec3(-r, 0.0, -len * .5 + (s - len - 3.14159265 * r)); yaw = 3.14159265; }
	else { float a = (s - 2.0 * len - 3.14159265 * r) / r; p = vec3(-r * cos(a), 0.0, len * .5 + r * sin(a)); yaw = 3.14159265 + a; }
	p.y = .025 * rock * sin(clock * 1.3 + ic.r * 50.0);
	return vec4(p, yaw);
}

vec3 boat_turn(vec3 v, float yaw) {
	float c = cos(yaw); float s = sin(yaw);
	return vec3(v.x * c + v.z * s, v.y, -v.x * s + v.z * c);
}

// A vertex (model space) to its place: rolled a little, turned to the heading, moved.
vec3 boat_vertex(vec3 v, vec4 ic, float clock) {
	vec4 place = boat_place(ic, clock);
	float roll = .035 * rock * sin(clock * .9 + ic.r * 70.0) + .02 * rock * sin(clock * 2.3 + ic.r * 30.0);
	float pitch = .012 * rock * sin(clock * 1.1 + ic.r * 20.0);
	v = vec3(v.x * cos(roll) - v.y * sin(roll), v.x * sin(roll) + v.y * cos(roll), v.z);
	v.y += v.z * pitch;
	return boat_turn(v, place.w) + place.xyz;
}
