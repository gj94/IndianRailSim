shader_type spatial;
// Multiplicative wear pass over a locomotive cab interior (material_overlay).
// The authored enamels are clean, uniform colours; real cabs carry grime
// blotches, scuffed lower panels, darker floors and vertical run marks.
// Works in car coordinates (to_car), so the pattern sticks to the cab as the
// train moves. Only darkens: never brightens the lit surface.
render_mode blend_mul, unshaded, cull_disabled, depth_draw_never, fog_disabled;
uniform mat4 to_car;                 // mesh space -> car space (Y up, metres)
uniform float floor_height = 1.58;   // cab floor in car space
uniform float strength = 1.6;
varying vec3 car_position;
varying vec3 car_normal;

float hash(vec3 p) {
	p = fract(p * vec3(.1031, .1030, .0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}
float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
	           mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}
void vertex() {
	car_position = (to_car * vec4(VERTEX, 1.0)).xyz;
	car_normal = normalize(mat3(to_car) * NORMAL);
}
void fragment() {
	vec3 p = car_position;
	float blot = vnoise(p * 2.3) * .55 + vnoise(p * 6.1) * .3 + vnoise(p * 17.0) * .15;
	float grime = smoothstep(.48, .86, blot) * .2;
	// Boots and mops: lower panels and the floor are darker and scuffed.
	float low = 1.0 - smoothstep(floor_height + .05, floor_height + .75, p.y);
	float scuff = low * (.1 + .12 * smoothstep(.4, .8, vnoise(p * vec3(9.0, 3.0, 9.0))));
	// Vertical run marks on walls.
	float wall = 1.0 - smoothstep(.35, .6, abs(car_normal.y));
	float runs = wall * smoothstep(.62, .9, vnoise(vec3(p.x * 11.0, p.y * .7, p.z * 11.0))) * .09;
	// Hand-worn grip edges (desk front, handrails) stay a little darker too.
	float dark = clamp((grime + scuff + runs) * strength, 0.0, .38);
	ALBEDO = vec3(1.0 - dark) * vec3(1.0, .985, .955);
}
