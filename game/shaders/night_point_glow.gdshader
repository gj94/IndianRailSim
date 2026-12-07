shader_type spatial;
// Camera-facing glow for lamps seen from afar: station platform lamps and street
// lights (game/station_lighting.gd, one MultiMesh). The instance colour is the
// lamp's colour; its alpha scales the lamp (street lights are weaker than platform
// fittings). A lamp a kilometre away is a few millimetres of screen, so the sprite
// keeps a minimum on-screen size and dims slowly with distance: a lit station
// reads from kilometres away as a row of points, as a real one does.
// Additive, depth-tested, never writes depth; no light, no shadow.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, fog_disabled, shadows_disabled;
uniform float energy = 0.0;
uniform float min_pixels = 7.5;
uniform float near_fade = 28.0;
varying float strength;
varying vec3 tint;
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
	// flux falls off, but slowly and never below .45: past 2 km a platform
	// lamp is still a clear point against the dark.
	strength = smoothstep(near_fade * .6, near_fade, d) * clamp(pow(160.0 / max(d,1.0), .35), .45, 1.0) * COLOR.a;
	// Seen from beyond a few hundred metres a row of lamps merges into the dark
	// unless each point is a little hotter than near by: the eye sees them so.
	strength *= mix(1.0, 1.4, smoothstep(250.0, 900.0, d));
	tint = COLOR.rgb;
}
void fragment() {
	float r = length(UV - vec2(.5)) * 2.0;
	// A broader core than the old glow (exp -22 r^2 left one dim pixel at 500 m).
	float core = exp(-r * r * 12.0);
	float halo = exp(-r * r * 3.5) * .12;
	ALBEDO = tint * (core + halo) * energy * strength;
}
