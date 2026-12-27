// A far aircraft crossing the sky (agent skywater, 13 Dec 2026, docs/sky-water-life.md):
// by day a speck drawing a contrail, by night its lights. One mesh, no script: the flight
// is worked out here from a clock. Every 400 s there may be one, each on its own
// heading; it flies at 9.5 km and is drawn 1200 m away along the true line of sight, at
// the size it would have there (so the land in front of it hides it, as it should).
// Mesh (game/sky_water_meshes.gd aircraft): forward -Z, metres. COLOR.a 1: the airframe;
// .75: the contrail (UV.x 0 at the engines .. 1 at its end); under .5: a lamp, COLOR.rgb
// its colour and UV.y its place in the flashing (0 steady, .5 the beacon, 1 the strobe).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled, fog_disabled;

uniform float clock_shift = 0.0; // tools only: the clock is TIME
uniform float active = 1.0;   // 0 under a full cloud deck or in rain (game/sky_water_life.gd)
uniform float night = 0.0;
uniform float day = 1.0;
const float PERIOD = 400.0; // nine to TIME's 3600 s
const float REACH = 46000.0;
const float HEIGHT = 9500.0;
const float DRAWN = 1200.0;

varying float kind;
varying float trail;
varying float lamp;

float h1(float n) { return fract(sin(n * 127.1 + 3.7) * 43758.5453); }

void vertex() {
	float clock = TIME + clock_shift;
	float pass = floor(clock / PERIOD);
	float t = fract(clock / PERIOD);
	float hd = h1(pass * 3.0 + 1.0) * 6.2831853;
	vec3 dir = vec3(cos(hd), 0.0, sin(hd));
	vec3 side = vec3(-dir.z, 0.0, dir.x);
	vec3 at = dir * (t - .5) * 2.0 * REACH + side * (h1(pass * 7.0 + 2.0) - .5) * 30000.0 + vec3(0.0, HEIGHT, 0.0);
	vec3 p = at + side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0) - dir * VERTEX.z;
	float far = length(p);
	// Some passes have no aircraft; none shows low over the horizon (the land would be behind it).
	float shown = step(h1(pass * 11.0 + 5.0), .62) * active * smoothstep(.10, .16, at.y / length(at));
	vec3 world = CAMERA_POSITION_WORLD + p * (DRAWN / far);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	kind = COLOR.a;
	trail = UV.x;
	lamp = 0.0;
	if (COLOR.a < .5) {
		float beat = fract(clock * .9);
		float flash = UV.y < .25 ? 1.0 : (UV.y < .75 ? step(beat, .12) : step(abs(beat - .5), .03) + step(abs(beat - .62), .03));
		lamp = flash * night;
	}
	COLOR.a = shown;
}

void fragment() {
	if (kind > .9) {
		// The airframe: a pale speck by day, nothing at night.
		ALBEDO = vec3(.82, .84, .88) * day;
		ALPHA = COLOR.a * day;
	} else if (kind > .5) {
		// The contrail: white, thinning out behind, gone at night.
		float edge = 1.0 - abs(UV.y - .5) * 2.0;
		ALBEDO = vec3(1.0, .99, .97);
		// (max: at the ribbon's far edge trail can come out a hair over 1, pow() of a negative is no number,
		// and that times nothing is still none: a black speck with a glow round it, even hidden in rain.)
		ALPHA = COLOR.a * day * (1.0 - night) * smoothstep(0.0, .02, trail) * pow(max(1.0 - trail, 0.0), 1.6) * smoothstep(0.0, .7, edge) * .75;
	} else {
		float d = length(UV2 - vec2(.5)) * 2.0;
		ALBEDO = COLOR.rgb * 3.0;
		ALPHA = COLOR.a * lamp * smoothstep(1.0, .2, d);
	}
}
