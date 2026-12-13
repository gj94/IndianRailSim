shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Cloth that moves in the game's wind (agent motion, docs/world-motion.md): washing on a
// line, a sari on a wall, a flag on a pole, bunting, a guard's flag in a hand. Make the
// material with WorldMotion.cloth(...) (game/world_motion.gd): that sets `world_motion` (the
// off switch TRAIN_GAME_NO_WORLD_MOTION leaves it 0 and the cloth hangs still).
//
// The mesh says where the cloth is held, one of two ways:
//   - UV2.x = 0 at the held edge (the line, the hoist) .. 1 at the free edge, UV2.y = a
//     number 0..1 for each piece (so neighbours move apart), with `use_uv2` on; or
//   - `pin` and `free_dir` (model space): free = distance from `pin` along `free_dir`, over
//     `cloth_length`. For a single flag: pin at the pole, free_dir along the flag.
// Colour: the vertex colour x `albedo` x the texture if one is given. In a MultiMesh,
// INSTANCE_CUSTOM.r is added to the piece's seed and INSTANCE_CUSTOM.g, if above 0, scales
// the flutter (0.5: half; a rolled flag: 0.01).
// `flag` off: it hangs and swings (wm_cloth_hang). `flag` on: it is held along one edge and
// flutters across its face (wm_cloth_flag: bunting pennants, a banner tied at the top).
// `streams` on (with `pin`, `free_dir` and `cloth_length` set, whatever `use_uv2` says): a
// flag on a pole. It flies downwind from its hoist whichever way the mesh points, hangs limp
// in a lull, and waves run out to its fly (wm_cloth_stream). Opted in with
// WorldMotion.opt_in(material, true) it also stands out in a passing train's slipstream.
#include "res://game/shaders/world_motion.gdshaderinc"
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform float roughness = .9;
uniform float translucency = .25;   // light through thin cotton
uniform bool flag = false;
uniform bool streams = false;
uniform bool use_uv2 = true;
uniform vec3 pin = vec3(0.0);
uniform vec3 free_dir = vec3(0.0, -1.0, 0.0);
uniform float cloth_length = 1.0;   // metres from the held edge to the free edge
uniform float flutter = 1.0;
uniform bool instanced = false;     // MultiMesh with custom data (see above)
// Cloth lying against something (a sari draped over a wall): where UV.x is above .5 the
// flutter only lifts it off, along its normal, never through what it lies on.
uniform bool uv_marks_outward = false;
void vertex() {
	float free = use_uv2 ? UV2.x : clamp(dot(VERTEX - pin, free_dir) / max(cloth_length, .01), 0.0, 1.0);
	float seed = use_uv2 ? UV2.y : 0.0;
	float gain = flutter;
	if (instanced) {
		seed = fract(seed + INSTANCE_CUSTOM.r);
		if (INSTANCE_CUSTOM.g > 0.0) gain *= INSTANCE_CUSTOM.g;
	} else seed = fract(seed + wm_seed(MODEL_MATRIX));
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 push;
	vec3 face = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (streams) {
		float d = max(dot(VERTEX - pin, free_dir), 0.0) * length(MODEL_MATRIX[0].xyz);
		push = wm_cloth_stream(normalize((MODEL_MATRIX * vec4(free_dir, 0.0)).xyz), d, clamp(d / max(cloth_length, .01), 0.0, 1.0), seed, cloth_length, wm_slipstream_at(MODEL_MATRIX[3].xyz));
	} else if (flag) {
		push = wm_cloth_flag(p, face, free, seed, cloth_length);
		if (uv_marks_outward && UV.x > .5) {
			// Blown off the wall, the hem swings out and up; it never goes through the wall.
			float lifted = abs(dot(push, face));
			push = face * lifted + vec3(0.0, lifted * .7, 0.0);
		}
	}
	else push = wm_cloth_hang(p, face, free, seed, cloth_length);
	VERTEX += wm_model(MODEL_MATRIX, push * gain);
}
void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	ALBEDO = COLOR.rgb * albedo.rgb * tex.rgb;
	ROUGHNESS = roughness;
	SPECULAR = .2;
	BACKLIGHT = ALBEDO * translucency;
}
