// How a passenger's body moves: the vertex half of game/shaders/passenger_figure.gdshader.
//
// Real bones without a skeleton: a person is a MultiMesh instance, its meshes carry four bones a
// vertex (glTF joints and weights), and where the 94 bones are is read from a texture of poses and
// movements (assets/models/passengers/poses.res, made by tools/blender/people/poses.py; the clips,
// sets and joints are set by game/passenger_motion.gd). Everything here depends only on simulation
// time, the person's seed and the instance data, so pause freezes people and head and outfit, two
// meshes, always agree.
//
// Instance custom data (game/passenger_figures.gd custom()):
//   r  the person's seed 0..1: which way they sit or stand, their timing, height, build
//   g  step length in metres, 0 standing; below 0: they keep to pose set -g - 1 (SETS in poses.py)
//   b  gait phase in cycles, by distance walked; of a talking pair the pair's phase
//   a  fade 0..1, + 2 attends to a door, + 4 x (0..7) an umbrella held up, + 32 / 64 the two of a
//      talking pair, + 128 under open sky, + 256 x (0..15) drawn in from the rain,
//      + 4096 x (0..15) a fast train passing, + 65536 under a station roof
// Whoever includes this declares before it `float has_thing(int k, float seed)`: 1 if this person has a thing
// (vertex blue / 16: 1 spectacles, 2 watch, 3 folded paper, 4 towel, 13 bag).
// (One value for everybody, set once a frame: a clock in each material had the renderer renew some 200 of them in every frame.)
global uniform float passenger_clock;
uniform highp sampler2D pose_rows : filter_nearest, repeat_disable, hint_default_black;
uniform bool pose_seated = false;
uniform bool pose_ready = false;              // false: the mesh as it was modelled
uniform vec3 pose_joint[94];                  // joints of this mesh in the pose it was modelled in
uniform vec4 pose_bind[4];                    // a seated mesh: its thighs and shins were modelled bent (L thigh, L shin, R thigh, R shin; the turn back)
uniform vec4 pose_clip[64];                   // first row, moments, seconds, eyes (1 shut, 2 down) + 4 x talks + 8 x a recorded one, whose own looking about is enough
uniform vec4 pose_set[40];                    // the four clips of a set
uniform vec4 pose_share[40];                  // and up to which 0..1 each is picked
uniform vec4 pose_stand = vec4(0.0);          // the sets of those told nothing: first, how many; the clip under an umbrella; -
uniform int pose_walk = 0;                    // first row of the walk (another for a sari and a mundu)
uniform vec4 pose_arms[2];                    // rows of umbrella, watch, fan, talk | train passing, drawn in, carrying, -   (packed: row + moments / 64)
uniform vec4 pose_arms_time[2];               // their seconds
uniform vec2 arm_free = vec2(1.0, 1.0);       // left, right: 0 for an arm that carries something
uniform float lid_shut = 0.50;                // how far the upper lid turns to meet the lower one, radians (each head's own: passenger_motion.gd configure)
#ifdef LINE
uniform vec4 line_arms[2];                    // rows of what the right arm does: umbrella, flag, load, wave | stick, hanging (packed as pose_arms)
uniform vec4 line_arms_time[2];
#endif
const float WALK_LEVEL = 0.26;                // strides of the walk's rows: 0, .26 .. 1.56 m
const int WALK_LEVELS = 7;
const int WALK_PHASES = 24;

vec4 q_mul(vec4 a, vec4 b) { return vec4(a.w * b.xyz + b.w * a.xyz + cross(a.xyz, b.xyz), a.w * b.w - dot(a.xyz, b.xyz)); }
vec3 q_rot(vec4 q, vec3 p) { vec3 u = 2.0 * cross(q.xyz, p); return p + q.w * u + cross(q.xyz, u); }
vec3 q_about(vec3 p, vec3 pivot, vec4 q) { return pivot + q_rot(q, p - pivot); }
// To their right by `yaw`, down by `pitch`, leaning to their right by `roll`.
vec4 q_look(float yaw, float pitch, float roll) {
	vec3 h = vec3(-pitch, -yaw, -roll) * 0.5; vec3 s = sin(h), c = cos(h);
	return q_mul(vec4(0.0, s.y, 0.0, c.y), q_mul(vec4(0.0, 0.0, s.z, c.z), vec4(s.x, 0.0, 0.0, c.x)));
}
float m_hash(float p) { uint h = uint(int(p) + 32768) * 1664525u + 1013904223u; h ^= h >> 15u; h *= 2246822519u; h ^= h >> 13u; return float(h & 0xffffffu) / 16777216.0; }

// Up to four moments and the part each has. (Written out, not as arrays: arrays indexed at run time cost half a millisecond a full coach.)
struct Rows { ivec4 row; vec4 part; };
ivec2 around(vec4 clip, float t, out float f) {
	float at = fract(t / clip.z) * clip.y; int n = int(clip.y + 0.5), i = int(at) % n; f = at - floor(at);
	return ivec2(i, (i + 1) % n) + int(clip.x + 0.5);
}
void bone_at(Rows r, int bone, out vec4 q, out vec3 j) {
	int x = bone * 2;
	q = texelFetch(pose_rows, ivec2(x, r.row.x), 0) * r.part.x; j = texelFetch(pose_rows, ivec2(x + 1, r.row.x), 0).xyz * r.part.x;
	if (r.part.y > 0.0) { vec4 a = texelFetch(pose_rows, ivec2(x, r.row.y), 0); q += a * (dot(a, q) < 0.0 ? -r.part.y : r.part.y); j += texelFetch(pose_rows, ivec2(x + 1, r.row.y), 0).xyz * r.part.y; }
	if (r.part.z > 0.0) {
		vec4 a = texelFetch(pose_rows, ivec2(x, r.row.z), 0); q += a * (dot(a, q) < 0.0 ? -r.part.z : r.part.z); j += texelFetch(pose_rows, ivec2(x + 1, r.row.z), 0).xyz * r.part.z;
		if (r.part.w > 0.0) { a = texelFetch(pose_rows, ivec2(x, r.row.w), 0); q += a * (dot(a, q) < 0.0 ? -r.part.w : r.part.w); j += texelFetch(pose_rows, ivec2(x + 1, r.row.w), 0).xyz * r.part.w; }
	}
	q = normalize(q);
}

void person_pose(float seed, vec4 custom, float t, uvec4 bones, vec4 weights, float loose, inout vec3 v, inout vec3 n, inout vec3 tangent,
		out float fade, out float roofed, out float open_sky, out float holds, out vec4 head
#ifdef LINE
		// People beside the line (line_people.gdshaderinc): two clips (below 0: as everybody) and how far they are in the second;
		// which of line_arms lies over the right arm, and how far; how much they turn their head, to their right.
		, vec4 line, vec2 line_more
#endif
		) {
	vec4 rnd = fract(seed * vec4(13.37, 71.13, 151.7, 313.3) + vec4(0.11, 0.37, 0.71, 0.5));
	vec4 rnd2 = fract(seed * vec4(29.9, 47.3, 97.1, 211.7) + vec4(0.3, 0.6, 0.2, 0.9));
	float flags = custom.a;
	roofed = step(65535.5, flags); flags -= 65536.0 * roofed;
	float brace = floor(flags / 4096.0 + 0.0001); flags -= 4096.0 * brace; brace /= 15.0;
	float hunch = floor(flags / 256.0 + 0.0001); flags -= 256.0 * hunch; hunch /= 15.0;
	open_sky = step(127.5, flags); flags -= 128.0 * open_sky;
	float talk_b = step(63.5, flags); flags -= 64.0 * talk_b;
	float talk_a = step(31.5, flags); flags -= 32.0 * talk_a;
	float hold_level = floor(flags * 0.25 + 0.001); flags -= 4.0 * hold_level;
	holds = smoothstep(0.0, 1.0, hold_level / 7.0);
#ifdef LINE
	holds = line_more.x;
#endif
	float attends = step(1.5, flags);
	fade = flags - 2.0 * attends;
	head = vec4(0.0, 1.6, 0.0, 0.105);
	float build = 0.97 + 0.07 * rnd2.x, tall = 0.965 + 0.065 * rnd.y;
	if (pose_ready) {
		head.y = -100.0;                      // (legs and skirts do not work out where the head is: far away, so no shade from it)
		// ---- which moments of which movements
		float stride = 2.0 * max(custom.g, 0.0) / build;
		float walk = pose_seated ? 0.0 : smoothstep(0.0, 0.16, stride);
		Rows rows; rows.row = ivec4(0); rows.part = vec4(0.0);
		float level = min(stride / WALK_LEVEL, float(WALK_LEVELS) - 1.001), lf = fract(level), phase = fract(custom.b) * float(WALK_PHASES), pf = fract(phase);
		int first = pose_walk + int(level) * WALK_PHASES, p1 = int(phase) % WALK_PHASES, p2 = (p1 + 1) % WALK_PHASES;
		if (walk >= 1.0) {
			rows.row = ivec4(first + p1, first + p2, first + WALK_PHASES + p1, first + WALK_PHASES + p2);
			rows.part = vec4((1.0 - lf) * (1.0 - pf), (1.0 - lf) * pf, lf * (1.0 - pf), lf * pf);
		}
		float eyes = 0.0, clip_talks = 0.0, keeps = 0.0, still = 1.0 - walk;
		if (walk < 1.0) {
			int set = custom.g < -0.5 ? int(-custom.g - 0.5) : int(pose_stand.x + floor(rnd.w * pose_stand.y * 0.9999));
			// They stay in one way of the set for a quarter of a minute to a minute, then take another.
			float lasts = 17.0 + 34.0 * rnd2.y, slot = t / lasts + rnd.z * 97.0, now = floor(slot), who = floor(seed * 9973.0);
			float changing = 1.0 - smoothstep(0.0, 1.7, (slot - now) * lasts), under = holds, f, g;
			vec4 share = pose_share[set], four = pose_set[set];
			float a = m_hash(now + who), b = m_hash(now - 1.0 + who);
			int ca = int((a < share.x ? four.x : (a < share.y ? four.y : (a < share.z ? four.z : four.w))) + 0.5);
			int cb = int((b < share.x ? four.x : (b < share.y ? four.y : (b < share.z ? four.z : four.w))) + 0.5);
#ifdef LINE
			if (line.x > -0.5) { ca = int(line.x + 0.5); cb = int(line.y + 0.5); changing = line.z; under = 0.0; }
#endif
			if (ca == cb || walk > 0.0 || under > 0.0) { changing = 0.0; }
			vec4 A = pose_clip[ca];
			float own = t * (0.88 + 0.24 * rnd.x) + rnd.y * 71.0;
			rows.row.xy = around(A, own, f); rows.part = vec4(1.0 - f, f, 0.0, 0.0);
			if (changing > 0.0) { rows.row.zw = around(pose_clip[cb], own, g); rows.part = vec4(rows.part.xy * (1.0 - changing), (1.0 - g) * changing, g * changing); }
			if (under > 0.0) { rows.row.z = int(pose_clip[int(pose_stand.z + 0.5)].x + 0.5); rows.part = vec4(rows.part.xy * (1.0 - under), under, 0.0); }
			if (walk > 0.0) {
				// Setting off and stopping: from the nearest moment of standing into the shortest steps (whose first level is feet together, whatever the phase).
				f = mix(f, step(0.5, f), smoothstep(0.0, 0.3, walk));
				int stand_row = under > 0.5 ? rows.row.z : (f > 0.5 ? rows.row.y : rows.row.x), other = f > 0.5 ? rows.row.x : rows.row.y; float o = under > 0.5 ? 0.0 : min(f, 1.0 - f);
				if (o > 0.0) { rows.row = ivec4(stand_row, first, first + WALK_PHASES + (pf > 0.5 ? p2 : p1), other); rows.part = vec4(still * (1.0 - o), walk * (1.0 - lf), walk * lf, still * o); }
				else { rows.row = ivec4(stand_row, first, first + WALK_PHASES + p1, first + WALK_PHASES + p2); rows.part = vec4(still, walk * (1.0 - lf), walk * lf * (1.0 - pf), walk * lf * pf); }
				// (bone_at asks in order and stops at a nought in the third place.)
				if (rows.part.z <= 0.0) { rows.row.z = rows.row.w; rows.part.z = rows.part.w; rows.part.w = 0.0; }
			}
			float fa = floor(A.w + 0.5);
			keeps = floor(fa / 8.0); fa -= 8.0 * keeps; clip_talks = floor(fa / 4.0); eyes = fa - 4.0 * clip_talks;
			keeps = eyes > 0.5 && eyes < 1.5 ? 1.0 : max(0.7 * keeps, changing);
		}

		// What this vertex needs is worked out, no more: legs know nothing of the head (a crowd is a million vertices).
		bvec4 used = greaterThan(weights, vec4(0.001)); ivec4 bs = ivec4(bones);
		#define ANY(from, to) (any(bvec4(used.x && bs.x >= (from) && bs.x <= (to), used.y && bs.y >= (from) && bs.y <= (to), used.z && bs.z >= (from) && bs.z <= (to), used.w && bs.w >= (from) && bs.w <= (to))))
		bool on_arm = ANY(11, 52) || ANY(91, 92), on_head = ANY(4, 10) || ANY(88, 90), on_trunk = on_arm || on_head || ANY(1, 3) || ANY(85, 87);

		// ---- what they do besides: talk, look at the watch, fan, hold an umbrella, draw in from rain and wind
		float talks = talk_a + talk_b, by_chance = step(-0.5, custom.g), checks = 0.0, speaks = 0.0, listens = 0.0;   // (the hands of those told how to sit are busy)
		vec2 over = vec2(0.0);                    // how much of it the left and the right arm take
		Rows arms; arms.row = ivec4(0); arms.part = vec4(0.0);
		if (on_arm || on_head) {
			float calm = still * (1.0 - smoothstep(0.0, 0.5, max(brace, hunch)));
			if (talks > 0.0) {
				float turn_a = smoothstep(-0.25, 0.25, sin(t * 0.23 + custom.b * TAU));
				speaks = (talk_a * turn_a + talk_b * (1.0 - turn_a)) * calm; listens = calm - speaks;
			}
			float alone = by_chance * (1.0 - holds) * (1.0 - attends) * (1.0 - talks) * calm;
			if (alone > 0.0) { checks = smoothstep(0.972, 0.992, sin(t * (0.09 + 0.05 * rnd2.z) + rnd.x * TAU)) * has_thing(2, seed) * arm_free.x * alone; }
			if (on_arm) {
				float fans = alone * (1.0 - checks) * has_thing(3, seed) * arm_free.y;
				if (fans > 0.0) { fans *= smoothstep(0.1, 0.5, sin(t * (0.17 + 0.08 * rnd.z) + rnd2.y * TAU)); }
				float gesture = speaks * by_chance * (1.0 - holds);
				if (gesture > 0.0) { gesture *= smoothstep(0.1, 0.8, sin(t * 0.55 + rnd.y * TAU)); }
				float drawn = smoothstep(0.1, 0.8, hunch) * (1.0 - holds), blown = smoothstep(0.35, 0.9, brace) * (1.0 - hunch) * (1.0 - holds) * (0.4 + 0.6 * still);
				int which = 0;
				over = arm_free.y > 0.5 ? vec2(0.0, holds) : vec2(holds, 0.0);
				if (drawn > max(over.x, over.y)) { which = 5; over = vec2(drawn); }
				if (blown > max(over.x, over.y)) { which = 4; over = vec2(blown); }
				if (checks > max(over.x, over.y)) { which = 1; over = vec2(checks, 0.0); }
				if (fans > max(over.x, over.y)) { which = 2; over = vec2(0.0, fans); }
				if (gesture > max(over.x, over.y)) { which = 3; over = vec2(0.0, gesture); }
				vec2 carry = vec2(1.0) - arm_free;
				if (max(carry.x, carry.y) > max(over.x, over.y)) { which = 6; over = carry; }
				if (max(over.x, over.y) > 0.0) {
					float packed = pose_arms[which / 4][which % 4], row = floor(packed);
					float f, lasts = pose_arms_time[which / 4][which % 4];
#ifdef LINE
					if (which == 0) { int l = int(line.w + 0.5); packed = line_arms[l / 4][l % 4]; row = floor(packed); lasts = line_arms_time[l / 4][l % 4]; }
#endif
					arms.row.xy = around(vec4(row, (packed - row) * 64.0, lasts, 0.0), t + rnd.x * 31.0, f); arms.part = vec4(1.0 - f, f, 0.0, 0.0);
				}
			}
		}

		// ---- the trunk: a little of a glance, bent in the rain, leaning from the train
		vec4 chest_q = vec4(0.0, 0.0, 0.0, 1.0), pelvis_q = chest_q, neck_q = chest_q, head_own = chest_q; vec3 chest_j = vec3(0.0), pelvis_j = chest_j, neck_j = chest_j, head_at = chest_j;
		float bend = 0.0, twist = 0.0, glance = 0.0, yaw = 0.0, pitch = 0.0, roll = 0.0, says = 0.0, side = rnd2.z < 0.5 ? -1.0 : 1.0;
		if (on_trunk) {
			float look = (1.0 - keeps) * (eyes > 1.5 ? 0.35 : 1.0);
			glance = smoothstep(0.93, 0.985, sin(t * (0.11 + 0.09 * rnd2.x) + rnd2.y * TAU)) * (1.0 - attends) * (1.0 - talks) * (1.0 - checks) * look;
			bend = 0.09 * hunch - 0.07 * smoothstep(0.2, 1.0, brace) * (1.0 - 0.6 * walk); twist = glance * side * 0.2;
#ifdef LINE
			twist += 0.4 * line_more.y;
#endif
			bone_at(rows, 3, chest_q, chest_j);
			if (bend != 0.0 || twist != 0.0) {
				bone_at(rows, 0, pelvis_q, pelvis_j);
				vec4 lean_all = q_look(twist, bend, 0.0); chest_q = q_mul(lean_all, chest_q); chest_j = q_about(chest_j, pelvis_j, lean_all);
			}
			head = vec4(chest_j + q_rot(chest_q, pose_joint[5] - pose_joint[3] + vec3(0.0, 0.062, 0.0)), 0.105);
			if (on_head) {
				// ---- the head: drifts, glances along the line, follows talk, bows to rain and wind
				says = max(speaks, clip_talks * smoothstep(-0.2, 0.3, sin(t * 0.4 + rnd.z * TAU)));
				yaw = (0.13 * sin(t * 0.37 + rnd.x * TAU) + 0.08 * sin(t * 0.83 + rnd.y * TAU)) * (1.0 - attends * 0.7) * (1.0 - 0.75 * talks) * (1.0 - checks) * look + glance * side * (pose_seated ? 0.6 : 0.95) - 0.2 * checks;
				pitch = (0.04 * sin(t * 0.47 + rnd.z * TAU) - 0.02) * look + 0.40 * checks; roll = 0.05 * sin(t * 0.29 + rnd2.x * TAU) * look;
				if (says > 0.0) { float words = says * (0.5 + 0.5 * sin(t * 0.9 + rnd.x * TAU)); yaw += words * 0.07 * sin(t * 1.7 + rnd.z * TAU); pitch += words * 0.05 * sin(t * 3.3 + rnd.y * TAU); }
				if (listens > 0.0) { pitch += listens * 0.07 * max(0.0, sin(t * 2.6 + rnd.x * TAU)) * smoothstep(0.55, 0.9, sin(t * 0.41 + rnd.y * TAU)); }
#ifdef LINE
				yaw += 0.8 * line_more.y;
#endif
				yaw = yaw * (1.0 - 0.7 * hunch) + 0.42 * smoothstep(0.45, 1.0, brace) * side; pitch += 0.16 * brace + 0.3 * hunch;
				vec4 head_q, turn_neck = q_look(yaw * 0.42, pitch * 0.4, roll * 0.4); vec3 head_j;
				bone_at(rows, 4, neck_q, neck_j); bone_at(rows, 5, head_q, head_j);
				neck_j.y -= 0.018 * hunch; head_j.y -= 0.018 * hunch;
				head_j = q_about(head_j, neck_j, turn_neck); neck_q = q_mul(turn_neck, neck_q);
				head_own = q_mul(chest_q, q_mul(q_look(yaw, pitch, roll), head_q)); head_at = chest_j + q_rot(chest_q, head_j);
				head = vec4(head_at + q_rot(head_own, vec3(0.0, 0.062, 0.0)), 0.105);
			}
		}

		// ---- each bone of this vertex
		vec3 rest_v = v, sum = vec3(0.0); vec4 q_sum = vec4(0.0);
		for (int i = 0; i < 4; i++) {
			float w = weights[i];
			if (w <= 0.001) { continue; }
			int b = int(bones[i]); vec4 q; vec3 j, p = rest_v, r = pose_joint[b];
			if (b >= 5 && b <= 10) {
				q = head_own; j = head_at; r = pose_joint[5];
				if (b >= 7) {
					// Eyes go before the head, and in small jumps; lids follow them, blink, and stay shut in sleep.
					float hop = t * (0.55 + 0.5 * rnd.w) + rnd.y * 50.0, k = floor(hop) + floor(seed * 7919.0);
					vec2 gaze = vec2(m_hash(k) - 0.5, m_hash(k + 77.0) - 0.5) * vec2(0.34, 0.14) * (1.0 - keeps);
					gaze = clamp(gaze + vec2(0.35 * glance * side, eyes > 1.5 ? 0.34 : 0.04), vec2(-0.5, -0.3), vec2(0.5, 0.5));
					float every = 2.6 + 3.2 * rnd2.x, since = fract(t / every + rnd.x) * every;
					float shut = max(eyes > 0.5 && eyes < 1.5 ? 1.0 : 0.0, smoothstep(0.0, 0.06, since) * smoothstep(0.2, 0.1, since));
					p = q_about(p, pose_joint[b], b <= 8 ? q_look(gaze.x, gaze.y, 0.0) : q_look(0.0, mix(max(gaze.y, 0.0) * 0.75, lid_shut, shut), 0.0));
				} else if (b == 6) {
					float open = says * 0.11 * max(0.0, sin(t * 9.0 + rnd.z * 9.0) * 0.6 + sin(t * 14.3 + rnd.y * 9.0) * 0.5);
					if (eyes > 0.5 && eyes < 1.5) { open = 0.012 + 0.03 * rnd2.w; }      // (asleep: slack, the lips just apart)
					p = q_about(p, pose_joint[6], q_look(0.0, open, 0.0));
				}
			} else if (b == 3) { q = chest_q; j = chest_j; }
			else if (b == 4) { q = q_mul(chest_q, neck_q); j = chest_j + q_rot(chest_q, neck_j); }
			else {
				bone_at(rows, b, q, j);
				bool left = (b >= 11 && b <= 31) || b == 92, right = (b >= 32 && b <= 52) || b == 91;
				if (left || right) {
					float o = left ? over.x : over.y;
					if (o > 0.0) { vec4 oq; vec3 oj; bone_at(arms, b, oq, oj); q = normalize(mix(q, dot(q, oq) < 0.0 ? -oq : oq, o)); j = mix(j, oj, o); }
				}
				if ((b == 1 || b == 2) && (bend != 0.0 || twist != 0.0)) { float k = b == 1 ? 0.35 : 0.7; vec4 l = q_look(twist * k, bend * k, 0.0); q = q_mul(l, q); j = q_about(j, pelvis_j, l); }
				if (b >= 88 && b <= 90) { float f = b == 88 ? 1.0 : (b == 89 ? 0.5 : 0.2); vec4 h = q_look(yaw * f, pitch * f, roll * f); q = q_mul(h, q); j = q_about(j, neck_j, h); }
				if (left || right || (b >= 85 && b <= 90)) { q = q_mul(chest_q, q); j = chest_j + q_rot(chest_q, j); }
				if (pose_seated) {
					if (b == 53) { q = q_mul(q, pose_bind[0]); } else if (b == 54) { q = q_mul(q, pose_bind[1]); }
					else if (b == 57) { q = q_mul(q, pose_bind[2]); } else if (b == 58) { q = q_mul(q, pose_bind[3]); }
				}
			}
			sum += w * (j + q_rot(q, p - r));
			q_sum += (dot(q, q_sum) < 0.0 ? -w : w) * q;
		}
		q_sum = normalize(q_sum);
		v = sum; n = q_rot(q_sum, n); tangent = q_rot(q_sum, tangent);
		// The air a train drags along pulls at whatever hangs free, and at hair.
		float air = smoothstep(0.55, 1.0, brace) * loose;
		if (air > 0.0) {
			float ripple = sin(t * 21.0 + rest_v.y * 13.0 + rest_v.x * 17.0 + rnd.x * TAU) * 0.6 + sin(t * 34.0 - rest_v.y * 9.0 + rest_v.z * 29.0 + rnd.y * TAU) * 0.4;
			v += vec3(n.x, 0.0, n.z) * 0.03 * air * (ripple + 0.3);
		}
	}
	// Seats are not all as high over the floor: a shin as much longer or shorter as it takes puts the feet on it (the rest of
	// the set's number, metres / 4; game/passenger_motion.gd told()).
	if (pose_seated && custom.g < -0.5) { float feet = (-custom.g - 1.0 - floor(-custom.g - 0.5)) * 0.25; v.y -= feet * clamp((0.42 - v.y) / 0.33, 0.0, 1.0); }
	// People are not all one height or build. (Seated: the seat and the floor stay where they are.)
	float base = pose_seated ? 0.45 : 0.0;
	v = vec3(v.x * build, v.y > base ? base + (v.y - base) * tall : v.y, v.z * build);
	head = vec4(head.x * build, base + (head.y - base) * tall, head.z * build, head.w * build);
}
