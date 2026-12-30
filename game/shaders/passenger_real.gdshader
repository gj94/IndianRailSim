shader_type spatial;
// MPFB passengers (docs/people.md): one baked RGBA atlas per figure, no skeleton.
// Every person is a rigid figure whose limbs are turned in the vertex shader about
// the joints of its own body (game/passenger_figures.gd sets them from manifest.json).
// Vertex colour (tools/blender/build_mpfb_passengers.py):
//   R  surface: 0 skin, .25 hair, .4 had by some only (spectacles; on the left arm a wristwatch, in
//      the right hand a folded paper; with a leg's code a towel over the shoulder),
//      .5 fixed colour, .75 lower garment, 1 upper garment
//   G  limb: 0 none, .2 left leg, .4 right leg, .6 left arm, .8 right arm, 1 skirt
//   B  how far the vertex follows the hip / shoulder, A the knee / elbow (smooth)
// Instance custom data (passenger_figures.gd custom()):
//   r  person seed 0..1 (pose, colours, height, timing)
//   g  step length in metres, 0 when standing (eased in and out by the caller)
//   b  gait phase in cycles, advanced by distance walked: feet do not slide
//   a  fade 0..1, plus 2 when the person attends to something (a door): no idle glances,
//      plus 4 x (0..7) for how far up the arm is that holds an umbrella (game/weather_umbrellas.gd
//      draws it in the hand; the arm comes up over a second, not in one frame),
//      plus 32 or 64 for the two of a pair talking to each other (b is then the pair's own
//      phase, the same for both, so one speaks while the other listens),
//      plus 128 for someone standing under open sky (platform_crowd_view.gd): in rain, wet,
//      plus 256 x (0..15) for how far the head is drawn in and the shoulders up (rain, nothing to
//      hold over it), plus 4096 x (0..15) for how a fast train close by takes them: half as it
//      comes (they lean away, chin down), whole while it runs past and its air pulls at cloth and
//      hair (platform_crowd_moves.gd),
//      plus 65536 for someone under a station roof (roof_bounce.gdshaderinc)
// Everything is keyed to passenger_clock (one value for everybody, passenger_figures.gd set_time()), so pause freezes people.
// Light (light() below): wrapped diffuse, so cloth and skin take light softly round to their
// sides, and a share of every light comes back from the ground and the things around, so the
// face of someone whose lamp is behind them can still be read. Nothing glows.
render_mode cull_disabled;
// Rain (agent bags, 10 Dec 2026): someone waiting under open sky gets wet from the ground water
// map at their feet (the film and the rain now there; one sample, only while anything is wet):
// clothes darken and lose their roughness, hair goes darker and glossy, skin takes a sheen; more
// on the head, shoulders and every upward face. An umbrella keeps the head and shoulders dry.
// Under a shed or in a coach (no flag) nobody is wet.
#include "res://game/shaders/weather_ground.gdshaderinc"
#include "res://game/shaders/roof_bounce.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
global uniform float passenger_clock;
uniform bool seated = false;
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
uniform float head_down = 0.0;               // looking at a phone
uniform float skirt_half = 0.09;             // skirt cloth follows the left leg at -x, the right at +x
uniform vec3 skin_reference = vec3(0.35, 0.16, 0.09);   // the tone the figure's skin was baked at (linear)
uniform vec4 wears = vec4(0.14, 0.4, 0.06, 0.0);   // share of these people in spectacles, with a wristwatch, with a folded paper to fan with, with a towel over the shoulder
global uniform float train_night_glow;        // 0 by day .. 1.8 at night (game/day_night.gd)
// What walls, floor and people under a station's lamps scatter onto a face the lamps are behind,
// at night: there is no lamp in the scene for it, and a brown face in the sky's light alone is black.
uniform float night_scatter = 0.075;
uniform float fill_light = 0.14;              // of each light, returned by its surroundings onto the unlit side
uniform bool skirted = false;                 // a mundu or a sari: the feet keep low and flat, inside the hem
uniform bool border_lower = false;            // a border (R .56) belongs to the lower garment (a mundu's kasavu), else to the upper (a sari's)
uniform vec3 pallu_line = vec3(0.0);           // a sari across the front: the slope of its edge, its height at the middle, 1 where there is one
uniform vec3 upper_palette[12];
uniform vec3 lower_palette[8];
varying vec3 tint;
varying vec4 surface;                         // roughness, specular, skin amount, hair amount
varying float fade;
varying float cloth;                          // 1 on garments and their borders
varying float roofed;                         // 1: under a station roof
varying float wet;                            // 0 dry .. 1 soaked (rain on someone in the open)
varying vec3 rest;                            // the vertex as modelled: where on the body, for folds and strands
varying vec3 down_view;                       // down the body in view space: the way hair hangs
varying float drape;                          // 1 on what hangs free from the waist (a mundu, a sari, a kurta's skirt)

// Shoulder flexion, abduction, twist, elbow flexion of the arm that holds an umbrella
// (game/passenger_figures.gd hold_point() works out where that puts the hand).
// (A uniform since 13 Dec 2026: station staff, porters and vendors hold other things in other ways,
// game/platform_life_figures.gd; everybody else keeps this default.)
uniform vec4 hold_pose = vec4(0.3, 0.0, 0.0, 1.95);
const vec4 hold_pose_seated = vec4(0.1, 0.0, 0.0, 1.0);
const float DUTY = 0.62;                      // part of the cycle a foot is on the ground

vec2 turn(vec2 p, float angle) {
	float c = cos(angle), s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// About the X axis through `pivot` (y, z): positive swings a hanging limb forward (-Z).
vec3 turn_x(vec3 p, vec2 pivot, float angle) {
	return vec3(p.x, pivot + turn(p.yz - pivot, angle));
}

vec3 turn_axis(vec3 p, vec3 axis, float angle) {
	float c = cos(angle), s = sin(angle);
	return p * c + cross(axis, p) * s + axis * dot(axis, p) * (1.0 - c);
}

// Thigh swing and knee flexion that put the ankle `u` ahead of the hip and `reach` below it.
vec2 leg_ik(float u, float reach, float l1, float l2) {
	float d = min(length(vec2(u, reach)), (l1 + l2) * 0.9995);
	float knee = PI - acos(clamp((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2), -1.0, 1.0));
	float thigh = atan(u, reach) + acos(clamp((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0));
	return vec2(thigh, knee);
}

// One foot through a walking cycle: x how far the ankle is ahead of the hip, y how far it is
// off the ground, z the pitch of the foot (toes up positive). On the ground (phase < DUTY) the
// ankle goes back exactly as fast as the body goes forward; in the air it is carried forward
// and leaves and lands at that same speed.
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

void vertex() {
	float seed = INSTANCE_CUSTOM.r;
	vec4 rnd = fract(seed * vec4(13.37, 71.13, 151.7, 313.3) + vec4(0.11, 0.37, 0.71, 0.5));
	vec4 rnd2 = fract(seed * vec4(29.9, 47.3, 97.1, 211.7) + vec4(0.3, 0.6, 0.2, 0.9));
	float flags = INSTANCE_CUSTOM.a;
	roofed = step(65535.5, flags); flags -= 65536.0 * roofed;
	float brace = floor(flags / 4096.0 + 0.0001); flags -= 4096.0 * brace; brace /= 15.0;
	float hunch = floor(flags / 256.0 + 0.0001); flags -= 256.0 * hunch; hunch /= 15.0;
	float open_sky = step(127.5, flags); flags -= 128.0 * open_sky;
	float talk_b = step(63.5, flags); flags -= 64.0 * talk_b;
	float talk_a = step(31.5, flags); flags -= 32.0 * talk_a;
	float hold_level = floor(flags * 0.25 + 0.001); flags -= 4.0 * hold_level;
	float holds = smoothstep(0.0, 1.0, hold_level / 7.0);
	float attends = step(1.5, flags);
	fade = flags - 2.0 * attends;
	float talks = talk_a + talk_b;
	float t = passenger_clock;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float code = COLOR.g * 5.0;
	// What only some people have (R .4) and is marked with a leg's code is a towel over the
	// shoulder: it goes with the trunk.
	float some = step(0.35, COLOR.r) * step(COLOR.r, 0.45);
	float is_leg = step(0.5, code) * step(code, 2.5) * (1.0 - some);
	float is_towel = step(0.5, code) * step(code, 2.5) * some;
	float is_arm = step(2.5, code) * step(code, 4.5);
	float is_skirt = step(4.5, code);
	float right_arm = step(3.5, code) * is_arm;
	float root = COLOR.b, mid = COLOR.a;

	// ---- colours: garments from the figure's palettes, skin and hair from the seed
	float kind = COLOR.r * 4.0;
	vec3 upper = upper_palette[int(rnd.x * 11.999)];
	vec3 lower = lower_palette[int(rnd.y * 7.999)];
	float shade = 0.9 + 0.2 * rnd2.z;
	// Deep brown to light wheat; never so dark that a face in shade is a silhouette.
	// The person's own brown, medium to deep, low in chroma (linear). The baked skin gives
	// only its light and dark (fragment), so a lighter person is lighter, not more orange.
	vec3 skin = mix(vec3(0.185, 0.098, 0.06), vec3(0.43, 0.26, 0.165), rnd.z * rnd.z * (3.0 - 2.0 * rnd.z));
	// A few heads are going grey; most hair keeps the baked colour, lifted so it is not a black hole.
	float greying = step(0.88, rnd2.w);
	vec3 hair = vec3(2.0 + 0.7 * rnd.w) + greying * vec3(2.2, 2.15, 2.1);
	tint = kind > 3.5 ? upper * shade : (kind > 2.5 ? lower * shade : (kind > 1.5 ? vec3(1.0) : (kind > 0.5 ? hair : skin)));
	// A border carries its garment's colour too: which texels are border (gold, coloured) and
	// which are cloth (baked a neutral light) is read from the atlas in fragment(), so a
	// triangle that reaches across a border line is right on both sides of it.
	cloth = step(2.1, kind);
	if (kind > 2.1 && kind < 2.5) { tint = (border_lower ? lower : upper) * shade; }
	surface = kind > 1.5 ? vec4(kind > 2.5 ? 0.93 : 0.7, 0.22, 0.0, 0.0) : (kind > 0.5 ? vec4(0.82, 0.1, 0.0, 1.0) : vec4(0.86, 0.2, 1.0, 0.0));

	// ---- what people wear and hold (the geometry is in every figure; see the end of this function)
	float has_watch = step(fract(seed * 733.1 + 0.4), wears.y);
	float has_paper = step(fract(seed * 389.3 + 0.77), wears.z) * arm_free.y * (1.0 - holds);   // (put away to hold an umbrella)
	float dozing = seated ? step(0.9, rnd.w) : 0.0;
	float standing_still = (seated ? 1.0 : 1.0 - smoothstep(0.0, 0.12, INSTANCE_CUSTOM.g)) * (1.0 - smoothstep(0.0, 0.5, max(brace, hunch)));
	// Two people talking: the pair's phase says whose turn it is; the speaker's head moves with
	// the words and a hand helps, the listener nods now and then.
	float turn_a = smoothstep(-0.25, 0.25, sin(t * 0.23 + INSTANCE_CUSTOM.b * TAU));
	float speaks = (talk_a * turn_a + talk_b * (1.0 - turn_a)) * standing_still;
	float listens = (talks - talk_a * turn_a - talk_b * (1.0 - turn_a)) * standing_still;
	float words = 0.5 + 0.5 * sin(t * 0.9 + rnd.x * TAU);
	float gesture = speaks * smoothstep(0.1, 0.8, sin(t * 0.55 + rnd.y * TAU));
	// A look at the watch: the wrist comes up across the chest for a few seconds, the head goes down to it.
	float checks = smoothstep(0.972, 0.992, sin(t * (0.09 + 0.05 * rnd2.z) + rnd.x * TAU)) * has_watch * arm_free.x * standing_still * (1.0 - holds) * (1.0 - talks) * (1.0 - attends) * (1.0 - dozing);
	// Fanning with the folded paper, in spells.
	float fans = smoothstep(0.1, 0.5, sin(t * (0.17 + 0.08 * rnd.z) + rnd2.y * TAU)) * has_paper * standing_still * (1.0 - holds) * (1.0 - attends) * (1.0 - dozing) * (1.0 - checks) * (1.0 - talks);
	float flap = sin(t * 19.0 + rnd.x * TAU);

	// ---- what the head does: drifts, the odd glance along the line, a few doze in their seats
	float glance = smoothstep(0.93, 0.985, sin(t * (0.11 + 0.09 * rnd2.x) + rnd2.y * TAU)) * (1.0 - attends) * (1.0 - talks) * (1.0 - checks);
	float glance_side = rnd2.z < 0.5 ? -1.0 : 1.0;
	float head_yaw = (0.16 * sin(t * 0.37 + rnd.x * TAU) + 0.1 * sin(t * 0.83 + rnd.y * TAU)) * (1.0 - attends * 0.7) * (1.0 - 0.75 * talks) * (1.0 - checks) + glance * glance_side * 0.95;
	float head_pitch = head_down + 0.04 * sin(t * 0.47 + rnd.z * TAU) - 0.03;
	head_yaw += speaks * words * 0.07 * sin(t * 1.7 + rnd.z * TAU) + 0.22 * checks;
	head_pitch += speaks * words * 0.05 * sin(t * 3.3 + rnd.y * TAU) + listens * 0.07 * max(0.0, sin(t * 2.6 + rnd.x * TAU)) * smoothstep(0.55, 0.9, sin(t * 0.41 + rnd.y * TAU)) + 0.36 * checks * (1.0 - head_down * 2.0);
	head_yaw *= (1.0 - dozing) * (1.0 - 0.7 * hunch);
	// A train tearing past: the face turned down and a little aside out of the wind. Rain on the
	// head: the chin on the chest.
	head_yaw += 0.42 * smoothstep(0.45, 1.0, brace) * (rnd2.z < 0.5 ? -1.0 : 1.0);
	head_pitch += 0.16 * brace + 0.3 * hunch;
	head_pitch = mix(head_pitch, 0.5 + 0.07 * sin(t * 0.6 + rnd.x * TAU), dozing);

	float walk = 0.0, twist_top = 0.0, twist_low = 0.0, lean = 0.0, roll = 0.0;
	vec3 shift = vec3(0.0);
	vec4 arm = vec4(0.0);   // shoulder flexion, abduction, twist about the upper arm, elbow flexion
	float side_sign = right_arm * 2.0 - 1.0;
	if (!seated) {
		float step_length = INSTANCE_CUSTOM.g;
		float stride = 2.0 * step_length;
		walk = smoothstep(0.0, 0.22, step_length);
		float amp = clamp(stride, 0.0, 1.0);
		// The figure is made a little broader or slighter at the end (build): the feet's reach is
		// taken in the finished figure's metres, or a broad person's feet would slide.
		float build = 0.97 + 0.07 * rnd2.x;
		float phase = INSTANCE_CUSTOM.b;
		float swing = cos(phase * TAU);

		// ---- standing: weight on one leg, then the other; the free knee gives
		float settle = sin(t * (0.19 + 0.16 * rnd.y) + rnd.x * TAU);
		float weight = (smoothstep(-0.55, 0.55, settle) * 2.0 - 1.0) * (0.35 + 0.65 * rnd2.x) * (1.0 - walk);
		float free_l = max(weight, 0.0), free_r = max(-weight, 0.0);

		// ---- legs: both solved, a skirt hangs between them
		float l1 = hip.x - knee_y, l2 = knee_y - ankle_y;
		vec3 fl = foot(fract(phase), stride), fr = foot(fract(phase + 0.5), stride);
		fl.yz *= amp; fr.yz *= amp;
		fl.x /= build; fr.x /= build;
		// In a mundu or a sari nobody lifts a heel high behind them: the foot would come out
		// of the back of the cloth (there is no leg in there to hold the hem out).
		if (skirted) { fl.yz *= vec2(0.3, 0.3); fr.yz *= vec2(0.3, 0.3); }
		float drop = mix(0.004, amp * (0.022 + 0.02 * cos(phase * 2.0 * TAU)), walk) + 0.012 * brace + 0.01 * hunch;
		vec2 ik_l = leg_ik(mix(0.035 * free_l, fl.x, walk), l1 + l2 - drop - fl.y * walk - free_l * 0.03, l1, l2);
		vec2 ik_r = leg_ik(mix(0.035 * free_r, fr.x, walk), l1 + l2 - drop - fr.y * walk - free_r * 0.03, l1, l2);
		float pitch_l = mix(-0.16 * free_l, fl.z, walk), pitch_r = mix(-0.16 * free_r, fr.z, walk);
		float leg_side = mix(step(1.5, code), smoothstep(-skirt_half, skirt_half, v.x), is_skirt);
		vec2 ik = mix(ik_l, ik_r, leg_side);
		float lower_body = is_leg + is_skirt;
		// Cloth takes less of the knee than the leg inside it.
		float knee = ik.y * mid * lower_body * (1.0 - 0.45 * is_skirt);
		float thigh = ik.x * root * lower_body;
		float ankle = (mix(pitch_l, pitch_r, leg_side) - ik.x + ik.y) * is_leg * (1.0 - smoothstep(ankle_y - 0.005, ankle_y + 0.05, v.y));
		v = turn_x(v, vec2(ankle_y, hip.y), ankle); n.yz = turn(n.yz, ankle);
		v = turn_x(v, vec2(knee_y, hip.y), -knee); n.yz = turn(n.yz, -knee);
		v = turn_x(v, hip, thigh); n.yz = turn(n.yz, thigh);

		// ---- trunk: the pelvis turns with the leading leg, the shoulders against it
		twist_low = -0.07 * swing * amp * walk;
		twist_top = 0.1 * swing * amp * walk + glance * glance_side * 0.22;
		// (The figures were posed swaybacked, shoulders behind the hips: the constant brings them over the feet.)
		lean = 0.085 + 0.075 * amp * walk + 0.012 * sin(t * 0.31 + rnd.z * TAU);
		lean += 0.1 * hunch - 0.075 * smoothstep(0.2, 1.0, brace) * (1.0 - 0.6 * walk);
		roll = 0.06 * weight * (1.0 - 0.6 * max(brace, hunch));
		shift = vec3(0.028 * weight + 0.012 * sin(phase * TAU) * amp * walk, -drop, 0.0);

		// ---- arms: swing against the legs when walking; a way of standing otherwise
		float way = rnd.w * 10.0;
		// 0-3.4 loose, -4.9 hands behind the back, -6.4 hands together in front,
		// -7.6 left hand on the hip, -8.7 right hand on the hip, -10 arms folded
		vec4 pose = vec4(0.02, 0.03, 0.2, 0.16 + 0.2 * rnd2.y);
		vec4 behind = vec4(-0.12, -0.05, 1.85, 1.0);
		vec4 front = vec4(0.2, 0.05, 1.05, 0.62);
		vec4 on_hip = vec4(-0.22, 0.5, 2.0, 1.38);
		vec4 folded = vec4(0.42, 0.1, 1.2, 1.62 - 0.14 * right_arm);
		pose = mix(pose, behind, step(3.4, way) * step(way, 4.9));
		pose = mix(pose, front, step(4.9, way) * step(way, 6.4));
		pose = mix(pose, on_hip, step(6.4, way) * step(way, 7.6) * (1.0 - right_arm) + step(7.6, way) * step(way, 8.7) * right_arm);
		pose = mix(pose, folded, step(8.7, way));
		// Whoever has a paper in the hand lets that arm hang, and lifts it to fan.
		pose = mix(pose, vec4(0.03, 0.04, 0.2, 0.2), has_paper * right_arm);
		pose = mix(pose, vec4(0.5, 0.16, 0.45, 1.72 + 0.15 * flap), fans * right_arm);
		pose.z += 0.22 * flap * fans * right_arm;
		pose = mix(pose, vec4(0.45, 0.05, 1.0, 1.75), checks * (1.0 - right_arm));
		// A speaker's free hand helps the words along.
		pose += vec4(0.12, 0.0, 0.25, 0.75 + 0.2 * sin(t * 2.3 + rnd.z * TAU)) * gesture * right_arm * (1.0 - has_paper) * step(way, 3.4);
		// Cold and wet, both arms are drawn across the front; as a train passes, one hand holds the
		// cloth down (the sari's end, a mundu, a shirt front) and the other arm stays close.
		pose = mix(pose, vec4(0.44, -0.02, 1.22, 1.74 - 0.12 * right_arm), smoothstep(0.1, 0.8, hunch));
		pose = mix(pose, right_arm > 0.5 ? vec4(0.12, -0.02, 0.9, 1.15) : vec4(0.02, 0.0, 0.5, 0.45), smoothstep(0.35, 0.9, brace) * step(way, 7.6) * (1.0 - hunch));
		float free_arm = mix(arm_free.x, arm_free.y, right_arm);
		float arm_swing = -side_sign * swing;
		vec4 walking = vec4(0.04 + 0.36 * amp * arm_swing, -0.03, 0.25, 0.22 + 0.3 * amp * max(arm_swing, -0.2));
		pose = mix(vec4(0.0, 0.0, 0.0, 0.0), pose, free_arm);
		walking = mix(vec4(0.1 * amp * arm_swing, 0.0, 0.0, 0.0), walking, free_arm);
		arm = mix(pose, walking, walk);
		arm.x += 0.015 * sin(t * 0.9 + rnd.y * TAU) * free_arm;
	} else {
		// ---- seated: the trunk settles and shifts, hands move a little on the lap
		lean = 0.025 * sin(t * 0.23 + rnd.x * TAU) + 0.02 * sin(t * 0.61 + rnd.y * TAU) + 0.07 * dozing;
		roll = 0.02 * sin(t * 0.17 + rnd.z * TAU);
		twist_top = glance * glance_side * 0.18;
		float fidget = smoothstep(0.6, 0.95, sin(t * (0.21 + 0.2 * rnd2.y) + rnd2.x * TAU + side_sign));
		arm = vec4(0.0, 0.0, 0.0, 0.05 * sin(t * 0.7 + rnd.y * TAU + side_sign) + 0.22 * fidget) * mix(arm_free.x, arm_free.y, right_arm) * (1.0 - dozing);
		arm = mix(arm, vec4(0.3, 0.08, 0.45, 1.0 + 0.15 * flap), fans * right_arm);
		arm.z += 0.22 * flap * fans * right_arm;
		arm = mix(arm, vec4(0.25, 0.0, 0.5, 0.85), checks * (1.0 - right_arm));
	}

	// An umbrella is held up in front of the shoulder, in the right hand unless that holds something.
	arm = mix(arm, seated ? hold_pose_seated : hold_pose, holds * (arm_free.y > 0.5 ? right_arm : 1.0 - right_arm));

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
	// The whole head turns as one: the neck twists over a few centimetres, and anything in
	// front of it above its base (jaw, chin) is head, however low it hangs.
	float jaw = smoothstep(neck.z - 0.03, neck.z - 0.06, VERTEX.z) * smoothstep(neck_span.x - 0.01, neck_span.x + 0.015, VERTEX.y);
	float head = max(smoothstep(neck_span.x, neck_span.y, VERTEX.y), jaw) * (1.0 - is_arm);
	v = turn_x(v, neck.yz, -head_pitch * head); n.yz = turn(n.yz, -head_pitch * head);
	v.xz = neck.xz + turn(v.xz - neck.xz, -head_yaw * head); n.xz = turn(n.xz, -head_yaw * head);

	// ---- trunk: arms and head go with the chest, legs with the pelvis
	float up = max(smoothstep(hip.x, chest_y, VERTEX.y), is_arm) * (1.0 - is_leg);
	float above = max(smoothstep(hip.x - 0.08, hip.x + 0.12, VERTEX.y), is_arm) * (1.0 - is_leg);   // (cloth hanging from the waist leans with the trunk where it is fastened)
	float trunk_yaw = mix(twist_low * (seated ? 0.0 : 1.0), twist_top, up);
	v.xz = turn(v.xz, -trunk_yaw); n.xz = turn(n.xz, -trunk_yaw);
	v = turn_x(v, hip, -lean * above); n.yz = turn(n.yz, -lean * above);   // positive leans forward
	float trunk_roll = roll * above * (1.0 - 1.7 * up);
	v.xy = vec2(0.0, hip.x) + turn(v.xy - vec2(0.0, hip.x), trunk_roll);
	// The feet stay where they are while the pelvis moves over them.
	float carried_by_pelvis = seated ? 0.0 : mix(smoothstep(ankle_y, hip.x, VERTEX.y), 1.0, above);
	v += shift * vec3(carried_by_pelvis, seated ? 0.0 : 1.0, 1.0);
	// Breathing.
	v.z -= sin(t * (1.5 + 0.5 * rnd.z) + rnd.x * 12.0) * 0.0035 * smoothstep(chest_y - 0.22, chest_y, VERTEX.y) * (1.0 - head) * (1.0 - is_arm);
	// Shoulders up to the ears, the head down between them.
	float shoulders = smoothstep(chest_y - 0.02, neck_span.x - 0.02, VERTEX.y);
	v.y += hunch * (0.028 * max(shoulders * smoothstep(0.03, 0.11, abs(VERTEX.x)), root * is_arm) * (1.0 - head) - 0.02 * head);
	// The air a train drags along pulls at whatever hangs free, and at hair.
	float air = smoothstep(0.55, 1.0, brace);
	if (air > 0.0 && kind > 0.5 && (kind < 1.5 || kind > 2.1)) {
		float loose = kind < 1.5 ? 0.0035 * head + 0.012 * (1.0 - head) : mix(0.005, 0.03 * smoothstep(hip.x, ankle_y, VERTEX.y), is_skirt);
		float ripple = sin(t * 21.0 + VERTEX.y * 13.0 + VERTEX.x * 17.0 + rnd.x * TAU) * 0.6 + sin(t * 34.0 - VERTEX.y * 9.0 + VERTEX.z * 29.0 + rnd.y * TAU) * 0.4;
		v += vec3(n.x, 0.0, n.z) * loose * air * (ripple + 0.3);
	}
	// People are not all one height or build.
	v *= vec3(0.97 + 0.07 * rnd2.x, seated ? 1.0 : 0.965 + 0.065 * rnd.y, 0.97 + 0.07 * rnd2.x);
	// Spectacles, a wristwatch (left arm) and a folded paper (right hand) are in every figure;
	// whoever does not have them has them folded away to a point (no pixels, no cost).
	float optional = step(1.4, kind) * step(kind, 1.8);
	float worn = mix(mix(step(fract(seed * 523.7 + 0.21), wears.x), step(fract(seed * 617.3 + 0.13), wears.w), is_towel), mix(has_watch, has_paper, right_arm), is_arm);
	v = mix(v, vec3(0.0, chest_y, 0.0), optional * (1.0 - worn));
	rest = VERTEX;
	drape = is_skirt;
	down_view = (VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * turn_x(vec3(0.0, -1.0, 0.0), vec2(0.0), -head_pitch), 0.0)).xyz;
	VERTEX = v;
	NORMAL = normalize(n);
	wet = 0.0;
	if (open_sky > 0.5 && weather_ground_any() > 0.0) {
		vec4 gw = weather_ground(MODEL_MATRIX[3].xz);
		float film = clamp(max(gw.r, gw.a * 1.2), 0.0, 1.0);
		if (film > 0.002) {
			float up_face = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y / max(length((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz), 1e-4);
			float high = smoothstep(0.95, 1.45, v.y);
			float exposed = mix(0.45, 1.0, max(clamp(up_face, 0.0, 1.0), high * 0.85)) * mix(0.35, 1.0, smoothstep(-0.6, 0.0, up_face));
			// Under an umbrella the head, shoulders and chest stay dry; the legs still catch the rain.
			exposed *= 1.0 - holds * 0.9 * smoothstep(0.75, 1.2, VERTEX.y);
			wet = clamp(film * exposed, 0.0, 1.0);
		}
	}
}

// (In whole numbers: a sine's last digits differ with how the compiler adds up, and the same
// lattice point then has two values: seams along the noise's cells.)
float hash1(float p) {
	uint h = uint(int(p) + 32768) * 1664525u + 1013904223u;
	h ^= h >> 15u; h *= 2246822519u; h ^= h >> 13u;
	return float(h & 0xffffffu) / 16777216.0;
}
float line_noise(float p) { float i = floor(p), f = p - i; return mix(hash1(i), hash1(i + 1.0), f * f * (3.0 - 2.0 * f)); }
// The same round the body: `cells` of them, closed at the back.
float ring_noise(float p, float cells) {
	float i = floor(p), f = p - i;
	return mix(hash1(mod(i, cells)), hash1(mod(i + 1.0, cells)), f * f * (3.0 - 2.0 * f));
}
float soft_noise(vec2 p) {
	vec2 i = floor(p), f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	float a = i.x + i.y * 57.0;
	return mix(mix(hash1(a), hash1(a + 1.0), f.x), mix(hash1(a + 57.0), hash1(a + 58.0), f.x), f.y);
}

// How cloth lies, metres of height at a place on the body as modelled: gathers falling from the
// waist where it hangs free, creases across the elbows, the waist and behind the knees elsewhere.
// (x the height, y how light: 0 in the depth of a fold, 1 on its back.)
vec2 folds(vec3 p, float which) {
	float round_body = atan(p.x, -p.z);
	// A shirt's tail or a kurta's skirt starts as the cloth above it does and falls into gathers below.
	float fall = which > 0.5 ? smoothstep(hip.x + 0.06, hip.x - 0.3, p.y) : 0.0;
	vec2 hung = vec2(0.0);
	if (fall > 0.0) {
		// (Deeper towards the hem; in front, where a sari and a mundu are tucked, closer together.)
		float bend = 0.35 * soft_noise(vec2(p.y * 5.0, abs(round_body) * 1.5));
		float wide = ring_noise(round_body * 5.0929582 + bend * 1.6, 32.0);
		float close_by = ring_noise(round_body * 17.0281 + bend * 2.2, 107.0) * smoothstep(1.1, 0.2, abs(round_body - 0.15));
		float h = wide * 0.011 + close_by * 0.006;
		hung = vec2(h, smoothstep(0.0, 0.013, h));
		if (fall >= 1.0) { return hung; }
	}
	vec2 worn;
	// The end of a sari across the front: gathers running with its edge, from the hip to the shoulder.
	float under_edge = pallu_line.y - pallu_line.x * p.x - p.y;
	if (pallu_line.z > 0.5 && which < 0.5 && under_edge > 0.02 && p.z < 0.03) {
		float run = under_edge * 30.0 + 1.3 * soft_noise(vec2(p.x * 7.0, p.y * 7.0));
		float h = (line_noise(run) * 0.007 + line_noise(run * 2.7 + 5.0) * 0.003) * smoothstep(0.02, 0.07, under_edge) * smoothstep(0.03, 0.0, p.z);
		worn = vec2(h, smoothstep(0.0, 0.008, h));
	} else {
		float bends = smoothstep(0.17, 0.0, abs(p.y - hip.x - 0.1)) + smoothstep(0.13, 0.0, abs(p.y - knee_y)) + smoothstep(0.14, 0.0, abs(p.y - elbow_l.y - 0.02)) * smoothstep(0.17, 0.2, abs(p.x));
		float across = soft_noise(vec2(abs(round_body) * 2.2 + p.y * 6.0, p.y * 24.0 + sin(round_body * 2.0) * 1.7));
		float lie = soft_noise(vec2(p.x * 11.0 + p.y * 7.0, p.y * 9.0 - p.x * 6.0 + p.z * 8.0 + 31.0));
		float h = across * 0.0042 * clamp(bends, 0.15, 1.0) + lie * 0.0065;
		worn = vec2(h, smoothstep(0.0, 0.008, h));
	}
	return mix(worn, hung, fall);
}

varying float strand;                         // (fragment to light) how much of the light this lock catches

vec3 hair_sky(float lock) { return vec3(0.026, 0.0225, 0.0205) * (0.3 + 1.4 * lock); }

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	float near = 1.0 - smoothstep(7.0, 15.0, -VERTEX.z);   // (finer than a pixel beyond)
	// Folds: the slope of folds() across the picture turns the normal, and their depths are darker.
	// (Worked out before anything is thrown away: the picture's differences come from four pixels
	// together, and one of them past the edge of a piece of the atlas is thrown away below. Dots
	// along every seam otherwise.)
	vec2 fold = vec2(0.0, 1.0);
	vec3 slope = vec3(0.0);
	if (near > 0.0 && cloth > 0.5) {
		fold = folds(rest, drape);
		vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
		vec3 rx = cross(dy, NORMAL), ry = cross(NORMAL, dx);
		float det = dot(dx, rx);
		slope = sign(det) * (dFdx(fold.x) * rx + dFdy(fold.x) * ry) / max(abs(det), 1e-9);
		slope *= min(1.0, 1.2 / max(length(slope), 1e-4));
	}
	// Hair ends in strands: where the atlas's alpha is soft (the hairline, a fringe, the nape,
	// thin hair on a crown) each pixel is in or out by a fine screen pattern, so the edge is
	// single hairs over the skin and not a cut line. Everything else is simply in or out.
	// The inside of the skin is never seen: where hair parts or thins, what shows through is
	// the dark inside of the hair beyond, not the back of the face (there is no scalp under
	// most hair: the body's is taken away under it).
	if (!FRONT_FACING && surface.z > 0.5) { discard; }
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (t.a < mix(0.5, 0.3 + 0.4 * grain, surface.w)) { discard; }
	if (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) > fade) { discard; }
	// The baked skin over the figure's own baked tone is what differs from plain skin there:
	// lips redder, brows and stubble darker, knuckles and creases. Each person's brown is
	// multiplied by it, so a face keeps its features whatever its colour.
	// (Darks a little darker: stubble, brows and nostrils are black hair and shadow, not grey paint.)
	vec3 detail = clamp(t.rgb / skin_reference, vec3(0.0), vec3(1.4));
	// (Half the colour of what differs: painted lips are a lipstick nobody on this platform wears.)
	detail = mix(vec3(dot(detail, vec3(0.3, 0.5, 0.2))), detail, 0.5);
	float deep = smoothstep(0.75, 0.0, dot(detail, vec3(0.3, 0.5, 0.2)));
	vec3 skin_colour = tint * mix(mix(vec3(1.0), detail, 0.86), detail * 0.55, deep * deep);
	float hi = max(t.r, max(t.g, t.b));
	float coloured = smoothstep(0.2, 0.4, (hi - min(t.r, min(t.g, t.b))) / max(hi, 0.05)) * step(0.5, cloth);
	ALBEDO = clamp(mix(t.rgb * mix(tint, vec3(1.0), coloured), skin_colour, surface.z), 0.0, 1.0);
	ROUGHNESS = surface.x;
	SPECULAR = surface.y;
	strand = 0.5;
	if (near > 0.0 && surface.w > 0.5) {
		// Hair: single strands and locks, lighter and darker, each catching the light by itself.
		float around = atan(rest.x - neck.x, rest.z - neck.z + 0.02) * 0.09;
		float sway = soft_noise(vec2(around * 60.0, rest.y * 14.0)) * 0.012;
		float fine = line_noise((around + sway) * 900.0), lock = line_noise((around + sway * 2.0) * 170.0 + 7.0);
		float drawn = clamp(dot(t.rgb, vec3(0.33)) * 14.0, 0.0, 1.0);
		strand = mix(0.5, clamp(fine * 0.45 + lock * 0.4 + drawn * 0.15, 0.0, 1.0), near);
		ALBEDO *= mix(1.0, 0.5 + 0.95 * strand, near);
	}
	// What a head of black hair gives back of the sky and of a lit wall, from all its threads
	// together: without it hair that no lamp reaches is a hole in the picture at dusk.
	ALBEDO += surface.w * hair_sky(strand);
	if (near > 0.0 && cloth > 0.5) {
		NORMAL = normalize(NORMAL - slope * near);
		ALBEDO *= mix(1.0, mix(0.84, 1.05, fold.y), near);
	}
	EMISSION = skin_colour * vec3(1.0, 0.9, 0.78) * (surface.z * night_scatter * min(train_night_glow, 1.0) * (0.5 + 0.5 * clamp(dot(NORMAL, VIEW), 0.0, 1.0)));
	EMISSION += roof_bounce(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y) * roofed;
	if (wet > 0.0) {
		// Cotton darkens most; hair darker and glossy; skin keeps its colour and shines.
		ALBEDO *= mix(1.0, mix(mix(0.45, 0.6, surface.w), 0.92, surface.z), wet);
		ROUGHNESS = mix(ROUGHNESS, mix(mix(0.42, 0.38, surface.w), 0.3, surface.z), wet);
		SPECULAR = mix(SPECULAR, mix(0.5, 0.3, surface.w), wet);
	}
}

void light() {
	// (What a head of black hair gives back of the whole sky it does not give back of the sun: in
	// full sun it stays black, with the band of light across it below.)
	vec3 own = surface.w > 0.5 ? max(ALBEDO - hair_sky(strand) * (LIGHT_IS_DIRECTIONAL ? 0.85 : 0.4), vec3(0.0)) / max(ALBEDO, vec3(0.001)) : vec3(1.0);
	float ndl = dot(NORMAL, LIGHT);
	float wrap = surface.x;   // (the dry roughness: a wet shirt still takes light round its folds)
	float lit = max(0.0, (ndl + wrap) / ((1.0 + wrap) * (1.0 + wrap)));
	// Light passing through ears, fingers and thin cloth: skin is not plastic.
	vec3 through = mix(vec3(0.14), vec3(0.08, 0.06, 0.05), surface.z) * max(0.0, (wrap - ndl) / ((1.0 + wrap) * (1.0 + wrap)));
	// (Skin takes more of it than cloth: light goes into skin and comes out again round the
	// corner, and a brown face a quarter as bright as the shirt under it has to be readable
	// under one lamp.)
	// (Under a lamp more of it comes back than under the sun: the lit floor and the wall are
	// close by, and there is no sky to outshine them.)
	float returned = fill_light * (LIGHT_IS_DIRECTIONAL ? 1.0 + 1.4 * surface.z : 1.35 + 2.65 * surface.z);
	DIFFUSE_LIGHT += own * ATTENUATION * LIGHT_COLOR * (vec3(lit + returned) + through) / PI;
	vec3 h = normalize(VIEW + LIGHT);
	if (surface.w > 0.5) {
		// Hair is threads, not a shell: light runs along it in a band across the strands (a dull
		// one the colour of the hair, a fine pale one that only some strands catch), it never
		// makes the round spot of a polished thing. Wet, the band is tight and bright.
		vec3 hang = normalize(down_view - NORMAL * dot(down_view, NORMAL) + NORMAL * (strand - 0.5) * 0.5);
		float th = dot(hang, h);
		float across = sqrt(max(1.0 - th * th, 0.0));
		float facing = smoothstep(-0.3, 0.6, ndl);
		float band = pow(across, 14.0) * 0.05 * (0.35 + strand) + pow(across, mix(70.0, 160.0, wet)) * smoothstep(0.45, 0.95, strand) * mix(0.05, 0.22, wet);
		float edge = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 4.0) * 0.05 * strand;
		SPECULAR_LIGHT += ATTENUATION * LIGHT_COLOR * facing * (band + edge) * SPECULAR_AMOUNT / PI;
	} else {
		// (Skin's own sheen is that of a smoother surface than its diffuse wrap: a forehead and a
		// cheekbone catch a lamp.)
		// Wet skin shines; wet cotton only loses its dryness (roughness), it is not a mirror.
		float sheen = wet * surface.z;
		float a = mix(ROUGHNESS * ROUGHNESS, mix(0.32, 0.12, wet), surface.z);
		float ndh = max(dot(NORMAL, h), 0.0);
		float d = ndh * ndh * (a * a - 1.0) + 1.0;
		SPECULAR_LIGHT += ATTENUATION * LIGHT_COLOR * max(ndl, 0.0) * min(a * a / (PI * d * d), 2.0 + surface.z + 6.0 * sheen) * (0.02 + 0.08 * sheen) * SPECULAR_AMOUNT;
	}
}
