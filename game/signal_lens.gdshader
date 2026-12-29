shader_type spatial;
render_mode unshaded, cull_back;
// Its own light: the shadow of a cloud over the land leaves it alone (game/shaders/sky_cloud_shade.gdshader).
stencil_mode write, 1;
// Opaque since 8 December 2026 (the user, wipers off in the rain: "the green signal does not even
// register under the water but headlight reflections do"). Drawn with blending, the lens was not
// in the picture the wet windscreen bends and blurs (the screen is copied before anything blended
// is drawn), and the water was then laid over it: a signal vanished behind a wet screen and came
// back in each wiped arc, while a mast in the headlight showed. The lit disc is now solid (cut out
// by discard) and its glow is a second, blended pass (game/signal_lens_halo.gdshader).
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
// How far above its night level the lit core burns (8 December 2026, the user, of a green at
// 119 m that was a dull dot beside masts white in the headlight: "We need to increase the signal
// power. Real IR signals are very bright with LED texture in them"). The core goes hot (paler
// in its middle, as a bright LED does to the eye and to the game's glow); the halo round it
// stays at the level that keeps the aspect's colour.
uniform float night_boost = 3.4;
uniform float day_boost = 1.5;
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
	float quad_world = lit ? core_world * (1.0 + 3.2 * night_k + 1.0 * far_k * night_k) : base_size;
	quad_world = min(quad_world, base_size * 140.0);
	core_frac = core_world / quad_world;
	VERTEX.xy *= quad_world / base_size;
}
void fragment() {
	float radius = length(UV-vec2(0.5))*2.0;
	float rc = radius / core_frac;
	float core = 1.0-smoothstep(0.66,0.88,rc);
	float halo = exp(-radius*radius*4.2) * (0.05 + 0.62*night_k + 0.2*far_k*night_k) * (1.0-core);
	float facing = smoothstep(0.40,0.80,dot(normalize(NORMAL),normalize(VIEW)));
	if (core<0.5) discard;
	if (facing<0.01) discard;
	// Ribbed lens is visible close up; the unlit aperture remains dark.
	float ribs = 0.94+0.06*sin(UV.y*130.0/max(core_frac,0.05));
	// Unlit: dark glass with a soft sky reflection near the top. Lit: a bright LED
	// cluster, whiter in the middle and fully coloured towards the rim.
	float sheen = exp(-dot(UV-vec2(0.42,0.32),UV-vec2(0.42,0.32))*55.0)*0.10*(1.0-night_k);
	vec3 glass = vec3(0.016,0.022,0.026)*ribs + vec3(sheen);
	vec3 led = mix(light_color.rgb, mix(light_color.rgb, vec3(1.0), mix(0.22, night_white, night_k)), 1.0-smoothstep(0.0,0.6,rc));
	// The LED cluster: rows of round emitters, seen close up (within some tens of metres on
	// screen); further off they run together into one bright disc.
	vec2 grid = (UV-vec2(0.5))/max(core_frac,0.05)*26.0;
	grid.x += 0.5*mod(floor(grid.y),2.0);
	float dot_d = length(fract(grid)-vec2(0.5));
	float seen = 1.0-smoothstep(0.12,0.45,fwidth(grid.y));
	float leds = mix(1.0, mix(0.30,1.25,1.0-smoothstep(0.26,0.44,dot_d)), seen*core);
	ALBEDO = lit ? led*ribs*leds*mix(mix(1.0,day_boost,core), night_level*mix(1.0,night_boost,core), night_k) : glass;
	// By day a little less than before over a smaller far disc: bright, not a bloom ball.
	EMISSION = lit ? led*(mix(mix(10.0,6.0,far_k),5.0,night_k)*core*ribs + 2.4*halo) : vec3(0.0);

}
