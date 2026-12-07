shader_type spatial;
// One raindrop's splash (game/weather_rain.gd, weather_rain_splash.gdshader): an upright
// card facing the camera on the surface where the drop landed, a few centimetres across.
// In its third of a second a thin crown rises and a ring of droplets is thrown out and falls
// back. Lit like the rain (scene lights only, a little sky by day), so at night splashes
// show in the headlight's pool and under platform lamps and nowhere else.
render_mode blend_sub, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords, specular_disabled, ambient_light_disabled;

uniform float life = .3;
uniform float splash_size = .14;
uniform float light_gain = 1.0;
uniform float ambient_gain = .5;
uniform float taa_gain = 1.0;
uniform vec3 sky_light = vec3(0.0); // drawn as the rain streaks are: subtractive, negated, marked
uniform float brightness = 1.0;
uniform int debug_mode = 0; // development: 1 solid quads, 2 the shape unlit, 3 lit at full strength
uniform mat4 shelter_inverse = mat4(1.0);
uniform vec3 shelter_half = vec3(0.0);
uniform vec3 shelter_centre = vec3(0.0);

varying float v_alpha;
varying float v_age;
varying float v_seed;

void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec4 cu = INSTANCE_CUSTOM;
	float age = cu.y / life;
	vec3 to_cam = CAMERA_POSITION_WORLD - c;
	float dist = max(length(to_cam), 1e-3);
	vec3 local = (shelter_inverse * vec4(c, 1.0)).xyz - shelter_centre;
	bool inside = shelter_half.x > 0.0 && all(lessThan(abs(local), shelter_half));
	if (cu.x < .5 || cu.w <= 0.0 || age >= 1.0 || inside) {
		VERTEX = c;
		v_alpha = 0.0;
	} else {
		vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), to_cam / dist) + vec3(1e-4, 0.0, 0.0));
		float px = 2.0 * dist / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		float w = splash_size * cu.w;
		// Far splashes are a pixel or two: fade them as they shrink below that.
		float shrink = clamp(w / (px * 3.0), 0.0, 1.0);
		v_alpha = shrink * shrink * brightness * taa_gain * smoothstep(.3, 1.2, dist);
		VERTEX = c + right * (UV.x - .5) * w + vec3(0.0, (1.0 - UV.y) * w * .7 - .006, 0.0);
	}
	v_age = clamp(age, 0.0, 1.0);
	v_seed = cu.z;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

float h(float n) { return fract(sin(n * 91.37 + v_seed * 437.1) * 24634.63); }

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, (1.0 - UV.y) / .7); // x -1..1, y 0 (surface) .. ~1.4
	float t = v_age;
	float a = 0.0;
	// The crown: a thin sheet rising round the impact, there for the first third.
	float crown_h = .55 * sqrt(t) * (1.0 - t);
	float crown_r = .25 + .45 * t;
	float on_wall = (1.0 - smoothstep(.0, .12, abs(abs(p.x) - crown_r * (.6 + .4 * p.y / max(crown_h, .01)))));
	a += on_wall * step(p.y, crown_h) * (1.0 - smoothstep(.1, .45, t)) * .8;
	// Droplets thrown out of the crown's rim, on parabolas.
	for (int k = 0; k < 6; k++) {
		float fk = float(k);
		float dx = (h(fk) * 2.0 - 1.0) * (.55 + .45 * h(fk + 7.0));
		float up = .7 + .9 * h(fk + 13.0);
		float x = dx * (.25 + 1.1 * t);
		float y = up * 2.4 * t * (1.0 - t) + .02;
		float d = length((p - vec2(x, y)) * vec2(1.0, 1.4));
		a += (1.0 - smoothstep(.02, .10, d)) * (1.0 - .5 * t) * .9;
	}
	// The flat ring on the surface at the very start.
	a += (1.0 - smoothstep(.0, .10, abs(p.y))) * (1.0 - smoothstep(.0, .6, abs(p.x))) * (1.0 - smoothstep(.0, .25, t)) * .6;
	float value = clamp(clamp(a, 0.0, 1.0) * v_alpha, 0.0, 1.0);
	if (debug_mode == 1) value = 1.0;
	if (debug_mode == 3) value = a > .05 ? 1.0 : 0.0;
	float mark = value > .012 ? 1.5 : value; // marks the pixel for the TAA pass (see the streaks)
	float k = value / max(mark, 1e-4);
	ALBEDO = vec3(.92, .95, 1.0) * k;
	ALPHA = mark;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
	EMISSION = -sky_light * ambient_gain * k;
	if (debug_mode == 1 || debug_mode == 2) EMISSION = -vec3(3.0) * (debug_mode == 1 ? 1.0 : clamp(a, 0.0, 1.0)) / ALPHA;
}

void light() {
	float mu = dot(LIGHT, VIEW);
	float phase = .5 + 2.0 * pow(max(-mu, 0.0), 5.0) + .9 * pow(max(mu, 0.0), 3.0);
	vec3 lit = LIGHT_COLOR * ATTENUATION * phase * light_gain / PI;
	DIFFUSE_LIGHT -= lit / (1.0 + .08 * max(lit.r, max(lit.g, lit.b)));
}
