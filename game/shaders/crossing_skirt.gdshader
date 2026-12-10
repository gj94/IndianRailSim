shader_type spatial;
// The hanging grille under a level-crossing boom (game/crossing_dressing.gd, 10 Dec 2026).
// The mesh is built with the boom lying level; every vertex carries in UV2.x the point
// along the boom it hangs from. As the boom lifts by `lift` (its pivot's rotation about Z),
// each rod is swung back by the same angle about that point, so the grille keeps hanging
// upright, as the parallelogram-linked skirts on Indian Railways' lifting barriers do.
render_mode diffuse_burley, specular_schlick_ggx;
instance uniform float lift = 0.0;
// Rain (agent bags, 10 Dec 2026): the painted grille wets with the ground water map at the
// crossing (film and rain now, one sample a vertex, only while anything is wet): darker and
// glossy, its tops first.
#include "res://game/shaders/weather_ground.gdshaderinc"
varying float wet;

void vertex() {
	vec3 top = vec3(UV2.x, 0.0, 0.0);
	vec3 d = VERTEX - top;
	float c = cos(-lift);
	float s = sin(-lift);
	VERTEX = top + vec3(d.x * c - d.y * s, d.x * s + d.y * c, d.z);
	NORMAL = vec3(NORMAL.x * c - NORMAL.y * s, NORMAL.x * s + NORMAL.y * c, NORMAL.z);
	wet = 0.0;
	if (weather_ground_any() > 0.0) {
		vec4 gw = weather_ground((MODEL_MATRIX * vec4(VERTEX, 1.0)).xz);
		float up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
		wet = clamp(max(gw.r, gw.a * 1.2) * mix(.6, 1.0, clamp(up, 0.0, 1.0)) * smoothstep(-.6, -.2, up), 0.0, 1.0);
	}
}

void fragment() {
	ALBEDO = COLOR.rgb * mix(1.0, .82, wet);
	ROUGHNESS = mix(.55, .14, wet);
	METALLIC = .2;
	SPECULAR = mix(.5, .55, wet);
}
