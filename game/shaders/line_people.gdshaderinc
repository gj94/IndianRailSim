// What somebody beside the line does (docs/line-life.md, game/line_life.gd), from their own instance data, the clock and how far away
// the traveller's eye is: no script moves anybody. For the new people (passenger_figure.gdshaderinc with LINE) and what they carry
// (passenger_line_prop.gdshader). Needs before it: weather_ground.gdshaderinc and train_night_glow.
// Instance custom data (line_life.gd _person()):
//   r  person seed 0..1
//   g  metres of path: 0 stays where they are; otherwise they walk their own -Z from -g/2 to +g/2 and begin again
//   b  what they do (POSE_* below)
//   a  1 + 2 x hi-visibility vest + 4 x out at night too + 8 x out in the rain too (under an umbrella) + 16 x never looks at the train
//      + 32 x an umbrella up against the sun as well + 64 x rides a bicycle (line_life_ride.gdshader moves it by the same rule)
//      + 128 x out only at the hours children go to school and come home
global uniform vec4 line_life_eye;            // xyz the traveller's eye (scene coordinates), w 1 once it is known
global uniform vec4 chaos_water;              // a flood on the line (game/chaos/flood.gd): xz its middle, y its surface, w how far it reaches (0: none)
global uniform float line_life_clock;         // the people's clock in seconds, wrapped (game/line_life_manager.gd)
global uniform float line_life_hour;          // the railway's hour of the day, 0..24
uniform vec4 line_clip[13];                   // of each POSE: the clip at work, at rest (below 0: as everybody stands or sits), which of line_arms, -
uniform float line_sits = 0.0;                // who sits: their pose set, as custom g tells it
uniform float line_short = 1.0;               // how much shorter their steps are (a mundu, a sari)
const int POSE_STAND = 0;    // stands; looks at the train when it is near
const int POSE_WAVE = 1;     // turns to the train and waves
const int POSE_FIELD = 2;    // bent double at field work; straightens now and then
const int POSE_GANG = 3;     // a trackman: works with a bar; stands at ease, clear, as the train comes
const int POSE_LOOKOUT = 4;  // holds a hand flag out as the train comes
const int POSE_SWEEP = 5;    // sweeps a yard
const int POSE_WASH = 6;     // beating clothes on the washing stone
const int POSE_LOAD = 7;     // a load on the head, a hand up to it
const int POSE_PLAY = 8;     // a child hopping about, or running a path
const int POSE_CAST = 9;     // an angler
const int POSE_HOLD = 10;    // a stick in the hand, standing or walking
const int POSE_CARRY = 11;   // something hanging from the hand
const int POSE_RIDE = 12;

struct LineDoes { vec4 custom; vec4 line; vec2 more; float yaw; float ahead; float gone; float dusk; float vest; float night; float umbrella; };

LineDoes line_person(float seed, vec4 told, mat4 at) {
	LineDoes d;
	vec4 rnd = fract(seed * vec4(13.37, 71.13, 151.7, 313.3) + vec4(0.11, 0.37, 0.71, 0.5));
	vec4 rnd2 = fract(seed * vec4(29.9, 47.3, 97.1, 211.7) + vec4(0.3, 0.6, 0.2, 0.9));
	float flags = told.a;
	float school = step(127.5, flags); flags -= 128.0 * school;
	float rides = step(63.5, flags); flags -= 64.0 * rides;
	float parasol = step(31.5, flags); flags -= 32.0 * parasol;
	float aloof = step(15.5, flags); flags -= 16.0 * aloof;
	float rain_too = step(7.5, flags); flags -= 8.0 * rain_too;
	float night_too = step(3.5, flags); flags -= 4.0 * night_too;
	d.vest = step(1.5, flags);
	int pose = clamp(int(told.b + 0.5), 0, 11);
	float path = told.g, t = line_life_clock + seed * 40.0;

	// ---- where the traveller is: how far, and which way in this person's own frame (people face their own -Z)
	vec3 feet = at[3].xyz, to_eye = line_life_eye.xyz - feet;
	float eye_far = mix(1.0e6, length(to_eye.xz), step(0.5, line_life_eye.w)), own_scale = max(length(at[0].xyz), 0.01);
	float eye_yaw = atan(dot(at[0].xyz, to_eye), -dot(at[2].xyz, to_eye));      // (the turn to their right that faces the eye)

	// ---- night, rain, the working day: most people go in; a few stay out
	d.night = clamp(train_night_glow / 1.8, 0.0, 1.0);
	d.gone = (1.0 - night_too) * step(0.28 + 0.3 * rnd2.y, d.night);
	// (Upright figures take the low sun and the sky full on while the ground round them goes dark: they are taken down with the light.)
	d.dusk = 1.0 - 0.38 * smoothstep(0.05, 0.5, d.night);
	float raining = weather_ground_any() > 0.0 ? smoothstep(0.1, 0.3, weather_ground(feet.xz).a) : 0.0;
	d.gone = max(d.gone, (1.0 - rain_too) * step(0.5, raining));
	float day_hour = line_life_hour + (rnd2.y - 0.5), hour = line_life_hour + (rnd2.z - 0.5) * 0.4;
	d.gone = max(d.gone, (1.0 - night_too) * (1.0 - step(6.5, day_hour) * step(day_hour, 18.0)));
	d.gone = max(d.gone, school * (1.0 - max(step(7.5, hour) * step(hour, 9.4), step(15.4, hour) * step(hour, 17.0))));
	if (chaos_water.w > 0.0 && feet.y < chaos_water.y - 0.08 && distance(feet.xz, chaos_water.xz) < chaos_water.w) { d.gone = 1.0; }      // nobody stands in it
	d.umbrella = max(rain_too * raining, parasol);

	// ---- how much the train has their attention
	float noticed = (1.0 - smoothstep(70.0 + 60.0 * rnd.y, 120.0 + 80.0 * rnd.y, eye_far)) * (1.0 - aloof);
	// A gang hears the lookout's whistle well before the train: they straighten and stand clear.
	float warned = 1.0 - smoothstep(150.0 + 50.0 * rnd.x, 230.0 + 50.0 * rnd.x, eye_far), flagged = 1.0 - smoothstep(420.0, 520.0, eye_far);
	// Field workers and washers straighten now and then, and some when the train passes.
	float rests = max(smoothstep(0.82, 0.95, sin(t * (0.11 + 0.06 * rnd2.x) + rnd.x * TAU)), noticed * step(0.68, rnd2.w));

	// ---- along a path: walked, run by a child, ridden
	float moves = step(0.5, path), speed = mix(pose == POSE_PLAY ? 2.7 + 0.6 * rnd.y : 1.05 + 0.35 * rnd.y, 3.6 + rnd.y, rides);
	float travel = fract(line_life_clock * speed / max(path, 1.0) + rnd2.y);
	d.ahead = (travel - 0.5) * path / own_scale * moves;
	float shows = mix(1.0, smoothstep(0.0, 0.03, travel) * (1.0 - smoothstep(0.97, 1.0, travel)), moves), walks = moves * (1.0 - rides);
	float step_length = clamp(0.30 + 0.30 * speed, 0.30, 0.74) * (0.92 + 0.16 * fract(seed * 7.31)) * line_short;

	// ---- what they do, as person_pose() takes it
	vec4 does = line_clip[rides > 0.5 ? POSE_RIDE : pose];
	d.line = vec4(does.xy, 0.0, does.z);
	if (pose == POSE_FIELD || pose == POSE_WASH) { d.line.z = rests; }
	if (pose == POSE_GANG) { d.line.z = warned; }
	// The arm laid over it: up all the time under a load, or while there is a train to wave or show a flag to.
	d.more = vec2(pose == POSE_LOAD || pose == POSE_HOLD || pose == POSE_CARRY ? 1.0 : 0.0, 0.0);
	if (pose == POSE_LOOKOUT) { d.more.x = flagged; }
	if (pose == POSE_WAVE) { d.more.x = noticed * smoothstep(-0.92, -0.7, sin(t * 0.9 + rnd.x * TAU)); }
	if (d.umbrella > 0.02 && pose != POSE_LOAD) { d.line = vec4(line_clip[POSE_LOAD].xy, 0.0, 0.0); d.more.x = smoothstep(0.0, 1.0, d.umbrella); }
	float still = -1.0;
	if (d.line.x < -0.5) { still = pose_seated ? line_sits : 0.0; }
	d.custom = vec4(seed, walks > 0.5 ? step_length : still, walks > 0.5 ? d.ahead / (2.0 * step_length) : 0.0, shows + 128.0);
	if (d.custom.b < 0.0) { d.custom.b += 4096.0; }

	// ---- those who turn their whole body to the train need no neck for it
	float body = (pose == POSE_WAVE || (pose == POSE_STAND && rnd2.w < 0.6)) && !pose_seated ? 1.0 - moves : 0.0;
	d.yaw = eye_yaw * noticed * body;
	float busy = pose == POSE_FIELD || pose == POSE_WASH ? 1.0 - rests : (pose == POSE_GANG ? 1.0 - warned : 0.0);
	d.more.y = clamp(eye_yaw * noticed * (1.0 - body) * (1.0 - busy), -1.15, 1.15) * (1.0 - rides);
	return d;
}

// A direction, and a place, of the posed person: turned to the train, and as far along their path as they are; nowhere when they are not out.
vec3 line_turn(vec3 n, LineDoes d) { float c = cos(d.yaw), s = sin(d.yaw); return vec3(c * n.x - s * n.z, n.y, s * n.x + c * n.z); }
vec3 line_place(vec3 v, LineDoes d) { return d.gone > 0.5 ? vec3(0.0) : line_turn(v, d) - vec3(0.0, 0.0, d.ahead); }
