shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Flood water over the line (game/chaos/flood.gd, docs/chaos-nature.md): a surface of its own, the only standing
// water the track ever has. The mesh carries what lies under it, so depth is known without reading the screen:
//   UV      metres across from the worked track (right +), metres along
//   UV2     the ground's height, the nearest track's reference height (rail top .5 over it); both from the anchor
//   CUSTOM0 metres to the nearest track's centre; 1 .. 0 how far inside the flood's outline; the rail top's
//           smoothed height there; how much the surface has sunk towards the ends
//   NORMAL  the way the track runs
// It is as thick as paint: a hand's depth hides everything. So it is drawn opaque, as the rivers are (the sky's
// light and the bounced light come out right, and nothing sorts wrongly against it), and the little that is seen
// through the last centimetres, stones and the rail's head, is painted here. Where the land or the track stands
// higher, the depth test cuts the water along it.
uniform float flood_level = -1.0;          // the surface over the rail's top, metres (the row's own number)
uniform vec2 drift = vec2(.12, .05); // which way it runs, metres a second (the anchor's x, z)
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 wake[2];                // a train in it: front, rear (metres along), speed (signed), its track (metres across)
uniform float wake_life[2];
uniform vec3 body_thick : source_color = vec3(.43, .36, .27);
uniform vec3 body_thin : source_color = vec3(.36, .315, .235);
global uniform vec4 weather_wind;
global uniform float train_night_glow;
#include "res://game/shaders/weather_wet.gdshaderinc"
varying vec3 at;                     // from the anchor: stays put when the map's origin moves
varying vec3 world_at;
varying vec3 along_dir;
varying float bed_rail;              // the surface over the nearest track's reference
varying float over_ground;           // the surface over the ground
varying float across;

void vertex() {
	float inside = CUSTOM0.y;
	float top = CUSTOM0.z + flood_level - CUSTOM0.w;
	// Low land beside the line: towards the outline the surface comes down to the ground.
	float held = smoothstep(3.2, 7.0, CUSTOM0.x);
	top = min(top, mix(1.0e4, UV2.x + mix(-.12, 2.8, inside * inside), step(.001, held)));
	top = min(top, UV2.y + .54 + held * 50.0);
	VERTEX.y = top;
	at = VERTEX;
	across = CUSTOM0.x;
	bed_rail = top - UV2.y;
	over_ground = top - UV2.x;
	along_dir = NORMAL;
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

// The ballast's height over the track's reference (game/track_view.gd bed_height).
float bed_height(float x) {
	return x < 1.62 ? mix(.282, .300, smoothstep(1.30, 1.62, x)) : (x < 1.90 ? mix(.300, .285, (x - 1.62) / .28)
		: (x < 2.48 ? mix(.285, -.10, (x - 1.90) / .58) : -.10 - (x - 2.48) * .6));
}

void fragment() {
	vec2 p = at.xz;
	float footprint = length(fwidth(p));
	vec4 coarse = texture(noise_tex, p * .11 - drift * TIME * .11);
	// How deep it is here: over the ballast, its stones a ragged edge, or over the land.
	float stones = (texture(noise_tex, p * 1.9).a - .5) * .075 + (texture(noise_tex, p * .13).b - .5) * .05;
	float over_bed = bed_rail - bed_height(across) - stones;
	float depth = across < 3.4 ? min(over_bed, max(over_ground, over_bed * step(across, 2.6))) : over_ground - stones * .8;
	float rail = 1.0 - smoothstep(.034, .048 + footprint * .5, abs(across - .874));
	depth = mix(depth, max(bed_rail - .5, 0.0), rail);

	// Small ripples, two sets carried by the drift; livelier where it is shallow or the wind is up.
	float shallow = exp(-max(depth, 0.0) * 7.0);
	float wind = clamp(length(weather_wind.xy) * .10, 0.0, 1.2);
	vec2 slope = (texture(noise_tex, p * .19 - drift * TIME * .19).rg - .5) * (.16 + .12 * wind);
	slope += (texture(noise_tex, p.yx * .57 - drift.yx * TIME * .75).gr - .5) * (.13 + .10 * wind);
	slope += (texture(noise_tex, p * 1.63 - drift * TIME * 2.4).rg - .5) * (.05 + .16 * shallow);
	// Slow slicks: smoother lanes drawn out along the drift.
	vec2 dd = normalize(drift + vec2(1e-5));
	vec2 q = vec2(dot(p, dd) - length(drift) * TIME, dot(p, vec2(-dd.y, dd.x)));
	float lane = texture(noise_tex, q * vec2(.011, .055)).b;
	slope *= mix(.45, 1.25, smoothstep(.38, .62, lane));
	vec4 rain = weather_ground_any() > 0.0 ? wet_rain_on_water(world_at.xz, weather_water.y, TIME) : vec4(0.0);
	if (depth <= .004) discard;

	// A train in it: churned between and beside the wheels, waves going out to both sides, froth behind.
	float foam = 0.0, stir = 0.0;
	vec3 side3 = cross(along_dir, vec3(0.0, 1.0, 0.0));
	for (int i = 0; i < 2; i++) {
		if (wake_life[i] <= 0.0) continue;
		float way = wake[i].z < 0.0 ? -1.0 : 1.0;
		float pace = clamp(abs(wake[i].z) / 5.5, 0.0, 1.3) * wake_life[i];
		float behind = (wake[i].x - UV.y) * way;
		float body = abs(wake[i].x - wake[i].y);
		float off = UV.x - wake[i].w, far = abs(off);
		float tail = max(behind - body, 0.0);
		float here = smoothstep(-.8, .6, behind) * exp(-tail * .055);
		float churn = here * (1.0 - smoothstep(1.0, 2.5, far)) * pace;
		vec4 boil = textureLod(noise_tex, vec2(UV.y * .34 + TIME * .22 * way, UV.x * .5), 0.0);
		stir = max(stir, churn);
		slope += (boil.rg - .5) * churn * .9;
		foam = max(foam, churn * smoothstep(.50, .72, boil.a) * (.35 + .65 * (1.0 - smoothstep(.0, .55, abs(far - 1.05)))));
		// The waves: crests leaning back from each bogie.
		float back = behind - max(far - 1.2, 0.0) * 1.9;
		float set = smoothstep(-.3, .8, back) * exp(-max(back - body, 0.0) * .16) * exp(-max(far - 1.5, 0.0) * .22) * smoothstep(.9, 1.7, far);
		float swell = .5 + .5 * cos(back * .541);   // bogies about 11.6 m apart
		float crest = sin(back * 2.7 + (coarse.r - .5) * 5.0) * (.35 + coarse.b * .9) * set * pace * (.35 + .65 * swell) * (1.0 - smoothstep(.10, .5, footprint));
		vec3 away = normalize(along_dir * way * -.46 + side3 * sign(off) * .88);
		slope += away.xz * crest * .11;
		foam = max(foam, smoothstep(.80, 1.0, crest * 1.2) * .25 * smoothstep(.45, .65, boil.b));
	}

	// Rain: rings and the matte grey of a downpour, only while it falls here.
	slope += rain.xy;

	// Colour: laterite silt in suspension, a little darker and greener where it is thin and still.
	float silt = clamp(.5 + (coarse.b - .5) * .35 + (lane - .5) * .45, 0.0, 1.0);
	vec3 albedo = mix(body_thin * .82, body_thick, silt) * .42;
	albedo = wet_rain_pale(albedo, rain.w * .5);
	// The bed through the last few centimetres: wet stones, or the rail's head as a dull line.
	float cover = 1.0 - exp(-depth * mix(17.0, 24.0, silt));
	float pebble = texture(noise_tex, p * 2.3).a;
	vec3 bed = mix(mix(vec3(.030, .023, .017), vec3(.13, .105, .080), smoothstep(.35, .75, pebble)), vec3(.11, .085, .066), rail);
	albedo = mix(bed, albedo, cover);

	// What floats: leaves and bits of straw, one to a cell, going with the drift; more gathered in the lanes.
	float floats = 0.0;
	if (footprint < .035) {
		vec2 cell_at = q * 1.6;
		vec2 cell = floor(cell_at);
		float h = wet_hash(cell + vec2(11.0, 5.0));
		if (h < .06 + .22 * smoothstep(.55, .72, lane)) {
			float a = h * 811.0 + sin(TIME * .11 + h * 90.0) * .5;
			vec2 l = fract(cell_at) - vec2(.3) - .4 * vec2(fract(h * 97.0), fract(h * 53.0));
			l = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * l / 1.6;
			float kind = fract(h * 211.0);
			vec2 half_size = kind < .75 ? vec2(.045, .019) : vec2(.10, .0045);
			float r = length(l / half_size);
			if (kind < .75) r = abs(l.y) / (half_size.y * max(1.0 - pow(abs(l.x) / half_size.x, 2.0), .001));
			floats = (1.0 - smoothstep(.8, 1.15 + footprint * 25.0, r)) * step(abs(l.x), half_size.x) * (1.0 - smoothstep(.018, .035, footprint)) * smoothstep(.01, .03, depth);
			vec3 leaf = mix(vec3(.10, .115, .028), vec3(.20, .125, .035), fract(h * 71.0));
			if (kind >= .75) leaf = vec3(.24, .19, .10);
			albedo = mix(albedo, leaf, floats);
		}
	}
	float night = clamp(train_night_glow / 1.8, 0.0, 1.0);
	foam = clamp(foam, 0.0, 1.0);
	albedo = mix(albedo, vec3(.50, .43, .34) * mix(1.0, .5, night), foam * .75);
	albedo *= 1.0 + .12 * stir;

	vec3 n_world = normalize(vec3(-slope.x, 1.0, -slope.y));
	vec3 eye = normalize(world_at - CAMERA_POSITION_WORLD);
	vec3 r = reflect(eye, n_world);
	// The trees round about in it: below a ragged line the mirror shows them, not the sky.
	float azimuth = atan(r.z, r.x);
	float line = .10 + .10 * textureLod(noise_tex, vec2(azimuth * .31, .37), 0.0).b + .05 * textureLod(noise_tex, vec2(azimuth * 1.7, .71), 0.0).a;
	float scatter = clamp(rain.z * 2.0, 0.0, 1.0);
	float trees = (1.0 - smoothstep(-.03 - .1 * scatter, .03 + .1 * scatter, r.y - line)) * (1.0 - .5 * scatter);
	float glance = pow(clamp(1.0 - max(dot(-eye, n_world), 0.0), 0.0, 1.0), 5.0);
	float mirror = (.035 + .965 * glance) * (1.0 - floats) * smoothstep(.0, .02, depth);
	albedo = mix(albedo, vec3(.020, .032, .014), trees * clamp(mirror * 1.6, 0.0, .8) * (1.0 - foam));

	float solid = max(floats, foam);
	ALBEDO = albedo;
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);
	ROUGHNESS = mix(max(.055 + .05 * wind, rain.z), .8, solid);
	SPECULAR = mix(mix(.5, .06, trees), .1, solid);
	AO = wet_puddle_ambient(.8);
	float dist = length(world_at - CAMERA_POSITION_WORLD);
	if (night > 0.0 && dist < 90.0) EMISSION = (1.0 - smoothstep(60.0, 90.0, dist)) * wet_light_reflections(VERTEX, NORMAL, VIEW_MATRIX, ROUGHNESS) * (1.0 - solid);
}
