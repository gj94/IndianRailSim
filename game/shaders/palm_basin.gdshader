shader_type spatial;
render_mode diffuse_burley;
// The basin dug round a coconut palm (docs/ground-as-it-is.md, game/verge_growth.gd basins): a low ring of
// earth with fallen leaves and husks in it. Its foot lies under the ground, so it has no edge.
uniform sampler2D carpet_litter : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D carpet_litter_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_noise : filter_linear, repeat_enable;
#include "res://game/shaders/land_plant.gdshaderinc"
varying vec2 at;
varying float inside; // 1 in the hollow .. 0 on the ring
varying vec2 wet;
void vertex() {
 vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
 at = p.xz; inside = UV.x;
 // No two rings alike, and none quite round.
 VERTEX.y *= .5 + 1.1 * textureLod(macro_noise, p.xz / 3.2, 0.0).r;
 wet = land_plant_wet(p);
}
void fragment() {
 vec4 fallen = texture(carpet_litter, at / 2.56);
 float detail = texture(macro_noise, at / 3.2 + vec2(.61, .07)).r;
 vec3 earth = mix(vec3(.150, .095, .056), vec3(.205, .125, .070), detail) * mix(.7, 1.1, fallen.a);
 float leaves = smoothstep(.35, .65, inside * .55 + detail * .6 + (fallen.a - .5) * .3);
 ALBEDO = mix(earth, fallen.rgb * .85, leaves);
 NORMAL_MAP = texture(carpet_litter_n, at / 2.56).rgb; NORMAL_MAP_DEPTH = .8;
 ROUGHNESS = .92; SPECULAR = .15;
 if (wet.x > 0.0) { ALBEDO *= mix(1.0, .62, wet.x); ROUGHNESS = mix(ROUGHNESS, .55, wet.x); }
}
