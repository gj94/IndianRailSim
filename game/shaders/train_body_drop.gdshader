shader_type spatial;
// One drop of rain on a coach side seen from outside (game/train_body_drops.gd,
// game/train_body_water.gd): a quad lying on the body drawn as a small clear lens, as the
// windscreen's drops are (glass_drop.gdshader). Clear water has no colour of its own: what
// shows a drop on paint is the paint beneath it, a little magnified and shifted (a stripe's
// edge, a letter), darker along its lower rim where the light is bent away, lighter low inside
// it where the drop gathers the sky's light on to the paint, and the sky or a lamp mirrored
// along its upper rim. So ALBEDO is nothing, the picture behind goes out as EMISSION, and the
// renderer's own lamps do their mirror. A running drop is a round head with a short neck and,
// behind that, the droplets it has left along its track: each stays where it was left on the
// body and dwindles as the head runs on. Never a line. Presentation only.
// The quad is drawn without the depth test and kept to the body by the depth behind it: the
// measured side is a few millimetres off the model here and there (doors, window rubbers),
// and a drop hidden in the paint would be wrong.
render_mode blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// Reads only the camera's wetness, never a place's: no ground or land map sampler bound.
#ifndef WEATHER_GROUND_NO_MAPS
#define WEATHER_GROUND_NO_MAPS
#endif
#include "res://game/shaders/weather_wet.gdshaderinc"
#include "res://game/shaders/train_body_holes.gdshaderinc"

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
// Seconds since the simulation's last step (30 a second): drops move on with their speed.
uniform float since_step = 0.0;
uniform float night = 0.0;
// How strongly a drop magnifies what is under it, and how much light it gathers low inside.
uniform float magnify = 0.5;
uniform float gather = 0.6;
uniform float shade = 0.38;
// The sky's light, mirrored on a drop's upper rim (nothing at night: the lamps are the renderer's).
uniform vec3 sky_light : source_color = vec3(0.7, 0.74, 0.8);
uniform float min_pixels = 2.2;
// How hard it rains, 0..1: the droplets a running drop leaves run together in a downpour.
uniform float flow = 0.0;
// The share of running drops that leave a streak in heavy rain (those with a seed below it).
uniform float streak_share = 0.16;
// How much of a drop on paint is drawn (1 at a stand; less at speed, game/train_body_water.gd).
uniform float paint_keep = 1.0;
// The layer fading in when a vehicle's water first shows (game/train_body_water.gd).
uniform float layer_fade = 1.0;
uniform int debug_solid = 0;
// A lamp's glint in a drop against the lamp's radiance.
const float GLINT = 0.5;
// A lamp mirrored along a wet track, against the lamp's radiance.
const float TRACK_LAMP = 0.08;
// The sky's highlight in a drop on paint that is dim against the sky, against the sky's light.
const float SKY_SPOT = 1.8;
// The sky caught along a run's wet track in light dim against the sky.
const float TRACK_SKY = 0.5;
// The most a track and a head's sky highlight may lift what lies under them, as a step in the
// picture's own (about square-root) brightness: modest on any paint, in any light.
const float TRACK_CAP = 0.14;
// How much higher the track's cap goes in a cloudburst (rain 1.0).
const float TRACK_CAP_STORM = 0.035;
// The darker companion of a track and a head's rim on pale paint: a step down in square-root brightness.
const float TRACK_SHADE = 0.12;
// How much wider a run's wet film is on pale, well-lit paint (seen by its darker side).
const float FILM_WIDE = 2.6;
const float HEAD_CAP = 0.25;
// Window glass lying glass_in metres in from the measured side (z0, z1, y0, y1 in the vehicle
// model's frame; game/train_body_profiles.gd `glass`): a drop whose middle is on it is drawn on
// the glass.
uniform vec4 glass[48];
// Each pane's side, as the holes' (+1 the +x side, -1 the -x side, 0 both).
uniform float glass_side[48];
uniform int glass_count = 0;
uniform float glass_in = 0.0;
// A pane's own depth in from the side where it differs (above 0), else glass_in.
uniform float glass_deep[48];
// The drip rails over the doorways (z0, z1, height, half-width; game/train_body_profiles.gd
// `rails`): nothing that ran down from above a rail goes on below it over the doorway.
uniform vec4 rails[8];
uniform int rail_count = 0;
// (Locomotives.) A drop with nothing behind it nearer than this (metres) is not on the body: seen
// edge-on from beside a cab, a side's drops would otherwise lie across the sky beyond it.
uniform float far_behind = 1e6;

// Is a model-frame point on a pane?
bool on_body_glass(vec3 m) {
	for (int g = 0; g < glass_count; g++) {
		vec4 o = glass[g];
		if (glass_side[g] != 0.0 && glass_side[g] * m.x <= 0.0) continue;
		if (m.z > o.x && m.z < o.y && m.y > o.z && m.y < o.w) return true;
	}
	return false;
}

varying vec2 local;
// (Packed, for the renderer's limit on varyings: stretch, seed, how far it has run (path),
// the drawn head's radius (m); how strongly it is shown, the true head radius (m).)
varying vec4 drop_a;
varying vec2 drop_b;
#define stretch drop_a.x
#define seed drop_a.y
#define path drop_a.z
#define radius drop_a.w
#define shown drop_b.x
#define true_radius drop_b.y
// 1 while a drop is a pixel or more across its radius, 0 well under a pixel.
// x: 1 while a drop is a pixel or more across its radius, 0 well under a pixel (far fade);
// y: the listed lamps on this side of the body (lamps_this_side).
varying vec2 far_lamps;
varying vec2 up_q;
varying vec3 axis_x;
varying vec3 axis_y;
varying vec3 axis_n;
varying vec3 up_view;
// How tight a lamp's glint on the crown is: never smaller than about a pixel (a real glint is
// a point of the lamp's own brightness, far smaller than a pixel, yet the eye sees it).
// The world to the vehicle model's frame, from this node: its three rows (xyz, w the offset).
varying vec4 frame_x;
varying vec4 frame_y;
varying vec4 frame_z;
varying float glint_e;
varying float glint_k;
// How much of a wet track is here, for the lamps with lights of their own (light()).
varying float track_k;
varying float on_glass;

float drop_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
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

// Drops are drawn this much larger than they are (game/train_body_drops.gd VISUAL).
const float DROP_VISUAL = 1.5;

void vertex() {
	local = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	// (The radius shares its number with the drop's local x, the stretch is its drawn length over
	// its drawn radius, the way is one angle: game/train_body_pack.gd.)
	float radius_m = mod(INSTANCE_CUSTOM.x, 8.0) * 0.001;
	vec3 inst_local = vec3(floor(INSTANCE_CUSTOM.x / 8.0) / 500.0 - 20.0, INSTANCE_CUSTOM.y, COLOR.a);
	stretch = max(COLOR.g / max(radius_m * DROP_VISUAL, 1e-6), 1.0);
	// (The seed shares its number with the slope of the side there: 256 seeds, and the side's
	// outward normal's upward part in the fraction; game/train_body_water.gd fill_drops.)
	seed = floor(INSTANCE_CUSTOM.z) / 256.0;
	if (seed >= body_keep) VERTEX = vec3(0.0);
	float normal_up = clamp(fract(INSTANCE_CUSTOM.z) / 0.99, 0.0, 1.0) * 2.0 - 1.0;
	up_q = vec2(sin(COLOR.b), cos(COLOR.b));
	radius = COLOR.g / stretch;
	true_radius = radius;
	// Never drawn smaller than min_pixels across its radius: from a platform a real bead is a
	// pixel or two, yet the eye sees each as a soft bead. It is fainter for it (shown).
	float pixel = length((MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz) * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float grow = clamp(min_pixels * pixel / max(radius, 1e-5), 1.0, 3.0);
	float drawn = 1.0 + (stretch - 1.0) / grow;
	VERTEX.x *= grow * drawn / stretch;
	VERTEX.y *= grow;
	shown = mix(1.0, 1.0 / grow, 0.6);
	// Under about a pixel a drop loses its contrast and is gone (by 10-15 m for most): what is
	// left at a distance is the body's own wet gloss, not dots held at two pixels.
	far_lamps.x = smoothstep(0.35, 1.1, radius / max(pixel, 1e-6));
	shown *= far_lamps.x;
	float length_m = COLOR.g * grow * drawn / stretch;
	stretch = drawn;
	radius *= grow;
	// (The quad's x axis is the way the drop is going, length_m metres long.)
	float moved = COLOR.r * since_step;
	VERTEX.x += moved / max(length_m, 1e-4);
	path = INSTANCE_CUSTOM.w + moved;
	axis_x = normalize(mat3(MODELVIEW_MATRIX) * vec3(1.0, 0.0, 0.0));
	axis_y = normalize(mat3(MODELVIEW_MATRIX) * vec3(0.0, 1.0, 0.0));
	axis_n = normalize(mat3(MODELVIEW_MATRIX) * vec3(0.0, 0.0, 1.0));
	up_view = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	// The body frame from this node itself (one material serves every car): the quad's axes are
	// the drop's way, across it and the side's normal; with the side's slope they give the
	// node's own axes (train_body_holes.gdshaderinc).
	vec3 qx = normalize(MODEL_MATRIX[0].xyz);
	vec3 qy = normalize(MODEL_MATRIX[1].xyz);
	vec3 qz = normalize(MODEL_MATRIX[2].xyz);
	vec3 along_w = qx * up_q.y - qy * up_q.x;
	vec3 slope_w = qx * up_q.x + qy * up_q.y;
	float normal_out = sqrt(max(1.0 - normal_up * normal_up, 0.0));
	mat4 body_frame = body_frame_from(qz * normal_out - slope_w * normal_up, qz * normal_up + slope_w * normal_out, along_w, MODEL_MATRIX[3].xyz, inst_local, body_place);
	// Nothing runs on below an open hole from above it.
	frame_x = vec4(body_frame[0].x, body_frame[1].x, body_frame[2].x, body_frame[3].x);
	frame_y = vec4(body_frame[0].y, body_frame[1].y, body_frame[2].y, body_frame[3].y);
	frame_z = vec4(body_frame[0].z, body_frame[1].z, body_frame[2].z, body_frame[3].z);
	far_lamps.y = lamps_this_side(body_frame, body_point(body_frame, MODEL_MATRIX[3].xyz).x < 0.0 ? -1.0 : 1.0);
	if (hole_count > 0 && COLOR.r > 0.01 && below_body_hole(body_point(body_frame, MODEL_MATRIX[3].xyz), normalize(body_dir(body_frame, MODEL_MATRIX[0].xyz)), INSTANCE_CUSTOM.w)) VERTEX = vec3(0.0);
	if (rail_count > 0 && COLOR.r > 0.01) {
		vec3 at_r = body_point(body_frame, MODEL_MATRIX[3].xyz);
		vec3 dir_r = normalize(body_dir(body_frame, MODEL_MATRIX[0].xyz));
		for (int k = 0; k < rail_count; k++) {
			vec4 rail = rails[k];
			if (dir_r.y > -0.05 || at_r.y >= rail.z || at_r.y < rail.z - 2.4) continue;
			float zr = at_r.z - dir_r.z * (rail.z - at_r.y) / -dir_r.y;
			// (Runs only: the door keeps the beads the rain puts on it.)
			if (zr > rail.x && zr < rail.y) VERTEX = vec3(0.0);
		}
	}
	on_glass = 0.0;
	if (glass_count > 0) {
		vec3 middle_at = body_point(body_frame, MODEL_MATRIX[3].xyz);
		for (int g = 0; g < glass_count; g++) {
			vec4 o = glass[g];
			if (glass_side[g] != 0.0 && glass_side[g] * middle_at.x <= 0.0) continue;
			if (middle_at.z > o.x && middle_at.z < o.y && middle_at.y > o.z && middle_at.y < o.w) {
				// (The quad's z axis is the side's normal, as long as the drop's drawn radius.)
				VERTEX.z -= (glass_deep[g] > 0.0 ? glass_deep[g] : glass_in) / max(length(MODEL_MATRIX[2].xyz), 1e-5);
				on_glass = 1.0;
				break;
			}
		}
	}
	// Only from outside: through a window of the coach you sit in they were white discs, for the lens looks at the picture behind it
	// as if that were the paint (the water on the window itself is coach_window_rain.gdshader).
	if (dot(qz, CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) < 0.0) VERTEX = vec3(0.0);
}

// The lamp a crown point mirrors, as the eye sees it: a lobe a little over a pixel wide on the
// drop (glint_e) at the lamp's colour; gone with distance from the lamp (its image shrinks
// below a pixel's worth of light) and behind the body.
float drop_glint(vec3 n, vec3 l, vec3 v) {
	return pow(max(dot(n, normalize(l + v)), 0.0), glint_e) * step(0.0, dot(n, l));
}

// The game's lamps without lights of their own (weather_lights: platform lamps, signals, train
// lamps) glinting in the drop, only those on this side of the body.
vec3 drop_lamps(vec3 view_pos, vec3 n, mat4 view_matrix, mat4 inv_view) {
	vec3 v = normalize(-view_pos);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < WET_LIGHTS; i++) {
		vec4 p = texelFetch(weather_lights, ivec2(i, 0), 0);
		if (p.w <= 0.0) break;
		if (!lamp_on_side(far_lamps.y, i)) continue;
		vec3 l = (view_matrix * vec4(p.xyz, 1.0)).xyz - view_pos;
		float d2 = max(dot(l, l), 0.25);
		sum += texelFetch(weather_lights, ivec2(i, 1), 0).rgb * drop_glint(n, l * inversesqrt(d2), v) * GLINT * min(1.0, 12.0 / d2);
	}
	return sum;
}

// A wet track is a thin cylinder of water lying along xis (view space): it mirrors a lamp all
// along its length wherever the lamp's half-vector is square to it, as a thin line of the lamp's
// colour (the listed lamps; lamps with lights of their own do the same in light()).
float track_glint(vec3 h, vec3 axis) {
	float c = dot(h, axis);
	return pow(max(1.0 - c * c, 0.0), 30.0);
}
vec3 track_lamps(vec3 view_pos, vec3 axis, mat4 view_matrix) {
	vec3 v = normalize(-view_pos);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < WET_LIGHTS; i++) {
		vec4 p = texelFetch(weather_lights, ivec2(i, 0), 0);
		if (p.w <= 0.0) break;
		if (!lamp_on_side(far_lamps.y, i)) continue;
		vec3 l = (view_matrix * vec4(p.xyz, 1.0)).xyz - view_pos;
		float d2 = max(dot(l, l), 0.25);
		sum += texelFetch(weather_lights, ivec2(i, 1), 0).rgb * track_glint(normalize(l * inversesqrt(d2) + v), axis) * TRACK_LAMP * min(1.0, 12.0 / d2);
	}
	return sum;
}

// How far a run has drifted sideways at `x` metres along its track (metres): slow uneven noise of a
// few millimetres (two scales, no regular wave), and now and then a short step of a few
// millimetres where it met a seam. Its own for each run (seed).
float drift_noise(float x) {
	float i = floor(x);
	float f = fract(x);
	return mix(drop_hash(vec2(i, 11.7)), drop_hash(vec2(i + 1.0, 11.7)), f * f * (3.0 - 2.0 * f)) - 0.5;
}
float run_drift(float x, float s) {
	float amp = mix(0.003, 0.011, drop_hash(vec2(s * 41.0, 2.0)));
	float slow = drift_noise(x / 0.22 + s * 53.0) * 0.75 + drift_noise(x / 0.08 + s * 17.0) * 0.25;
	float seg = x / 0.35 + s * 7.0;
	float seam = floor(seg);
	float here = drop_hash(vec2(seam, s * 29.0)) > 0.8 ? (drop_hash(vec2(seam, s * 31.0)) - 0.5) * 0.008 : 0.0;
	float before = drop_hash(vec2(seam - 1.0, s * 29.0)) > 0.8 ? (drop_hash(vec2(seam - 1.0, s * 31.0)) - 0.5) * 0.008 : 0.0;
	return slow * 2.0 * amp + mix(before, here, smoothstep(0.0, 0.03, fract(seg) * 0.35));
}

// The share of a brightness lum left when it is lowered by step in square-root brightness.
float cap_down(float lum, float step_down) {
	float l = max(lum, 1e-5);
	float s = max(sqrt(l) - step_down, 0.0);
	return s * s / l;
}

// The light (linear) that lifts a brightness lum by step in square-root brightness.
float cap_step(float lum, float step_up) {
	float s = sqrt(max(lum, 0.0)) + step_up;
	return s * s - max(lum, 0.0);
}

void fragment() {
	// q in drop radii: x along the motion (head at +x), y across.
	vec2 q = vec2(local.x * stretch, local.y);
	vec2 head = vec2(stretch - 1.0, 0.0);
	vec2 lens = q - head;
	float d = length(lens);
	// The middle of the water nearest the pixel, in the quad's own coordinates.
	vec2 middle = vec2(head.x / stretch, 0.0);
	float small = 0.0;
	float fade = 1.0;
	float thread = 0.0;
	// In light dim against the sky (a storm by day) a run's track is a thin continuous wet line that
	// catches the sky faintly, breaking into beads only at its old end (track_glow: how much of
	// the sky it catches here; track_alpha: its share of a pixel where it is thinner than one).
	float sky_lum0 = dot(sky_light, vec3(0.299, 0.587, 0.114));
	float under_early = dot(textureLod(screen_tex, SCREEN_UV, 0.0).rgb, vec3(0.299, 0.587, 0.114));
	float dim_early = sky_lum0 > 0.01 ? 1.0 - smoothstep(0.15, 0.45, under_early / sky_lum0) : 0.0;
	// (On pale, well-lit paint a run's wet film is wider than its bright core: it shows as a slightly
	// darker, glossier band a few millimetres wide; FILM_WIDE times the track.)
	float pale_early = smoothstep(0.03, 0.25, under_early);
	float track_glow = 0.0;
	float track_glow_lamp = 0.0;
	float track_alpha = 1.0;
	// (In a downpour in dim light most of the small beads left along the tracks have run into
	// them: fewer drawn, unevenly.)
	if (dim_early > 0.5 && flow > 0.5 && stretch <= 1.01 && true_radius < 0.0012 && fract(seed * 7.3) > 0.4) discard;
	// A drop on real paint is never a perfect circle.
	d *= 1.0 + 0.07 * sin(atan(lens.y, lens.x) * 3.0 + seed * 40.0);
	float behind_head = head.x - q.x;
	if (stretch > 1.01 && behind_head > 0.0 && d > 1.0) {
		// The neck: the head drawn out to a point over two and a half radii.
		float neck = clamp(1.0 - behind_head / 2.5, 0.0, 1.0);
		float nd = abs(q.y) / max(0.8 * neck, 0.001);
		if (behind_head < 2.5 && nd < 1.0) {
			d = nd; lens = vec2(0.0, q.y / max(0.8 * neck, 0.001)) * 0.8; middle = vec2(local.x, 0.0);
		} else {
			// The droplets left along the track: cells of the track's own length (so each
			// stays where it was left on the body), a droplet in most, each its own size, all on
			// the line the drop ran; smaller the longer ago the head passed. In a downpour
			// they are bigger and closer and run together: a knotted thread of water.
			float pitch = (2.4 - 0.9 * flow) * true_radius;
			float run = path - behind_head * radius;   // metres along the track
			float old = clamp(behind_head / max(2.0 * stretch - 2.0, 0.001), 0.0, 1.0);
			fade = 1.0 - old * old;
			// In light dim against the sky (slow air only, as the streaks) the track is a thin
			// continuous wet line; each run its own strength and length.
			// (At night too: there the lamps, not the sky, are what the track catches.)
			// (At speed as well: short, as the tails are; drops crawl back across the windows.)
			float track = max(dim_early, step(0.5, night)) * smoothstep(0.2, 0.6, flow) * mix(1.0, 0.9, clamp((1.0 - paint_keep) / 0.6, 0.0, 1.0));
			track *= step(old, mix(0.3, 1.0, drop_hash(vec2(seed * 71.0, 3.0))));
			// A run on a real side wanders a little: a slow uneven drift of a few millimetres over
			// tens of centimetres, now and then a short sideways step at a seam; its own for each run,
			// never a wave. The head stays at the end of its own track (no drift there).
			float wander = 0.0;
			if (track > 0.0) wander = (run_drift(run, seed) - run_drift(path, seed)) / max(radius, 1e-5);
			float qy = q.y - wander;
			float first = floor(run / pitch);
			d = 2.0;
			for (int k = -1; k <= 1; k++) {
				float cell = first + float(k);
				float h1 = drop_hash(vec2(cell, seed * 97.0));
				if (h1 > 0.8 + 0.2 * flow) continue;
				// (Along a wet track most of what it left has run into the track: only a few distinct
				// beads, unevenly, near its old end.)
				if (track > 0.5 && (old < 0.55 || drop_hash(vec2(cell + 7.0, seed * 13.0)) > 0.3)) continue;
				float h2 = drop_hash(vec2(cell + 31.0, seed * 53.0));
				float br = mix(0.24, 0.52, h2 * h2) * (1.0 + 0.5 * flow) * sqrt(1.0 - old) * mix(1.0, mix(0.6, 1.4, h1), track);
				// (On the line the drop ran, never to one side of it: the user, 8 December 2026, "when water
				// leaves a tail, the tail cannot zigzag".)
				vec2 at = vec2((cell + 0.3 + 0.4 * h1) * pitch, 0.0);
				vec2 bead = vec2((run - at.x) / radius, qy - at.y) / max(br, 0.001);
				if (length(bead) < d) {
					d = length(bead); lens = bead;
					middle = vec2((head.x - (path - at.x) / radius) / stretch, at.y);
				}
			}
			small = 1.0;
			// In heavy rain the track behind a running drop is a streak of water: an unbroken
			// thread, thicker and thinner along its length, thinning to nothing behind (the
			// user, 9 December 2026: "at heavy rain, there should be streaks of water over
			// the windows"). It lies on the line the drop ran, as the droplets do.
			// Only a few of them (one running drop in six), "just a few, not many".
			float heavy = max(smoothstep(0.3, 0.7, flow) * step(seed, streak_share), track * mix(0.7, 1.3, drop_hash(vec2(seed * 19.0, 5.0))));
			if (heavy > 0.0) {
				// (Thicker and thinner along it: knots a few centimetres apart along a dim light's
				// track, closer in a streak.)
				float along = run / (pitch * mix(1.7, 7.0, track));
				float knots = mix(drop_hash(vec2(floor(along), seed * 29.0)), drop_hash(vec2(floor(along) + 1.0, seed * 29.0)), smoothstep(0.0, 1.0, fract(along)));
				float tw = (0.2 + 0.22 * knots) * heavy * sqrt(1.0 - old);
				// (Never thinner than about half a pixel: fainter instead.)
				tw *= mix(1.0, FILM_WIDE, pale_early * track);
				float tw_px = max(tw, 0.8 * fwidth(q.y));
				float td = abs(qy) / max(tw_px, 0.001);
				if (td < d) {
					d = td; lens = vec2(0.0, qy / max(tw_px, 0.001)) * 0.8; middle = vec2(local.x, 0.0); thread = 1.0;
					track_alpha = tw / max(tw_px, 0.001);
					// (A track two pixels wide or more, close by, catches less per pixel than a hairline far
					// off: close up it is a clear thin film, not a bright line.)
					track_glow = track * (1.0 - old * old) * mix(0.35, 1.0, 1.0 - clamp(tw / (2.0 * fwidth(q.y)), 0.0, 1.0));
					track_glow_lamp = track * (1.0 - old * old);
				}
			}
		}
	}
	if (d > 1.0) discard;
	// No water over an open doorway or grille.
	if (hole_count > 0 && in_body_hole(frame_point(frame_x, frame_y, frame_z, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz), 0.0)) discard;
	// A running drop's tail ends at a pane's edge: on the pane for a drop on it, off it for a drop
	// on the paint.
	if (glass_count > 0 && on_body_glass(frame_point(frame_x, frame_y, frame_z, (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz)) != (on_glass > 0.5)) discard;
	// The body behind: nothing nearer than the drop.
	// (Window glass is not in the depth picture: over a window the saloon is what lies behind,
	// so there is no "too far behind".)
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 scene = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float gap = VERTEX.z - scene.z / scene.w;
	if (gap < -0.03 || gap > far_behind) discard;
	// From inside the vehicle (the side's outward normal points away from the eye) a drop is seen only
	// through a window, with the open air far behind it: a cab's lining lies within those 3 cm of the body
	// or, where the measured body runs lower than the ceiling, a hand's breadth beyond it.
	if (gap < 0.35 && dot(axis_n, VERTEX) > 0.0) discard;
	// On paint (the body is just behind) the drop is drawn whole: the picture of the paint under
	// it, bent. Over a window the glass and its lit saloon are drawn after that picture was
	// taken, so there the drop only shades and brightens what is on the screen.
	float on_paint = 1.0 - smoothstep(0.05, 0.08, gap);
	// (On a measured pane it is over glass, whatever lies close behind it: the picture under it
	// was taken before the glass was drawn.)
	on_paint *= 1.0 - on_glass;
	float aa = max(fwidth(d), 0.02);
	// (A lobe whose half-width on the crown is the larger of a tenth of the drop and a pixel and a
	// half (under TAA a smaller point is lost),
	// dimmer the wider it is drawn: the light of a point spread over a pixel. The droplets of a
	// tail are small and catch little.)
	float glint_w = max(0.12, 1.2 * aa);
	glint_e = clamp(1.386 / pow(1.25 * glint_w, 2.0), 3.0, 80.0);
	glint_k = 0.12 / glint_w * mix(1.0, 0.2, small) * (1.0 - 0.6 * thread) * layer_fade * mix(0.3, 1.0, far_lamps.x);
	// Smaller than a pixel it is gone; beyond 30-45 m all of them are.
	float size = clamp(1.0 / aa, 0.0, 1.0);
	float away = 1.0 - smoothstep(28.0, 45.0, length(VERTEX));
	float edge = 1.0 - smoothstep(1.0 - clamp(aa, 0.1, 0.35), 1.0, d);
	// The paint under the drop, drawn in towards the drop's middle (a magnifier).
	vec2 dx = dFdx(local);
	vec2 dy = dFdy(local);
	float det = dx.x * dy.y - dx.y * dy.x;
	vec2 to_middle = vec2(0.0);
	if (abs(det) > 1e-9) {
		vec2 p = middle - local;
		to_middle = vec2(dy.y * p.x - dy.x * p.y, -dx.y * p.x + dx.x * p.y) / det;
	}
	vec2 uv = clamp(SCREEN_UV + to_middle / VIEWPORT_SIZE * magnify, vec2(0.002), vec2(0.998));
	vec3 col = textureLod(screen_tex, uv, 0.0).rgb;
	// (What lies under the water, for the caps on its highlight and track below.)
	float under_lum = dot(col, vec3(0.299, 0.587, 0.114));
	// Up the side within the drop: -1 its lower edge .. 1 its upper.
	float v = dot(lens, up_q);
	// Lit from above (the sky), a drop on an upright side is darker in its upper half, where its
	// water throws the light on downwards, and bright in a crescent low inside, where that
	// light lands on the paint; a thin dark line runs round its rim.
	// (Under a platform lamp as under the sky: both light it from above, and both scale with the
	// paint's own light.)
	float day = 1.0;
	// How glancing the eye's view of the side is there (the skirt from low down, the side seen
	// along the coach): 0 face on .. 1 at a glance.
	float glancing = 1.0 - smoothstep(0.3, 0.75, abs(dot(axis_n, normalize(VERTEX))));
	// (On pale paint a drop reads mostly by its shade, on dark paint and glass by its light: the
	// crescent can add little to paint that is nearly white already.)
	float pale = smoothstep(0.08, 0.5, dot(col, vec3(0.299, 0.587, 0.114))) * on_paint;
	// (Dark paint: clear water over it is dark too, with one small highlight from the sky; the
	// soft sky arc that reads as a bead on light grey would turn it into a white dot.)
	// (Dim against the sky, not dark in itself: dark paint, or any paint in a storm's dim light,
	// is far darker than the sky a drop mirrors. There a drop is seen by a small bright highlight
	// of the sky and a darker rim.)
	float sky_lum = dot(sky_light, vec3(0.299, 0.587, 0.114));
	float dim_under = sky_lum > 0.01 ? 1.0 - smoothstep(0.15, 0.45, dot(col, vec3(0.299, 0.587, 0.114)) / sky_lum) : 0.0;
	float dark_paint = on_paint * dim_under;
	float upper = shade * mix(0.7, 1.25, pale) * day * smoothstep(-0.15, 0.7, v) * (1.0 - smoothstep(0.75, 1.0, d) * 0.5);
	float crescent = gather * mix(1.3, 0.35, pale) * mix(1.0, 0.6, small) * day * smoothstep(0.15, 0.75, -v) * smoothstep(0.2, 0.7, d) * (1.0 - smoothstep(0.8, 1.0, d)) * (1.0 - 0.7 * glancing);
	float line = 0.3 * (1.0 + 0.6 * dark_paint) * smoothstep(0.8, 0.95, d);
	col *= 1.0 - upper;
	col += col * crescent;
	col *= 1.0 - line;
	// A streak gathers the light along its middle.
	float core = thread * (1.0 - smoothstep(0.0, 0.7, d));
	col += col * core * mix(0.5, 0.12, pale);
	// On pale, well-lit paint water is seen as much by its darker side as by its highlight: a run is a
	// thin lens, so its edges and the wet track behind it are a touch darker (a capped step down in
	// square-root brightness, as the highlight is a capped step up), never a grey line.
	float pale_lit = smoothstep(0.03, 0.25, under_lum);
	float track_edge = thread * smoothstep(0.0, 0.85, d) * (0.6 + 0.4 * track_alpha);
	col *= mix(1.0, cap_down(under_lum, TRACK_SHADE), track_edge * pale_lit);
	// (A head: its rim a little darker again on pale paint.)
	col *= mix(1.0, cap_down(under_lum, TRACK_SHADE * 1.5), (1.0 - small) * (1.0 - thread) * smoothstep(0.55, 0.95, d) * pale_lit);
	// Over glass: how much it darkens what is there, and the light it adds.
	float dim = 1.0 - (1.0 - upper) * (1.0 - line) * (1.0 - 0.12 * track_edge * pale_lit);
	vec3 lit = sky_light * (crescent * 0.12 + core * 0.07);
	ALBEDO = vec3(0.0);
	// (The renderer's own sky mirror on the rim: little over dark paint, where it was a white ring.)
	float specular = 0.5 * (1.0 - 0.7 * dark_paint);
	ROUGHNESS = 0.2;
	// The crown: the surface's own normal tipped outwards towards the rim.
	float tip = min(d, 1.0) * 1.25;
	vec2 out_q = lens / max(length(lens), 1e-4);
	NORMAL = normalize(axis_n * cos(tip) + (axis_x * out_q.x + axis_y * out_q.y) * sin(tip));
	// The sky mirrored in the crown: water mirrors little face on (2 %) and much at a glancing
	// angle, so it shows as a bright arc along the rim that faces the sky.
	// (A softer rise than the true one: the true arc is a tenth of the drop wide, less than a
	// pixel of most drops, and would be lost.)
	vec3 seen = reflect(normalize(VERTEX), NORMAL);
	float glance = 1.0 - max(dot(NORMAL, -normalize(VERTEX)), 0.0);
	float mirror = 0.02 + 0.98 * pow(glance, 4.0);
	// (Seen at a glance, from low down or along the coach, a drop a few pixels across is all rim:
	// the soft arc would turn it pale. There it keeps less of the sky and gathers less light.)
	vec3 shine = sky_light * mirror * smoothstep(0.0, 0.5, dot(seen, up_view)) * mix(0.45, 0.2, small) * shown * (1.0 - 0.8 * glancing);
	// (On paint or glass dim against the sky: the sky mirrored in the upper crown as one compact highlight,
	// far brighter than the paint, and nothing of the pale arc round the rim.)
	// (Never smaller than about a pixel and a half across: under TAA a smaller point is lost.)
	float spot_r = max(0.5, 0.75 * aa);
	float spot = (1.0 - smoothstep(spot_r * 0.3, spot_r, length(lens - up_q * 0.45))) * (1.0 - thread);
	// (and the rest of its upper half a little of the sky, by its tipped crown)
	spot = max(spot, 0.08 * smoothstep(-0.1, 0.5, dot(lens, up_q)) / SKY_SPOT);
	vec3 sky_spot = sky_light * spot * mix(SKY_SPOT, SKY_SPOT * 0.5, small) * mix(0.25, 1.0, smoothstep(0.0009, 0.0022, true_radius)) * sqrt(shown) * (1.0 - 0.6 * glancing);
	// (Capped: a head's highlight is a crisp point a modest step above what it lies on, never a
	// white comet in brighter light; a small floor keeps it on near-black paint.)
	sky_spot *= min(1.0, cap_step(under_lum, HEAD_CAP) / max(dot(sky_spot, vec3(0.299, 0.587, 0.114)), 1e-5));
	shine = mix(shine, sky_spot, dim_under);
	// The wet track: the sky caught faintly along it, much fainter than the head.
	vec3 track_sky = sky_light * TRACK_SKY * track_glow * (1.0 - smoothstep(0.2, 1.0, d)) * (1.0 - 0.6 * glancing);
	// (Capped likewise: a track is only a modest step above the paint, plus a small floor.)
	// (A cloudburst's tracks a step stronger than heavy rain's.)
	// (On pale, well-lit paint a track shows mostly by its darker side: less lift there.)
	float track_cap = (TRACK_CAP + TRACK_CAP_STORM * smoothstep(0.65, 1.0, flow)) * mix(1.0, 0.3, pale_lit);
	track_sky *= min(1.0, cap_step(under_lum, track_cap) / max(dot(track_sky, vec3(0.299, 0.587, 0.114)), 1e-5));
	shine += track_sky;
	// The lamps, signals and train lamps the game draws without lights of their own.
	// (Each is a glint, a point of the lamp's colour, never a wash over the drop.)
	// (These lamps cast no shadows: on paint a drop glints only where the paint is lit. Over glass
	// there is no telling, so their glint is faint there; a lamp with a light of its own glints
	// through light(), with its cone, distance and shadows.)
	float paint_lit = mix(0.08, smoothstep(0.004, 0.03, dot(textureLod(screen_tex, SCREEN_UV, 0.0).rgb, vec3(0.299, 0.587, 0.114))), on_paint);
	shine += drop_lamps(VERTEX, NORMAL, VIEW_MATRIX, INV_VIEW_MATRIX) * glint_k * paint_lit;
	// The lamps along a wet track: only where the lamp lights the paint, capped as the sky's is.
	vec3 track_lamp = track_lamps(VERTEX, axis_x, VIEW_MATRIX) * track_glow_lamp * paint_lit * (1.0 - smoothstep(0.2, 1.0, d));
	track_lamp *= min(1.0, cap_step(under_lum, track_cap) / max(dot(track_lamp, vec3(0.299, 0.587, 0.114)), 1e-5));
	shine += track_lamp;
	track_k = track_glow_lamp * layer_fade * far_lamps.x;
	col += shine;
	lit += shine;
	// (The tail follows the drop and is gone a little way behind it: fainter as well as smaller.)
	float a = edge * size * away * shown * mix(1.0, 0.85 * fade, small) * mix(1.0, track_alpha, thread);
	// (At speed the paint shows mostly a wet sheen: what runs on it is fainter than on glass.)
	a *= mix(1.0, paint_keep, on_paint) * layer_fade;
	// (Premultiplied: colour added, and how much of what is behind is kept.)
	EMISSION = mix(lit, col, on_paint) * a;
	ALPHA = mix(dim, 1.0, on_paint) * a;
	// (The renderer adds its own sky mirror on top of a premultiplied drop, not scaled by its
	// alpha: it fades with the drop, tails and distance included, or every faint drop keeps a
	// white crown.)
	if (a < 0.01) discard;
	SPECULAR = specular * min(a, 1.0);
	if (debug_solid == 1) { EMISSION = vec3(1.0, 0.0, 0.0); ALPHA = 1.0; }
}

void light() {
	// A lamp mirrored on the crown: a small bright spark, the way a wet coach glitters under
	// platform lamps. Not the sun: it rains under cloud, and a spark from the sky's one
	// directional light turned every drop white by day. Nothing else of the light: clear
	// water has no colour of its own.
	// (ATTENUATION has the lamp's distance and its shadows: in the dark there is nothing.)
	if (!LIGHT_IS_DIRECTIONAL) SPECULAR_LIGHT += ATTENUATION * LIGHT_COLOR * drop_glint(NORMAL, LIGHT, VIEW) * GLINT * glint_k;
	// (And along a wet track, as track_lamps does for the listed lamps.)
	if (!LIGHT_IS_DIRECTIONAL) SPECULAR_LIGHT += ATTENUATION * LIGHT_COLOR * track_glint(normalize(LIGHT + VIEW), axis_x) * TRACK_LAMP * 0.5 * track_k;
}
