// Fish rising (agent skywater, 13 Dec 2026, docs/sky-water-life.md): a ring spreading on
// still water where a fish has taken something off the surface, then another somewhere
// near. One MultiMesh instance is one fish's beat: a flat quad a few metres across on the
// water, drawn as two thin rings widening and fading. The time is the renderer's TIME.
// Instance custom data: r seed.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float active = 1.0; // 0 in rain (the rain's own rings take over)
uniform float day = 1.0;
uniform float clock_shift = 0.0;
const float REACH = 2.4;    // metres a ring spreads to

varying float age;
varying float shown;

float h1(float n) { return fract(sin(n * 127.1 + 3.7) * 43758.5453); }

void vertex() {
	float seed = INSTANCE_CUSTOM.r;
	float period = 7.0 + 15.0 * h1(seed * 3.0);
	float beat = (TIME + clock_shift) / period + seed * 7.0;
	float rise = floor(beat);
	// Each rise a little way from the last; most of the time between rises nothing shows.
	age = fract(beat) * period / 4.5;
	vec2 at = (vec2(h1(rise * 1.7 + seed * 13.0), h1(rise * 2.3 + seed * 29.0)) - .5) * 7.0;
	shown = step(h1(seed * 91.0) * .98, active - .01) * step(age, 1.0);
	VERTEX = vec3(VERTEX.x * REACH * 2.0 * shown + at.x, VERTEX.y, VERTEX.z * REACH * 2.0 * shown + at.y);
}

void fragment() {
	float d = length(UV - vec2(.5)) * 2.0;          // 0 the middle .. 1 the quad's edge
	float first = age;                              // the ring's radius, 0..1
	float second = max(age - .22, 0.0) * .8;
	float width = .035 + .03 * age;
	float ring = (1.0 - smoothstep(0.0, width, abs(d - first))) + .6 * (1.0 - smoothstep(0.0, width, abs(d - second))) * step(.001, second);
	float fade = (1.0 - age) * (1.0 - age) * smoothstep(0.0, .06, age);
	ALBEDO = vec3(.74, .80, .82) * mix(.12, 1.0, day);
	ALPHA = clamp(ring * fade * .55 * shown * step(d, 1.0), 0.0, 1.0);
}
