shader_type spatial;
// Animals beside the line (docs/line-life.md, game/line_life.gd): cattle, buffalo, goats,
// dogs and hens from tools/blender/scenery_line_life.py, moved here with no skeleton and no
// script. Each vertex says which part it belongs to (UV.x: 0 body, 1 neck and head, 2 tail,
// 3-6 the legs) and how far it follows that part's joint (UV.y); the joints are uniforms
// (assets/models/line_life/line_life.json). Vertex colour: RGB the baked colour (sRGB), A how
// much of the coat it takes.
// Instance custom data (line_life.gd):
//   r  seed 0..1 (coat, size of movements, timing)
//   g  metres of path: 0 stays; otherwise walks its own -Z from -g/2 to +g/2 and begins again
//   b  0 grazes (head down, lifted now and then), 1 stands with the head up, 2 pecks about (a hen);
//      plus up to .4 that only changes the coat (animals led together share a seed)
//   a  1 + 4 x out at night too + 8 x out in the rain too + 16 x led along the path by
//      somebody: it keeps that walker's pace and place (the figure shader's rule, from the
//      same seed), a few metres ahead of them
#include "res://game/shaders/weather_ground.gdshaderinc"
global uniform vec4 line_life_eye;
global uniform float train_night_glow;
global uniform vec4 chaos_water;             // a flood on the line (game/chaos/flood.gd): xz its middle, y its surface, w how far it reaches (0: none)
global uniform float line_life_hour;         // the railway's hour of the day
global uniform float line_life_clock;        // the people's clock in seconds, wrapped (game/line_life_manager.gd)
uniform vec3 neck = vec3(0.0, 1.0, -0.6);
uniform vec3 tail = vec3(0.0, 1.1, 0.6);
uniform vec3 front = vec3(0.0, 0.87, -0.5);
uniform vec3 hind = vec3(0.0, 0.89, 0.5);
uniform float graze = 1.2;        // the turn of the neck that puts the muzzle on the ground
uniform float stride = 0.6;       // metres a leg covers in a step
uniform float speed = 0.8;        // m/s on a path
uniform float patchy = 0.4;       // share of these animals with patches of a second colour
uniform float patch_scale = 2.2;  // patches per metre
uniform float tail_rate = 3.2;
uniform bool watchful = false;    // turns its head to the train (a dog)
uniform vec3 coats[6];
varying vec3 coat_a;
varying vec3 coat_b;
varying vec3 rest;
varying float fade;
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
	float seed = INSTANCE_CUSTOM.r;
	vec4 rnd = fract(seed * vec4(13.37, 71.13, 151.7, 313.3) + vec4(0.11, 0.37, 0.71, 0.5));
	float flags = INSTANCE_CUSTOM.a;
	float led = step(15.5, flags); flags -= 16.0 * led;
	float rain_too = step(7.5, flags); flags -= 8.0 * rain_too;
	float night_too = step(3.5, flags); flags -= 4.0 * night_too;
	fade = clamp(flags, 0.0, 1.0);
	float what = floor(INSTANCE_CUSTOM.b + 0.5);
	float path = INSTANCE_CUSTOM.g;
	float walks = step(0.5, path);
	float t = line_life_clock + seed * 50.0;
	float part = floor(UV.x * 8.0);
	float w = UV.y;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	rest = VERTEX * patch_scale + vec3(seed * 37.0, seed * 11.0, seed * 23.0) + vec3(INSTANCE_CUSTOM.b * 17.0);
	float variety = INSTANCE_CUSTOM.b - what;
	vec4 own = fract((seed + variety * 3.71) * vec4(13.37, 71.13, 151.7, 313.3) + vec4(0.11, 0.37, 0.71, 0.5));
	coat_a = coats[int(own.x * 5.999)];
	coat_b = own.w < patchy ? coats[int(own.y * 5.999)] : coat_a;

	vec3 feet = MODEL_MATRIX[3].xyz;
	vec3 to_eye = line_life_eye.xyz - feet;
	float eye_far = mix(1.0e6, length(to_eye.xz), step(0.5, line_life_eye.w));
	float own_scale = max(length(MODEL_MATRIX[0].xyz), 0.01);
	vec2 eye_dir = vec2(dot(MODEL_MATRIX[0].xyz, to_eye), dot(MODEL_MATRIX[2].xyz, to_eye));
	float eye_yaw = atan(-eye_dir.x, -eye_dir.y);
	float noticed = (watchful ? 1.0 : 0.0) * (1.0 - smoothstep(50.0, 90.0, eye_far));

	float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
	float gone = (1.0 - night_too) * step(0.3 + 0.3 * rnd.z, night);
	// (Cattle and goats are led out after six and home before half past six in the evening.)
	float day_hour = line_life_hour + (rnd.z - 0.5);
	gone = max(gone, (1.0 - night_too) * (1.0 - step(6.3, day_hour) * step(day_hour, 18.2)));
	float raining = 0.0;
	if (weather_ground_any() > 0.0) { raining = smoothstep(0.1, 0.3, weather_ground(feet.xz).a); }
	gone = max(gone, (1.0 - rain_too) * step(0.5, raining));

	// ---- along a path: legs from the distance covered
	float pace = mix(speed * (0.9 + 0.2 * rnd.y), 1.05 + 0.35 * rnd.y, led);
	float travel = fract(line_life_clock * pace / max(path, 1.0) + mix(rnd.z, fract(seed * 47.3 + 0.6), led));
	float phase = travel * path / max(2.0 * stride * own_scale, 0.05);
	fade *= mix(1.0, smoothstep(0.0, 0.04, travel) * (1.0 - smoothstep(0.96, 1.0, travel)), walks);

	// ---- head: down at the grass, lifted now and then; a hen pecks
	float lifts = smoothstep(0.7, 0.92, sin(t * (0.1 + 0.07 * rnd.x) + rnd.y * TAU));
	float grazing = step(what, 0.5) * (1.0 - walks);
	float pecking = step(1.5, what);
	float peck = pecking * smoothstep(0.55, 1.0, sin(t * (5.0 + 2.0 * rnd.x))) * smoothstep(-0.2, 0.4, sin(t * 0.7 + rnd.z * TAU));
	float down = grazing * graze * (1.0 - lifts) + grazing * 0.05 * sin(t * 2.6 + rnd.x * 9.0) * (1.0 - lifts) + peck * graze
		+ walks * (0.12 + 0.05 * sin(phase * 2.0 * TAU)) + 0.03 * sin(t * 0.6 + rnd.y * 9.0);
	float head_yaw = 0.22 * sin(t * 0.31 + rnd.z * TAU) * (1.0 - noticed) + clamp(eye_yaw, -1.2, 1.2) * noticed * 0.85
		+ pecking * 0.5 * sin(t * 1.9 + rnd.x * 9.0);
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
		// The body rides a little on the legs; a hen tips forward to peck.
		v.y += 0.012 * sin(phase * 2.0 * TAU) * walks;
		float tip = peck * 0.5;
		v.yz = front.yz + turn(v.yz - front.yz, -tip); n.yz = turn(n.yz, -tip);
	}
	// Breathing flanks.
	v.x *= 1.0 + 0.012 * sin(t * 1.3 + rnd.x * 9.0) * step(part, 0.5);
	v.z -= (travel - 0.5) * path / own_scale * walks;
	if (chaos_water.w > 0.0 && MODEL_MATRIX[3].y < chaos_water.y - 0.08 && distance(MODEL_MATRIX[3].xz, chaos_water.xz) < chaos_water.w) { gone = 1.0; } // nobody stands in it
	VERTEX = v * (1.0 - gone);
	// (A sliver of a triangle can come with no normal at all.)
	NORMAL = dot(n, n) > 1.0e-8 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	// (Wet through while it rains, dry again as the film on everything else goes, not in one step.)
	wet = weather_ground_any() > 0.0 ? max(raining, smoothstep(0.1, 0.7, weather_ground(feet.xz).r)) : 0.0;
}

void fragment() {
	if (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) > fade) { discard; }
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
