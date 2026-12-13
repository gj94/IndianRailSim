// Butterflies in the verge and dragonflies over the wet ground (agent skywater, 13 Dec
// 2026, docs/sky-water-life.md): what a traveller sees from a standing train. One MultiMesh
// instance is one insect, a pair of wings a few centimetres across, wandering about where
// it was placed; the time is the renderer's TIME.
// Mesh (game/sky_water_meshes.gd flutterer): wings out along +-X (UV.x 1 on a wing, 0 on
// the body), the body along Z. Instance custom data: r seed, g colour (0..1), b 0 a
// butterfly / 1 a dragonfly.
shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, diffuse_lambert, specular_disabled;

uniform float active = 1.0;
uniform float clock_shift = 0.0;

varying vec3 tint;

float h1(float n) { return fract(sin(n * 127.1 + 3.7) * 43758.5453); }

vec3 butterfly_at(float t, float seed, float a, float b) {
	return vec3(sin(t * .7 * (.6 + a) + seed * 40.0) + .45 * sin(t * 1.9 + seed * 11.0),
		.30 * sin(t * 1.3 + seed * 20.0) + .16 * sin(t * 4.1 + seed * 5.0),
		cos(t * .6 * (.7 + b) + seed * 30.0) + .45 * cos(t * 2.3 + seed * 7.0)) * vec3(2.0, 1.0, 2.0);
}

// A dragonfly holds, then darts to another place within a few metres.
vec3 dragonfly_at(float t, float seed) {
	float beat = t / 1.3 + seed * 9.0;
	float k = floor(beat);
	vec3 from = vec3(h1(k * 1.3 + seed * 17.0), h1(k * 2.1 + seed * 5.0), h1(k * 3.7 + seed * 23.0)) - .5;
	vec3 to = vec3(h1((k + 1.0) * 1.3 + seed * 17.0), h1((k + 1.0) * 2.1 + seed * 5.0), h1((k + 1.0) * 3.7 + seed * 23.0)) - .5;
	return mix(from, to, smoothstep(.72, 1.0, fract(beat))) * vec3(5.0, .9, 5.0);
}

void vertex() {
	float clock = TIME + clock_shift;
	float seed = INSTANCE_CUSTOM.r;
	float dragon = step(.5, INSTANCE_CUSTOM.b);
	vec3 origin = MODEL_MATRIX[3].xyz;
	float a = h1(seed * 3.0); float b = h1(seed * 5.0);
	vec3 p = mix(butterfly_at(clock, seed, a, b), dragonfly_at(clock, seed), dragon);
	vec3 ahead = mix(butterfly_at(clock + .12, seed, a, b), dragonfly_at(clock + .12, seed), dragon);
	vec3 fwd = ahead - p;
	fwd.y *= .3;
	fwd = length(fwd) > .0005 ? normalize(fwd) : vec3(sin(seed * 40.0), 0.0, cos(seed * 40.0));
	vec3 side = normalize(cross(fwd, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(side, fwd);
	// A butterfly's wings clap up and fall; a dragonfly's are a flat blur.
	float beat = abs(sin(clock * (8.0 + 4.0 * a) + seed * 50.0));
	float lift = mix(.15 + 1.15 * beat, .06, dragon) * UV.x;
	vec3 v = VERTEX;
	v.z *= mix(1.0, .42, dragon * UV.x);
	v = vec3(v.x * cos(lift), abs(v.x) * sin(lift) + v.y, v.z);
	float size = mix(.05, .055, dragon) * (.8 + .5 * b);
	float shown = step(h1(seed * 91.0) * .98, active - .01);
	vec3 world = origin + p + (side * v.x + up * v.y - fwd * v.z) * size * shown;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * up);
	// Common grass yellow, a white, a dark swallowtail, a tawny one; dragonflies red or amber.
	float c = INSTANCE_CUSTOM.g;
	vec3 wing = c < .4 ? vec3(.80, .66, .10) : (c < .6 ? vec3(.82, .82, .76) : (c < .8 ? vec3(.05, .05, .07) : vec3(.70, .30, .06)));
	wing = mix(wing, c < .5 ? vec3(.55, .10, .06) : vec3(.50, .36, .12), dragon);
	tint = mix(vec3(.04, .035, .03), wing, UV.x);
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = .7;
}
