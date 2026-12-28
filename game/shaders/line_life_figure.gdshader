shader_type spatial;
// People beside the line (docs/line-life.md, game/line_life.gd): the MPFB figures of
// docs/people.md (the same meshes, atlases and vertex colours as passenger_real.gdshader,
// from which the limb turning, the walk and the light are taken) doing what people beside
// a Kerala railway do. No script moves anybody: the pose comes from the instance's own
// data, the clock and how far away the traveller's eye is.
// Vertex colour (tools/blender/build_mpfb_passengers.py):
//   R  surface: 0 skin, .25 hair, .4 had by some only, .5 fixed colour, .75 lower garment, 1 upper garment
//   G  limb: 0 none, .2 left leg, .4 right leg, .6 left arm, .8 right arm, 1 skirt
//   B  how far the vertex follows the hip / shoulder, A the knee / elbow (smooth)
// Instance custom data (line_life.gd):
//   r  person seed 0..1
//   g  metres of path: 0 stays where they are; otherwise they walk their own -Z from
//      -g/2 to +g/2 and begin again (faded in and out at the ends)
//   b  what they do (POSE_* below)
//   a  1 + 2 x hi-visibility vest + 4 x out at night too + 8 x out in the rain too
//      (under an umbrella) + 16 x never looks at the train + 32 x an umbrella up
//      against the sun as well (its prop is one that is always there) + 64 x rides a
//      bicycle along the path (a seated figure; game/shaders/line_life_ride.gdshader moves
//      the bicycle under it by the same rule) + 128 x out only at the hours children go
//      to school and come home
// A prop (a flag, a bar, an umbrella, a lamp, a load on the head: `prop` true) is a small
// mesh with the same vertex colours as the arm or the head that carries it, drawn with the
// same instance data: it goes wherever that arm or head goes. Its UV.y says when it is
// there: < .25 always, < .5 in rain only (the umbrella), < .75 at night only (a lamp; its
// upper half-band shines), else whenever the right hand is not holding the umbrella (tools).
render_mode cull_disabled;
#include "res://game/shaders/weather_ground.gdshaderinc"
global uniform vec4 line_life_eye;            // xyz the traveller's eye (scene coordinates), w 1 once it is known
global uniform float train_night_glow;        // 0 by day .. 1.8 at night (game/day_night.gd)
global uniform vec4 chaos_water;             // a flood on the line (game/chaos/flood.gd): xz its middle, y its surface, w how far it reaches (0: none)
global uniform float line_life_clock;         // the people's clock in seconds, wrapped (game/line_life_manager.gd)
global uniform float line_life_hour;          // the railway's hour of the day, 0..24
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool seated = false;
uniform bool prop = false;
uniform vec2 hip = vec2(0.91, 0.0);          // y, z of the hip joints
uniform float knee_y = 0.5;
uniform float ankle_y = 0.08;
uniform float chest_y = 1.25;
uniform vec3 neck = vec3(0.0, 1.47, 0.0);    // the head turns about this
uniform vec2 neck_span = vec2(1.43, 1.52);   // vertices from here up follow the head
uniform vec3 shoulder_l = vec3(-0.18, 1.4, 0.0);
uniform vec3 shoulder_r = vec3(0.18, 1.4, 0.0);
uniform vec3 elbow_l = vec3(-0.22, 1.1, 0.0);
uniform vec3 elbow_r = vec3(0.22, 1.1, 0.0);
uniform vec2 arm_free = vec2(1.0, 1.0);      // left, right: 0 for an arm that holds something
uniform float head_down = 0.0;
uniform float skirt_half = 0.09;
uniform vec3 skin_reference = vec3(0.35, 0.16, 0.09);
uniform vec4 wears = vec4(0.14, 0.4, 0.06, 0.0);
uniform float fill_light = 0.14;
uniform bool skirted = false;
uniform bool border_lower = false;
uniform vec3 upper_palette[12];
uniform vec3 lower_palette[8];
uniform vec3 vest = vec3(1.25, 0.2, 0.012);   // what the baked neutral cloth is multiplied by for a hi-visibility vest
varying vec3 tint;
varying vec4 surface;                         // roughness, specular, skin amount, hair amount
varying float fade;
varying float cloth;
varying float wet;
varying float vest_y;                         // height on a vest (for its reflective bands), -1 elsewhere
varying float glow;                           // a prop that shines at night
varying float dusk;                           // 1 by day, less as the light goes (see vertex())

const float POSE_STAND = 0.0;    // stands, shifts weight; looks at the train when it is near
const float POSE_WAVE = 1.0;     // turns to the train and waves
const float POSE_FIELD = 2.0;    // bent double at field work; straightens now and then
const float POSE_GANG = 3.0;     // a trackman: works bent with a bar; stands at ease, clear, as the train comes
const float POSE_LOOKOUT = 4.0;  // holds a hand flag out to the side as the train comes
const float POSE_SWEEP = 5.0;    // sweeps a yard
const float POSE_WASH = 6.0;     // bent at the washing stone, beating clothes
const float POSE_LOAD = 7.0;     // a load on the head, a hand up to it
const float POSE_PLAY = 8.0;     // a child running about on the spot, jumping
const float POSE_CAST = 9.0;     // an angler: a rod held out over the water, lifted when something bites

const vec4 hold_pose = vec4(0.3, 0.0, 0.0, 1.95);
const float DUTY = 0.62;

vec2 turn(vec2 p, float angle) {
	float c = cos(angle), s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec3 turn_x(vec3 p, vec2 pivot, float angle) {
	return vec3(p.x, pivot + turn(p.yz - pivot, angle));
}

vec3 turn_axis(vec3 p, vec3 axis, float angle) {
	float c = cos(angle), s = sin(angle);
	return p * c + cross(axis, p) * s + axis * dot(axis, p) * (1.0 - c);
}

vec2 leg_ik(float u, float reach, float l1, float l2) {
	float d = min(length(vec2(u, reach)), (l1 + l2) * 0.9995);
	float knee = PI - acos(clamp((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2), -1.0, 1.0));
	float thigh = atan(u, reach) + acos(clamp((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0));
	return vec2(thigh, knee);
}

vec3 foot(float phase, float stride) {
	float a = stride * DUTY * 0.5;
	float grounded = step(phase, DUTY);
	float pitch_ground = 0.28 * (1.0 - smoothstep(0.0, 0.1, phase)) - 0.55 * smoothstep(DUTY - 0.22, DUTY, phase);
	float q = clamp((phase - DUTY) / (1.0 - DUTY), 0.0, 1.0);
	float m = -stride * (1.0 - DUTY);
	float q2 = q * q, q3 = q2 * q;
	float carried = (2.0 * q3 - 3.0 * q2 + 1.0) * -a + (q3 - 2.0 * q2 + q) * m + (3.0 * q2 - 2.0 * q3) * a + (q3 - q2) * m;
	float pitch_air = mix(-0.55, 0.28, smoothstep(0.1, 0.9, q));
	float lift_ground = 0.11 * sin(max(-pitch_ground, 0.0));
	float lift_air = mix(0.0575, 0.0, q) + 0.06 * sin(PI * q);
	return vec3(mix(carried, a - stride * phase, grounded), mix(lift_air, lift_ground, grounded), mix(pitch_air, pitch_ground, grounded));
}

float is_pose(float code, float which) {
	return step(abs(code - which), 0.5);
}

void vertex() {
	float seed = INSTANCE_CUSTOM.r;
	vec4 rnd = fract(seed * vec4(13.37, 71.13, 151.7, 313.3) + vec4(0.11, 0.37, 0.71, 0.5));
	vec4 rnd2 = fract(seed * vec4(29.9, 47.3, 97.1, 211.7) + vec4(0.3, 0.6, 0.2, 0.9));
	float flags = INSTANCE_CUSTOM.a;
	float school = step(127.5, flags); flags -= 128.0 * school;
	float rides = step(63.5, flags); flags -= 64.0 * rides;
	float parasol = step(31.5, flags); flags -= 32.0 * parasol;
	float aloof = step(15.5, flags); flags -= 16.0 * aloof;
	float rain_too = step(7.5, flags); flags -= 8.0 * rain_too;
	float night_too = step(3.5, flags); flags -= 4.0 * night_too;
	float hivis = step(1.5, flags); flags -= 2.0 * hivis;
	fade = clamp(flags, 0.0, 1.0);
	float pose_code = floor(INSTANCE_CUSTOM.b + 0.5);
	float path = INSTANCE_CUSTOM.g;
	float t = line_life_clock + seed * 40.0;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float code = COLOR.g * 5.0;
	float some = step(0.35, COLOR.r) * step(COLOR.r, 0.45);
	float is_leg = step(0.5, code) * step(code, 2.5) * (1.0 - some);
	float is_towel = step(0.5, code) * step(code, 2.5) * some;
	float is_arm = step(2.5, code) * step(code, 4.5);
	float is_skirt = step(4.5, code);
	float right_arm = step(3.5, code) * is_arm;
	float root = COLOR.b, mid = COLOR.a;

	// ---- where the traveller is: how far, and which way in this person's own frame
	vec3 feet = MODEL_MATRIX[3].xyz;
	vec3 to_eye = line_life_eye.xyz - feet;
	float eye_far = mix(1.0e6, length(to_eye.xz), step(0.5, line_life_eye.w));
	float own_scale = max(length(MODEL_MATRIX[0].xyz), 0.01);
	vec2 eye_dir = vec2(dot(MODEL_MATRIX[0].xyz, to_eye), dot(MODEL_MATRIX[2].xyz, to_eye));
	// The turn (to the person's left, positive) that faces the eye; people face their own -Z.
	float eye_yaw = atan(-eye_dir.x, -eye_dir.y);

	// ---- night and rain: most people go in; a few stay out (a patrolman, somebody under an umbrella)
	float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
	float gone = (1.0 - night_too) * step(0.28 + 0.3 * rnd2.y, night);
	// (Upright figures take the low sun and the sky full on while the ground round them goes
	// dark: from dusk on they stood out of it as if lit. They are taken down with the light.)
	dusk = 1.0 - 0.38 * smoothstep(0.05, 0.5, night);
	float raining = 0.0;
	if (weather_ground_any() > 0.0) {
		raining = smoothstep(0.1, 0.3, weather_ground(feet.xz).a);
	}
	gone = max(gone, (1.0 - rain_too) * step(0.5, raining));
	// Schoolchildren on the path: from about half past seven to half past nine, and from half
	// past three to five (each a little earlier or later).
	// The working day: people come out between six and seven and go in between half past five
	// and half past six, each at their own time (a gang knocks off before the light goes).
	float day_hour = line_life_hour + (rnd2.y - 0.5);
	gone = max(gone, (1.0 - night_too) * (1.0 - step(6.5, day_hour) * step(day_hour, 18.0)));
	float hour = line_life_hour + (rnd2.z - 0.5) * 0.4;
	float school_time = max(step(7.5, hour) * step(hour, 9.4), step(15.4, hour) * step(hour, 17.0));
	gone = max(gone, school * (1.0 - school_time));
	float umbrella = max(rain_too * raining, parasol) * arm_free.y;

	// ---- colours
	float kind = COLOR.r * 4.0;
	vec3 upper = upper_palette[int(rnd.x * 11.999)];
	vec3 lower = lower_palette[int(rnd.y * 7.999)];
	float shade = 0.9 + 0.2 * rnd2.z;
	vec3 skin = mix(vec3(0.185, 0.098, 0.06), vec3(0.43, 0.26, 0.165), rnd.z * rnd.z * (3.0 - 2.0 * rnd.z));
	float greying = step(0.88, rnd2.w);
	vec3 hair = vec3(2.0 + 0.7 * rnd.w) + greying * vec3(2.2, 2.15, 2.1);
	tint = kind > 3.5 ? upper * shade : (kind > 2.5 ? lower * shade : (kind > 1.5 ? vec3(1.0) : (kind > 0.5 ? hair : skin)));
	cloth = step(2.1, kind);
	if (kind > 2.1 && kind < 2.5) { tint = (border_lower ? lower : upper) * shade; }
	surface = kind > 1.5 ? vec4(kind > 2.5 ? 0.93 : 0.7, 0.22, 0.0, 0.0) : (kind > 0.5 ? vec4(0.5, 0.38, 0.0, 1.0) : vec4(0.86, 0.2, 1.0, 0.0));
	// A trackman's vest: the trunk of the upper garment (not the sleeves), orange, two pale bands.
	vest_y = -1.0;
	if (hivis > 0.5 && kind > 3.5 && is_arm < 0.5 && !prop) {
		tint = vest * (0.9 + 0.2 * rnd2.z);
		vest_y = VERTEX.y - chest_y;
	}
	glow = 0.0;
	float has_paper = 0.0;
	float has_watch = step(fract(seed * 733.1 + 0.4), wears.y);

	// ---- what they are doing
	float standing = seated ? 0.0 : 1.0;
	float walks = step(0.5, path) * standing;
	float p_wave = is_pose(pose_code, POSE_WAVE);
	float p_field = is_pose(pose_code, POSE_FIELD);
	float p_gang = is_pose(pose_code, POSE_GANG);
	float p_lookout = is_pose(pose_code, POSE_LOOKOUT);
	float p_sweep = is_pose(pose_code, POSE_SWEEP);
	float p_wash = is_pose(pose_code, POSE_WASH);
	float p_load = is_pose(pose_code, POSE_LOAD);
	float p_play = is_pose(pose_code, POSE_PLAY);
	float p_cast = is_pose(pose_code, POSE_CAST);
	// How much the train has their attention (0 far away .. 1 close).
	float noticed = (1.0 - smoothstep(70.0 + 60.0 * rnd.y, 120.0 + 80.0 * rnd.y, eye_far)) * (1.0 - aloof);
	// A gang hears the lookout's whistle well before the train: they straighten and stand clear.
	float warned = 1.0 - smoothstep(150.0 + 50.0 * rnd.x, 230.0 + 50.0 * rnd.x, eye_far);
	float flagged = 1.0 - smoothstep(420.0, 520.0, eye_far);
	// Field workers and washers straighten now and then, and some when the train passes.
	float rests = smoothstep(0.82, 0.95, sin(t * (0.11 + 0.06 * rnd2.x) + rnd.x * TAU));
	float bent = max(p_field, p_wash) * (1.0 - max(rests, noticed * step(0.68, rnd2.w)));
	float gang_work = p_gang * (1.0 - warned);
	// The stroke of the work: a bar or a beater lifted and brought down, cloth beaten on the stone,
	// hands in the mud. 0 down .. 1 up.
	float beat_rate = mix(mix(1.3, 2.6, p_gang), 3.4, p_wash) * (0.85 + 0.3 * rnd.z);
	float stroke_wave = sin(t * beat_rate + rnd.y * TAU);
	float stroke = smoothstep(-0.9, 0.9, stroke_wave);
	// Waving: in spells while the train is near; children wave harder, with both arms now and then.
	float waving = p_wave * noticed * smoothstep(-0.92, -0.7, sin(t * 0.9 + rnd.x * TAU));
	float small = step(own_scale, 0.95);   // (a child: grown-ups lift one hand and do not jump)
	float both_arms = step(0.6, rnd2.x) * small;
	float hop = (p_wave * step(0.6, rnd2.z) * noticed * small + p_play * (1.0 - walks)) * abs(sin(t * (4.6 + 2.0 * rnd.z)));

	// ---- the head: drifts; follows the train when it has their attention
	float glance = smoothstep(0.93, 0.985, sin(t * (0.11 + 0.09 * rnd2.x) + rnd2.y * TAU)) * (1.0 - noticed);
	float glance_side = rnd2.z < 0.5 ? -1.0 : 1.0;
	float head_yaw = (0.16 * sin(t * 0.37 + rnd.x * TAU) + 0.1 * sin(t * 0.83 + rnd.y * TAU)) * (1.0 - noticed) + glance * glance_side * 0.95;
	float head_pitch = head_down + 0.04 * sin(t * 0.47 + rnd.z * TAU) - 0.03;
	// Those who turn their whole body to the train (wavers, people standing about) need no neck for it.
	float turns_body = max(p_wave, is_pose(pose_code, POSE_STAND) * step(rnd2.w, 0.6)) * standing * (1.0 - walks);
	float body_yaw = eye_yaw * noticed * turns_body;
	float left_over = eye_yaw * noticed * (1.0 - turns_body) * (1.0 - bent) * (1.0 - gang_work);
	head_yaw += clamp(left_over, -1.15, 1.15) * 0.8;
	head_pitch += 0.55 * max(bent, gang_work * (1.0 - stroke) * 0.6);

	float walk = 0.0, twist_top = 0.0, twist_low = 0.0, lean = 0.0, roll = 0.0;
	vec3 shift = vec3(0.0);
	vec4 arm = vec4(0.0);
	float side_sign = right_arm * 2.0 - 1.0;
	// ---- along a path: walked (the gait's phase from the distance), run by a child, ridden
	float moves = step(0.5, path);
	float speed = mix(mix(1.05 + 0.35 * rnd.y, 2.7 + 0.6 * rnd.y, p_play), 3.6 + rnd.y, rides);
	float travel = fract(line_life_clock * speed / max(path, 1.0) + rnd2.y);
	fade *= mix(1.0, smoothstep(0.0, 0.03, travel) * (1.0 - smoothstep(0.97, 1.0, travel)), moves);
	if (!seated) {
		// ---- walking a path: the phase comes from the distance covered, so the feet do not slide
		float skirt_step = skirted ? 0.72 : 1.0;
		float step_length = clamp(0.30 + 0.30 * speed, 0.30, 0.74) * (0.92 + 0.16 * fract(seed * 7.31)) * skirt_step * walks;
		float covered = travel * path;
		float stride = 2.0 * step_length;
		walk = walks;
		float amp = clamp(stride, 0.0, 1.0);
		float build = 0.97 + 0.07 * rnd2.x;
		float phase = covered / max(stride, 0.1) / own_scale;
		float swing = cos(phase * TAU);

		// ---- standing: weight on one leg, then the other
		float settle = sin(t * (0.19 + 0.16 * rnd.y) + rnd.x * TAU);
		float weight = (smoothstep(-0.55, 0.55, settle) * 2.0 - 1.0) * (0.35 + 0.65 * rnd2.x) * (1.0 - walk) * (1.0 - bent) * (1.0 - gang_work);
		float free_l = max(weight, 0.0), free_r = max(-weight, 0.0);

		// ---- trunk
		float work_lean = bent * (1.22 + 0.1 * sin(t * 0.7 + rnd.z * 9.0) - 0.28 * p_wash * stroke) + gang_work * (0.95 - 0.6 * stroke) + p_sweep * 0.5;
		// Bent over, the pelvis goes back as the trunk goes forward, and the knees give.
		float back = 0.2 * bent + 0.14 * gang_work * (1.0 - stroke) + 0.08 * p_sweep;
		float crouch = 0.05 * bent + 0.07 * gang_work * (1.0 - stroke) + 0.03 * p_sweep;

		// ---- legs
		float l1 = hip.x - knee_y, l2 = knee_y - ankle_y;
		vec3 fl = foot(fract(phase), stride), fr = foot(fract(phase + 0.5), stride);
		fl.yz *= amp; fr.yz *= amp;
		fl.x /= build; fr.x /= build;
		if (skirted) { fl.yz *= vec2(0.3, 0.3); fr.yz *= vec2(0.3, 0.3); }
		float drop = mix(0.004 + crouch, amp * (0.022 + 0.02 * cos(phase * 2.0 * TAU)), walk);
		float play_l = p_play * (1.0 - walks) * 0.22 * sin(t * 6.0 + rnd.x * 9.0), play_r = -play_l;
		vec2 ik_l = leg_ik(mix(0.035 * free_l + back + max(play_l, 0.0), fl.x, walk), l1 + l2 - drop - fl.y * walk - free_l * 0.03 - max(play_l, 0.0) * 0.5, l1, l2);
		vec2 ik_r = leg_ik(mix(0.035 * free_r + back + max(play_r, 0.0), fr.x, walk), l1 + l2 - drop - fr.y * walk - free_r * 0.03 - max(play_r, 0.0) * 0.5, l1, l2);
		float pitch_l = mix(-0.16 * free_l, fl.z, walk), pitch_r = mix(-0.16 * free_r, fr.z, walk);
		float leg_side = mix(step(1.5, code), smoothstep(-skirt_half, skirt_half, v.x), is_skirt);
		vec2 ik = mix(ik_l, ik_r, leg_side);
		float lower_body = is_leg + is_skirt;
		float knee = ik.y * mid * lower_body * (1.0 - 0.45 * is_skirt);
		float thigh = ik.x * root * lower_body;
		float ankle = (mix(pitch_l, pitch_r, leg_side) - ik.x + ik.y) * is_leg * (1.0 - smoothstep(ankle_y - 0.005, ankle_y + 0.05, v.y));
		v = turn_x(v, vec2(ankle_y, hip.y), ankle); n.yz = turn(n.yz, ankle);
		v = turn_x(v, vec2(knee_y, hip.y), -knee); n.yz = turn(n.yz, -knee);
		v = turn_x(v, hip, thigh); n.yz = turn(n.yz, thigh);

		twist_low = -0.07 * swing * amp * walk;
		twist_top = 0.1 * swing * amp * walk + glance * glance_side * 0.22 + clamp(left_over, -0.6, 0.6) * 0.45
			+ p_sweep * 0.42 * sin(t * 2.4 + rnd.x * 9.0);
		lean = 0.085 + 0.075 * amp * walk + 0.012 * sin(t * 0.31 + rnd.z * TAU) + work_lean;
		roll = 0.06 * weight;
		shift = vec3(0.028 * weight + 0.012 * sin(phase * TAU) * amp * walk, -drop + 0.09 * hop, back);

		// ---- arms
		float way = rnd.w * 10.0;
		vec4 pose = vec4(0.02, 0.03, 0.2, 0.16 + 0.2 * rnd2.y);
		vec4 behind = vec4(-0.26, 0.04, 2.7, 0.62);
		vec4 front = vec4(0.2, 0.05, 1.05, 0.62);
		vec4 on_hip = vec4(-0.22, 0.5, 2.0, 1.38);
		vec4 folded = vec4(0.42, 0.1, 1.2, 1.62 - 0.14 * right_arm);
		// (Only people who simply stand take a way of standing; whoever holds a tool lets the arm hang.)
		float plain = is_pose(pose_code, POSE_STAND) + p_wave;
		pose = mix(pose, behind, plain * step(3.4, way) * step(way, 4.9));
		pose = mix(pose, front, plain * step(4.9, way) * step(way, 6.4));
		pose = mix(pose, on_hip, plain * (step(6.4, way) * step(way, 7.6) * (1.0 - right_arm) + step(7.6, way) * step(way, 8.7) * right_arm));
		pose = mix(pose, folded, plain * step(8.7, way));
		// Waving: the arm up beside the head, the whole of it going from side to side.
		float flap = sin(t * (7.0 + 3.0 * rnd.z));
		vec4 wave_pose = vec4(0.12, 2.45 + 0.34 * flap, 0.2, 0.3 + 0.2 * flap);
		pose = mix(pose, wave_pose, waving * max(right_arm, both_arms));
		// Bent in the field: the arms hang to the ground and work there.
		vec4 field_pose = vec4(work_lean * 0.96 + 0.22 * sin(t * 2.3 + rnd.x * 9.0 + side_sign), 0.06, 0.2, 0.25 + 0.2 * sin(t * 2.9 + rnd.y * 9.0 + side_sign));
		pose = mix(pose, field_pose, p_field * bent);
		// Washing: both hands bring the cloth up over the shoulder and down on the stone.
		vec4 wash_pose = vec4(0.75 + 1.75 * stroke, 0.1, 0.3, 0.55 + 0.5 * stroke);
		pose = mix(pose, wash_pose, p_wash * bent);
		// A trackman at work: both hands on the bar, lifted and driven down; at ease the bar stands in the right hand.
		// (The arms hang straight down under the bent trunk, so the bar stays upright: it is the
		// back that lifts it and drives it down.)
		vec4 gang_pose = vec4(0.9 * (0.95 - 0.6 * stroke) - 0.12, 0.06, 0.25, 0.22);
		pose = mix(pose, vec4(0.0, 0.0, 0.0, 0.0), p_gang * right_arm);
		pose = mix(pose, gang_pose, gang_work);
		// The lookout's flag: held straight out from the shoulder while a train is in sight.
		pose = mix(pose, vec4(0.0, 0.0, 0.0, 0.0), p_lookout * right_arm);
		pose = mix(pose, vec4(0.0, 1.45 + 0.03 * sin(t * 1.7), 0.0, 0.06), p_lookout * right_arm * flagged);
		// Sweeping: both hands low on the broom, the trunk doing the work.
		pose = mix(pose, vec4(0.55 + 0.2 * sin(t * 2.4 + rnd.x * 9.0), 0.1, 0.6, 0.7), p_sweep);
		// A load on the head: one hand up to steady it.
		pose = mix(pose, vec4(0.1, 2.3, -1.5, 1.7), p_load * (rnd2.x < 0.5 ? right_arm : 1.0 - right_arm));
		// Children playing: arms about.
		pose = mix(pose, vec4(0.5 * sin(t * 5.0 + side_sign * 2.0), 0.6 + 0.5 * sin(t * 3.1 + side_sign), 0.2, 0.7), p_play * (1.0 - walks));
		// Angling: the rod arm out in front, lifted sharply now and then.
		float bite = smoothstep(0.965, 1.0, sin(t * 0.31 + rnd.x * TAU));
		pose = mix(pose, vec4(0.0, 0.0, 0.0, 0.0), p_cast * right_arm);
		pose = mix(pose, vec4(1.0 + 0.03 * sin(t * 0.9) + 0.45 * bite, 0.1, 0.0, 0.35 + 0.3 * bite), p_cast * right_arm);
		float free_arm = mix(arm_free.x, arm_free.y, right_arm);
		float arm_swing = -side_sign * swing;
		vec4 walking = vec4(0.04 + 0.36 * amp * arm_swing, -0.03, 0.25, 0.22 + 0.3 * amp * max(arm_swing, -0.2));
		// (Carrying something, the arm stays with it; a tool in the hand swings little.)
		walking = mix(walking, pose, max(p_load, max(p_lookout, p_cast) * right_arm));
		walking = mix(walking, vec4(0.1 * amp * arm_swing, 0.0, 0.0, 0.0), p_gang * right_arm);
		pose = mix(vec4(0.0, 0.0, 0.0, 0.0), pose, free_arm);
		walking = mix(vec4(0.1 * amp * arm_swing, 0.0, 0.0, 0.0), walking, free_arm);
		arm = mix(pose, walking, walk);
		arm.x += 0.015 * sin(t * 0.9 + rnd.y * TAU) * free_arm;
	} else {
		lean = 0.025 * sin(t * 0.23 + rnd.x * TAU) + 0.02 * sin(t * 0.61 + rnd.y * TAU);
		roll = 0.02 * sin(t * 0.17 + rnd.z * TAU);
		twist_top = glance * glance_side * 0.18 + clamp(left_over, -0.7, 0.7) * 0.5;
		float fidget = smoothstep(0.6, 0.95, sin(t * (0.21 + 0.2 * rnd2.y) + rnd2.x * TAU + side_sign));
		arm = vec4(0.0, 0.0, 0.0, 0.05 * sin(t * 0.7 + rnd.y * TAU + side_sign) + 0.22 * fidget) * mix(arm_free.x, arm_free.y, right_arm);
		// On a bicycle: the knees go up and down in turn (the whole leg about the hip: enough at
		// the distance a rider is seen from), the trunk leans to the handlebars, both hands on them.
		float pedal_side = mix(step(1.5, code), smoothstep(-skirt_half, skirt_half, v.x), is_skirt);
		float pedal = rides * 0.3 * sin((travel * path / 2.2 + pedal_side * 0.5) * TAU) * root * (is_leg + is_skirt);
		v = turn_x(v, hip, pedal); n.yz = turn(n.yz, pedal);
		lean += 0.36 * rides;
		arm = mix(arm, vec4(0.52, 0.1, 0.0, 0.22), rides);
		// Somebody on a bench lifts a hand to the train now and then.
		float flap = sin(t * (7.0 + 3.0 * rnd.z));
		arm = mix(arm, vec4(0.9, 0.5, 0.3, 1.5 + 0.3 * flap), p_wave * noticed * right_arm * smoothstep(-0.2, 0.2, sin(t * 0.7 + rnd.x * TAU)));
	}

	// In the rain, whoever is still out holds an umbrella up in the right hand.
	arm = mix(arm, hold_pose, umbrella * right_arm);

	// ---- arm: elbow, then the twist of the upper arm, then the shoulder
	vec3 shoulder = mix(shoulder_l, shoulder_r, right_arm);
	vec3 elbow = mix(elbow_l, elbow_r, right_arm);
	vec3 bone = normalize(elbow - shoulder);
	float elbow_turn = arm.w * mid * is_arm;
	v = turn_x(v, elbow.yz, elbow_turn); n.yz = turn(n.yz, elbow_turn);
	float arm_twist = -side_sign * arm.z * root * is_arm;
	v = shoulder + turn_axis(v - shoulder, bone, arm_twist); n = turn_axis(n, bone, arm_twist);
	float flex = arm.x * root * is_arm;
	v = turn_x(v, shoulder.yz, flex); n.yz = turn(n.yz, flex);
	float abduct = side_sign * arm.y * root * is_arm;
	v.xy = shoulder.xy + turn(v.xy - shoulder.xy, abduct); n.xy = turn(n.xy, abduct);

	// ---- head on the neck
	float jaw = smoothstep(neck.z - 0.03, neck.z - 0.06, VERTEX.z) * smoothstep(neck_span.x - 0.01, neck_span.x + 0.015, VERTEX.y);
	float head = max(smoothstep(neck_span.x, neck_span.y, VERTEX.y), jaw) * (1.0 - is_arm);
	v = turn_x(v, neck.yz, -head_pitch * head); n.yz = turn(n.yz, -head_pitch * head);
	v.xz = neck.xz + turn(v.xz - neck.xz, -head_yaw * head); n.xz = turn(n.xz, -head_yaw * head);

	// ---- trunk
	float up = max(smoothstep(hip.x, chest_y, VERTEX.y), max(is_arm, is_towel)) * (1.0 - is_leg - is_skirt);
	float above = max(smoothstep(hip.x - 0.08, hip.x + 0.12, VERTEX.y), max(is_arm, is_towel)) * (1.0 - is_leg - is_skirt);
	float trunk_yaw = mix(twist_low * (seated ? 0.0 : 1.0), twist_top, up);
	v.xz = turn(v.xz, -trunk_yaw); n.xz = turn(n.xz, -trunk_yaw);
	// (A deep bend is shared between the hip and the back, so the back curves.)
	float low_part = min(lean, 0.5) + 0.55 * max(lean - 0.5, 0.0);
	float high_part = 0.45 * max(lean - 0.5, 0.0);
	v = turn_x(v, hip, -low_part * above); n.yz = turn(n.yz, -low_part * above);
	vec2 waist = vec2(mix(hip.x, chest_y, 0.45), hip.y);
	vec2 waist_now = hip + turn(waist - hip, -low_part);
	float over_waist = max(smoothstep(waist.x - 0.06, waist.x + 0.1, VERTEX.y), max(is_arm, is_towel)) * (1.0 - is_leg - is_skirt);
	v = turn_x(v, waist_now, -high_part * over_waist); n.yz = turn(n.yz, -high_part * over_waist);
	float trunk_roll = roll * above * (1.0 - 1.7 * up);
	v.xy = vec2(0.0, hip.x) + turn(v.xy - vec2(0.0, hip.x), trunk_roll);
	float carried_by_pelvis = seated ? 0.0 : mix(smoothstep(ankle_y, hip.x, VERTEX.y), 1.0, above);
	v += shift * vec3(carried_by_pelvis, seated ? 0.0 : 1.0, carried_by_pelvis);
	v.z -= sin(t * (1.5 + 0.5 * rnd.z) + rnd.x * 12.0) * 0.0035 * smoothstep(chest_y - 0.22, chest_y, VERTEX.y) * (1.0 - head) * (1.0 - is_arm);
	v *= vec3(0.97 + 0.07 * rnd2.x, seated ? 1.0 : 0.965 + 0.065 * rnd.y, 0.97 + 0.07 * rnd2.x);
	// What only some people have: nobody beside the line has a folded paper.
	float optional = step(1.4, kind) * step(kind, 1.8);
	float worn = mix(mix(step(fract(seed * 523.7 + 0.21), wears.x), step(fract(seed * 617.3 + 0.13), wears.w), is_towel), mix(has_watch, has_paper, right_arm), is_arm);
	if (!prop) { v = mix(v, vec3(0.0, chest_y, 0.0), optional * (1.0 - worn)); }
	// The whole person turns to the train, and goes along their path.
	v.xz = turn(v.xz, -body_yaw); n.xz = turn(n.xz, -body_yaw);
	v.z -= (travel - 0.5) * path / own_scale * moves;
	// A prop is there only when its time comes (see the top).
	if (prop) {
		float when = floor(UV.y * 4.0);
		float there = when < 0.5 ? 1.0 : (when < 1.5 ? step(0.5, umbrella) : (when < 2.5 ? step(0.45, night) : 1.0 - step(0.5, umbrella)));
		gone = max(gone, 1.0 - there);
		glow = step(1.5, when) * step(when, 2.5) * step(0.5, fract(UV.y * 4.0));
	}
	if (chaos_water.w > 0.0 && MODEL_MATRIX[3].y < chaos_water.y - 0.08 && distance(MODEL_MATRIX[3].xz, chaos_water.xz) < chaos_water.w) { gone = 1.0; } // nobody stands in it
	VERTEX = v * (1.0 - gone);
	NORMAL = normalize(n);
	wet = 0.0;
	if (weather_ground_any() > 0.0) { // (clothes dry with the film; until 28 Dec 2026 they were dry at once when the rain eased)
		vec4 gw = weather_ground(feet.xz);
		float film = clamp(max(gw.r, gw.a * 1.2), 0.0, 1.0);
		float up_face = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y / max(length((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz), 1e-4);
		float high = smoothstep(0.95, 1.45, v.y);
		float exposed = mix(0.45, 1.0, max(clamp(up_face, 0.0, 1.0), high * 0.85)) * mix(0.35, 1.0, smoothstep(-0.6, 0.0, up_face));
		exposed *= 1.0 - umbrella * 0.9 * smoothstep(0.75, 1.2, VERTEX.y);
		wet = clamp(film * exposed, 0.0, 1.0) * (prop ? 0.4 : 1.0);
	}
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	if (!FRONT_FACING && surface.z > 0.5) { discard; }
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (!prop && t.a < mix(0.5, 0.3 + 0.4 * grain, surface.w)) { discard; }
	if (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) > fade) { discard; }
	vec3 detail = clamp(t.rgb / skin_reference, vec3(0.0), vec3(1.4));
	detail = mix(vec3(dot(detail, vec3(0.3, 0.5, 0.2))), detail, 0.5);
	float deep = smoothstep(0.75, 0.0, dot(detail, vec3(0.3, 0.5, 0.2)));
	vec3 skin_colour = tint * mix(mix(vec3(1.0), detail, 0.86), detail * 0.55, deep * deep);
	float hi = max(t.r, max(t.g, t.b));
	float coloured = smoothstep(0.2, 0.4, (hi - min(t.r, min(t.g, t.b))) / max(hi, 0.05)) * step(0.5, cloth);
	vec3 base = mix(t.rgb * mix(tint, vec3(1.0), coloured), skin_colour, surface.z);
	if (prop) { base = t.rgb; }
	// The vest's two retro-reflective bands: pale grey by day.
	if (vest_y > -0.9) {
		float band = max(1.0 - smoothstep(0.018, 0.026, abs(vest_y + 0.02)), 1.0 - smoothstep(0.018, 0.026, abs(vest_y + 0.17)));
		// (Plain fluorescent cloth: only the light and dark of the shirt under it shows, not its checks.)
		float fold = mix(1.0, clamp(dot(t.rgb, vec3(0.3, 0.5, 0.2)) * 1.15, 0.5, 1.0), 0.3);
		base = mix(vec3(0.8, 0.12, 0.012) * fold * (0.85 + 0.25 * fract(tint.r * 7.3)), vec3(0.62, 0.64, 0.62), band);
	}
	ALBEDO = clamp(base, 0.0, 1.0) * dusk;
	ROUGHNESS = surface.x;
	SPECULAR = surface.y;
	if (glow > 0.5) { EMISSION = t.rgb * 5.0 * clamp(train_night_glow, 0.0, 1.8); }
	if (wet > 0.0) {
		ALBEDO *= mix(1.0, mix(mix(0.45, 0.6, surface.w), 0.92, surface.z), wet);
		ROUGHNESS = mix(ROUGHNESS, mix(mix(0.42, 0.22, surface.w), 0.3, surface.z), wet);
		SPECULAR = mix(SPECULAR, 0.5, wet);
	}
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float wrap = surface.x;
	float lit = max(0.0, (ndl + wrap) / ((1.0 + wrap) * (1.0 + wrap)));
	vec3 through = mix(vec3(0.14), vec3(0.08, 0.06, 0.05), surface.z) * max(0.0, (wrap - ndl) / ((1.0 + wrap) * (1.0 + wrap)));
	DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR * (vec3(lit + fill_light * (1.0 + 1.4 * surface.z)) + through) / PI;
	vec3 h = normalize(VIEW + LIGHT);
	float sheen = wet * max(surface.z, surface.w);
	float a = mix(ROUGHNESS * ROUGHNESS, mix(0.32, 0.12, wet), surface.z);
	float ndh = max(dot(NORMAL, h), 0.0);
	float d = ndh * ndh * (a * a - 1.0) + 1.0;
	float rim = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 4.0) * 0.35 * surface.w;
	SPECULAR_LIGHT += ATTENUATION * LIGHT_COLOR * max(ndl, 0.0) * (min(a * a / (PI * d * d), 2.0 + 1.0 * surface.z + 6.0 * sheen) * (0.02 + 0.08 * sheen) * SPECULAR_AMOUNT + rim * 0.25 / PI);
}
