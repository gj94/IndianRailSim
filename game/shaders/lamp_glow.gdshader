shader_type spatial;
// Camera-facing glow for distant lamps. A lamp a kilometre away is a few
// millimetres of screen, so the sprite keeps a minimum on-screen size and
// dims with distance instead. Additive, depth-tested, never writes depth.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, fog_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0,.9,.72,1.0);
uniform float energy = 0.0;
uniform float min_pixels = 6.5;
uniform float near_fade = 28.0;
varying float strength;
void vertex() {
	vec3 centre = (MODELVIEW_MATRIX * vec4(0.0,0.0,0.0,1.0)).xyz;
	float d = length(centre);
	float pixel = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	// Physical glow radius ~0.7 m; far away, hold a small fixed pixel size.
	float size = max(0.9, pixel * min_pixels);
	// Pull toward the camera so the lamp's own housing does not clip it.
	centre += normalize(-centre) * min(1.2, d * .2);
	VERTEX = centre + vec3(VERTEX.xy * size, 0.0);
	NORMAL = vec3(0.0,0.0,1.0);
	// Near: the real lens and light pool carry the look. Far: a point source's
	// flux falls off, but never to nothing (it stays a visible pinpoint).
	strength = smoothstep(near_fade * .6, near_fade, d) * clamp(pow(140.0 / max(d,1.0), .7), .16, 1.0);
}
void fragment() {
	float r = length(UV - vec2(.5)) * 2.0;
	float core = exp(-r * r * 22.0);
	float halo = exp(-r * r * 4.0) * .10;
	ALBEDO = tint.rgb * (core + halo) * energy * strength;
}
