shader_type spatial;
// People at work on the line in chaos mode (docs/chaos-view.md, game/chaos/kit.gd): the MPFB
// figures of docs/people.md with both hands really on the tool. Nobody is moved by script: the
// pose comes from the instance uniforms below and the people's clock (line_life_clock).
//
// How a figure is posed: the pose function gives the trunk's bend, the feet, a tool (a point and
// a direction) and where each hand is; the legs and the arms are then solved (two bones each).
// The tool is part of the figure's gear (`prop` true): a mesh in the tool's own space, drawn with
// the same uniforms, so hands and tool never part.
//
// Vertex colour of a figure: as line_life_figure.gdshader. Of the gear: R x 15 what carries it
// (0 the head, 1 the trunk, 2 the tool, 3 what the left hand holds), G x 15 when it is there
// (SHOWN_* below), B how much it flutters (cloth). UV.x the palette's column, UV.y > .5 it shines.
render_mode cull_disabled;
#include "res://game/shaders/weather_ground.gdshaderinc"
global uniform float train_night_glow;
global uniform float line_life_clock;
instance uniform vec4 person = vec4(0.5, 0.0, 1.0, 0.0);   // seed, pose, tempo, when its loop began (people's clock)
instance uniform vec4 work = vec4(0.0);                    // where the work is, in the figure's own frame; w: see each pose
instance uniform vec4 trip = vec4(0.0);                    // the place it stands clear at (own frame: right, up, back), and the turn there
instance uniform vec4 gate = vec4(0.0, 0.0, 1.0, 0.0);     // when it set off, 1 to stand clear / -1 back to work / 0 at work, seconds it takes, metres
instance uniform vec4 look = vec4(0.0);                    // the turn of the head: from, to, since when, how much
instance uniform vec4 signs = vec4(0.0);                   // what is shown to trains: from, to, since when (0 nothing, 1 red, 2 green); w flags
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform bool prop = false;
uniform vec2 hip = vec2(0.91, 0.0);
uniform float knee_y = 0.5;
uniform float ankle_y = 0.08;
uniform float chest_y = 1.25;
uniform vec3 neck = vec3(0.0, 1.47, 0.0);
uniform vec2 neck_span = vec2(1.43, 1.52);
uniform vec3 shoulder_l = vec3(-0.18, 1.4, 0.0);
uniform vec3 shoulder_r = vec3(0.18, 1.4, 0.0);
uniform vec3 elbow_l = vec3(-0.22, 1.1, 0.0);
uniform vec3 elbow_r = vec3(0.22, 1.1, 0.0);
uniform vec3 grip_l = vec3(-0.23, 0.82, -0.08);
uniform vec3 grip_r = vec3(0.23, 0.82, -0.08);
uniform float skirt_half = 0.09;
uniform vec3 skin_reference = vec3(0.35, 0.16, 0.09);
uniform vec4 wears = vec4(0.14, 0.4, 0.06, 0.0);
uniform float fill_light = 0.14;
uniform bool skirted = false;
uniform bool border_lower = false;
uniform vec3 upper_palette[12];
uniform vec3 lower_palette[8];
varying vec3 tint;
varying vec4 surface;
varying float cloth;
varying float wet;
varying vec2 vest_at;                         // the height on a vest (for its bands), and whether there is one
varying float glow;
varying float dusk;
varying float returns;                       // a reflecting band (fragment to light)

const float VEST = 1.0;
const float CAPE = 2.0;
const float HELMET = 4.0;
const float HEADLAMP = 8.0;
const float DUTY = 0.62;

vec2 turn(vec2 p, float angle) {
	float c = cos(angle), s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}
vec3 turn_x(vec3 p, vec2 pivot, float angle) { return vec3(p.x, pivot + turn(p.yz - pivot, angle)); }
vec3 turn_y(vec3 p, float angle) { p.xz = turn(p.xz, -angle); return p; }   // positive: to the figure's left

vec2 leg_ik(float u, float reach, float l1, float l2) {
	float d = clamp(length(vec2(u, reach)), 0.12, (l1 + l2) * 0.9995);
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

// The shortest turn of a onto b (unit vectors), as a quaternion.
vec4 between(vec3 a, vec3 b) {
	float k = dot(a, b);
	if (k < -0.9995) { return vec4(1.0, 0.0, 0.0, 0.0); }
	return normalize(vec4(cross(a, b), 1.0 + k));
}
vec3 spun(vec4 q, vec3 v) { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }

struct Pose {
	float drop;      // the pelvis lowered (metres)
	float back;      // and carried back
	float lean;      // the trunk forward (radians)
	float twist;     // the trunk to the left
	float roll;
	float ul;        // each foot forward of where it stands at rest
	float ur;
	float nod;       // the head down
	vec3 hl;         // the hands (figure space)
	vec3 hr;
	float el;        // how far the elbows go out (0 down and back .. 1 straight out)
	float er;
	vec3 a;          // the tool: its foot
	vec3 d;          // and the way from there to its handle (unit)
	float spin;      // turned about its own length
	float full;      // how much it carries (stones on a shovel, in a pan)
};

Pose mixed(Pose p, Pose q, float k) {
	p.drop = mix(p.drop, q.drop, k); p.back = mix(p.back, q.back, k); p.lean = mix(p.lean, q.lean, k); p.twist = mix(p.twist, q.twist, k);
	p.roll = mix(p.roll, q.roll, k); p.ul = mix(p.ul, q.ul, k); p.ur = mix(p.ur, q.ur, k); p.nod = mix(p.nod, q.nod, k);
	p.hl = mix(p.hl, q.hl, k); p.hr = mix(p.hr, q.hr, k); p.el = mix(p.el, q.el, k); p.er = mix(p.er, q.er, k);
	p.a = mix(p.a, q.a, k); p.d = normalize(mix(p.d, q.d, k) + vec3(0.0, 1.0e-4, 0.0)); p.spin = mix(p.spin, q.spin, k); p.full = mix(p.full, q.full, k);
	return p;
}

// The across direction of a tool lying along d (its own X).
vec3 across(vec3 d, float spin) {
	vec3 z = cross(vec3(1.0, 0.0, 0.0), d);
	float l = length(z);
	z = l > 0.02 ? z / l : vec3(0.0, 0.0, 1.0);
	vec3 x = normalize(cross(d, z));
	return x * cos(spin) + cross(d, x) * sin(spin);
}

float ease(float a, float b, float x) { return smoothstep(a, b, x); }

// ---- at ease: with a long tool planted, a pan at the side, or empty hands
Pose standing(float kind, vec4 rnd, vec4 rnd2, float t) {
	Pose p;
	p.drop = 0.006; p.back = 0.0; p.lean = 0.05 + 0.012 * sin(t * 0.31 + rnd.z * TAU); p.twist = 0.06 * sin(t * 0.23 + rnd.y * TAU); p.roll = 0.0;
	p.ul = 0.03; p.ur = -0.03; p.nod = 0.0; p.spin = 0.0; p.full = 0.0;
	p.el = 0.15; p.er = 0.15;
	p.hl = shoulder_l + vec3(-0.07, -0.53, -0.05);
	p.hr = shoulder_r + vec3(0.07, -0.53, -0.05);
	p.a = p.hr; p.d = vec3(0.0, 1.0, 0.0);
	if (kind > 0.5 && kind < 1.5) {           // planted
		p.a = vec3(0.34, 0.0, -0.2); p.d = normalize(vec3(-0.05, 1.0, 0.06));
		p.hr = p.a + p.d * (1.0 + 0.16 * rnd.w);
		if (rnd2.x > 0.6) { p.hl = p.a + p.d * (1.17 + 0.16 * rnd.w); p.twist -= 0.25; p.el = 0.35; }  // both hands on it, leaning
		else if (rnd2.x > 0.3) { p.hl = vec3(-0.2, hip.x + 0.1, 0.02); p.el = 1.0; }        // a hand on the hip
	} else if (kind > 1.5) {                  // a pan against the hip
		p.a = vec3(0.36, 0.66, -0.02); p.d = normalize(vec3(1.0, 0.25, 0.0)); p.hr = p.a + vec3(0.03, 0.17, -0.02);
	} else {
		float way = rnd.w * 10.0;
		if (way > 7.5) { p.hl = vec3(0.1, 1.12, -0.2); p.hr = vec3(-0.12, 1.15, -0.24); p.el = 0.5; p.er = 0.5; }   // folded
		else if (way > 5.0) { p.hl = vec3(0.03, 0.93, 0.16); p.hr = vec3(-0.03, 0.96, 0.18); p.el = 0.8; p.er = 0.8; } // behind the back
		else if (way > 2.5) { p.hr = vec3(0.21, hip.x + 0.1, 0.02); p.er = 1.0; }                          // on the hip
	}
	return p;
}

// ---- at work; `t` seconds of its own loop
Pose working(float code, vec4 rnd, vec4 rnd2, float t, float steps) {
	Pose p = standing(0.0, rnd, rnd2, t);
	float own = rnd.x * TAU;
	if (code < 1.5) {
		// 1 A crowbar under the rail: steep, then pressed down together, held, let up. work: its point.
		float c = fract(t / 2.7);
		float h = ease(0.10, 0.27, c) * (1.0 - ease(0.60, 0.80, c));
		h -= 0.12 * h * max(0.0, sin(c * 60.0)) * ease(0.3, 0.36, c);
		float rise = mix(1.16, 0.56, h);
		p.a = work.xyz; p.d = vec3(0.0, sin(rise), cos(rise));
		p.hr = p.a + p.d * 1.30; p.hl = p.a + p.d * 1.0;
		p.lean = mix(0.22, 0.86, h); p.drop = mix(0.02, 0.17, h); p.back = mix(0.02, 0.2, h);
		p.ul = 0.24; p.ur = -0.2; p.nod = 0.25; p.el = 0.35; p.er = 0.35;
	} else if (code < 2.5) {
		// 2 A shovel: into the heap ahead, up, round and thrown. work: the heap's foot; w: the turn it is thrown to.
		float c = fract(t / 3.4);
		float thrust = ease(0.02, 0.2, c) * (1.0 - ease(0.26, 0.42, c));
		float lift = ease(0.26, 0.44, c) * (1.0 - ease(0.72, 0.96, c));
		float toss = ease(0.42, 0.58, c) * (1.0 - ease(0.68, 0.94, c));
		vec3 low = work.xyz + vec3(0.0, 0.02, 0.0);
		p.a = mix(mix(low + vec3(0.0, 0.1, 0.38), low, thrust), vec3(0.0, 0.62, -0.98), lift) + vec3(0.0, 0.22, -0.16) * toss;
		vec3 end = mix(mix(vec3(0.06, 0.95, -0.02), vec3(0.06, 0.74, -0.34), thrust), vec3(0.1, 0.92, -0.04), lift);
		p.d = normalize(end - p.a);
		p.twist = work.w * toss;
		p.a = turn_y(p.a, p.twist); p.d = turn_y(p.d, p.twist);
		p.hr = p.a + p.d * 1.18; p.hl = p.a + p.d * 0.60;
		p.spin = 1.1 * ease(0.52, 0.6, c) * (1.0 - ease(0.7, 0.9, c));
		p.full = ease(0.16, 0.24, c) * (1.0 - step(0.555, c));
		p.lean = mix(mix(0.45, 0.98, thrust), 0.28, lift); p.drop = mix(0.05, 0.16, thrust); p.back = mix(0.05, 0.16, thrust);
		p.ul = 0.26 + 0.05 * thrust; p.ur = -0.2; p.nod = 0.25; p.er = 0.5;
	} else if (code < 3.5) {
		// 3 A beater (the packing pick): swung up over the shoulder and down on the ballast. work: where it strikes.
		float c = fract(t / 1.9);
		float up = ease(0.08, 0.5, c) * (1.0 - pow(clamp((c - 0.52) / 0.13, 0.0, 1.0), 2.0));
		float angle = mix(-0.72, 2.25, up);
		vec3 u = vec3(0.0, sin(angle), -cos(angle));
		vec3 low_end = work.xyz - vec3(0.0, sin(-0.72), -cos(-0.72)) * 0.95;
		vec3 end = mix(low_end, vec3(0.02, 1.62, -0.24), up);
		p.a = end + u * 0.95; p.d = -u;
		p.hr = p.a + p.d * 0.90; p.hl = p.a + p.d * mix(0.70, 0.52, up);
		p.lean = mix(0.86, -0.06, up); p.drop = mix(0.14, 0.02, up); p.back = mix(0.18, 0.0, up);
		p.ul = 0.2; p.ur = -0.16; p.nod = mix(0.2, 0.3, up); p.el = 0.45; p.er = 0.45;
	} else if (code < 4.5) {
		// 4 A hand tamper: plunged between the sleepers, shaking, drawn out, put in again. work: its foot.
		float c = fract(t / 3.6);
		float in_ = ease(0.0, 0.14, c) * (1.0 - ease(0.74, 0.88, c));
		float shake = in_ * (fract(sin(floor(line_life_clock * 43.0) * 12.9898 + rnd.x * 9.0) * 43758.5453) - 0.5);
		p.a = work.xyz + vec3(0.05 * sin(floor(t / 3.6) * 2.4) + 0.005 * shake, 0.2 - 0.26 * in_ + 0.014 * shake, 0.004 * shake);
		p.d = normalize(vec3(0.0, 1.0, 0.2));
		vec3 x = vec3(1.0, 0.0, 0.0);
		p.hr = p.a + p.d * 1.0 + x * 0.25; p.hl = p.a + p.d * 1.0 - x * 0.25;
		p.lean = 0.32 + 0.2 * in_; p.drop = 0.03 + 0.06 * in_; p.back = 0.08 * in_;
		p.ul = 0.22; p.ur = -0.18; p.nod = 0.4; p.el = 0.6; p.er = 0.6;
	} else if (code < 5.5) {
		// 5 A pan of ballast on the head from the heap to the track and back (steps: 0 taking it up,
		// 0..1; 1 on the way; 2..3 tipping it out; 3 on the way back). work: where it is emptied.
		float taking = clamp(steps, 0.0, 1.0);
		float tipping = clamp(steps - 2.0, 0.0, 1.0);
		float down = 1.0 - ease(0.45, 0.95, taking);
		vec3 low = vec3(0.0, 0.16, -0.5);
		vec3 crown = vec3(0.0, neck.y + 0.29, neck.z - 0.02);
		vec3 tipped = vec3(0.0, 0.62, -0.62);
		p.a = mix(crown, low, down);
		p.d = vec3(0.0, 1.0, 0.0);
		float over = ease(0.0, 0.4, tipping) * (1.0 - ease(0.75, 1.0, tipping));
		p.a = mix(p.a, tipped, over); p.d = normalize(mix(p.d, vec3(0.0, 0.25, -1.0), over));
		p.hr = p.a + across(p.d, 0.0) * 0.24 + p.d * 0.06; p.hl = p.a - across(p.d, 0.0) * 0.24 + p.d * 0.06;
		p.lean = 0.05 + 0.95 * down + 0.6 * over; p.drop = 0.2 * down + 0.05 * over; p.back = 0.22 * down + 0.08 * over;
		p.nod = 0.0; p.el = 0.9; p.er = 0.9;
		p.full = ease(0.2, 0.4, taking) * (1.0 - ease(0.35, 0.5, tipping));
		if (steps > 2.8) {
			Pose q = standing(2.0, rnd, rnd2, t);
			p = mixed(p, q, ease(2.8, 3.0, steps));
		}
	} else if (code < 6.5) {
		// 6 A T-spanner on a bolt: turned with both hands, taken back, turned again. work: the bolt.
		float c = fract(t / 1.6);
		float angle = mix(-0.85, 0.85, ease(0.0, 0.55, c) * (1.0 - ease(0.65, 1.0, c)));
		p.a = work.xyz; p.d = normalize(vec3(0.0, 1.0, 0.06)); p.spin = angle;
		vec3 x = across(p.d, angle);
		p.hr = p.a + p.d * 0.98 + x * 0.27; p.hl = p.a + p.d * 0.98 - x * 0.27;
		p.lean = 0.42; p.drop = 0.05; p.back = 0.1; p.twist = 0.25 * angle; p.ul = 0.16; p.ur = -0.12; p.nod = 0.4; p.el = 0.5; p.er = 0.5;
	} else if (code < 7.5) {
		// 7 Down on his heels, both hands at something low. work: the hands' place.
		float c = fract(t / 1.15 + rnd.x);
		float tap = ease(0.0, 0.4, c) * (1.0 - ease(0.5, 0.62, c)) * step(0.25, fract(t * 0.043 + rnd.y));
		p.drop = 0.50; p.back = 0.24; p.lean = 0.62 + 0.03 * sin(t * 0.7); p.ul = 0.03; p.ur = 0.10;
		p.a = work.xyz + vec3(0.02 * sin(t * 1.9 + own), 0.0, 0.0); p.d = normalize(vec3(0.35, 0.8, 0.6));
		p.a.y += 0.16 * tap;
		p.hr = p.a + p.d * 0.24; p.hl = work.xyz + vec3(-0.12 + 0.02 * sin(t * 1.1), 0.05, 0.03);
		p.nod = 0.3; p.el = 0.5; p.er = 0.5;
	} else if (code < 8.5) {
		// 8 The one in charge: looks along the work, points, writes something down.
		float c = fract(t / 17.0 + rnd.x);
		float points = ease(0.42, 0.46, c) * (1.0 - ease(0.58, 0.63, c));
		float writes = 1.0 - ease(0.30, 0.36, c) + ease(0.9, 0.98, c);
		p = standing(0.0, vec4(rnd.xyz, 0.3), rnd2, t);
		p.a = vec3(-0.06, 1.12, -0.32); p.d = normalize(vec3(0.0, 0.75, 0.55));
		p.hl = p.a + vec3(-0.09, 0.02, 0.02); p.el = 0.35;
		p.hr = mix(p.hr, vec3(0.05 + 0.02 * sin(t * 7.0), 1.2, -0.3), writes);
		p.hr = mix(p.hr, vec3(0.34, 1.3 + 0.03 * sin(t * 3.0), -0.66), points);
		p.er = 0.4; p.nod = 0.42 * writes; p.twist = -0.35 * points + 0.3 * sin(t * 0.17) * (1.0 - writes);
	} else if (code < 9.5) {
		// 9 The flagman: see vertex(), which holds the flag or the lamp out.
		p.a = vec3(0.24, 0.72, -0.06); p.d = normalize(vec3(0.12, -1.0, -0.15)); p.hr = p.a; p.er = 0.1;
	} else if (code < 10.5) {
		// 10 On a ladder: one hand holds it, the other works at the lamp unit. work: that hand's place.
		p.lean = 0.10 + 0.04 * sin(t * 0.4 + own); p.drop = 0.03; p.ul = 0.05; p.ur = 0.02;
		p.hl = vec3(-0.19, 1.16, -0.36);
		float both = step(0.5, fract(t / 13.0));
		p.hr = work.xyz + vec3(0.03 * sin(t * 2.6), 0.03 * sin(t * 3.4 + own), 0.0);
		p.hl = mix(p.hl, work.xyz + vec3(-0.16, -0.06, 0.02), both * ease(0.5, 0.56, fract(t / 13.0)) * (1.0 - ease(0.94, 1.0, fract(t / 13.0))));
		p.a = p.hr; p.d = normalize(vec3(0.1, -0.35, 0.9)); p.nod = -0.12; p.el = 0.5; p.er = 0.5;
	} else if (code < 11.5) {
		// 11 A chain saw: let down through the trunk, drawn out, set again. work: the cut's top; w: how deep it goes.
		float c = fract(t / 9.0);
		float cut = ease(0.08, 0.72, c) * (1.0 - ease(0.78, 0.9, c));
		float shake = fract(sin(floor(line_life_clock * 47.0) * 12.9898) * 43758.5453) - 0.5;
		p.a = work.xyz + vec3(0.003 * shake, -work.w * cut + 0.004 * shake, 0.0);
		p.d = normalize(vec3(0.0, 0.22, 1.0));
		p.hr = p.a + p.d * 0.86 + vec3(0.0, 0.03, 0.0); p.hl = p.a + p.d * 0.56 + vec3(-0.02, 0.17, 0.0);
		p.lean = 0.55 + 0.3 * cut; p.drop = 0.08 + 0.18 * cut; p.back = 0.14; p.ul = 0.3; p.ur = -0.24; p.nod = 0.2; p.el = 0.6; p.er = 0.6;
	} else if (code < 12.5) {
		// 12 Stones by hand: bent for one, up with it, round and thrown clear. work: where it lies; w: the turn it is thrown to.
		float c = fract(t / 5.2);
		float bent = ease(0.0, 0.16, c) * (1.0 - ease(0.26, 0.44, c));
		float round_ = ease(0.36, 0.56, c) * (1.0 - ease(0.7, 0.9, c));
		float throw_ = ease(0.54, 0.62, c) * (1.0 - ease(0.7, 0.85, c));
		p.a = mix(vec3(0.0, 0.92, -0.32), work.xyz, bent) + vec3(0.0, 0.12, -0.24) * throw_;
		p.d = vec3(0.0, 1.0, 0.0); p.twist = work.w * round_;
		p.a = turn_y(p.a, p.twist);
		vec3 x = turn_y(vec3(1.0, 0.0, 0.0), p.twist);
		p.hr = p.a + x * 0.15; p.hl = p.a - x * 0.15;
		p.full = ease(0.17, 0.2, c) * (1.0 - step(0.61, c));
		p.lean = 0.12 + 1.0 * bent; p.drop = 0.02 + 0.3 * bent; p.back = 0.24 * bent; p.ul = 0.1; p.ur = -0.1; p.nod = 0.2 * bent; p.el = 0.5; p.er = 0.5;
	} else if (code < 13.5) {
		// 13 A long staff put down ahead to feel the ground or the water. work: its foot.
		float c = fract(t / 2.8);
		float up = ease(0.0, 0.25, c) * (1.0 - ease(0.45, 0.62, c));
		p.a = work.xyz + vec3(0.12 * sin(floor(t / 2.8) * 1.9), 0.3 * up, -0.1 * up); p.d = normalize(vec3(0.1, 1.0, 0.36));
		p.hr = p.a + p.d * 1.3; p.er = 0.4; p.lean = 0.16 - 0.08 * up; p.nod = 0.35;
	} else if (code < 14.5) {
		// 14 Driving animals off: a stick lifted and shaken, the other arm out.
		float spell = ease(-0.35, 0.05, sin(t * 0.8 + own));
		p.a = mix(vec3(0.33, 1.05, -0.35), vec3(0.42, 1.62 + 0.1 * sin(t * 8.0), -0.2), spell);
		p.d = normalize(mix(vec3(0.05, 0.7, -0.7), vec3(0.2 + 0.25 * sin(t * 8.0), 0.9, -0.35), spell));
		p.hr = p.a; p.er = 0.6; p.lean = 0.1;
		p.hl = mix(p.hl, vec3(-0.52, 1.22 + 0.12 * sin(t * 6.0 + 1.0), -0.35), spell * step(0.4, rnd.y)); p.el = 0.4;
	} else {
		// 15 A crank handle in the end of a point machine, turned round and round with both hands. work: the hole it is in.
		float round_ = t * 5.2 + 0.35 * sin(t * 5.2 + 0.6);
		p.a = work.xyz; p.d = normalize(vec3(0.0, 0.10, 1.0)); p.spin = round_;
		vec3 x = across(p.d, round_);
		vec3 grip = p.a + p.d * 0.35 + x * 0.19;
		p.hr = grip + p.d * 0.05; p.hl = grip - p.d * 0.05;
		p.lean = 0.86 + 0.10 * dot(x, vec3(0.0, -1.0, 0.0)); p.drop = 0.27 + 0.05 * dot(x, vec3(0.0, -1.0, 0.0)); p.back = 0.24;
		p.twist = 0.10 * x.x; p.ul = 0.24; p.ur = -0.16; p.nod = 0.1; p.el = 0.6; p.er = 0.6;
	}
	return p;
}

void vertex() {
	float seed = person.x;
	float code = floor(person.y + 0.5);
	vec4 rnd = fract(seed * vec4(13.37, 71.13, 151.7, 313.3) + vec4(0.11, 0.37, 0.71, 0.5));
	vec4 rnd2 = fract(seed * vec4(29.9, 47.3, 97.1, 211.7) + vec4(0.3, 0.6, 0.2, 0.9));
	float flags = signs.w;
	float lamp_on = step(7.5, flags); flags -= 8.0 * lamp_on;
	float helmet = step(3.5, flags); flags -= 4.0 * helmet;
	float cape = step(1.5, flags); flags -= 2.0 * cape;
	float vest = step(0.5, flags);
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	vec3 feet = MODEL_MATRIX[3].xyz;
	float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
	dusk = 1.0 - 0.38 * smoothstep(0.05, 0.5, night);
	float raining = 0.0;
	if (weather_ground_any() > 0.0) { raining = smoothstep(0.1, 0.3, weather_ground(feet.xz).a); }
	float shoulder_y = shoulder_r.y;

	// ---- the clock: how long since he set off (a start up to a minute ahead is waited for)
	float now = line_life_clock;
	float since = mod(now - gate.x + 64.0, 4096.0) - 64.0;
	float along = gate.y == 0.0 ? 0.0 : clamp(since / max(gate.z, 0.1), 0.0, 1.0);
	float away = gate.y > 0.5 ? along : (gate.y < -0.5 ? 1.0 - along : 0.0);          // 0 at his work .. 1 standing clear
	// The work goes on by its own loop, stands still while he is away and starts again when he is back.
	float t = mod((gate.y > 0.5 ? gate.x + min(since, 0.5) : now) - person.w + 64.0, 4096.0) - 64.0;
	t = max(t, 0.0) * person.z;
	float idle = now + seed * 40.0;
	// (Off at once: a stroke is not finished when the whistle goes.)
	float busy = 1.0 - smoothstep(0.0, 0.12, away);

	// ---- the way he goes: a path of his work (the pan), then the way clear of the track
	vec3 place = vec3(0.0);
	float heading = 0.0, walk = 0.0, covered = 0.0, pace = 1.2;
	float steps = 0.0;
	if (code > 4.5 && code < 5.5) {
		float d = length(work.xz);
		float out_ = d / 1.05, home = d / 1.25;
		float loop = 4.2 + out_ + 2.2 + home;
		float c = mod(t, loop);
		float way = atan(-work.x, -work.z);
		if (c < 4.2) { steps = clamp(c / 3.4, 0.0, 1.0); heading = way * smoothstep(3.3, 4.2, c) + (1.0 - smoothstep(0.0, 0.7, c)) * (way + PI); }
		else if (c < 4.2 + out_) { float q = (c - 4.2) / out_; steps = 1.0; place = work.xyz * q; covered = d * q; heading = way; walk = smoothstep(0.0, 0.05, q) * (1.0 - smoothstep(0.95, 1.0, q)); pace = 1.05; }
		else if (c < 6.4 + out_) { float q = (c - 4.2 - out_) / 2.2; steps = 2.0 + 0.95 * q; place = work.xyz; heading = way + PI * smoothstep(0.82, 1.0, q); }
		else { float q = (c - 6.4 - out_) / home; steps = 3.0; place = work.xyz * (1.0 - q); covered = d * q; heading = way + PI; walk = smoothstep(0.0, 0.05, q) * (1.0 - smoothstep(0.95, 1.0, q)); pace = 1.25; }
	}
	float far_ = length(trip.xz - place.xz);
	if (away > 0.0) {
		float q = mix(away, smoothstep(0.0, 1.0, away), 0.5);
		float to = atan(-(trip.x - place.x), -(trip.z - place.z)) + (gate.y < 0.0 ? PI : 0.0);
		float goes = step(0.35, far_);
		float turned = mix(0.0, smoothstep(0.02, 0.16, away) * (1.0 - smoothstep(0.86, 0.99, away)), goes);
		float rest_turn = mix(heading, trip.w, smoothstep(0.45, 0.55, away));
		if (goes < 0.5) { rest_turn = mix(heading, trip.w, smoothstep(0.1, 0.9, away)); }
		float difference = mod(to - rest_turn + PI, TAU) - PI;
		heading = rest_turn + difference * turned;
		place = mix(place, trip.xyz, q);
		walk = goes * smoothstep(0.04, 0.16, away) * (1.0 - smoothstep(0.88, 0.98, away));
		covered = gate.y < 0.0 ? far_ * (1.0 - q) : far_ * q;
		pace = clamp(far_ / max(gate.z, 0.1), 0.5, 2.2);
	}

	// ---- what he does
	float kind = code > 0.5 && (code < 4.5 || (code > 5.5 && code < 6.5) || (code > 12.5 && code < 13.5)) ? 1.0 : (code > 4.5 && code < 5.5 ? 2.0 : 0.0);
	Pose rest = standing(kind, rnd, rnd2, idle);
	if (kind == 1.0) { rest.a.y += 0.12 * walk; rest.hr.y += 0.04 * walk; }
	Pose p = rest;
	if (code > 0.5 && busy > 0.0) { p = mixed(rest, working(code, rnd, rnd2, t, steps), busy); }
	if (code > 13.5 && code < 14.5 && away > 0.0) { p.a = mix(p.a, rest.hr, 1.0 - busy); }
	float shows = 0.0, shown = 0.0, second = 0.0;
	vec3 b_at = vec3(-0.24, 0.72, -0.06), b_dir = normalize(vec3(-0.12, -1.0, -0.15));
	if (code > 8.5 && code < 9.5) {
		// The flags: red in the right hand, green in the left; by night one lamp, swung for danger, held still for go.
		float turned = smoothstep(0.0, 0.9, mod(now - signs.z + 64.0, 4096.0) - 64.0);
		float red = mix(step(abs(signs.x - 1.0), 0.5), step(abs(signs.y - 1.0), 0.5), turned);
		float green = mix(step(abs(signs.x - 2.0), 0.5), step(abs(signs.y - 2.0), 0.5), turned);
		shows = red + green; shown = green > red ? 2.0 : 1.0; second = green;
		float dark = step(0.45, night);
		float wave = sin(idle * 3.3);
		vec3 up_r = normalize(vec3(0.22 + 0.32 * wave, 1.0, -0.1)), up_l = normalize(vec3(-0.2 - 0.05 * wave, 1.0, -0.08));
		vec3 at_r = vec3(0.50 + 0.05 * wave, 1.34, -0.28), at_l = vec3(-0.52, 1.36, -0.26);
		vec3 lamp_red = vec3(0.34 + 0.24 * sin(idle * 4.2), 1.12 + 0.05 * abs(sin(idle * 4.2)), -0.42), lamp_green = vec3(0.36, 1.5, -0.38);
		p.a = vec3(0.24, 0.72, -0.06); p.d = normalize(vec3(0.12, -1.0, -0.15));   // (Lowered, wherever he stands.)
		p.a = mix(p.a, mix(at_r, lamp_red, dark), red); p.d = normalize(mix(p.d, mix(up_r, vec3(0.0, 1.0, 0.0), dark), red) + vec3(1e-4));
		if (dark > 0.5) { p.a = mix(p.a, lamp_green, green); p.d = normalize(mix(p.d, vec3(0.0, 1.0, 0.0), green) + vec3(1e-4)); }
		else { b_at = mix(b_at, at_l, green); b_dir = normalize(mix(b_dir, up_l, green) + vec3(1e-4)); }
		p.hr = p.a; p.hl = b_at; p.er = 0.3; p.el = 0.3;
	}

	// ---- colours of a figure
	float limb = COLOR.g * 5.0;
	float some = step(0.35, COLOR.r) * step(COLOR.r, 0.45);
	float is_leg = step(0.5, limb) * step(limb, 2.5) * (1.0 - some);
	float is_towel = step(0.5, limb) * step(limb, 2.5) * some;
	float is_arm = step(2.5, limb) * step(limb, 4.5);
	float is_skirt = step(4.5, limb);
	float right_arm = step(3.5, limb) * is_arm;
	float root = COLOR.b, mid = COLOR.a;
	float carrier = floor(COLOR.r * 15.0 + 0.5), when = floor(COLOR.g * 15.0 + 0.5), loose = COLOR.b;
	if (prop) { is_leg = 0.0; is_towel = 0.0; is_arm = 0.0; is_skirt = 0.0; right_arm = 0.0; some = 0.0; root = 0.0; mid = 0.0; }
	float dress = prop ? 2.0 : COLOR.r * 4.0;
	vec3 upper = upper_palette[int(rnd.x * 11.999)];
	vec3 lower = lower_palette[int(rnd.y * 7.999)];
	float shade = 0.9 + 0.2 * rnd2.z;
	vec3 skin = mix(vec3(0.185, 0.098, 0.06), vec3(0.36, 0.21, 0.13), rnd.z * rnd.z * (3.0 - 2.0 * rnd.z));
	vec3 hair = vec3(2.0 + 0.7 * rnd.w) + step(0.8, rnd2.w) * vec3(2.2, 2.15, 2.1);
	tint = dress > 3.5 ? upper * shade : (dress > 2.5 ? lower * shade : (dress > 1.5 ? vec3(1.0) : (dress > 0.5 ? hair : skin)));
	cloth = prop ? 0.0 : step(2.1, dress);
	if (dress > 2.1 && dress < 2.5) { tint = (border_lower ? lower : upper) * shade; }
	surface = dress > 1.5 ? vec4(dress > 2.5 ? 0.93 : 0.7, 0.22, 0.0, 0.0) : (dress > 0.5 ? vec4(0.5, 0.38, 0.0, 1.0) : vec4(0.86, 0.2, 1.0, 0.0));
	vest_at = vec2(VERTEX.y - chest_y, vest > 0.5 && dress > 3.5 && is_arm < 0.5 && !prop ? 1.0 : 0.0);
	glow = 0.0;

	// (The sleeve stands off the bent arm, or the elbow comes through it in blotches.)
	if (is_arm > 0.5 && dress > 2.1) { v += n * 0.011 * smoothstep(0.0, 0.5, max(root, mid)); }

	// ---- legs
	float l1 = hip.x - knee_y, l2 = knee_y - ankle_y;
	float step_length = clamp(0.30 + 0.30 * pace, 0.30, 0.74) * (0.92 + 0.16 * fract(seed * 7.31)) * (skirted ? 0.72 : 1.0);
	float stride = 2.0 * step_length;
	float phase = covered / max(stride, 0.1);
	float swing = cos(phase * TAU);
	float settle = sin(idle * (0.19 + 0.16 * rnd.y) + rnd.x * TAU);
	float weight = (smoothstep(-0.55, 0.55, settle) * 2.0 - 1.0) * (0.35 + 0.65 * rnd2.x) * (1.0 - walk) * (code < 0.5 ? 1.0 : 1.0 - busy);
	float free_l = max(weight, 0.0), free_r = max(-weight, 0.0);
	vec3 fl = foot(fract(phase), stride), fr = foot(fract(phase + 0.5), stride);
	if (skirted) { fl.yz *= 0.3; fr.yz *= 0.3; }
	p.drop = mix(p.drop, 0.022 + 0.02 * cos(phase * 2.0 * TAU), walk);
	p.back *= 1.0 - walk;
	p.lean = mix(p.lean, code > 4.5 && code < 5.5 && steps < 2.5 ? 0.03 : 0.12, walk);
	vec2 ik_l = leg_ik(mix(p.ul + p.back + 0.035 * free_l, fl.x, walk), l1 + l2 - p.drop - fl.y * walk - free_l * 0.03, l1, l2);
	vec2 ik_r = leg_ik(mix(p.ur + p.back + 0.035 * free_r, fr.x, walk), l1 + l2 - p.drop - fr.y * walk - free_r * 0.03, l1, l2);
	float leg_side = mix(step(1.5, limb), smoothstep(-skirt_half, skirt_half, v.x), is_skirt);
	vec2 ik = mix(ik_l, ik_r, leg_side);
	float lower_body = is_leg + is_skirt;
	float knee = ik.y * mid * lower_body * (1.0 - 0.45 * is_skirt);
	float thigh = ik.x * root * lower_body;
	float pitch = mix(mix(-0.16 * free_l, fl.z, walk), mix(-0.16 * free_r, fr.z, walk), leg_side);
	float ankle = (pitch - ik.x + ik.y) * is_leg * (1.0 - smoothstep(ankle_y - 0.005, ankle_y + 0.05, v.y));
	if (lower_body > 0.5) {
		v = turn_x(v, vec2(ankle_y, hip.y), ankle); n.yz = turn(n.yz, ankle);
		v = turn_x(v, vec2(knee_y, hip.y), -knee); n.yz = turn(n.yz, -knee);
		v = turn_x(v, hip, thigh); n.yz = turn(n.yz, thigh);
		// (Feet a little apart when he is bent to something.)
		v.x += (leg_side * 2.0 - 1.0) * 0.07 * busy * step(0.5, code) * (1.0 - smoothstep(ankle_y, hip.x, VERTEX.y)) * is_leg;
	}

	// ---- the trunk's own turn, bend and lean, as one motion (and its reverse, for the hands)
	float trunk_yaw = p.twist + 0.1 * swing * walk;
	float low_part = min(p.lean, 0.5) + 0.55 * max(p.lean - 0.5, 0.0);
	float high_part = 0.45 * max(p.lean - 0.5, 0.0);
	vec2 waist = vec2(mix(hip.x, chest_y, 0.45), hip.y);
	vec2 waist_now = hip + turn(waist - hip, -low_part);
	vec3 shift = vec3(0.028 * weight + 0.012 * sin(phase * TAU) * walk, -p.drop, p.back);

	// ---- arms: each hand to its place, the elbow where it hangs
	if (is_arm > 0.5) {
		vec3 shoulder = mix(shoulder_l, shoulder_r, right_arm), elbow = mix(elbow_l, elbow_r, right_arm), grip = mix(grip_l, grip_r, right_arm);
		float side = right_arm * 2.0 - 1.0;
		vec3 hand = mix(p.hl, p.hr, right_arm);
		// Walking with a hand free, the arm swings.
		float free_hand = kind == 1.0 ? 1.0 - right_arm : (kind == 2.0 ? (steps > 2.5 ? 1.0 - right_arm : 0.0) : 1.0);
		vec3 swung = shoulder + vec3(side * 0.07, -0.54 + 0.05 * abs(swing), -0.04 + 0.2 * side * swing);
		hand = mix(hand, swung, walk * free_hand);
		vec3 h = hand - shift;
		h.yz = waist_now + turn(h.yz - waist_now, high_part);
		h = turn_x(h, hip, low_part);
		h = turn_y(h, -trunk_yaw);
		float a1 = length(elbow - shoulder), a2 = length(grip - elbow);
		vec3 reach = h - shoulder;
		float d = clamp(length(reach), 0.1, (a1 + a2) * 0.992);
		vec3 dir = normalize(reach + vec3(0.0, -1.0e-4, 0.0));
		vec3 pole = normalize(vec3(side * mix(0.25, 1.3, mix(p.el, p.er, right_arm)), -0.75, 0.55));
		pole -= dir * dot(pole, dir);
		pole = length(pole) > 0.02 ? normalize(pole) : vec3(side, 0.0, 0.0);
		float cosine = clamp((a1 * a1 + d * d - a2 * a2) / (2.0 * a1 * d), -1.0, 1.0);
		vec3 elbow_now = shoulder + (dir * cosine + pole * sqrt(1.0 - cosine * cosine)) * a1;
		vec4 upper_turn = between(normalize(elbow - shoulder), normalize(elbow_now - shoulder));
		vec4 fore_turn = between(normalize(grip - elbow), normalize(shoulder + dir * d - elbow_now));
		vec3 as_upper = shoulder + spun(upper_turn, v - shoulder), as_fore = elbow_now + spun(fore_turn, v - elbow);
		// (The hem of a loose shirt hangs by the hand and was taken along with it: cloth goes with the
		// arm only where it is a sleeve.)
		vec3 ua = elbow - shoulder, ub = grip - elbow;
		float near_upper = length(VERTEX - shoulder - ua * clamp(dot(VERTEX - shoulder, ua) / dot(ua, ua), 0.0, 1.0));
		float near_fore = length(VERTEX - elbow - ub * clamp(dot(VERTEX - elbow, ub) / dot(ub, ub), 0.0, 1.0));
		root *= 1.0 - step(2.1, dress) * smoothstep(0.085, 0.12, min(near_upper, near_fore));
		v = mix(v, mix(as_upper, as_fore, mid), root);
		n = mix(n, mix(spun(upper_turn, n), spun(fore_turn, n), mid), root);
	}

	// ---- the head on the neck
	float look_yaw = mix(look.x, look.y, smoothstep(0.0, 1.3, mod(now - look.z + 64.0, 4096.0) - 64.0));
	float watching = look.w * (code < 0.5 || code > 7.5 ? 1.0 : 1.0 - busy) * (1.0 - walk);
	float head_yaw = mix(0.3 * sin(idle * 0.37 + rnd.x * TAU) * (1.0 - busy * step(0.5, code)), clamp(look_yaw + 0.08 * sin(idle * 0.7 + rnd.y * 9.0), -1.25, 1.25), watching);
	float head_pitch = mix(p.nod, 0.0, watching) + 0.03 * sin(idle * 0.47 + rnd.z * TAU) - 0.35 * p.lean * step(0.6, p.lean) * step(code, 0.5);
	float jaw = smoothstep(neck.z - 0.03, neck.z - 0.06, VERTEX.z) * smoothstep(neck_span.x - 0.01, neck_span.x + 0.015, VERTEX.y);
	float head = max(smoothstep(neck_span.x, neck_span.y, VERTEX.y), jaw) * (1.0 - is_arm);
	if (prop) { head = step(carrier, 0.5); }
	v = turn_x(v, neck.yz, -head_pitch * head); n.yz = turn(n.yz, -head_pitch * head);
	v.xz = neck.xz + turn(v.xz - neck.xz, -head_yaw * head); n.xz = turn(n.xz, -head_yaw * head);

	// ---- the trunk
	bool in_hand = prop && carrier > 1.5;
	if (!in_hand) {
		float whole = max(is_arm, max(is_towel, prop ? head : 0.0));
		float keeps = 1.0 - is_leg - is_skirt;
		float up = max(smoothstep(hip.x, chest_y, VERTEX.y), whole) * keeps;
		float above = max(smoothstep(hip.x - 0.08, hip.x + 0.12, VERTEX.y), whole) * keeps;
		float over_waist = max(smoothstep(waist.x - 0.06, waist.x + 0.1, VERTEX.y), whole) * keeps;
		v.xz = turn(v.xz, -trunk_yaw * up); n.xz = turn(n.xz, -trunk_yaw * up);
		v = turn_x(v, hip, -low_part * above); n.yz = turn(n.yz, -low_part * above);
		v = turn_x(v, waist_now, -high_part * over_waist); n.yz = turn(n.yz, -high_part * over_waist);
		float carried = mix(smoothstep(ankle_y, hip.x, VERTEX.y), 1.0, above);
		v += shift * vec3(carried, 1.0, 1.0);
		v.z -= sin(idle * 1.7 + rnd.x * 12.0) * 0.0035 * smoothstep(chest_y - 0.22, chest_y, VERTEX.y) * (1.0 - head) * (1.0 - is_arm);
	} else {
		// ---- a tool, in its own space: Y from its foot to its handle
		vec3 at = carrier > 2.5 ? b_at : p.a;
		vec3 d = carrier > 2.5 ? b_dir : p.d;
		if (code > 8.5 && code < 9.5) {
			// The cloth streams from its staff; furled when it is not shown.
			float out_ = carrier > 2.5 ? second : (shows - second);
			float gust = sin(idle * 7.5 - v.x * 7.0) * 0.6 + sin(idle * 12.3 - v.x * 11.0) * 0.4;
			v.z += loose * gust * 0.09 * out_; v.y -= loose * loose * (0.10 + 0.05 * sin(idle * 1.7)) * out_;
			v.x *= mix(1.0, mix(0.14, 1.0, out_), step(0.02, loose));
			n = normalize(n + vec3(gust * 0.5 * loose, 0.0, 0.0));
			if (carrier > 2.5) { v.x = -v.x; }
		}
		vec3 x = across(d, p.spin);
		vec3 z = cross(x, d);
		if (when > 3.5 && when < 4.5) { v = mix(vec3(0.0, v.y, 0.0), v, p.full); }
		v = at + x * v.x + d * v.y + z * v.z;
		n = x * n.x + d * n.y + z * n.z;
	}
	if (!prop) {
		v *= vec3(0.98 + 0.05 * rnd2.x, 1.0, 0.98 + 0.05 * rnd2.x);
		// Spectacles, a watch, a towel: only some have them.
		float optional = step(1.4, dress) * step(dress, 1.8);
		float worn = mix(mix(step(fract(seed * 523.7 + 0.21), wears.x), step(fract(seed * 617.3 + 0.13), wears.w) * (1.0 - vest), is_towel), mix(step(fract(seed * 733.1 + 0.4), wears.y), 0.0, right_arm), is_arm);
		v = mix(v, vec3(0.0, chest_y, 0.0), optional * (1.0 - worn));
	}
	// ---- turned the way he goes, and there
	v.xz = turn(v.xz, -heading); n.xz = turn(n.xz, -heading);
	v += place;

	float gone = 0.0;
	if (prop) {
		float dark = step(0.45, night);
		float hat = step(rnd2.y, 0.72);
		float there = 1.0;
		if (when > 0.5 && when < 1.5) { there = cape * step(0.5, raining); }        // 1 in the rain
		else if (when > 1.5 && when < 2.5) { there = dark; }                         // 2 at night
		else if (when > 2.5 && when < 3.5) { there = 1.0 - dark; }                   // 3 by day
		else if (when > 3.5 && when < 4.5) { there = step(0.02, p.full); }           // 4 what the tool carries
		else if (when > 4.5 && when < 5.5) { there = helmet * hat; }                 // 5 a helmet
		else if (when > 5.5 && when < 6.5) { there = (1.0 - helmet * hat) * step(rnd2.z, 0.7) * (1.0 - cape * step(0.5, raining)); }  // 6 a cloth round the head
		else if (when > 6.5 && when < 7.5) { there = helmet * hat * lamp_on * dark * step(rnd.y, 0.6); glow = 1.0; } // 7 a lamp on the helmet
		else if (when > 7.5 && when < 8.5) { there = dark * step(0.5, shows) * step(shown, 1.5); glow = 1.0; }       // 8 the lamp shows red
		else if (when > 8.5 && when < 9.5) { there = dark * step(0.5, shows) * step(1.5, shown); glow = 1.0; }       // 9 or green
		else if (when > 9.5 && when < 10.5) { there = cape * step(0.5, raining) * (1.0 - helmet * hat); }            // 10 a hood, under no helmet
		if (glow > 0.5 && there > 0.5) {
			// A lamp far away is held to a few pixels, as the signals' lenses are.
			vec3 seen = (MODELVIEW_MATRIX * vec4(v, 1.0)).xyz;
			float pixel = 2.0 * length(seen) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
			v += n * max(0.0, pixel * (when > 7.5 ? 2.6 : 1.5) - 0.05);
		}
		if ((when > 0.5 && when < 1.5) || when > 9.5) {
			// (Raincoats are bought one by one: orange, yellow or navy.)
			float dye = fract(seed * 631.7 + 0.17);
			UV.x = ((UV.y > 0.25 ? 5.0 : (dye < 0.42 ? 13.0 : (dye < 0.74 ? 9.0 : 8.0))) + 0.5) / 16.0;
		}
		gone = 1.0 - there;
	}
	VERTEX = v * (1.0 - gone);
	NORMAL = dot(n, n) > 1.0e-8 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	wet = 0.0;
	if (weather_ground_any() > 0.0) { // (clothes dry with the film; until 28 Dec 2026 they were dry at once when the rain eased)
		vec4 gw = weather_ground(feet.xz);
		float film = clamp(max(gw.r, gw.a * 1.2), 0.0, 1.0);
		float up_face = (MODEL_MATRIX * vec4(NORMAL, 0.0)).y / max(length((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz), 1e-4);
		float exposed = mix(0.45, 1.0, max(clamp(up_face, 0.0, 1.0), smoothstep(0.95, 1.45, v.y) * 0.85)) * mix(0.35, 1.0, smoothstep(-0.6, 0.0, up_face));
		wet = clamp(film * exposed, 0.0, 1.0) * (prop ? 0.7 : 1.0);
	}
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	if (!FRONT_FACING && surface.z > 0.5) { discard; }
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	if (!prop && t.a < mix(0.5, 0.3 + 0.4 * grain, surface.w)) { discard; }
	vec3 detail = clamp(t.rgb / skin_reference, vec3(0.0), vec3(1.4));
	detail = mix(vec3(dot(detail, vec3(0.3, 0.5, 0.2))), detail, 0.5);
	float deep = smoothstep(0.75, 0.0, dot(detail, vec3(0.3, 0.5, 0.2)));
	vec3 skin_colour = tint * mix(mix(vec3(1.0), detail, 0.86), detail * 0.55, deep * deep);
	float hi = max(t.r, max(t.g, t.b));
	float coloured = smoothstep(0.2, 0.4, (hi - min(t.r, min(t.g, t.b))) / max(hi, 0.05)) * step(0.5, cloth);
	vec3 base = mix(t.rgb * mix(tint, vec3(1.0), coloured), skin_colour, surface.z);
	if (prop) { base = t.rgb; }
	SPECULAR = surface.y;
	ROUGHNESS = surface.x;
	returns = 0.0;
	if (vest_at.y > 0.5) {
		float vest_y = vest_at.x;
		float band = max(1.0 - smoothstep(0.020, 0.029, abs(vest_y + 0.02)), 1.0 - smoothstep(0.020, 0.029, abs(vest_y + 0.17)));
		float fold = mix(1.0, clamp(dot(t.rgb, vec3(0.3, 0.5, 0.2)) * 1.15, 0.5, 1.0), 0.3);
		base = mix(vec3(0.9, 0.15, 0.012) * fold * (0.88 + 0.22 * fract(tint.r * 7.3)), vec3(0.66, 0.68, 0.66), band);
		returns = band;           // (light(): the bands send a lamp's light back to it)
	}
	if (prop && UV.y > 0.25 && UV.y < 0.5) { returns = 1.0; }
	ALBEDO = clamp(base, 0.0, 1.0) * dusk;
	if (glow > 0.5) { EMISSION = t.rgb * 14.0; }
	if (wet > 0.0) {
		ALBEDO *= mix(1.0, mix(mix(0.5, 0.6, surface.w), 0.92, surface.z), wet * (vest_at.y > 0.5 ? 0.5 : 1.0));
		ROUGHNESS = mix(ROUGHNESS, prop ? 0.18 : mix(mix(0.42, 0.22, surface.w), 0.3, surface.z), wet);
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
	if (!LIGHT_IS_DIRECTIONAL && returns > 0.0) {
		// As the speed boards' sheeting (speed_board_plate.gdshader), weaker and wider.
		vec3 falling = ATTENUATION * LIGHT_COLOR * 60.0;
		vec3 back = falling / (1.0 + max(max(falling.r, falling.g), falling.b) / 1.8);
		DIFFUSE_LIGHT += back * returns * smoothstep(0.15, 0.6, ndl) * smoothstep(0.996, 0.9998, dot(LIGHT, VIEW));
	}
}
