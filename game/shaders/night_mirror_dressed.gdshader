shader_type spatial;
// night_mirror_copy.gdshader for a Vande Bharat car in its orange dress: its seats have other colours, painted in CUSTOM0.
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;
uniform float light = 1.0;
varying vec3 dressed;
void vertex() { dressed = CUSTOM0.rgb; }
void fragment() { ALBEDO = dressed * dressed * (4.0 * light); }
