shader_type spatial;
// MPFB passengers: one baked RGBA atlas per figure. Vertex colour carries
// R cloth mask, G limb code (.2 left leg, .4 right leg, .6 left arm,
// .8 right arm, 1 skirt) and B skirt sway weight. Instance custom data:
// r variety seed, g walk amount, b second seed, a fade.
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float simulation_time = 0.0;
uniform bool seated = false;
uniform vec3 hip_l = vec3(-0.1, 0.9, 0.0);
uniform vec3 hip_r = vec3(0.1, 0.9, 0.0);
uniform vec3 shoulder_l = vec3(-0.18, 1.4, 0.0);
uniform vec3 shoulder_r = vec3(0.18, 1.4, 0.0);
varying vec4 person_data;
varying float cloth;

vec3 turn_x(vec3 p, vec3 pivot, float angle) {
	p -= pivot; float c = cos(angle), s = sin(angle);
	return pivot + vec3(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
}

vec3 hue_turn(vec3 c, float angle) {
	// Rotation about the grey axis keeps whites, greys and blacks unchanged.
	const vec3 k = vec3(0.57735);
	float ca = cos(angle);
	return c * ca + cross(k, c) * sin(angle) + k * dot(k, c) * (1.0 - ca);
}

void vertex() {
	person_data = INSTANCE_CUSTOM;
	cloth = COLOR.r;
	float walk = INSTANCE_CUSTOM.g;
	if (!seated && walk > 0.0) {
		float phase = simulation_time * 7.5 + INSTANCE_CUSTOM.r * 6.283185;
		int limb = int(round(COLOR.g * 5.0));
		if (limb == 1 || limb == 2) {
			float swing = sin(phase + (limb == 1 ? 1.5708 : -1.5708)) * .37 * walk;
			VERTEX = turn_x(VERTEX, limb == 1 ? hip_l : hip_r, swing);
			NORMAL = turn_x(NORMAL, vec3(0.0), swing);
		} else if (limb == 3 || limb == 4) {
			float swing = -sin(phase + (limb == 3 ? 1.5708 : -1.5708)) * .26 * walk;
			VERTEX = turn_x(VERTEX, limb == 3 ? shoulder_l : shoulder_r, swing);
			NORMAL = turn_x(NORMAL, vec3(0.0), swing);
		} else if (limb == 5) {
			VERTEX.z += sin(phase + VERTEX.x * 7.0) * .055 * walk * COLOR.b;
		}
		VERTEX.y += abs(sin(phase)) * .018 * walk;
	}
	// Breathing follows simulation time, so pause freezes it too.
	VERTEX.z += sin(simulation_time * 1.7 + INSTANCE_CUSTOM.r * 12.0) * .003 * smoothstep(.85, 1.35, VERTEX.y);
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	if (t.a < .5) { discard; }
	if (fract(sin(dot(FRAGCOORD.xy, vec2(12.9898, 78.233))) * 43758.5453) > person_data.a) { discard; }
	vec3 c = t.rgb;
	// Each passenger: own garment colour and a slightly different skin tone.
	vec3 garment = clamp(hue_turn(c, person_data.r * 6.283185), 0.0, 1.0) * (.85 + person_data.b * .3);
	vec3 skin = c * (.86 + person_data.b * .26);
	ALBEDO = mix(skin, garment, step(.5, cloth));
	ROUGHNESS = mix(.6, .9, cloth);
	SPECULAR = .3;
}
