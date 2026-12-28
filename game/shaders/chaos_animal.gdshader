shader_type spatial;
// The cattle of chaos mode (game/chaos/cattle.gd, docs/chaos-view.md): the animals of
// line_life_animal.gdshader (its models, joints and coats), each of them told by the script where it walks
// next: from one place to another, over the bank of the bed, and what it does before and there. Legs,
// turning, head and tail are done here. One node each; its transform is the event's place, unturned.
#include "res://game/shaders/weather_ground.gdshaderinc"
global uniform vec4 line_life_eye;
global uniform float line_life_clock;        // the people's clock in seconds, wrapped (game/line_life_manager.gd)
uniform vec3 neck = vec3(0.0, 1.0, -0.6);
uniform vec3 tail = vec3(0.0, 1.1, 0.6);
uniform vec3 front = vec3(0.0, 0.87, -0.5);
uniform vec3 hind = vec3(0.0, 0.89, 0.5);
uniform float graze = 1.2;        // the turn of the neck that puts the muzzle on the ground
uniform float stride = 0.6;       // metres a leg covers in a step
uniform float patchy = 0.4;       // share of these animals with patches of a second colour
uniform float patch_scale = 2.2;  // patches per metre
uniform float tail_rate = 3.2;
uniform bool watchful = false;
instance uniform vec4 who = vec4(0.5, 1.0, 0.0, 1.0);        // seed, size, when it sets off (people's clock), seconds it takes
instance uniform vec4 from_at = vec4(0.0);                    // where it was, w: the way it faced
instance uniform vec4 to_at = vec4(0.0);                      // where it goes, w: the way it will face
instance uniform vec4 bank = vec4(0.3, 0.0, 0.7, 0.0);        // share of the way and height at the shoulder of the bed, and at its foot
instance uniform vec4 doing = vec4(0.0);                      // 0 grazes, 1 head up: before, and there
uniform vec3 coats[6];
varying vec3 coat_a;
varying vec3 coat_b;
varying vec3 rest;
varying float wet;

vec2 turn(vec2 p, float angle) {
	float c = cos(angle), s = sin(angle);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

float hash3(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash3(i), hash3(i + vec3(1, 0, 0)), f.x), mix(hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), f.x), mix(hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	float seed = who.x;
	vec4 rnd = fract(seed * vec4(13.37, 71.13, 151.7, 313.3) + vec4(0.11, 0.37, 0.71, 0.5));
	float since = mod(line_life_clock - who.z + 64.0, 4096.0) - 64.0;
	float q = clamp(since / max(who.w, 0.1), 0.0, 1.0);
	q = mix(q, smoothstep(0.0, 1.0, q), 0.25);
	vec2 way = to_at.xz - from_at.xz;
	float far_ = length(way);
	float walks = step(0.3, far_) * smoothstep(0.0, 0.06, q) * (1.0 - smoothstep(0.95, 1.0, q));
	vec3 place = vec3(from_at.xz + way * q, 0.0).xzy;
	place.y = q < bank.x ? mix(from_at.y, bank.y, q / max(bank.x, 0.001)) : (q < bank.z ? mix(bank.y, bank.w, (q - bank.x) / max(bank.z - bank.x, 0.001)) : mix(bank.w, to_at.y, (q - bank.z) / max(1.0 - bank.z, 0.001)));
	// It turns to the way it goes in the first steps, and in the last to the way it will stand.
	float to = far_ > 0.3 ? atan(-way.x, -way.y) : to_at.w;
	float first = smoothstep(0.0, 0.14, q), last = smoothstep(0.88, 1.0, q);
	float heading = from_at.w + (mod(to - from_at.w + PI, TAU) - PI) * first;
	heading += (mod(to_at.w - heading + PI, TAU) - PI) * last;
	float what = q < 0.5 ? doing.x : doing.y;
	float up = q <= 0.0 ? doing.x : (q >= 1.0 ? doing.y : mix(mix(doing.x, 1.0, first), doing.y, last));
	float t = line_life_clock + seed * 50.0;
	float part = floor(UV.x * 8.0);
	float w = UV.y;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	rest = VERTEX * patch_scale + vec3(seed * 37.0, seed * 11.0, seed * 23.0);
	vec4 own = fract(seed * vec4(13.37, 71.13, 151.7, 313.3) + vec4(0.11, 0.37, 0.71, 0.5));
	coat_a = coats[int(own.x * 5.999)];
	coat_b = own.w < patchy ? coats[int(own.y * 5.999)] : coat_a;

	vec3 feet = (MODEL_MATRIX * vec4(place, 1.0)).xyz;
	vec3 to_eye = line_life_eye.xyz - feet;
	float eye_far = mix(1.0e6, length(to_eye.xz), step(0.5, line_life_eye.w));
	float own_scale = who.y;
	vec2 eye_dir = vec2(dot(MODEL_MATRIX[0].xyz, to_eye), dot(MODEL_MATRIX[2].xyz, to_eye));
	float eye_yaw = atan(-eye_dir.x, -eye_dir.y);
	float noticed = (watchful ? 1.0 : 0.0) * (1.0 - smoothstep(50.0, 90.0, eye_far));

	float raining = 0.0;
	if (weather_ground_any() > 0.0) { raining = smoothstep(0.1, 0.3, weather_ground(feet.xz).a); }

	// ---- on its way: legs from the distance covered
	float phase = far_ * q / max(2.0 * stride * own_scale, 0.05);

	// ---- head: down at the grass, lifted now and then
	float lifts = smoothstep(0.7, 0.92, sin(t * (0.1 + 0.07 * rnd.x) + rnd.y * TAU));
	float grazing = (1.0 - up) * (1.0 - walks);
	float down = grazing * graze * (1.0 - lifts) + grazing * 0.05 * sin(t * 2.6 + rnd.x * 9.0) * (1.0 - lifts)
		+ walks * (0.12 + 0.05 * sin(phase * 2.0 * TAU)) + 0.03 * sin(t * 0.6 + rnd.y * 9.0);
	float head_yaw = 0.22 * sin(t * 0.31 + rnd.z * TAU) * (1.0 - noticed) + clamp(eye_yaw, -1.2, 1.2) * noticed * 0.85;
	if (part > 0.5 && part < 1.5) {
		v.yz = neck.yz + turn(v.yz - neck.yz, -down * w); n.yz = turn(n.yz, -down * w);
		v.xz = neck.xz + turn(v.xz - neck.xz, -head_yaw * w); n.xz = turn(n.xz, -head_yaw * w);
	}
	// ---- tail: swishes in bursts
	if (part > 1.5 && part < 2.5) {
		float burst = smoothstep(-0.1, 0.6, sin(t * 0.43 + rnd.x * TAU));
		float swish = 0.55 * sin(t * tail_rate + rnd.y * TAU) * burst * w;
		v.xy = tail.xy + turn(v.xy - tail.xy, swish); n.xy = turn(n.xy, swish);
	}
	// ---- legs: diagonal pairs together when walking; standing, a hind foot rests now and then
	if (part > 2.5 && part < 6.5) {
		float is_hind = step(4.5, part);
		float left = 1.0 - step(0.5, mod(part - 3.0, 2.0));
		vec3 pivot = mix(front, hind, is_hind);
		float offset = mix(left, 1.0 - left, is_hind) * 0.5;
		float swing = 0.42 * sin((phase + offset) * TAU) * walks;
		v.yz = pivot.yz + turn(v.yz - pivot.yz, swing * w); n.yz = turn(n.yz, swing * w);
	} else {
		// The body rides a little on the legs.
		v.y += 0.012 * sin(phase * 2.0 * TAU) * walks;
	}
	// Breathing flanks.
	v.x *= 1.0 + 0.012 * sin(t * 1.3 + rnd.x * 9.0) * step(part, 0.5);
	v *= own_scale;
	v.xz = turn(v.xz, -heading); n.xz = turn(n.xz, -heading);
	VERTEX = v + place;
	// (A sliver of a triangle can come with no normal at all.)
	NORMAL = dot(n, n) > 1.0e-8 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	// (Wet through while it rains, dry again as the film on everything else goes, not in one step.)
	wet = weather_ground_any() > 0.0 ? max(raining, smoothstep(0.1, 0.7, weather_ground(feet.xz).r)) : 0.0;
}

void fragment() {
	// (Across a leg a few millimetres thick the smoothed normals of the two sides cancel.)
	if (any(isnan(NORMAL)) || dot(NORMAL, NORMAL) < 0.25) { NORMAL = vec3(0.0, 0.0, 1.0); }
	vec3 base = pow(max(COLOR.rgb, vec3(0.0)), vec3(2.2));
	float patch = smoothstep(0.5, 0.58, noise3(rest) * 0.7 + noise3(rest * 2.3) * 0.3);
	vec3 coat = mix(coat_a, coat_b, patch);
	ALBEDO = clamp(base * mix(vec3(1.0), coat / 0.6, COLOR.a), vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.82, 0.45, wet);
	SPECULAR = 0.25;
	ALBEDO *= mix(1.0, 0.7, wet * COLOR.a);
}
