// Fireflies in the growth beside the line on damp nights (agent skywater, 13 Dec 2026,
// docs/sky-water-life.md): one MultiMesh instance is one firefly, a point of light a few
// centimetres across that wanders about where it was placed and flashes in its own time.
// Instance custom data: r seed, g the cluster's seed (neighbours flash nearly together).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;

uniform float clock_shift = 0.0; // tools only: the clock is TIME
uniform float active = 0.0;   // share out now: night, damp air, no downpour (game/sky_water_life.gd)

varying float glow;

float h1(float n) { return fract(sin(n * 127.1 + 3.7) * 43758.5453); }

void vertex() {
	float clock = TIME + clock_shift;
	float seed = INSTANCE_CUSTOM.r;
	float group = INSTANCE_CUSTOM.g;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float a = h1(seed * 3.0); float b = h1(seed * 5.0);
	vec3 drift = vec3(sin(clock * .45 * (.6 + a) + seed * 40.0) * 1.3 + sin(clock * 1.7 + seed * 9.0) * .15,
		sin(clock * .33 * (.7 + b) + seed * 20.0) * .45,
		cos(clock * .40 * (.7 + b) + seed * 30.0) * 1.3 + cos(clock * 1.9 + seed * 7.0) * .15);
	// A flash every second or so, its neighbours within a beat of it; dark between.
	float beat = clock * (.75 + .25 * h1(group * 7.0)) + group * 13.0 + (a - .5) * .5;
	float flash = pow(max(0.0, sin(beat * 6.2831853)), 3.0);
	// Some sit dark for a while.
	flash *= step(.35, h1(floor(clock * .11 + seed * 17.0) + seed));
	float shown = step(h1(seed * 91.0) * .98, active - .01);
	glow = flash * shown;
	vec4 view = VIEW_MATRIX * vec4(origin + drift, 1.0);
	// A few centimetres, but never under about three pixels.
	float size = max(.07, -view.z * .0032) * (.6 + .4 * flash) * shown;
	view.xy += VERTEX.xy * size;
	VERTEX = view.xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float d = length(UV - vec2(.5)) * 2.0;
	float core = smoothstep(1.0, 0.0, d);
	ALBEDO = vec3(.62, 1.0, .22) * glow * core * 3.5;
}
