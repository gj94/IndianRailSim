shader_type spatial;
// Water leaving the lower edge of a coach body (game/train_body_drops.gd,
// game/train_body_water.gd): drops in flight, the unbroken neck of a stream, and the splash
// where a drop lands. Clear water, blended over the picture: it shows what is behind it bent
// and turned over, a little of the sky's light by day and the lamps at night; never a white
// bar. Each drop is where it really is: it let go of the lip (or of the foot of a stream's
// neck) `age` seconds ago and has fallen under gravity since, drawn out along its way by its
// speed as the eye and a camera see it. At speed the air along the coach takes it back.
// One MultiMesh instance per drop, neck or splash; the instance's origin is where the water
// let go. COLOR: age at the simulation's step (s), speed there (m/s), radius (m), the fall
// left to the ground (m). INSTANCE_CUSTOM: kind (0 drop, 1 neck, 2 splash, 3 spray off the
// trailing end), seed, the neck's length (m). At speed a falling drop is torn into fine spray
// the air carries back (torn). Presentation only.
// At night falling water takes light only from lamps on its own side of the body (the coach
// shadows the far side's water, and the renderer's shadows do the rest), as faint glints, and
// the far side's water is not seen under the body.
render_mode blend_mix, depth_draw_never, cull_disabled, fog_disabled, ambient_light_disabled, skip_vertex_transform;

#include "res://game/shaders/train_body_holes.gdshaderinc"
// Reads only the camera's wetness, never a place's: no ground or land map sampler bound.
#ifndef WEATHER_GROUND_NO_MAPS
#define WEATHER_GROUND_NO_MAPS
#endif
#include "res://game/shaders/weather_wet.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float since_step = 0.0;
// The lip's height over the rail (the model's frame).
uniform float lip_height = 1.18;
// The layer fading in when a vehicle's water first shows.
uniform float layer_fade = 1.0;
uniform float night = 0.0;
// The air along the coach, m/s (+z of the vehicle).
uniform float air_along = 0.0;
// The sky's light on the water (nothing at night).
uniform vec3 sky_light : source_color = vec3(0.6, 0.64, 0.7);
// A pouring stream (a corner spout's, game/train_body_spouts.gd): drawn this much wider, and
// whiter with the air it carries. 1 and 0 for the water leaving the lower edge.
uniform float stream_width = 1.0;
uniform float stream_light = 0.0;
// ... and the sky caught along its two edges only (clear in the middle: the coach is seen
// through it).
uniform float stream_edge = 0.0;
// The air in a pouring stream scatters a lamp's light: it shows faintly at night under a lamp
// (0 for the drops leaving the lower edge).
uniform float stream_glow = 0.0;
// The lip of the measured section (height, half-width), and where the water leaves the body
// elsewhere (the footsteps under a door: z0, z1, height, half-width in the vehicle model's
// frame; game/train_body_profiles.gd `lips`).
uniform vec2 lip = vec2(0.0);
uniform vec4 lips[8];
uniform int lip_count = 0;
// The drip rails over the doorways (z0, z1, height, half-width of its lip; game/train_body_
// profiles.gd `rails`): the roof's water running down on to a rail is turned aside and leaves
// from its two ends, so the water near a rail's end lets go there, from the rail's height.
uniform vec4 rails[8];
uniform int rail_count = 0;
const float RAIL_END = 0.12;
// 0 for water that leaves a cab front (game/train_body_water.gd front): it is on neither side,
// and is not hidden under the body.
uniform float side_fade = 1.0;
const float GRAVITY = 9.81;
// How much more of the sky falling water shows in light dim against the sky.
const float FALL_DIM_SKY = 0.22;
// What the eye keeps of a moving drop: it is seen drawn out over this long.
const float SHUTTER = 0.014;
// How much of the air's speed falling water picks up, and how soon.
const float AIR_SHARE = 0.6;
const float AIR_TIME = 0.6;

varying vec2 corner;
varying float kind;
varying float seed;
varying float age;
varying float opacity;
varying float neck;
varying float half_width;   // of the quad, metres
varying float half_length;
varying float water;        // the water's own half-width, metres
varying vec3 wide_v;
// The side's outward direction (view space) and its sign in the model's frame.
varying vec3 out_v;
varying float side_sign;
// This drop's share of a lamp's glint now (a falling drop wobbles: it catches a lamp in flashes).
varying float glint;
// How far a drop is torn into spray by fast air (0 whole .. 1 spray), and a pixel at its distance (m).
varying float torn;
varying float speck_px;
// The listed lamps on this side of the body (lamps_this_side).
varying float lamp_mask;

float fall_hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float fall_noise(float x) {
	float i = floor(x), f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(fall_hash(i), fall_hash(i + 1.0), f);
}

// Which of the listed lamps (weather_lights) stand on this side of the body, a bit each (worked
// out once a drop in the vertex stage; lamp_on_side reads it).
float lamps_this_side(mat4 frame, float side) {
	float mask = 0.0;
	for (int i = 0; i < WET_LIGHTS; i++) {
		vec4 p = texelFetch(weather_lights, ivec2(i, 0), 0);
		if (p.w <= 0.0) break;
		if (body_point(frame, p.xyz).x * side >= 1.2) mask += exp2(float(i));
	}
	return mask;
}
bool lamp_on_side(float mask, int i) { return mod(floor(mask / exp2(float(i))), 2.0) > 0.5; }

void vertex() {
	corner = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	// (Kind and seed share their numbers with the instance's local position: game/train_body_pack.gd.)
	kind = mod(INSTANCE_CUSTOM.x, 4.0);
	seed = fract(INSTANCE_CUSTOM.y) / 0.999;
	vec3 inst_local = vec3(floor(INSTANCE_CUSTOM.x / 4.0) / 500.0 - 20.0, floor(INSTANCE_CUSTOM.y) / 1000.0 - 2.0, INSTANCE_CUSTOM.w);
	neck = INSTANCE_CUSTOM.z;
	bool kept = seed < body_keep;
	age = COLOR.r + (kind < 0.5 || kind > 1.5 ? since_step : 0.0);
	float v0 = COLOR.g;
	float r = COLOR.b;
	float left = COLOR.a;
	vec3 origin = MODEL_MATRIX[3].xyz;
	// (The instances carry no turn of their own: the node's axes are MODEL_MATRIX's.)
	mat4 body_frame = body_frame_from(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz), MODEL_MATRIX[3].xyz, inst_local, body_place);
	vec3 up = normalize(MODEL_MATRIX[1].xyz);
	vec3 along = normalize(MODEL_MATRIX[2].xyz);
	if (kind < 1.5 && lip_count > 0) {
		float z = body_point(body_frame, origin).z;
		for (int k = 0; k < lip_count; k++) {
			if (z > lips[k].x && z < lips[k].y) {
				origin += up * (lips[k].z - lip.x) + normalize(MODEL_MATRIX[0].xyz) * (lips[k].w - lip.y);
				left += lips[k].z - lip.x;
			}
		}
	}
	if (kind < 1.5 && rail_count > 0) {
		vec3 m = body_point(body_frame, origin);
		for (int k = 0; k < rail_count; k++) {
			vec4 rail = rails[k];
			if (abs(m.z - rail.x) < RAIL_END || abs(m.z - rail.y) < RAIL_END) {
				origin += up * (rail.z - m.y) + normalize(MODEL_MATRIX[0].xyz) * (rail.w - abs(m.x));
				left += rail.z - m.y;
				break;
			}
		}
	}
	float gale = abs(air_along) * AIR_SHARE;
	float pixel = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	vec3 centre;
	vec3 going = -up;
	vec3 wide;
	opacity = 1.0;
	torn = 0.0;
	speck_px = 0.0;
	if (kind < 0.5) {
		float h = v0 * age + 0.5 * GRAVITY * age * age;
		float taken = 1.0 - exp(-age / AIR_TIME);
		vec3 velocity = -up * (v0 + GRAVITY * age) + along * air_along * AIR_SHARE * taken;
		centre = origin - up * h + along * air_along * AIR_SHARE * (age - AIR_TIME * taken);
		going = normalize(velocity);
		half_length = r * 1.5 + length(velocity) * SHUTTER * 0.5;
		water = r * 1.2 * stream_width;
		// Drawn out along its way it is fainter. In fast air it is torn into fine spray that the
		// air carries back, spreading and thinning, and is gone within a metre or two.
		torn = smoothstep(0.25, 0.9, gale * age * 0.5);
		float spread = torn * (0.012 + 0.05 * gale * age * 0.5);
		half_length += spread * 1.6;
		opacity = mix(clamp(r * 3.4 / (2.0 * half_length), 0.3, 1.0), 0.8, torn) * (1.0 - smoothstep(1.2, 3.2, gale * age * 0.5));
		if (h > left) opacity = 0.0;
	} else if (kind < 1.5) {
		// A stream's neck: from the lip to its foot (shorter in moving air, which tears it).
		float length_m = neck / (1.0 + gale * 0.25);
		centre = origin - up * length_m * 0.5 + along * air_along * AIR_SHARE * 0.004;
		half_length = length_m * 0.5;
		water = r * stream_width;
		opacity = 1.0 - smoothstep(4.0, 12.0, gale);
	} else if (kind > 2.5) {
		// Spray torn off the trailing end (the side's running water, the roof's): taken back by
		// the air at once, falling as it goes, spreading and thinning; gone in half a second.
		float taken = 1.0 - exp(-age / 0.12);
		vec3 velocity = along * air_along * 0.5 * taken - up * GRAVITY * age;
		centre = origin + along * air_along * 0.5 * (age - 0.12 * taken) - up * 0.5 * GRAVITY * age * age;
		going = normalize(velocity + up * 1e-4);
		torn = 1.0;
		float sp = 0.015 + 0.3 * age;
		half_length = sp * 1.6 + length(velocity) * SHUTTER * 0.5;
		water = sp;
		opacity = 0.75 * (1.0 - smoothstep(0.12, 0.45, age)) * smoothstep(5.0, 15.0, gale);
		if (0.5 * GRAVITY * age * age > left) opacity = 0.0;
	} else {
		centre = origin + up * 0.03;
		half_length = 0.035;
		water = 0.05;
		opacity = 1.0 - smoothstep(2.0, 6.0, gale);
		going = up;
	}
	vec3 to_eye = CAMERA_POSITION_WORLD - centre;
	wide = normalize(cross(going, to_eye) + vec3(1e-5));
	float px = length(to_eye) * pixel;
	// (Never thinner than a pixel and a half: its light is shared out over the wider streak.)
	half_width = kind < 1.5 ? max(water * 1.6, px * 0.9) : water;
	if (kind < 1.5) opacity *= min(1.0, water * 1.6 / (px * 0.9));
	// (Spray: as wide as it has spread; its droplets are drawn as they are, not the quad.)
	if ((kind < 0.5 || kind > 2.5) && torn > 0.0) { half_width = max(half_width, torn * (0.012 + 0.03 * gale * age * 0.5)); speck_px = px; }
	opacity *= (1.0 - smoothstep(30.0, 50.0, length(to_eye))) * layer_fade;
	// Under an open doorway little reaches the lip: only the rain on the threshold.
	vec3 at_m = body_point(body_frame, origin);
	if (hole_count > 0 && seed > lip_under_hole(at_m, lip_height)) opacity = 0.0;
	// The far side's water is behind the body: not seen under it either. (From the line's own
	// axis, beyond an end, both sides are seen.)
	side_sign = at_m.x < 0.0 ? -1.0 : 1.0;
	if (kind < 2.5) opacity *= mix(1.0, smoothstep(-1.9, -1.4, body_point(body_frame, CAMERA_POSITION_WORLD).x * side_sign), side_fade);
	// (Outward: the node's x for a side's tile; for the whole-vehicle spray node, by the side.)
	lamp_mask = lamps_this_side(body_frame, side_sign);
	out_v = (VIEW_MATRIX * vec4(normalize(MODEL_MATRIX[0].xyz) * side_sign * body_place.x, 0.0)).xyz;
	glint = smoothstep(0.55, 1.0, fall_hash(seed * 17.0 + floor(TIME * 9.0 + seed * 5.0)));
	if (!kept) opacity = 0.0;
	if (opacity <= 0.001) { half_width = 0.0; half_length = 0.0; }
	vec3 world = centre + wide * corner.x * half_width + going * corner.y * half_length;
	wide_v = (VIEW_MATRIX * vec4(wide, 0.0)).xyz;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(to_eye, 0.0)).xyz);
}

// The game's lamps that have no light of their own (weather_wet.gdshaderinc weather_lights:
// platform lamps, signals, train lamps) glinting in the water, from this side of the body only.
vec3 fall_lamps(vec3 view_pos, vec3 n, mat4 view_matrix) {
	vec3 v = normalize(-view_pos);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < WET_LIGHTS; i++) {
		vec4 p = texelFetch(weather_lights, ivec2(i, 0), 0);
		if (p.w <= 0.0) break;
		if (!lamp_on_side(lamp_mask, i)) continue;
		vec3 l = (view_matrix * vec4(p.xyz, 1.0)).xyz - view_pos;
		float d2 = max(dot(l, l), 0.25);
		l *= inversesqrt(d2);
		float spec = pow(max(dot(n, normalize(l + v)), 0.0), 90.0);
		sum += texelFetch(weather_lights, ivec2(i, 1), 0).rgb * (p.w * p.w / d2) * (0.01 + spec * (0.2 + 0.9 * glint));
	}
	return sum;
}

void fragment() {
	float shape = 0.0;
	float across = corner.x;
	if (kind < 0.5 || kind > 2.5) {
		// A drop: a rounded head leading, drawn out behind.
		float e = length(vec2(corner.x, corner.y > 0.0 ? corner.y : corner.y * 0.8));
		shape = 1.0 - smoothstep(0.55, 1.0, e);
		if (torn > 0.0) {
			// Torn by the air: the drop's water as a few fine droplets, each its own size and
			// place in the spreading spray, each drawn out a little by its speed; faint, clear.
			vec2 p = vec2(corner.x * half_width, corner.y * half_length);
			float specks = 0.0;
			for (int i = 0; i < 7; i++) {
				float k = seed * 43.0 + float(i) * 5.17;
				vec2 at = vec2((fall_hash(k) - 0.5) * 1.6 * half_width, (fall_hash(k + 1.3) - 0.5) * 1.7 * half_length);
				float size = max(mix(0.0005, 0.0012, fall_hash(k + 2.9)), speck_px * 0.6);
				vec2 off = (p - at) / vec2(size, size + half_length * 0.12);
				specks = max(specks, (1.0 - smoothstep(0.4, 1.0, length(off))) * min(1.0, 0.0011 / size));
			}
			shape = mix(shape, specks, torn);
			across = mix(across, 0.0, torn);
		}
	} else if (kind < 1.5) {
		// The neck: full at the lip, thinning as the water speeds up, swelling and pinching
		// in beads that travel down it, breaking near its foot. No two alike (seed).
		float t = corner.y * 0.5 + 0.5;
		float down = t * half_length * 2.0;
		float travel = down * 55.0 - TIME * (6.0 + 9.0 * sqrt(t)) + seed * 71.0;
		float bead = fall_noise(travel) * 0.65 + fall_noise(travel * 2.3 + 5.0) * 0.35;
		float thin = mix(1.0, 0.42, sqrt(t)) * (0.75 + 0.5 * bead);
		float wander = (fall_noise(down * 9.0 + seed * 13.0 + TIME * 0.6) - 0.5) * 0.004 * t;
		float x = (corner.x * half_width - wander) / max(water * thin, 1e-5);
		// (Whole for its first half, then only where the beads are.)
		float whole = 1.0 - smoothstep(0.45, 1.0, t) * (1.0 - smoothstep(0.38, 0.62, bead));
		shape = (1.0 - smoothstep(0.6, 1.0, abs(x))) * whole * smoothstep(0.0, 0.04, t);
		across = clamp(x, -1.0, 1.0);
	} else {
		// A splash on stone: a few specks thrown up and out, and a breath of mist; gone in a
		// fifth of a second.
		vec2 p = vec2(corner.x * water, (corner.y * 0.5 + 0.5) * half_length * 2.0);
		float pm = max(fwidth(corner.x) * water, 1e-4);
		float specks = 0.0;
		for (int i = 0; i < 6; i++) {
			float k = seed * 31.0 + float(i) * 7.3;
			float a = mix(0.35, 2.79, fall_hash(k));
			float speed = mix(0.35, 1.0, fall_hash(k + 2.1));
			vec2 at = vec2(cos(a), sin(a)) * speed * age - vec2(0.0, 0.5 * GRAVITY * age * age);
			float size = max(mix(0.0012, 0.0022, fall_hash(k + 4.7)), pm * 0.7);
			specks = max(specks, (1.0 - smoothstep(0.5, 1.0, length(p - at) / size)) * min(1.0, 0.002 / size));
		}
		float mist = exp(-dot(p - vec2(0.0, 0.008), p - vec2(0.0, 0.008)) / (0.0004 + age * 0.004)) * 0.09;
		shape = max(specks, mist) * (1.0 - smoothstep(0.1, 0.22, age));
		across = 0.0;
	}
	float alpha = shape * opacity;
	if (alpha < 0.004) discard;
	// What is behind, turned over across the water's width (a lens), a little blurred.
	vec2 grad = vec2(dFdx(corner.x), dFdy(corner.x));
	float per = dot(grad, grad);
	vec2 shift = per > 1e-12 ? grad / per : vec2(0.0);
	vec2 uv = clamp(SCREEN_UV - shift * across * 1.7 / VIEWPORT_SIZE, vec2(0.002), vec2(0.998));
	vec3 behind = textureLod(screen_tex, uv, 1.0).rgb;
	// The sky's light in clear water: most at its edges, where it is bent furthest.
	// (In light dim against the sky, as a storm's by day, the water shows more of the sky than of the
	// dark ballast and underframe behind it: a clear grey-silver thread, never a white rod.)
	float sky_l = dot(sky_light, vec3(0.299, 0.587, 0.114));
	float dim_b = sky_l > 0.01 ? 1.0 - smoothstep(0.15, 0.45, dot(behind, vec3(0.299, 0.587, 0.114)) / sky_l) : 0.0;
	vec3 col = mix(behind, sky_light, (kind > 1.5 ? 0.28 : 0.12 + 0.2 * across * across + stream_light) + FALL_DIM_SKY * dim_b);
	col += sky_light * stream_edge * smoothstep(0.55, 0.85, abs(across)) * (1.0 - smoothstep(0.9, 1.0, abs(across)));
	col *= 1.0 - 0.25 * smoothstep(0.7, 1.0, abs(across));
	ALBEDO = vec3(0.5);
	SPECULAR = 0.5;
	ROUGHNESS = 0.12;
	NORMAL = normalize(NORMAL + wide_v * across * 0.9);
	EMISSION = col + fall_lamps(VERTEX, NORMAL, VIEW_MATRIX) * (kind > 0.5 && kind < 1.5 ? 0.4 : 1.0);
	ALPHA = alpha * 0.9;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		// No N.L: water throws a lamp's light on towards the eye from any side.
		DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR * 0.1;
		vec3 h = normalize(LIGHT + VIEW);
		SPECULAR_LIGHT += ATTENUATION * LIGHT_COLOR * pow(max(dot(NORMAL, h), 0.0), 90.0) * 1.5;
	} else {
		// A lamp: only on its own side of the body (ATTENUATION has its distance and, where the
		// lamp casts them, its shadows), a breath of light in the water and a glint now and then.
		float lit = smoothstep(-0.2, 0.2, dot(LIGHT, out_v));
		DIFFUSE_LIGHT += ATTENUATION * LIGHT_COLOR * (0.025 + stream_glow) * lit;
		vec3 h = normalize(LIGHT + VIEW);
		float neck_share = kind > 0.5 && kind < 1.5 ? 0.4 : 1.0;
		SPECULAR_LIGHT += ATTENUATION * LIGHT_COLOR * pow(max(dot(NORMAL, h), 0.0), 90.0) * (0.2 + 0.9 * glint) * lit * neck_share;
	}
}
