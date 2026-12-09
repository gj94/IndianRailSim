shader_type spatial;
// MPFB passengers (docs/people.md): one baked RGBA atlas per figure, no skeleton.
// Every person is a rigid figure whose limbs are turned in the vertex shader about
// the joints of its own body (game/passenger_figures.gd sets them from manifest.json).
// Vertex colour (tools/blender/build_mpfb_passengers.py):
//   R  surface: 0 skin, .25 hair, .5 fixed colour, .75 lower garment, 1 upper garment
//   G  limb: 0 none, .2 left leg, .4 right leg, .6 left arm, .8 right arm, 1 skirt
//   B  how far the vertex follows the hip / shoulder, A the knee / elbow (smooth)
// Instance custom data (passenger_figures.gd custom()):
//   r  person seed 0..1 (pose, colours, height, timing)
//   g  step length in metres, 0 when standing (eased in and out by the caller)
//   b  gait phase in cycles, advanced by distance walked: feet do not slide
//   a  fade 0..1, plus 2 when the person attends to something (a door): no idle glances
// Everything is keyed to simulation_time, so pause freezes people.
// Wrapped diffuse: cloth and skin take light softly round to their sides, so someone lit
// from beyond (a platform lamp further along) is not a black shape.
render_mode diffuse_lambert_wrap, specular_schlick_ggx, cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float simulation_time = 0.0;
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
uniform vec3 upper_palette[12];
uniform vec3 lower_palette[8];
varying vec3 tint;
varying vec4 surface;                         // roughness, specular, skin amount, hair amount
varying float fade;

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
	float attends = step(1.5, INSTANCE_CUSTOM.a);
	fade = INSTANCE_CUSTOM.a - 2.0 * attends;
	float t = simulation_time;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float code = COLOR.g * 5.0;
	float is_leg = step(0.5, code) * step(code, 2.5);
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
	vec3 skin = mix(vec3(0.27, 0.15, 0.095), vec3(0.54, 0.34, 0.23), rnd.z);
	// A few heads are going grey; most hair keeps the baked colour, lifted so it is not a black hole.
	float greying = step(0.88, rnd2.w);
	vec3 hair = vec3(2.0 + 0.7 * rnd.w) + greying * vec3(2.2, 2.15, 2.1);
	tint = kind > 3.5 ? upper * shade : (kind > 2.5 ? lower * shade : (kind > 1.5 ? vec3(1.0) : (kind > 0.5 ? hair : skin)));
	surface = kind > 1.5 ? vec4(kind > 2.5 ? 0.93 : 0.7, 0.22, 0.0, 0.0) : (kind > 0.5 ? vec4(0.5, 0.38, 0.0, 1.0) : vec4(0.86, 0.1, 1.0, 0.0));

	// ---- what the head does: drifts, the odd glance along the line, a few doze in their seats
	float glance = smoothstep(0.93, 0.985, sin(t * (0.11 + 0.09 * rnd2.x) + rnd2.y * TAU)) * (1.0 - attends);
	float glance_side = rnd2.z < 0.5 ? -1.0 : 1.0;
	float dozing = seated ? step(0.9, rnd.w) : 0.0;
	float head_yaw = (0.16 * sin(t * 0.37 + rnd.x * TAU) + 0.1 * sin(t * 0.83 + rnd.y * TAU)) * (1.0 - attends * 0.7) + glance * glance_side * 0.95;
	float head_pitch = head_down + 0.04 * sin(t * 0.47 + rnd.z * TAU) - 0.03;
	head_yaw *= 1.0 - dozing;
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
		float drop = mix(0.004, amp * (0.022 + 0.02 * cos(phase * 2.0 * TAU)), walk);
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
		lean = 0.05 * amp * walk + 0.012 * sin(t * 0.31 + rnd.z * TAU);
		roll = 0.06 * weight;
		shift = vec3(0.028 * weight + 0.012 * sin(phase * TAU) * amp * walk, -drop, 0.0);

		// ---- arms: swing against the legs when walking; a way of standing otherwise
		float way = rnd.w * 10.0;
		// 0-3.4 loose, -4.9 hands behind the back, -6.4 hands together in front,
		// -7.6 left hand on the hip, -8.7 right hand on the hip, -10 arms folded
		vec4 pose = vec4(0.02, 0.03, 0.2, 0.16 + 0.2 * rnd2.y);
		vec4 behind = vec4(-0.26, 0.04, 2.7, 0.62);
		vec4 front = vec4(0.2, 0.05, 1.05, 0.62);
		vec4 on_hip = vec4(-0.22, 0.5, 2.0, 1.38);
		vec4 folded = vec4(0.42, 0.1, 1.2, 1.62 - 0.14 * right_arm);
		pose = mix(pose, behind, step(3.4, way) * step(way, 4.9));
		pose = mix(pose, front, step(4.9, way) * step(way, 6.4));
		pose = mix(pose, on_hip, step(6.4, way) * step(way, 7.6) * (1.0 - right_arm) + step(7.6, way) * step(way, 8.7) * right_arm);
		pose = mix(pose, folded, step(8.7, way));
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
	}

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
	float up = max(smoothstep(hip.x, chest_y, VERTEX.y), is_arm) * (1.0 - is_leg - is_skirt);
	float above = max(smoothstep(hip.x - 0.08, hip.x + 0.12, VERTEX.y), is_arm) * (1.0 - is_leg - is_skirt);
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
	// People are not all one height or build.
	v *= vec3(0.97 + 0.07 * rnd2.x, seated ? 1.0 : 0.965 + 0.065 * rnd.y, 0.97 + 0.07 * rnd2.x);
	VERTEX = v;
	NORMAL = normalize(n);
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	if (t.a < .5) { discard; }
	if (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) > fade) { discard; }
	// Skin: the person's brown times the baked skin's shading, with a quarter of the baked
	// colour's own variation kept (lips, brows painted into the skin).
	float shading = dot(t.rgb, vec3(0.3, 0.5, 0.2)) / 0.17;
	vec3 skin_colour = mix(tint * clamp(shading, 0.35, 1.3), t.rgb * (dot(tint, vec3(0.3, 0.5, 0.2)) / 0.17), 0.25);
	ALBEDO = clamp(mix(t.rgb * tint, skin_colour, surface.z), 0.0, 1.0);
	ROUGHNESS = surface.x;
	SPECULAR = surface.y;
	// Light passing through ears, fingers and thin cloth: skin is not plastic.
	BACKLIGHT = mix(vec3(0.14), vec3(0.14, 0.09, 0.07), surface.z);
	// Hair catches the light along its edge instead of being a black shape.
	RIM = 0.35 * surface.w;
	RIM_TINT = 0.4;
}
