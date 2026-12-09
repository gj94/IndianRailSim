shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The Walayar ghat's cut faces and stonework (game/ghat_earthworks.gd, game/ghat_works.gd).
// One surface per tile; what each triangle is lives in vertex alpha:
//   0 gneiss rock (blasted faces, benches, boulders)   1 stone masonry (breast and wing walls)
//   2 earth (ramps, spoil, catch-water bunds)          3 concrete (drain linings, plinths)
// Vertex colour is the base tint (sRGB-ish, linearised by the code); UV.x the dryness of
// the country (0 Kerala's wet west, 1 Tamil Nadu's rain shadow) for the growth on ledges.
// Rock detail is procedural (no rock photograph in assets/): foliation bands of the
// gneiss, blocky fracture patches, iron staining, dark water streaks, presplit drill
// traces on the steep blasted faces, and a bump from the same height field.
uniform sampler2D masonry_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D masonry_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://game/shaders/land_wet.gdshaderinc"
varying vec3 world_pos;
varying float drain_dir; // a lined drain's floor: the way its water runs (radians + 2), else 0
varying vec3 world_normal;
varying float dryness;
varying float bare;

float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + .5)) + ivec2(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h) * (1.0 / 4294967295.0);
}
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1)), f.x), f.y);
}
// Octaves turned against each other: no lattice-aligned squares.
const mat2 TURN = mat2(vec2(.8, -.6), vec2(.6, .8));
float fbm(vec2 p) {
	float v = noise(p) * .52;
	p = TURN * p * 2.03 + 17.1; v += noise(p) * .28;
	p = TURN * p * 2.01 + 3.7; v += noise(p) * .14;
	p = TURN * p * 2.07 + 9.2; v += noise(p) * .06;
	return v;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0)).xyz);
	dryness = UV.x;
	bare = UV.y < 1.0 ? UV.y : 0.0;
	drain_dir = UV.y >= 1.0 ? UV.y : 0.0;
}

void fragment() {
	float footprint = length(fwidth(world_pos.xz)) + length(fwidth(world_pos.y));
	int kind = int(floor(COLOR.a * 3.0 + .5));
	vec3 n = world_normal;
	// Horizontal coordinate along a face, and height: a face's own plane.
	vec2 side = normalize(vec2(-n.z, n.x) + vec2(1e-4));
	float along = dot(world_pos.xz, side);
	vec2 face_uv = vec2(along, world_pos.y);
	vec2 top_uv = world_pos.xz;
	float steep = 1.0 - smoothstep(.55, .85, abs(n.y));
	vec2 uv = mix(top_uv, face_uv, steep);
	vec3 paint = COLOR.rgb;
	float height = 0.0;
	float bump = .0;
	float rough = .9;
	vec3 tex_normal = vec3(.5, .5, 1.0);
	float tex_depth = 0.0;
	vec2 tex_uv = uv;
	if (kind == 0) {
		// Gneiss: grey, in large patches of fresher and more weathered rock, with
		// dipping foliation bands and dark joints (filtered: no pixel noise at a distance).
		float blur = clamp(length(fwidth(uv)) * 1.5, 0.0, 1.0);
		float patches = fbm(uv * .18 + 2.7);
		float band_coord = world_pos.y * .8 + along * .3 + fbm(uv * .2) * 2.5;
		float band = smoothstep(.2, .8, sin(band_coord * 1.3) * .5 + .5) * smoothstep(.3, .6, fbm(uv * .12 + 7.0));
		float grain = mix(noise(TURN * uv * 1.3), .5, blur * .6);
		float fine = mix(noise(TURN * TURN * uv * 4.7), .5, blur);
		float mottle = mix(fbm(TURN * uv * .7 + 3.3), .5, blur);
		vec3 rock = paint * mix(.68, 1.15, patches) * mix(.84, 1.1, mottle) * mix(1.0, .9, band) * mix(.9, 1.06, grain) * mix(.95, 1.04, fine);
		// Joints: sub-horizontal sheeting every 2-3 m and steep cross joints, dark and
		// a little recessed; softened with distance.
		float jy = world_pos.y * .42 + along * .06 + fbm(uv * .15 + 5.0) * .3;
		float jx = along * .28 + world_pos.y * .05 + fbm(uv * .12 + 9.0) * .35;
		// Each family filtered by its own screen rate: lines thinner than a pixel fade out
		// instead of aliasing into stripes at grazing angles.
		float fy = fwidth(jy), fx = fwidth(jx);
		float jwy = .02 + fy * 1.2, jwx = .02 + fx * 1.2;
		float joint = max((1.0 - smoothstep(jwy * .5, jwy * 1.6, 1.0 - abs(fract(jy) - .5) * 2.0)) * (1.0 - smoothstep(.08, .25, fy)),
			(1.0 - smoothstep(jwx * .5, jwx * 1.6, 1.0 - abs(fract(jx) - .5) * 2.0)) * steep * (1.0 - smoothstep(.08, .25, fx)));
		joint *= smoothstep(.3, .55, noise(uv * .45 + 1.3));
		rock *= mix(1.0, .62, joint * (1.0 - blur * .5));
		// Iron staining (rust brown) seeping from joints, paler weathered rinds.
		float rust = smoothstep(.55, .8, fbm(uv * .25 + 4.1));
		rock = mix(rock, rock * vec3(1.22, .93, .70), rust * .65);
		float rind = smoothstep(.6, .82, fbm(uv * .4 + 11.0));
		rock = mix(rock, vec3(dot(rock, vec3(.33))) * 1.15, rind * .4);
		// Dark water streaks running down the faces from the ledges.
		float streak = smoothstep(.6, .9, noise(vec2(along * .22, world_pos.y * .03))) * steep * (1.0 - smoothstep(.15, .5, fwidth(along * .22)));
		rock *= mix(1.0, .72, streak);
		// Presplit drill traces: half-barrels of the blast holes about 0.9 m apart on the
		// steep blasted faces, in runs broken where the rock spalled.
		float tw = .06 + fwidth(along / .9) * 1.5;
		float trace_fade = 1.0 - smoothstep(.1, .3, fwidth(along / .9));
		float trace = 1.0 - smoothstep(tw * .4, tw, abs(fract(along / .9) - .5));
		trace *= steep * smoothstep(.6, .75, noise(vec2(along * .3, world_pos.y * .15))) * (1.0 - blur);
		rock *= mix(1.0, .86, trace * trace_fade);
		paint = rock;
		// A gentle bump: screen-space derivatives of a noisy field turn blotchy if strong.
		height = patches * 1.2 + grain * .25 - joint * .15 - trace * .1;
		bump = .16 * (1.0 - blur * .7);
		rough = .84 - streak * .2;
	} else if (kind == 1) {
		// Coursed rubble masonry (CC0 stone_block_wall) at about 1.2 m a repeat.
		vec2 m = vec2(along, world_pos.y) / 1.25;
		if (steep < .5) m = world_pos.xz / 1.25;
		tex_uv = m;
		paint *= texture(masonry_albedo, m).rgb * 1.25;
		tex_normal = texture(masonry_normal, m).rgb; tex_depth = .9;
		rough = .88;
	} else if (kind == 2) {
		vec2 m = uv / 2.6;
		tex_uv = m;
		paint *= texture(earth_albedo, m).rgb * 1.15;
		tex_normal = texture(earth_normal, m).rgb; tex_depth = .7;
		rough = .95;
	} else {
		paint *= texture(concrete_albedo, uv / 2.0).rgb * 1.2;
		rough = .86;
	}
	// Growth on ledges and the tops of walls: green in Kerala, straw in Tamil Nadu.
	if (kind != 3) {
		float up = smoothstep(.62, .9, n.y);
		float tuft = smoothstep(.35, .7, fbm(world_pos.xz * .45 + 2.0));
		vec3 growth = mix(vec3(.16, .22, .07), vec3(.42, .36, .2), dryness) * mix(.7, 1.15, fbm(world_pos.xz * 1.3));
		paint = mix(paint, growth, up * mix(.35, .9, tuft) * (kind == 2 ? .6 : 1.0) * (1.0 - bare));
	}
	ALBEDO = clamp(paint, 0.0, 1.0);
	ROUGHNESS = rough;
	SPECULAR = .3;
	// Bump from the procedural height field (surface gradient, view space).
	if (bump > 0.0) {
		vec3 dpdx = dFdx(VERTEX), dpdy = dFdy(VERTEX);
		float dhdx = dFdx(height), dhdy = dFdy(height);
		vec3 r1 = cross(dpdy, NORMAL), r2 = cross(NORMAL, dpdx);
		float det = dot(dpdx, r1);
		vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
		NORMAL = normalize(abs(det) * NORMAL - grad * bump);
	} else if (tex_depth > 0.0) {
		// Tangent frame from the texture's own world-space UV (as scenery_architecture).
		vec3 p2 = cross(dFdy(VERTEX), NORMAL), p1 = cross(NORMAL, dFdx(VERTEX));
		vec2 a = dFdx(tex_uv), b = dFdy(tex_uv);
		vec3 t = p2 * a.x + p1 * b.x, bt = p2 * a.y + p1 * b.y;
		float scale = inversesqrt(max(max(dot(t, t), dot(bt, bt)), 1e-8));
		vec3 tb = tex_normal * 2.0 - 1.0; tb.xy *= tex_depth;
		NORMAL = normalize(mat3(t * scale, bt * scale, NORMAL) * normalize(tb));
	}
	if (weather_ground_any() > 0.0) {
		// The ghat in the monsoon (docs/wet-weather.md "The land in the rain"): the gneiss
		// darkens and takes a film, water comes down the blasted faces in threads from the joints
		// and ledges (sheets in a downpour, running on a while after), masonry darkens in runs,
		// earth goes to mud, and the lined side drains fill and run brown along the cutting.
		vec4 gw = land_water(world_pos.xz);
		float wet = land_wetness(world_pos.xz, gw, (n.y - .5) * .6, footprint);
		float porous = kind == 2 ? 1.0 : (kind == 1 ? .7 : (kind == 3 ? .6 : .45));
		ALBEDO *= mix(1.0, wet_darkening(porous), wet);
		// Rough enough that the bumped gneiss does not sparkle: a dark sheen, glints in the threads.
		ROUGHNESS = mix(ROUGHNESS, mix(.50, .46, porous) + .1 * steep, wet);
		SPECULAR = mix(SPECULAR, .34, wet);
		float near_eye = 1.0 - smoothstep(140.0, 220.0, length(world_pos - CAMERA_POSITION_WORLD));
		float water_now = 0.0;
		if ((gw.z > .002 || gw.w > .2) && near_eye > 0.0) {
			// High: faces within about 80 m; Epic out to 200 m (weather_detail).
			float face_reach = mix(80.0, 200.0, clamp((weather_detail - 1.0) * 2.0, 0.0, 1.0));
			float face_near = 1.0 - smoothstep(face_reach * .6, face_reach, length(world_pos - CAMERA_POSITION_WORLD));
			if (steep > .3 && kind != 3 && face_near > 0.0 && weather_detail >= 1.0) {
				// Water down the blasted faces along the fall line: wandering threads from the
				// joints, darker wet streaks with a silvery core, pale where it surges.
				// Rock sheds the rain at once: the faces run within minutes of heavy rain, and on
				// while the ground above drains.
				float pours = max(smoothstep(.2, .8, gw.w), smoothstep(.12, .6, gw.z)) * (kind == 2 ? .6 : 1.0) * mix(.75, 1.3, land_flow(world_pos.xz));
				vec4 fw = land_face_flow(world_pos.xz, world_pos.y, n, pours, TIME, footprint);
				float streak = fw.x * face_near * steep, core = fw.y * face_near * steep;
				// Mostly darker-than-face wet streaks; the core a thin sheen, pale froth only close.
				float close = 1.0 - smoothstep(15.0, 35.0, length(world_pos - CAMERA_POSITION_WORLD));
				ALBEDO *= mix(1.0, .52, streak) * mix(1.0, .85, core);
				ALBEDO = mix(ALBEDO, vec3(.36, .36, .34), fw.z * core * .45 * close);
				ROUGHNESS = mix(mix(ROUGHNESS, .46, streak), .22, core);
				SPECULAR = mix(mix(SPECULAR, .26, streak), .32, core);
				// Close by (a side window, the cab passing), the cores are crisp silver: the sky
				// caught in a moving film a few millimetres thick.
				float core_close = core * (1.0 - smoothstep(10.0, 25.0, length(world_pos - CAMERA_POSITION_WORLD)));
				ROUGHNESS = mix(ROUGHNESS, .07, core_close);
				SPECULAR = mix(SPECULAR, .5, core_close);
				vec3 across3 = vec3(side.x, 0.0, side.y);
				NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(across3 * fw.w, 0.0)).xyz * core * .6);
				water_now = streak;
			}
			if (drain_dir >= 1.0 && n.y > .9) {
				// The drain floor: brown water rising over it and running along the cut.
				float fill = max(smoothstep(.06, .35, gw.z), smoothstep(.3, .8, gw.w) * .8);
				if (fill > 0.0) {
					float ang = drain_dir - 2.0 - PI;
					vec4 flow = weather_detail >= 1.0 ? land_runoff(world_pos.xz, vec2(cos(ang), sin(ang)), 1.0, .6 + 2.2 * fill, TIME, footprint) : vec4(0.0);
					vec2 rings = wet_ripples_at(world_pos.xz, gw.w, TIME, footprint);
					ALBEDO = mix(ALBEDO, land_muddy_water(flow.y * smoothstep(.3, .8, fill)), fill);
					ROUGHNESS = mix(ROUGHNESS, .05 + .08 * fill, fill);
					SPECULAR = mix(SPECULAR, .5, fill);
					AO = min(AO, wet_puddle_ambient(fill));
					vec2 tilt = (flow.zw * .5 + rings) * fill;
					NORMAL = normalize(mix(NORMAL, wet_water_normal(vec2(0.0), VIEW_MATRIX), fill) + (VIEW_MATRIX * vec4(-tilt.x, 0.0, -tilt.y, 0.0)).xyz);
					water_now = max(water_now, fill);
				}
			} else if (n.y > .97) {
				// Puddles on the benches, the cut's top and the drains' lips.
				vec2 water = land_puddle(world_pos.xz, (kind == 2 ? .1 : -.1) + land_gather(world_pos.xz), gw.z);
				if (water.x > 0.0) {
					vec2 slope = wet_ripples_at(world_pos.xz, gw.w, TIME, footprint) * water.x;
					ALBEDO *= mix(1.0, .55, water.x);
					ROUGHNESS = mix(ROUGHNESS, .04 + .05 * gw.w, water.x);
					AO = min(AO, wet_puddle_ambient(water.x));
					NORMAL = normalize(mix(NORMAL, wet_water_normal(vec2(0.0), VIEW_MATRIX), water.x) + (VIEW_MATRIX * vec4(-slope.x, 0.0, -slope.y, 0.0)).xyz);
					water_now = max(water_now, water.x);
				}
			}
		}
		// Lamps and signals in the wet rock: only close by (the list's loop over every rock
		// pixel of a cutting was most of this shader's cost in the wet).
		float dist = length(world_pos - CAMERA_POSITION_WORLD);
		if (dist < 90.0) EMISSION = max(wet, water_now) * (1.0 - smoothstep(60.0, 90.0, dist)) * wet_light_reflections(VERTEX, NORMAL, VIEW_MATRIX, ROUGHNESS);
	}
}
