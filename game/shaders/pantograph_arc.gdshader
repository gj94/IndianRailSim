shader_type spatial;
// A pantograph arcing on the contact wire (game/pantograph_arcs.gd, docs/night-effects.md):
// a blue-white flash at the collector head and the arc itself, drawn out along the wire
// from where it struck as the pantograph runs on, until it breaks. One MultiMesh at the
// world origin, two instances per arc, written once when it strikes:
//   MODEL_MATRIX[3].xyz  where it struck (world, on the contact wire)
//   MODEL_MATRIX[0].xyz  the train's velocity (m/s, world): the head is there + v t
//   MODEL_MATRIX[1].xyz  (how long it burns s, flash size m, kind: 0 flash, 1 arc)
//   INSTANCE_CUSTOM      (time struck, brightness, seed 0..1, 0)
// Camera-facing, additive, depth tested, no light of its own (the one short-lived lamp
// for the brightest arc at night is a separate OmniLight3D). By day a dimmer flash.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
global uniform float train_night_glow;
uniform float now = 0.0;
uniform float day_level = .6;
// A far arc keeps at least this many pixels at night: the flash is seen from far off.
uniform float min_pixels = 24.0;
// With temporal anti-aliasing on (game/train_effects.gd): the thin arc thread needs more.
uniform float taa_gain = 1.0;
varying float strength;
varying float kind;
varying float seed;
varying float t_arc;
varying float lengthwise;

float hash(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

// The arc never burns steadily: it strikes, gutters and re-strikes every few milliseconds.
float flicker(float t, float s) {
	float step_k = floor(t * 160.0);
	return mix(.25, 1.0, hash(step_k + s * 917.0));
}

void vertex() {
	float t = now - INSTANCE_CUSTOM.x;
	vec3 shape = MODEL_MATRIX[1].xyz;
	float burn = shape.x;
	kind = shape.z;
	seed = INSTANCE_CUSTOM.z;
	t_arc = t;
	lengthwise = 0.0;
	if (t < 0.0 || t > burn || burn <= 0.0) {
		VERTEX = vec3(0.0);
		strength = 0.0;
	} else {
		vec3 root = MODEL_MATRIX[3].xyz;
		vec3 v = MODEL_MATRIX[0].xyz;
		vec3 head = root + v * t;
		float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
		float k = t / burn;
		// A bright first strike, then it gutters out.
		float envelope = (1.0 + 2.0 * exp(-t / .012)) * (1.0 - k * k * k);
		strength = INSTANCE_CUSTOM.y * envelope * flicker(t, seed) * mix(day_level, 1.0, night);
		if (kind < .5) {
			vec3 c = (VIEW_MATRIX * vec4(head, 1.0)).xyz;
			float d = max(length(c), .05);
			float pixel = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
			float size = max(shape.y * mix(.7, 1.0, night), pixel * min_pixels * mix(.35, 1.0, night));
			// Seen from far off it is a point of light that dims, not one that shrinks away.
			strength *= clamp(pow(300.0 / d, .6), .2, 1.0);
			// Just in front of the collector head, so its own frame does not cut it.
			c += normalize(-c) * min(.6, d * .1);
			VERTEX = c + vec3(VERTEX.xy * size, 0.0);
		} else {
			vec3 a = (VIEW_MATRIX * vec4(root, 1.0)).xyz;
			vec3 b = (VIEW_MATRIX * vec4(head, 1.0)).xyz;
			vec3 mid = (a + b) * .5;
			float d = max(length(mid), .05);
			float pixel = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
			// The band the jagged arc wanders in: 0.12 m, or a few pixels far off.
			float width = max(.12, pixel * 5.0);
			vec3 axis = b - a;
			float span = length(axis);
			vec3 along = span > 1e-4 ? axis / span : vec3(0.0, 1.0, 0.0);
			vec3 across = cross(along, normalize(-mid));
			across = length(across) > 1e-4 ? normalize(across) : vec3(1.0, 0.0, 0.0);
			float y = VERTEX.y + .5;
			lengthwise = y;
			VERTEX = mix(a, b, y) + along * (VERTEX.y * width * .5) + across * (VERTEX.x * width);
			strength *= span > .01 ? 1.0 : 0.0;
		}
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	if (strength <= 0.0) discard;
	vec3 colour;
	if (kind < .5) {
		float r = length(UV - vec2(.5)) * 2.0;
		float core = exp(-r * r * 45.0) * 7.0;
		float inner = exp(-r * r * 10.0) * 1.5;
		// Faded to nothing before the quad's edge (no square outline round a bright flash).
		float halo = exp(-r * r * 3.0) * .4 * (1.0 - smoothstep(.55, 1.0, r));
		// White-hot core, violet-blue air glow round it, a trace of copper green.
		colour = vec3(.92, .96, 1.0) * core + vec3(.62, .72, 1.0) * inner + vec3(.42, .50, 1.0) * halo;
	} else {
		float x = UV.x * 2.0 - 1.0;
		// The arc wanders across its band and jumps to a new path every few milliseconds.
		float jump = floor(t_arc * 110.0);
		float y = lengthwise * 9.0;
		float n0 = hash(floor(y) + jump * 7.1 + seed * 131.0);
		float n1 = hash(floor(y) + 1.0 + jump * 7.1 + seed * 131.0);
		float centre = (mix(n0, n1, smoothstep(0.0, 1.0, fract(y))) - .5) * 1.1;
		float dist = abs(x - centre);
		float line = exp(-dist * dist * 260.0) * 7.0 + exp(-dist * dist * 18.0) * .5;
		colour = vec3(.85, .92, 1.0) * line * taa_gain;
	}
	ALBEDO = colour * strength;
}
