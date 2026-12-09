shader_type spatial;
// Water running off roofs (docs/wet-weather.md): drips and broken streams falling from an
// eave, a sheet edge, a gutter spout or a coach's cantrail, with a splash where each lands.
// One MultiMesh instance per edge segment (game/weather_drips.gd); everything moves here.
// Instance transform: origin = the segment's start, basis x = the segment (start to end),
// basis y.y = the fall to the ground below, basis z = outward (horizontal, unit).
// INSTANCE_CUSTOM: x drips a second per lane, y flow 0 (drips) .. 1 (a pouring stream),
// z seed, w lanes along the segment (0..LANES).
// The mesh (weather_drips.gd mesh()): LANES lanes x DROPS drop quads + one splash quad,
// UV = (lane, drop index; DROPS = the splash), UV2 = the quad corner (-1..1, 0..1).
// Drops answer the scene's lights in every direction (a water drop throws a lamp back at
// you from wherever it is): bright in lamplight at night, faint grey streaks by day.
// Drawn as the rain is (game/weather_rain_taa.gd): subtractive blending of negated light,
// which adds the light as blend_add would but lowers the colour buffer's alpha, so the
// rain's compositor pass lets TAA take this frame's colour there. Under TAA a drop that is
// somewhere else every frame otherwise fades to almost nothing.
render_mode blend_sub, depth_draw_never, cull_disabled, world_vertex_coords, shadows_disabled, specular_disabled, fog_disabled, ambient_light_disabled;
const float GRAVITY = 9.81;
const float DROPS = 4.0;
uniform vec2 wind = vec2(0.0);       // world x, z drift, metres a second
uniform float brightness = 1.0;      // 0 hides everything (dry), 1 full
// Trains running near the camera (weather_drips.gd): each one's head and tail (world) and its
// velocity. The air a train drags along beside it and behind it takes the water falling from
// a platform shed's eave with it as it rushes through.
uniform int train_count = 0;
uniform vec3 train_head[3];
uniform vec3 train_tail[3];
uniform vec3 train_velocity[3];
uniform vec3 sky_glint = vec3(.05);  // the sky's light on a drop (set by weather_drips.gd: faint by day, none at night)
varying float glow;
varying vec2 corner;
varying float splash;
varying float stream;     // 1 on a lane's continuous stream (its last drop quad), 0 elsewhere
varying float stream_m;   // that stream's length, metres
varying float wiggle;     // a stream's own number: where its bends and bulges fall
varying float body;       // 0 a thin clear thread .. 1 a cloudburst's overflow: a rope of broken water, pale with the sky's light

float drip_hash(float n) { return fract(sin(n*12.9898)*43758.5453); }

// The air a passing train drags along at a point: about half its speed against its side, dying
// away over a couple of metres out from it, and trailing off behind its last coach.
vec3 slipstream(vec3 p) {
	vec3 total = vec3(0.0);
	for (int i = 0; i < train_count; i++) {
		vec3 ab = train_tail[i]-train_head[i];
		float t = clamp(dot(p-train_head[i], ab)/max(dot(ab, ab), 1.0), -.03, 1.5);
		vec3 near = train_head[i]+ab*t;
		float d = length((p-near).xz);
		float up = p.y-near.y;
		float k = .5*exp(-max(d-1.7, 0.0)/1.6)*(1.0-smoothstep(4.5, 7.0, up));
		if (t > 1.0) k *= exp(-(t-1.0)*5.0);
		total += train_velocity[i]*k;
	}
	return total;
}

void vertex() {
	vec3 start = MODEL_MATRIX[3].xyz;
	vec3 along = MODEL_MATRIX[0].xyz;
	float fall = max(MODEL_MATRIX[1].y, .2);
	vec3 out_dir = MODEL_MATRIX[2].xyz;
	// The air past the edge (a moving coach's: weather_drips.gd puts it in the basis' spare y.x
	// and y.z; zero for buildings). Water leaving the edge is taken back by it: a drop picks
	// up the air's speed over about half a second (blown(t) is the share of air x t it has
	// gone), so off a coach at speed the streams lie back along the side and tear into spray.
	vec3 air = vec3(MODEL_MATRIX[1].x, 0.0, MODEL_MATRIX[1].z);
	float gale = length(air);
	// How long the water takes to pick up the air's speed: fine drips about half a second, a
	// downpour's heavy drops and ropes of water several times that (a rope falling four
	// metres in a 10 m/s wind leans well under a metre; with half a second it flew off the
	// roof sideways, 7 Dec 2026).
	float tau = mix(.45, 3.0, smoothstep(.4, 1.0, INSTANCE_CUSTOM.y));
	float lane = UV.x;
	float which = UV.y;
	corner = UV2;
	float lanes = INSTANCE_CUSTOM.w;
	float seed = INSTANCE_CUSTOM.z;
	// A negative seed: this edge's water lands on the track bed, where nothing splashes
	// (weather_drips.gd; review, 9 Dec 2026: white bursts along the rail).
	float bed_splash = step(0.0, seed);
	seed = abs(seed);
	float flow = INSTANCE_CUSTOM.y;
	float rate = max(INSTANCE_CUSTOM.x, .02);
	glow = 0.0; splash = 0.0; stream = 0.0; stream_m = 0.0; body = 0.0; wiggle = 0.0;
	vec3 at = vec3(0.0);
	float r1 = drip_hash(lane*1.37+seed*91.7);
	float r2 = drip_hash(lane*7.11+seed*13.3+3.1);
	// Lanes past this segment's count, and the drops a thin flow does not have, fold away.
	float active = step(lane+.5, lanes);
	// Up to three drops in flight a lane: a fourth added fill in a storm and nothing to see.
	float drops_used = 1.0+floor(flow*(DROPS-2.0)+.5);
	float landing = sqrt(2.0*fall/GRAVITY);
	// Drips: one drop per lane every 1/rate s; a stream: DROPS in flight one after another.
	float period = mix(1.0/rate, landing/drops_used, flow);
	// No two lanes alike (7 December 2026, the user: "they should have some randomness. Not fall
	// like a straight evenly spaced stream"): some run fast and some slow, they sit unevenly
	// along the edge (bunched where the sheet's valleys gather the water), and each fall wanders
	// as it comes down.
	period = max(period*mix(.6, 1.7, r2), landing/drops_used);
	float lane_x = clamp((lane+.5+1.5*(r1-.5)+.6*sin(lane*1.9+seed))/max(lanes, 1.0), 0.0, 1.0);
	vec3 top = start+along*lane_x+out_dir*.03;
	// A wander of a few centimetres for every metre fallen, slowly changing, each lane its own.
	vec3 wander = (normalize(along)*sin(TIME*(.7+r1)+r2*40.0)+out_dir*sin(TIME*(.5+.8*r2)+r1*30.0)+normalize(along)*.5*sin(TIME*(2.3+r2)+r1*17.0))*.045;
	// A train rushing past drags the falling water along (not a coach's own gutters: they
	// carry their car's air already).
	if (gale < .5) { air += slipstream(top-vec3(0.0, fall*.5, 0.0)); gale = length(air); }
	vec3 to_eye = CAMERA_POSITION_WORLD-top; to_eye.y = 0.0;
	vec3 side = normalize(cross(vec3(0,1,0), normalize(to_eye+vec3(1e-4,0,0))));
	if (which > DROPS-1.5 && which < DROPS-.5) {
		// In a downpour each lane pours: a thin unbroken stream off the edge for the first half
		// of the fall, beading as it goes (the fragment), drops below it.
		// Only where the water gathers (a third of the lanes: the sheet's valleys, a tile's
		// channel); clear water, so faint but for its glints: a wall of white streams is wrong.
		float pour = smoothstep(.5, .95, flow)*step(r1, mix(.33, .5, smoothstep(.9, 1.0, flow)));
		// (In moving air the unbroken length is short: the stream is torn up at once.)
		stream_m = fall*.55/(1.0+gale*.12);
		float pixel = length(CAMERA_POSITION_WORLD-top)*2.0/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y);
		// At a cloudburst's flow the water comes off in ropes two centimetres thick, broken and
		// full of air: they show pale against a coach side or dark trees by day (the thin clear
		// thread of ordinary heavy rain added so little light that nothing showed, 7 Dec 2026).
		body = smoothstep(.85, 1.0, flow);
		float width_m = mix(mix(.008, .014, flow), .017, body);
		float drawn = max(width_m, pixel*1.2);
		// Its chord: from the edge to where the water is after falling stream_m.
		float ts = sqrt(2.0*stream_m/GRAVITY);
		vec3 chord = vec3(0.0, -stream_m, 0.0)+air*(ts-tau*(1.0-exp(-ts/tau)))+wander*stream_m;
		vec3 run = normalize(chord);
		vec3 wide = normalize(cross(run, CAMERA_POSITION_WORLD-top)+vec3(1e-5));
		vec3 centre = top+chord*.5+out_dir*.05*flow;
		// (The quad is four times the water's width: the stream is drawn inside it as a bending,
		// thickening and thinning line, not as the straight ribbon it was, 8 December 2026: "fall
		// down in irregular shapes rather than straight line".)
		at = centre+wide*corner.x*drawn-run*(corner.y-.5)*length(chord);
		wiggle = r1*90.0+r2*37.0;
		stream_m = length(chord);
		// (Gone by 45 m: a row of far streams a pixel wide each summed to a white line along the roof.)
		glow = pour*active*mix(.24, .34, body)*sqrt(width_m/drawn)*(1.0-smoothstep(25.0, 45.0, length(CAMERA_POSITION_WORLD-top)));
		stream = 1.0;
	} else if (which < DROPS-.5) {
		float k = which;
		active *= step(k+.5, drops_used);
		float t = fract(TIME/period+r2+k/drops_used)*period;
		// Each drop lives for its fall; in drips the lane then waits for the next one.
		float alive = step(t, landing);
		float speed = GRAVITY*t;
		float drop = .5*GRAVITY*t*t;
		float blown = t-tau*(1.0-exp(-t/tau));
		vec3 centre = top-vec3(0.0, drop, 0.0)+vec3(wind.x, 0.0, wind.y)*t*.35+out_dir*t*.25*flow+air*blown+wander*drop;
		// The way it is going: down, and back with the air it has picked up.
		vec3 going = normalize(vec3(0.0, -max(speed, .3), 0.0)+air*(1.0-exp(-t/tau)));
		speed = length(vec3(0.0, speed, 0.0)+air*(1.0-exp(-t/tau)));
		// The streak a fast drop leaves on the eye; a stream's drops are long and thin.
		// The streak a falling drop leaves on the eye (and on a camera at 1/30 s): never a dot,
		// which read as snow in lamplight; a stream's drops long and thin.
		float length_m = clamp(.10+speed*mix(.045, .065, flow), .10, mix(.5, .7, flow));
		float width_m = mix(.010, .016, flow);
		// Never thinner than about a pixel and a third: a far drop is a glint, not a flicker.
		// The light it throws is shared out over the wider streak (a little brighter than
		// strictly even, as glare makes a lit drop look).
		float pixel = length(CAMERA_POSITION_WORLD-centre)*2.0/(abs(PROJECTION_MATRIX[1][1])*VIEWPORT_SIZE.y); // abs: negative on Direct3D 12
		float drawn = max(width_m, pixel*1.3);
		vec3 wide = gale > .5 ? normalize(cross(going, CAMERA_POSITION_WORLD-centre)+vec3(1e-5)) : side;
		at = centre+wide*corner.x*drawn-going*(corner.y-.5)*length_m;
		// A drop swells and lets go: it fades in over its first tenth of a second, so the eave
		// is not lined with a fringe of stubs.
		// Blown two to six metres back it has broken into spray too fine to see, and what is seen of it in fast air is fainter (long bright smears across the windows at 100 km/h were too much).
		glow = alive*active*mix(.55, 1.0, flow)*sqrt(width_m/drawn)*smoothstep(0.0, .10, t)*(1.0-smoothstep(2.0, 6.0, gale*blown))*mix(1.0, .5, smoothstep(5.0, 25.0, gale));
		// Beyond 20 m a single drop is a pixel-wide dash: in rows they read as white blocks, and the
		// sheets carry the water's look there (weather_eave_sheet.gdshader).
		glow *= 1.0-smoothstep(18.0, 40.0, length(CAMERA_POSITION_WORLD-centre));
	} else {
		// The splash: a short flat burst on the ground just after each drop lands.
		float t = fract(TIME/period+r2)*period-landing;
		float age = clamp(t/.16, 0.0, 1.0);
		// (No splash under a moving coach: its water reaches the ground as spray, far behind.)
		float showing = step(0.0, t)*step(t, .16)*(1.0-smoothstep(3.0, 8.0, gale))*bed_splash;
		vec3 ground = top+wander*fall-vec3(0.0, fall, 0.0)+vec3(wind.x, 0.0, wind.y)*landing*.35+out_dir*landing*.25*flow;
		float size = mix(.04, .16+.10*flow, age);
		at = ground+side*corner.x*size+vec3(0.0, corner.y*size*.55+.01, 0.0);
		glow = showing*active*(1.0-age)*.7;
		splash = 1.0;
	}
	// A drop not in flight (a quiet lane, a drop a drip has not got, the pause between drips,
	// a splash not showing) folds to a point: nothing is rasterised for it.
	if (glow <= 0.0) at = top;
	VERTEX = at;
	NORMAL = normalize(CAMERA_POSITION_WORLD-at+vec3(0.0, 1e-3, 0.0));
}

void fragment() {
	// A bright core across the streak, soft ends; the splash a ring-ish blob.
	float across = 1.0-abs(corner.x);
	// (1 - smoothstep(a, b)), never smoothstep with its edges reversed: on Direct3D 12 that
	// returned garbage, negative values among it (the rain agent, 8 Dec 2026).
	float shape = splash > .5 ? smoothstep(0.0, .6, across)*(1.0-smoothstep(.3, 1.0, corner.y)) : across*across*smoothstep(0.0, .25, corner.y)*(1.0-smoothstep(.55, 1.0, corner.y));
	if (stream > .5) {
		// Unbroken at the edge, beading further down as it speeds up and breaks.
		float down = (1.0-corner.y)*stream_m;
		float beads = smoothstep(.25, .75, fract(sqrt(down)*7.0-TIME*6.0));
		// (A bending, swelling line was tried the same night and looked worse: "even worse". The plain
		// thread stays until the train water lab settles how a stream should look.)
		shape = across*across*mix(1.0, beads, smoothstep(.05, .6, down/max(stream_m, .01)))*(1.0-smoothstep(.75, 1.0, 1.0-corner.y));
	}
	ALBEDO = vec3(.85, .9, 1.0);
	ALPHA = clamp(shape*glow*brightness, 0.0, 1.0);
	if (ALPHA < .003) discard;
	// The sky's light: faint grey streaks against dark ground and foliage by day. Negated
	// (subtractive blending adds it).
	// (Clear water: only a little paler than a single drop. At over twice this the streams were
	// white bars.)
	EMISSION = -sky_glint*(1.0+.35*body*stream);
	ROUGHNESS = 1.0;
}

void light() {
	// No N.L: a drop scatters a lamp's light toward the eye from any side.
	DIFFUSE_LIGHT -= ATTENUATION*LIGHT_COLOR*1.1;
}
