shader_type spatial;
// Luggage beside the waiting crowd (game/platform_luggage.gd, agent bags, 10 Dec 2026).
// Vertex colour = albedo (linear), UV.x roughness, UV.y metallic, UV2.x 1 for a bag standing
// under open sky (no shed over it). In rain (the ground water map at the bag) a bag in the
// open darkens and shines as it wets, its top first; under a shed it stays dry.
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://game/shaders/weather_ground.gdshaderinc"
#include "res://game/shaders/roof_bounce.gdshaderinc"
varying float wet;

void vertex() {
	wet = 0.0;
	if (UV2.x > .5 && weather_ground_any() > 0.0) {
		vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec4 gw = weather_ground(wp.xz);
		vec3 wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float film = max(gw.r, gw.a * 1.2);
		wet = clamp(film * mix(.55, 1.0, clamp(wn.y, 0.0, 1.0)) * smoothstep(-.6, -.2, wn.y), 0.0, 1.0);
	}
}

void fragment() {
	float porosity = mix(.65, .05, UV.y) * smoothstep(.3, .9, UV.x);   // cloth and jute drink, steel and plastic hardly
	ALBEDO = COLOR.rgb * mix(1.0, mix(.88, .5, porosity), wet);
	ROUGHNESS = mix(UV.x, mix(.12, .35, porosity), wet);
	METALLIC = UV.y;
	SPECULAR = mix(.4, .5, wet);
	EMISSION = roof_bounce(COLOR.rgb, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y) * step(UV2.x, .5);
}
