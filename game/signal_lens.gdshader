shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never;
// Unshaded: what shows is ALBEDO (EMISSION is ignored in unshaded mode). Under the
// AgX tonemapper a saturated source turns pale as it brightens: red goes orange
// above about .8 and salmon by 1.5, yellow and green go pale above about 1.2. The
// white LED centre (22 % white) made a red lens orange-yellow in the middle at
// night. At night the aspects take a level per colour where they keep their
// colour (game/signal_asset.gd: night_level) and no white centre; by day nothing
// changes. The defaults keep the old look (route feathers: white lamps).
global uniform float train_night_glow;
uniform vec4 light_color : source_color = vec4(1.0,0.04,0.01,1.0);
uniform bool lit = false;
// Quad size at rest and the least it is held to on screen (route feathers use smaller lamps).
uniform float base_size = 0.18;
uniform float min_pixels = 9.0;
// By day a far lens is a small bright point, not a bauble: held to fewer pixels.
uniform float day_min_pixels = 3.0;
uniform float night_level = 1.0;
uniform float night_white = 0.22;
varying float core_frac;
varying float night_k;
varying float far_k;
void vertex() {
	// A bounded optical footprint preserves a small bright source through pixel
	// sampling/TAA. It is depth-tested, directional and never drawn through scenery.
	// Real LED signal heads are sighted from well over a kilometre: hold the
	// lit aspect at >= 7 px across, and at night surround it with a halo.
	float distance_m = length((MODELVIEW_MATRIX * vec4(0.0,0.0,0.0,1.0)).xyz);
	float pixel_width = 2.0 * distance_m / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	night_k = clamp(train_night_glow / 1.8, 0.0, 1.0);
	far_k = smoothstep(150.0, 900.0, distance_m);
	float held = mix(min(day_min_pixels, min_pixels), min_pixels, night_k);
	float core_world = lit ? max(base_size, pixel_width * held) : base_size;
	float quad_world = lit ? core_world * (1.0 + 1.5 * night_k + 0.5 * far_k * night_k) : base_size;
	quad_world = min(quad_world, base_size * 140.0);
	core_frac = core_world / quad_world;
	VERTEX.xy *= quad_world / base_size;
}
void fragment() {
	float radius = length(UV-vec2(0.5))*2.0;
	float rc = radius / core_frac;
	float core = 1.0-smoothstep(0.66,0.88,rc);
	float halo = exp(-radius*radius*5.0) * (0.05 + 0.37*night_k + 0.16*far_k*night_k) * (1.0-core);
	float facing = smoothstep(0.40,0.80,dot(normalize(NORMAL),normalize(VIEW)));
	if (rc>1.0 && !lit) discard;
	if (facing<0.01) discard;
	// Ribbed lens is visible close up; the unlit aperture remains dark.
	float ribs = 0.94+0.06*sin(UV.y*130.0/max(core_frac,0.05));
	// Unlit: dark glass with a soft sky reflection near the top. Lit: a bright LED
	// cluster, whiter in the middle and fully coloured towards the rim.
	float sheen = exp(-dot(UV-vec2(0.42,0.32),UV-vec2(0.42,0.32))*55.0)*0.10*(1.0-night_k);
	vec3 glass = vec3(0.016,0.022,0.026)*ribs + vec3(sheen);
	vec3 led = mix(light_color.rgb, mix(light_color.rgb, vec3(1.0), mix(0.22, night_white, night_k)), 1.0-smoothstep(0.0,0.6,rc));
	ALBEDO = lit ? led*ribs*mix(1.0, night_level, night_k) : glass;
	// By day a little less than before over a smaller far disc: bright, not a bloom ball.
	EMISSION = lit ? led*(mix(mix(10.0,6.0,far_k),5.0,night_k)*core*ribs + 2.4*halo) : vec3(0.0);
	ALPHA = (lit ? max(core,halo) : core)*facing;
}
