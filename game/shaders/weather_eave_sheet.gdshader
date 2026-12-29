shader_type spatial;
// Water off roofs as it reads in a monsoon (docs/wet-weather.md "Curtains, ropes and splashes"):
// the curtain off an unguttered eave (separate bead threads in steady rain, a broken sheet in a
// downpour), a gutter's overflow, the rope out of a spout or a downpipe's shoe; where it lands a
// bed of churned water and a low spray. One MultiMesh instance per edge segment
// (game/weather_drips.gd); the mesh (weather_drips.gd mesh_of_sheet()) has three parts in UV2.x:
// 0 the falling water (a strip along the edge, rows down the fall), 1 the bed where it lands,
// 2 the spray standing over it. UV = (along 0..1, down / across / up 0..1).
// Instance transform: origin the segment's start, basis x the segment, y = (air x, fall, air z),
// z outward (horizontal, unit). INSTANCE_CUSTOM: x amount 0..1 (0 nothing, .3 sparse bead
// threads, .6 a bead curtain, 1 a broken sheet; a rope: how full it runs), y the speed the
// water leaves the edge (m/s), z seed, w kind (0 sheet eave, 1 tile eave, 2 rope, 3 gutter
// overflow).
// The water's own light, so it reads by day against a grey sky as well as at night: each thread
// is a lens (its core shows the scene behind it flipped and darker, a little of the light lost
// in the falling water), its rims mirror the sky (the scene's own reflections and Fresnel, from
// the thread's round normal), the lower fall is aerated and pale; edge-on, a curtain's threads
// stack up as real ones do. Lamps and headlights give glints capped below a flare (custom light()).
// Under TAA the threads stay put across the edge while their beads run down them: the beads blur
// into the streaks a camera sees, the threads remain.
render_mode blend_mix, depth_draw_never, cull_disabled, world_vertex_coords, shadows_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
const float GRAVITY = 9.81;
const float ROPE_WHITE = .7;         // the clots of water a spout's rope breaks into: how white
uniform vec2 wind = vec2(0.0);       // world x, z, metres a second
uniform float gust = 0.0;            // 0..1, the gust now
uniform float brightness = 1.0;      // 0 hides everything
uniform float daylight = 1.0;        // 1 day .. 0 night
uniform float reach = 140.0;         // metres: faded out by here
uniform float spray = 1.0;           // 0: no spray wall (below the High preset)
// Cars standing or moving under the edges (weather_drips.gd): centre x, roof y, centre z,
// half length; and each one's heading (x, z). Water over a car lands on its roof.
uniform int car_count = 0;
uniform vec4 cars[24];
uniform vec2 car_dir[24];
varying vec3 sheet;        // x metres along the edge, y 0..1 down the fall / across the bed / up the spray, z the fall (m)
varying float part;
varying float amount;
varying float kind;
varying float on_track;    // 1: it lands on the track bed (nothing drawn there: no foam, no spray, no strip)
varying float seed;
varying float far_fade;
varying float near_fade;
varying float eye_m;      // metres from the eye: beyond 40 the threads are their mean (cheap)  // the falling water fades within a few metres of the eye (seen from inside it, its threads were slabs)
varying vec3 plane_normal; // world, towards the camera
varying float torn;        // 0..1: a passing train's air is tearing the falling water up here
#include "res://game/shaders/weather_passing.gdshaderinc"

// An integer hash of the float's bits: sin() hashes of large arguments are coarse on the GPU
// (Direct3D 12) and laid the curtain's noise out in blocks (night picture, 9 Dec 2026).
float sh_hash(float n) {
	uint h = floatBitsToUint(n*1.0001+.5);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h)*(1.0/4294967295.0);
}
float sh_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	float a = sh_hash(i.x+i.y*57.0), b = sh_hash(i.x+1.0+i.y*57.0);
	float c = sh_hash(i.x+(i.y+1.0)*57.0), d = sh_hash(i.x+1.0+(i.y+1.0)*57.0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Where the water is t seconds after leaving the edge at `top`.
vec3 trajectory(vec3 top, vec3 out_dir, float speed, vec3 drift, float t) {
	float tau = 1.3;
	float blown = t-tau*(1.0-exp(-t/tau));
	return top+out_dir*speed*t+drift*blown-vec3(0.0, .5*GRAVITY*t*t, 0.0);
}

void vertex() {
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 along = MODEL_MATRIX[0].xyz;
	float fall = max(MODEL_MATRIX[1].y, .15);
	vec3 air = vec3(MODEL_MATRIX[1].x, 0.0, MODEL_MATRIX[1].z);
	vec3 out_dir = MODEL_MATRIX[2].xyz;
	amount = INSTANCE_CUSTOM.x*brightness;
	float speed = INSTANCE_CUSTOM.y;
	seed = INSTANCE_CUSTOM.z;
	kind = INSTANCE_CUSTOM.w;
	on_track = step(9.5, kind);
	kind -= on_track*10.0;
	part = UV2.x;
	float u = UV.x, v = UV.y;
	float len = length(along);
	// A rope (spout, downpipe shoe) is a narrow strip turned to the camera round the vertical.
	if (kind > 1.5 && kind < 2.5) {
		vec3 to_eye = CAMERA_POSITION_WORLD-start; to_eye.y = 0.0;
		vec3 across = normalize(cross(vec3(0.0, 1.0, 0.0), normalize(to_eye+vec3(1e-4, 0.0, 0.0))));
		// (Near the eye at its own size, a few fingers; the wider one is for reading from across the tracks.)
		len = mix(.07, .16, amount)*mix(.45, 1.0, smoothstep(3.0, 14.0, length(CAMERA_POSITION_WORLD-start-vec3(0.0, -fall*.5, 0.0))));
		along = across*len;
		start -= along*.5;
	}
	vec3 top = start+along*u+out_dir*.03;
	// The fall here, cut short by a car's roof below the edge.
	float drop = fall;
	for (int i = 0; i < car_count; i++) {
		vec2 d = top.xz-cars[i].xz;
		float a = dot(d, car_dir[i]);
		float side = abs(d.x*car_dir[i].y-d.y*car_dir[i].x);
		if (abs(a) < cars[i].w && side < 1.62 && top.y > cars[i].y+.05) drop = min(drop, top.y-cars[i].y);
	}
	float landing = sqrt(2.0*drop/GRAVITY);
	// The wind leans the falling water and a gust sways the curtain in and out.
	// (Plumb curtains beside slanting rain looked drawn: the water off a roof leans with the wind
	// as it picks it up, and a gust sways it in a wave running along the eave.)
	vec3 drift = vec3(wind.x, 0.0, wind.y)*.85+air;
	// Sections of a few metres swing on their own in a gust (the wave along the eave, and each
	// section's own phase).
	float section = floor((u*len+seed*7.0)/3.0);
	float sway = sin(TIME*1.7-u*len*.35+start.x*.31+seed)*.45+sin(TIME*.73+u*len*.11+seed*3.0)*.3+sin(TIME*2.3+section*2.7)*.25*smoothstep(.2, .8, gust);
	drift += (out_dir*1.8+normalize(along+vec3(1e-5))*.7)*sway*(.25+gust*1.6);
	// A train rushing by: its bow pushes the curtain out, its slipstream drags it along beside the
	// coaches in shivers and tears it up, and behind the last coach it swings back.
	torn = 0.0;
	if (passing_any()) {
		vec3 train_air = passing_air(top-vec3(0.0, drop*.55, 0.0));
		float gale = length(train_air);
		if (gale > .05) {
			float shiver = sin(TIME*7.3-u*len*1.1+seed*2.0)*.6+sin(TIME*12.7+u*len*2.3+seed*5.0)*.4;
			drift += train_air*(1.0+.32*shiver)+out_dir*shiver*min(gale, 9.0)*.12;
			torn = smoothstep(1.5, 9.0, gale);
			// The blow shakes loose what the sheet and its gutter were holding.
			amount *= 1.0+torn*.25;
		}
	}
	vec3 at;
	vec3 land = trajectory(top, out_dir, speed, drift, landing);
	land.y = top.y-drop;
	if (part < .5) {
		at = trajectory(top, out_dir, speed, drift, v*landing);
		if (v > .999) at = land;
		sheet = vec3(u*len+seed*7.0, v, drop);
	} else if (part < 1.5) {
		// The bed: a band across the landing line, wider in a downpour and under a rope.
		float wide = mix(.35, .8, amount)*(kind > 1.5 && kind < 2.5 ? 1.8 : 1.0);
		vec3 o = normalize(vec3(out_dir.x, 0.0, out_dir.z)+vec3(1e-4, 0.0, 0.0));
		if (kind > 1.5 && kind < 2.5) o = normalize(vec3(along.z, 0.0, -along.x)+vec3(1e-4, 0.0, 0.0));
		at = land+o*(v-.45)*wide+vec3(0.0, .025, 0.0);
		if (kind > 1.5 && kind < 2.5) at += along*(u-.5)*1.5/max(len, .01)*.6;
		sheet = vec3(u*len+seed*7.0, v, wide);
	} else {
		// The spray: a low wall of mist standing over the landing line.
		float high = mix(.25, 1.1, amount*amount)*(kind > 1.5 && kind < 2.5 ? 1.2 : 1.0);
		at = land+vec3(0.0, v*high, 0.0)+drift*.06*v;
		if (kind > 1.5 && kind < 2.5) at += along*(u-.5)*2.5/max(len, .01)*.6;
		sheet = vec3(u*len+seed*7.0, v, high);
	}
	float dist = length(CAMERA_POSITION_WORLD-at);
	far_fade = 1.0-smoothstep(reach*.7, reach, dist);
	near_fade = smoothstep(1.2, 4.5, dist);
	// (A rope is a hand wide: faded like the curtain, one 3 m off lost its top and began in the open sky.)
	if (kind > 1.5 && kind < 2.5) near_fade = smoothstep(.4, 1.4, dist);
	eye_m = dist;
	// Far away the spray is a few pixels and the bed hardly more: not drawn (cost, review 9 Dec).
	if ((part > 1.5 && dist > 45.0) || (part > .5 && part < 1.5 && dist > 90.0)) at = start;
	// On the track bed the landing water leaves nothing to see but the wet stones, which the ground
	// already darkens (geographic_ground, track ballast): a strip drawn here, meant as the darker
	// wet line, was paler than they are by day and lay along the rail as a white band (23 Dec 2026).
	// On a coach's roof under the eave it stays.
	if (part > .5 && part < 1.5 && on_track > .5 && drop >= fall-.01) at = start;
	if (amount <= .001 || far_fade <= 0.0 || (part > 1.5 && (spray < .5 || on_track > .5))) at = start;
	plane_normal = normalize(cross(normalize(along+vec3(1e-5)), vec3(0.0, 1.0, 0.0)));
	if (dot(plane_normal, CAMERA_POSITION_WORLD-at) < 0.0) plane_normal = -plane_normal;
	if (part > .5 && part < 1.5) plane_normal = vec3(0.0, 1.0, 0.0);
	VERTEX = at;
	NORMAL = plane_normal;
}

// Threads across the edge: (coverage, signed place across the nearest thread -1..1, its width in
// pixels). `x` metres along, `y_m` metres fallen, `px` metres a pixel along.
// `heavy`: this part of the edge runs heavy (thicker threads).
vec3 threads(float x, float y_m, float px, float pitch, float width, float density, float heavy, out float which) {
	which = floor(x/pitch);
	float k0 = floor(x/pitch);
	float best = 0.0, across = 0.0, pixels = 1.0;
	for (int j = -1; j <= 1; j++) {
		float k = k0+float(j);
		float h1 = sh_hash(k*1.37+seed*3.1), h2 = sh_hash(k*7.11+seed), h3 = sh_hash(k*3.3+seed*5.7);
		// Threads come and go as the sheet's water finds its valleys.
		float on = step(h1, density)*smoothstep(.25, .45, sh_noise(vec2(k*.71, TIME*.35+h2*9.0))+density*.35);
		if (on <= 0.0) continue;
		// Each wanders a few centimetres a metre fallen, slowly.
		float centre = (k+.5+.4*(h2-.5))*pitch+(sin(TIME*(.8+h3)+h1*30.0)*.025+sin(y_m*1.7+h2*20.0)*.02)*y_m;
		// It leaves the edge as a rope, necks within half a metre, then thickens again as it
		// breaks into a train of drops; each thread its own size and fullness.
		float neck = mix(1.7, .65, smoothstep(0.0, .45, y_m))+smoothstep(.8, 2.5, y_m)*.6;
		// (Near the eye at its own size: the wider one is for reading from across the tracks, and at
		// 2-4 m made strips of glass a hand wide.)
		float w = width*(.45+1.1*h3)*neck*(1.0+heavy*1.2)*mix(.40, 1.0, smoothstep(2.5, 9.0, eye_m));
		float drawn = max(w, px*1.4);
		float d = (x-centre)/(drawn*.5);
		float c = on*max(0.0, 1.0-d*d)*min(1.0, w/drawn*1.25)*(.55+.6*h2);
		if (c > best) { best = c; which = k; across = clamp(d, -1.0, 1.0); pixels = drawn/px; }
	}
	return vec3(best, across, pixels);
}

void fragment() {
	if (amount <= .001) discard;
	float x = sheet.x;
	float px = max(fwidth(x), 1e-4);
	float a;
	vec3 colour = vec3(0.0);
	float rim_light = 0.0;
	vec3 n_world = plane_normal;
	float aerated = 0.0, single = 0.0;
	float view_cos = abs(dot(normalize(CAMERA_POSITION_WORLD-(INV_VIEW_MATRIX*vec4(VERTEX, 1.0)).xyz), plane_normal));
	if (part < .5) {
		float y = sheet.y, y_m = y*sheet.z;
		bool rope = kind > 1.5 && kind < 2.5;
		// Pitch and width of the threads: a sheet roof's corrugations (7.6 cm), a tile's channels,
		// a gutter brimming over in patches; a rope one thick stream.
		// A gutter brims over its lip in thick, broken streams where it sags or is choked.
		float pitch = kind < .5 ? .076 : (kind < 1.5 ? .19 : (rope ? 1.0 : .32));
		float width = kind < .5 ? mix(.007, .014, amount) : (kind < 1.5 ? mix(.009, .022, amount) : mix(.022, .05, amount));
		float density = clamp(amount*1.35, 0.0, 1.0);
		// A gutter's lip beads all along in steady rain; only when it brims over does it run in
		// patches where it sags or is choked.
		if (kind > 2.5) density = clamp(amount*2.2, 0.0, 1.0)*mix(1.0, smoothstep(.4, .7, sh_noise(vec2(x*.35, TIME*.15))), smoothstep(.6, .9, amount));
		// Never even along its length: a sheet roof sags and its laps gather the water, a gutter
		// sags between brackets, a tile course runs heavier here and nearly dry there; a few gaps.
		float run = sh_noise(vec2(x*.45+seed*3.7, 7.0))*.65+sh_noise(vec2(x*1.3+seed, 3.0))*.35;
		density *= mix(.25, 1.35, smoothstep(.2, .8, run))*step(.12, run);
		float heavy = smoothstep(.62, .85, run);
		vec3 t;
		float which = 0.0, apart = 0.0; // apart: 1 where single threads can be told from one another
		float clots = 0.0;
		if (rope) {
			// Across the rope: UV.x runs 0..1 over its width (the strip is the rope).
			float s = (UV.x-.5)*2.0;
			float wobble = .25*sin(y_m*4.0-TIME*9.0+seed)*smoothstep(.1, .8, y_m);
			float d = (s-wobble)/mix(.55, .95, amount);
			t = vec3(max(0.0, 1.0-d*d), clamp(d, -1.0, 1.0), 4.0);
			// Close to it is strands and gaps running down, not one smooth strip.
			t.x *= mix(1.0, smoothstep(.2, .8, sh_noise(vec2(UV.x*7.0+seed, y_m*1.3-TIME*6.5))), .6*(1.0-smoothstep(7.0, 18.0, eye_m)));
			// A metre or two down it breaks up: clots of water with air between them, thinner towards the foot.
			clots = smoothstep(.34, .62, sh_noise(vec2(UV.x*2.6+seed*3.0, y_m*2.1-TIME*8.5)))*smoothstep(.7, 2.0, y_m);
			t.x *= mix(1.0, .12+clots*mix(1.0, .6, smoothstep(2.0, 5.0, y_m)), smoothstep(.7, 2.0, y_m));
		} else if (eye_m > 40.0) {
			// Far: the threads are finer than a pixel apart; their mean coverage alone.
			// (Brighter than the threads' bare coverage: at 20-60 m a real curtain reads as a line of
			// grey streaks, its moving beads smeared by the eye; review 2.)
			t = vec3(min(density*max(clamp(width*1.1/pitch, 0.0, 1.0)*2.4, .3), .55), 0.0, 1.0);
		} else {
			t = threads(x, y_m, px, pitch, width, clamp(density, 0.0, 1.0), heavy, which);
			// Unresolved threads (closer together than a couple of pixels): their mean coverage.
			float mean = min(density*max(clamp(width*1.1/pitch, 0.0, 1.0)*2.4, .3), .55);
			float res = smoothstep(1.2, 3.5, pitch/px);
			t.x = mix(mean, t.x, res);
			t.y *= res;
			apart = res;
			// Close to, a stream is a bundle of strands running down, never one smooth strip.
			if (eye_m < 12.0) t.x *= mix(1.0, smoothstep(.15, .75, sh_noise(vec2(x*260.0, y_m*1.1-TIME*6.0))), .55*(1.0-smoothstep(5.0, 12.0, eye_m)));
		}
		// A downpour's sheet between the threads, torn into gaps and tongues.
		float sheet_fill = (kind < 1.5) ? smoothstep(.72, .97, amount)*smoothstep(.38, .62, sh_noise(vec2(x*2.2+seed*13.0, y_m*.45-TIME*1.4)))*.32 : 0.0;
		// Edge-on, the sheet's torn tongues are stretched into slabs: their mean instead.
		sheet_fill = mix(smoothstep(.72, .97, amount)*.14, sheet_fill, smoothstep(.12, .45, view_cos));
		// The stream necks into beads a metre or so down, and breaks up lower still.
		// Lower down the beads are drops with gaps between them.
		float gap = smoothstep(.8, 2.2, y_m);
		float bead = fract(y_m*mix(2.6, 1.6, gap)-TIME*7.5+sh_hash(which+seed));
		float beads = mix(.35, 0.0, gap)+mix(.65, 1.0, gap)*smoothstep(.10+gap*.20, .50, bead)*(1.0-smoothstep(.82, 1.0, bead));
		// Threads closer than a few pixels: their beads average out (each its own phase made a
		// mosaic of blocks).
		// (Beyond 25 m too: each thread's beads in its own phase made a checkerboard over a dark
		// slope at 40-60 m.)
		beads = mix(.66, beads, rope ? 1.0 : smoothstep(2.0, 5.0, pitch/px)*(1.0-smoothstep(18.0, 30.0, eye_m)));
		// The beads are the threads' own, each in its phase. (Laid over the sheet between them as well,
		// by the thread's place along the edge, they cut it into upright slabs of glass one pitch wide
		// with hard sides, plain to see from a platform in a downpour: 23 Dec 2026.)
		float broken = smoothstep(.6, 1.8, y_m);
		float cov = max(t.x*mix(1.0, beads, broken), sheet_fill*mix(1.0, .6, broken));
		// Torn up by a train's air: gaps blown through it, what is left broken into spray lower down.
		if (torn > .0) {
			float rip = sh_noise(vec2(x*1.7-TIME*5.0*torn, y_m*2.2-TIME*6.0))*.6+sh_noise(vec2(x*6.0-TIME*9.0*torn, y_m*5.0-TIME*9.0))*.4;
			cov *= mix(1.0, smoothstep(.30, .62, rip)*1.15, torn*smoothstep(.1, .9, y_m));
		}
		single = apart*smoothstep(sheet_fill*.5, sheet_fill+.05, t.x);
		cov *= smoothstep(0.0, .04, y)*(1.0-smoothstep(.9, 1.0, y));
		// (A rope's aerated foot at .55 read as an opaque white bar: never whiter than the sky.)
		aerated = min(1.0, smoothstep(.35, 1.0, y)*smoothstep(.55, 1.0, amount)*(rope ? .25 : .4)+clots*ROPE_WHITE+torn*smoothstep(.15, .7, y)*.35);
		a = cov;
		// The thread's round normal: its rims face across the view, so they mirror the sky.
		vec3 along_w = normalize(cross(vec3(0.0, 1.0, 0.0), plane_normal));
		n_world = normalize(plane_normal*sqrt(max(0.0, 1.0-t.y*t.y))+along_w*t.y);
		// What the rims mirror: the light above and around, which by day is the sky (the top of
		// the picture: under a roof its underside, and then the water is dark, as it is). The
		// core takes away some of the scene behind (lost in the falling water): drawn as a
		// darkening by alpha with the mirrored light as emission over it. (Sampling the scene
		// behind each pixel showed the screen copy's blocks as a mosaic in the sheet.)
		// (No screen read: the sky's light reaches the rims through the scene's own reflections and
		// the ambient on ALBEDO; reading the picture cost a full-screen copy.)
		colour = vec3(0.0);
		// A dark core, a bright edge: against the sky a little darker than the sky with silver
		// rims, against a dark shed or trees lighter than them.
		rim_light = mix(.2, .95, t.y*t.y)*mix(.5, 1.0, daylight);
	} else if (part < 1.5) {
		// The bed: churned, aerated water spreading from the landing line.
		float across = sheet.y;
		float line = exp(-pow((across-.45)*3.2, 2.0));
		float churn = sh_noise(vec2(x*5.0+TIME*.7, across*9.0-TIME*3.1))*.6+sh_noise(vec2(x*13.0-TIME*1.3, across*21.0+TIME*4.0))*.4;
		// Over the track only a coach's roof has a bed (see vertex()): no foam there.
		// (A rope's foam drawn whole lay as a white disc round a downpipe's shoe: broken churn only.)
		bool rope_bed = kind > 1.5 && kind < 2.5;
		float foam = line*smoothstep(rope_bed ? .55 : .35, .8, churn)*.8*amount*(1.0-on_track)*(rope_bed ? .5 : 1.0);
		// (Both in proportion to the water falling: a light flow's bed was a white stripe like paint.)
		float band = exp(-pow((across-.45)*2.0, 2.0))*mix(.35, .6, amount)*smoothstep(0.0, .45, amount)*mix(1.0, .55, on_track);
		a = max(foam, band);
		a *= smoothstep(0.0, .15, across)*(1.0-smoothstep(.8, 1.0, across));
		// Where there is no foam the bed is the dark, glossy, churned water of the landing.
		aerated = foam/max(a, 1e-3)*.85;
	} else {
		// The spray: mist boiling up off the landing line, thinning upwards.
		float up = sheet.y;
		float boil = sh_noise(vec2(x*2.3+TIME*.4, up*2.0-TIME*1.6))*.6+sh_noise(vec2(x*6.0-TIME*.9, up*5.0-TIME*2.9))*.4;
		a = (1.0-up)*(1.0-up)*smoothstep(.25, .8, boil)*mix(.10, .45, amount*amount)*(1.0-on_track);
		a *= smoothstep(0.0, .1, up);
		// Splash crowns: bright flecks thrown up just over the floor.
		float fleck = step(.80, sh_noise(vec2(x*28.0, up*16.0-TIME*14.0)))*(1.0-smoothstep(.1, .5, up))*amount;
		a = max(a, fleck*mix(.65, .35, on_track));
		aerated = 1.0;
	}
	// A rope's bed and spray are a patch round where it lands: soft at its ends too.
	if (part > .5 && kind > 1.5 && kind < 2.5) a *= smoothstep(0.0, .3, UV.x)*(1.0-smoothstep(.7, 1.0, UV.x));
	// Edge-on, a curtain's threads stand behind one another: what lets light through is its
	// transmission to the power of the path through it.
	// (Capped at four layers: seen right along a platform, eight made a white wall of the
	// curtain over the next platform.)
	// (Only where they cannot be told apart: a single thread is as thick from any side, and at the
	// fourth power each stood out as a flat strip with hard sides along a wall.)
	if (part < .5 && !(kind > 1.5 && kind < 2.5)) a = 1.0-pow(max(1.0-a, 0.0), mix(1.0/max(view_cos, .25), 2.0, single));
	a *= far_fade;
	if (part < .5) {
		// Out = behind x (1 - darkening) + mirrored light: alpha the darkening (or the aerated
		// water's cover), emission what is mirrored over it.
		a *= near_fade;
		// (Darkening capped: edge-on along a building the stacked curtain laid a dark band over the wall.)
		// (A spout's rope more, being thinner and full of gaps: whole and a hand wide it was a dark pillar standing in the sky, 29 Dec 2026.)
		float dark = kind > 1.5 && kind < 2.5 ? min(a*.9, .32) : min(a*.5, .32);
		float alpha = clamp(max(dark, a*aerated), 0.0, .72);
		ALPHA = alpha;
		EMISSION = alpha > .004 ? colour*a*rim_light*(1.0-aerated)/alpha : vec3(0.0);
	} else {
		ALPHA = clamp(a, 0.0, .9);
	}
	if (ALPHA < .004) discard;
	// At night the clear water shows only where a lamp lights it: it scatters the lamp's light
	// (ALBEDO lit by light() alone: the night's ambient is nearly black).
	// (Night: never a lit sheet; a little scatter, the glints are the specular.)
	// By day the falling water is lit by the sky as a pale grey thread would be (the scene's own
	// ambient: lighter than a dark shed or trees behind it, darker than the sky itself); the
	// mirrored light at the rims on top. (With only the top of the picture as its light it vanished
	// against a dark shed under a dark roof: review, 9 Dec 2026.)
	ALBEDO = mix(vec3(mix(.10, .55, daylight)), vec3(.62, .64, .66)*mix(.45, 1.0, daylight), aerated);
	// (The bed on the ballast is a wet strip among stones, not a mirror: glossy it read as a pale band in the lamps.)
	ROUGHNESS = mix(part > .5 && part < 1.5 ? mix(.05, .8, on_track) : .08, .7, aerated);
	// On the track bed rough wet stone: no sheet of specular (nothing may read as standing water).
	SPECULAR = part > .5 && part < 1.5 && on_track > .5 ? .15 : mix(.6, .3, aerated);
	NORMAL = normalize((VIEW_MATRIX*vec4(n_world, 0.0)).xyz);
}

void light() {
	// Lamps and headlights light the water from any side (no N.L for the clear threads: a drop
	// scatters light to the eye), capped so a lamp behind a curtain glints and never flares.
	vec3 l = ATTENUATION*LIGHT_COLOR/PI;
	float lum = dot(l, vec3(.3, .59, .11));
	l *= min(1.0, 1.6/max(lum, 1e-4));
	DIFFUSE_LIGHT += l*(.4+.6*max(dot(NORMAL, LIGHT), 0.0));
	vec3 h = normalize(LIGHT+VIEW);
	SPECULAR_LIGHT += l*pow(max(dot(NORMAL, h), 0.0), 40.0)*.8*SPECULAR_AMOUNT;
}
