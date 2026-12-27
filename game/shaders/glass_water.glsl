#[versions]
wipe_film = "#define STAGE 0";
wipe_drops = "#define STAGE 1";
move = "#define STAGE 2";
bin = "#define STAGE 3";
find = "#define STAGE 4";
join = "#define STAGE 5";
rain = "#define STAGE 6";
flow = "#define STAGE 7";
settle = "#define STAGE 8";
gather = "#define STAGE 9";
splat = "#define STAGE 10";
resolve = "#define STAGE 11";
tally_drops = "#define STAGE 12";
tally_film = "#define STAGE 13";
burst = "#define STAGE 14";
#[compute]
#version 450
#VERSION_DEFINES
// All the water on one windscreen (game/glass_water.gd; docs/windshield-rain.md).
// Water is counted in whole units of 1e-5 cubic millimetres, so nothing is lost to rounding: every
// exchange takes from one place exactly what it gives to another. It is held in two forms that trade
// all the time: the film (a depth for every cell of the glass: tracks, sheets, streams, what a blade
// leaves and the ridge it pushes) and drops (bodies with a volume, a place and a speed). Both are
// drawn into one height map (SPLAT, RESOLVE), which is all the picture is made from.
// Units inside: millimetres, micronewtons, metres a second.
layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

struct Drop { vec2 pos; vec2 vel; vec2 lean; int vol; float seed; float rest; float age; int moving; int target; };

layout(set = 0, binding = 0, std140) uniform Params {
	vec4 glass;      // width, height, cell (mm), dt (s)
	ivec4 grid;      // cells across, up, drops, step number
	ivec4 bins;      // bins across, up, wipers, raindrops this step
	vec4 rain;       // mean raindrop (mm3), splashed-off share, drying (mm/s), share of great drops
	vec4 air;        // speed through the air, crosswind (m/s), rake (rad), stagnation height (mm, glass y)
	vec4 front;      // centre x (mm), half size of the cab front (mm), gusts 0..1, time (s)
	vec4 wiper[2];   // pivot (mm), reach from, to
	vec4 swing[2];   // angle from, to, phi, turning (-1, 0, 1)
	vec4 extra;      // force along the glass from braking (m/s2, up +), mask cell (mm), mask w, h
	vec4 tune;       // how much splashing is seen, 0..2 (1 as meant); drops the roof throws down this step; how hard it pours, 0..1
} p;
// Each stage is a program of its own (the versions above; main, at the end).
layout(push_constant) uniform Push { int unused; int a; int b; int c; } pc;
layout(set = 0, binding = 1, std430) buffer Drops { Drop drops[]; };
layout(set = 0, binding = 2, std430) buffer Film { int film[]; };
layout(set = 0, binding = 3, std430) buffer Change { int change[]; };
layout(set = 0, binding = 4, std430) buffer Heads { int heads[]; };
layout(set = 0, binding = 5, std430) buffer Links { int links[]; };
layout(set = 0, binding = 6, std430) buffer Gains { int gains[]; };
layout(set = 0, binding = 7, std430) buffer Free { int free_count; int free_list[]; };
layout(set = 0, binding = 8, std430) buffer Caps { int caps[]; };
layout(set = 0, binding = 9, std430) buffer Account { uint account[]; };
layout(set = 0, binding = 10, std430) readonly buffer Mask { uint mask[]; };
// Raindrops that have just hit, for as long as their burst is seen (a ring of the last HITS).
struct Hit { vec2 pos; float reach; float born; float seed; float force; vec2 spare; };
layout(set = 0, binding = 12, std430) buffer Hits { int hit_count; int pad_[7]; Hit hits[]; };
const int HITS = 8192;
// How much of a burst stands in each cell, 0..1000 (a in the picture).
layout(set = 0, binding = 13, std430) buffer Churn { int churn[]; };
layout(set = 0, binding = 11, rgba16f) uniform writeonly image2D height_map;

const float UNIT = 1e-5;
const float PER = 1e5;
const float BIN = 5.0;
const float TAU = 6.2831853;
const float CAP = 0.785;       // volume of a cap of contact angle 50 degrees over radius cubed
const float CREST = 0.466;     // its height over its radius
const float HOLD = 34.6;       // what holds a drop, per mm of radius (surface tension x hysteresis)
const float KINETIC = 0.55;    // a running drop is held by this share of it
const float DRAG = 0.389;      // air on a drop: x U^2 R^2
const float SLIDE = 300.0;     // viscous drag of a running drop, per mm of radius
// Account lines, each a pair of words (low, high).
const int LANDED = 0, SPLASHED = 1, RAN_OFF = 2, DRIED = 3, ON_FILM = 4, ON_DROPS = 5, WIPED = 6, COUNT = 7, RUNNING = 8, UP = 9, DOWN = 10, LEFT = 11;

uint hash(uint x) { x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; x ^= x >> 16; return x; }
float rnd(inout uint s) { s = hash(s + 0x9e3779b9u); return float(s >> 8) / 16777216.0; }
float hash2(vec2 q) { ivec2 i = ivec2(floor(q)); return float(hash(uint(i.x) * 73856093u ^ uint(i.y) * 19349663u) >> 8) / 16777216.0; }
float noise(vec2 q) {
	vec2 i = floor(q), f = fract(q); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y);
}
// Grease and dust: where water holds harder and where it lets go, 0.65..1.35.
float dirt(vec2 q) { return 0.65 + 0.45 * noise(q / 9.0) + 0.25 * noise(q / 2.7 + 31.0); }

void book(int line, int units) {
	if (units <= 0) return;
	uint before = atomicAdd(account[line * 2], uint(units));
	if (before + uint(units) < before) atomicAdd(account[line * 2 + 1], 1u);
}
bool on_glass(vec2 q) {
	if (q.x < 0.0 || q.y < 0.0 || q.x >= p.glass.x || q.y >= p.glass.y) return false;
	ivec2 m = clamp(ivec2(q / p.extra.y), ivec2(0), ivec2(p.extra.zw) - 1);
	int k = m.y * int(p.extra.z) + m.x;   // (four to a word)
	return ((mask[k >> 2] >> (8 * (k & 3))) & 255u) != 0u;
}
int cell_of(vec2 q) {
	ivec2 c = ivec2(q / p.glass.z);
	if (c.x < 0 || c.y < 0 || c.x >= p.grid.x || c.y >= p.grid.y) return -1;
	return c.y * p.grid.x + c.x;
}
float per_mm() { return PER * p.glass.z * p.glass.z; }  // units for a millimetre of depth in a cell
float depth(int c) { return float(film[c]) / per_mm(); }
float depth_at(vec2 q) { int c = cell_of(q); return c < 0 ? 0.0 : depth(c); }
float radius(int vol) { return clamp(pow(max(float(vol) * UNIT, 0.0) / CAP, 1.0 / 3.0), 0.0, 12.0); }

// The air along the glass, m/s. It parts at a point low on the cab front and runs out from there,
// gathering speed towards the edges (flow against a blunt body); on a leaning glass it also keeps
// the share of the train's speed that lies along the slope. Both come from the cab's own shape.
vec2 air_at(vec2 q) {
	float u = p.air.x;
	vec2 from = q - vec2(p.front.x + clamp(p.air.y / max(abs(u), 3.0), -1.0, 1.0) * p.front.y * 0.6, p.air.w);
	vec2 out_ = from / p.front.y;
	out_ /= sqrt(1.0 + dot(out_, out_) * 0.6);
	vec2 v = out_ * u * cos(p.air.z) + vec2(0.0, u * sin(p.air.z) * 0.85) + vec2(-p.air.y * 0.7, 0.0);
	// Eddies: a few centimetres across, carried along with the air, stronger in gusts.
	float s = length(v);
	if (s < 0.2) return v;
	vec2 drift = v / s * p.front.w * (40.0 + s * 9.0);
	float n1 = noise((q - drift) / 55.0) + noise((q - drift * 1.7) / 21.0 + 7.0) - 1.0;
	float n2 = noise((q - drift) / 48.0 + 91.0) + noise((q - drift * 1.6) / 19.0 + 47.0) - 1.0;
	float k = 0.45 + 0.35 * p.front.z;
	return v * (1.0 + k * n1) + vec2(-v.y, v.x) * k * 0.8 * n2;
}

// Adds units of water to the film round a place, exactly.
void pour(vec2 q, int units) {
	if (units <= 0) return;
	int left = units;
	int reach = units > int(per_mm()) ? 1 : 0;
	int n = (2 * reach + 1) * (2 * reach + 1);
	int share = units / n;
	int home = cell_of(q);
	if (home < 0) { book(RAN_OFF, units); return; }
	if (reach > 0) for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 at = q + vec2(x, y) * p.glass.z;
		int c = cell_of(at);
		if ((x == 0 && y == 0) || c < 0 || !on_glass(at)) continue;
		atomicAdd(film[c], share); left -= share;
	}
	atomicAdd(film[home], left);
}
// Takes up to all but `keep` units from a cell; what it got.
int take(int c, int keep) {
	int had = atomicExchange(film[c], 0);
	int back = min(had, keep);
	if (back > 0) atomicAdd(film[c], back);
	return had - back;
}
// A new drop, or (no room) the same water as film.
void birth(vec2 q, int units, vec2 v, float s) {
	if (units <= 0) return;
	int slot = atomicAdd(free_count, -1) - 1;
	if (slot < 0) { atomicAdd(free_count, 1); pour(q, units); return; }
	Drop d;
	d.pos = q; d.vel = v; d.lean = vec2(0.0); d.vol = units; d.seed = s; d.rest = 0.0; d.age = 0.0;
	d.moving = dot(v, v) > 0.0 ? 1 : 0; d.target = -1;
	drops[free_list[slot]] = d;
}

// The angle of the blade at this distance from the pivot, from the tip's. The blade is a straight bar
// whose line passes the pivot at swing.z mm (signed), so its points do not lie on one radius.
float lean(int w, float dist) {
	float h = p.swing[w].z;
	return asin(clamp(h / max(dist, 1.0), -1.0, 1.0)) - asin(clamp(h / p.wiper[w].w, -1.0, 1.0));
}
// Where a point stands to a blade this step: x the angle past the start of this step's sweep in the
// way it turns, y the angle swept, z distance from the pivot; false when out of the blade's reach.
bool under_blade(int w, vec2 q, out vec3 r) {
	vec2 d = q - p.wiper[w].xy;
	float dist = length(d);
	r = vec3(0.0, 0.0, dist);
	if (p.swing[w].w == 0.0 || dist < p.wiper[w].z || dist > p.wiper[w].w) return false;
	float bend = lean(w, dist);
	float rel = mod(atan(d.y, d.x) - bend - p.swing[w].x + 3.0 * TAU * 0.5, TAU) - TAU * 0.5;
	r.x = rel * p.swing[w].w;
	r.y = abs(p.swing[w].y - p.swing[w].x);
	return r.x >= -2.0 / dist && r.x <= r.y + 4.0 / dist;
}
// The place just ahead of the blade that water at q is pushed to.
vec2 pushed(int w, float dist, float ahead) {
	float bend = lean(w, dist);
	float a = p.swing[w].y + bend + p.swing[w].w * ahead / max(dist, 20.0);
	return p.wiper[w].xy + dist * vec2(cos(a), sin(a));
}
void push_water(int w, vec2 q, float dist, int units, inout uint s) {
	// A ridge: narrow while there is little, wider the more it holds; it creeps out along the rubber.
	float ahead = 5.5 + 3.0 * rnd(s);
	vec2 to = pushed(w, dist + 1.5 * rnd(s), ahead);
	float there = depth_at(to);
	if (there > 0.5) to = pushed(w, dist + 5.0 * rnd(s), ahead + min(there * 7.0, 26.0) * rnd(s));
	if (!on_glass(to)) { book(RAN_OFF, units); return; }
	book(WIPED, units);
	pour(to, units);
}

void wipe_film(ivec2 c) {
	int i = c.y * p.grid.x + c.x;
	if (film[i] <= 0) return;
	vec2 q = (vec2(c) + 0.5) * p.glass.z;
	uint s = hash(uint(i)) ^ hash(uint(p.grid.w) * 7919u);
	for (int w = 0; w < p.bins.z; w++) {
		vec3 r;
		if (!under_blade(w, q, r)) continue;
		// The rubber leaves a few micrometres, uneven, and a line where it is nicked or lifts: there
		// a thread of water gets under it. The nicks stay in their places along the blade.
		float along = r.z;
		float thin = 0.0015 + 0.003 * noise(vec2(along / 2.2, float(w) * 9.0)) * noise(vec2(along / 14.0, q.x / 30.0));
		float back = p.swing[w].w * (w == 0 ? 1.0 : 1.0) > 0.0 ? 0.90 : 0.84;
		float nick = noise(vec2(along / 1.6, float(w) * 31.0 + p.swing[w].w * 3.0));
		float lift = noise(vec2(along / 40.0 + 5.0, float(p.grid.w / 9) * 0.37));
		if (nick > back && lift > 0.42) thin += 0.10 * (nick - back) / (1.0 - back) + 0.02;
		// The more water it meets, the more gets under it: at a downpour's rate it rides on water.
		thin += 0.16 * min(depth(i), 0.15) * (0.4 + 1.2 * noise(vec2(along / 5.0, float(p.grid.w / 14) * 0.6)));
		int got = take(i, int(thin * per_mm()));
		if (got > 0) push_water(w, q, along, got, s);
	}
}
void wipe_drop(int i) {
	if (drops[i].vol <= 0) return;
	uint s = hash(uint(i) * 31u) ^ hash(uint(p.grid.w));
	for (int w = 0; w < p.bins.z; w++) {
		vec3 r;
		if (!under_blade(w, drops[i].pos, r)) continue;
		int v = drops[i].vol;
		drops[i].vol = 0;
		push_water(w, drops[i].pos, r.z, v, s);
		return;
	}
}

void move(int i) {
	Drop d = drops[i];
	int got = atomicExchange(gains[i], 0);
	d.vol += got;
	if (d.vol <= 0) {
		drops[i].vol = 0;
		int k = atomicAdd(free_count, 1);
		free_list[k] = i;
		return;
	}
	float dt = p.glass.w;
	uint s = hash(uint(i) * 131u) ^ hash(uint(p.grid.w) * 104729u);
	d.age += dt;
	if (got > d.vol / 3) d.age = min(d.age, 0.05);
	float R = radius(d.vol);
	float V = float(d.vol) * UNIT;
	// Drying: from the rim, so with the radius; faster in moving air.
	int gone = min(d.vol, int(p.rain.z * 30.0 * R * dt * PER + rnd(s)));
	d.vol -= gone; book(DRIED, gone);
	// What pulls: gravity along the glass, the air (slower close to the glass, where a small drop sits),
	// and the train's own braking on a leaning glass.
	float along = cos(p.air.z);
	vec2 wind = air_at(d.pos);
	float speed = length(wind);
	float deep = pow(clamp(CREST * R / 5.0, 0.0, 1.0), 0.25) * (0.88 + 0.24 * d.seed);
	vec2 F = vec2(0.0, -9.81 * along * V + p.extra.x * V);
	float U = speed * deep;
	if (speed > 0.01) F += wind / speed * DRAG * U * U * R * R;
	float f = length(F);
	vec2 dir = f > 1e-6 ? F / f : vec2(0.0, -1.0);
	// What holds: the edge of the drop on the dirt under it; less on glass still wet.
	vec2 nose = d.pos + dir * (R + 1.5);
	vec2 side = vec2(-dir.y, dir.x);
	float wl = depth_at(nose + side * (0.6 * R + 1.5)), wr = depth_at(nose - side * (0.6 * R + 1.5)), wc = depth_at(nose);
	float wet = smoothstep(0.001, 0.012, max(wc, max(wl, wr)));
	float hold = HOLD * R * dirt(d.pos) * (1.0 - 0.55 * wet);
	float grip = d.moving == 1 ? hold * KINETIC : hold * (d.rest > 0.0 ? 1.6 : 1.0);
	d.rest = max(0.0, d.rest - dt);
	vec2 want = vec2(0.0);
	if (f > grip) {
		float v = (f - hold * KINETIC) / (SLIDE * R);
		v = v / (1.0 + v / 1.8);
		// It picks its way: towards wet glass, and round what holds harder.
		float dl = dirt(nose + side * 2.5), dr = dirt(nose - side * 2.5);
		float turn = clamp((wl - wr) * 40.0, -0.6, 0.6) + (dr - dl) * 1.6 / (1.0 + v * 4.0);
		want = normalize(dir + side * turn) * v;
		d.moving = 1;
	} else {
		if (d.moving == 1) d.rest = 0.15 + 0.8 * rnd(s) * rnd(s);
		d.moving = 0;
	}
	d.vel += (want - d.vel) * (1.0 - exp(-dt * (d.moving == 1 ? 14.0 : 40.0)));
	// It leans the way it is pulled while it hangs, and trembles as the air does.
	d.lean += (F / max(hold, 1e-3) - d.lean) * (1.0 - exp(-dt * 25.0));
	vec2 was = d.pos;
	vec2 go = d.vel * dt * 1000.0;
	float run = length(go);
	if (d.moving == 0 && run < 0.02) { d.vel = vec2(0.0); run = 0.0; }
	if (run > 0.0) d.pos += go;
	// Off the glass: the seal turns water running down along itself; else it has gone.
	if (!on_glass(d.pos)) {
		vec2 slid = d.pos;
		bool kept = false;
		if (go.y < 0.0) for (int k = 1; k <= 6 && !kept; k++) {
			float o = float(k) * 3.0;
			if (on_glass(vec2(was.x + o, d.pos.y))) { slid = vec2(was.x + o, d.pos.y); kept = true; }
			else if (on_glass(vec2(was.x - o, d.pos.y))) { slid = vec2(was.x - o, d.pos.y); kept = true; }
		}
		if (!kept) { book(RAN_OFF, d.vol); d.vol = 0; drops[i] = d; return; }
		d.pos = slid;
	}
	// The film under it joins it.
	int k = int(ceil(R * 0.9 / p.glass.z));
	ivec2 home = ivec2(d.pos / p.glass.z);
	k = min(k, 4);
	for (int y = -k; y <= k; y++) for (int x = -k; x <= k; x++) {
		ivec2 c = home + ivec2(x, y);
		if (c.x < 0 || c.y < 0 || c.x >= p.grid.x || c.y >= p.grid.y) continue;
		vec2 o = (vec2(c) + 0.5) * p.glass.z - d.pos;
		if (dot(o, o) > R * R * 0.8) continue;
		int ci = c.y * p.grid.x + c.x;
		if (film[ci] > 0) d.vol += take(ci, 0);
	}
	// A running drop leaves its track: a film as wide as itself, thicker the faster it goes, and in a
	// hard wind the drop is drawn out into it and breaks up (Weber number).
	if (run > 0.0) {
		float v = run / dt * 0.001;
		float weber = 1.2 * U * U * R * 0.001 / 0.072;
		float thick = 0.010 + 0.045 * min(v / 0.35, 1.5) + 0.03 * clamp(weber - 4.0, 0.0, 4.0);
		float wide = R * (weber > 6.0 ? 0.55 : 0.8);
		vec2 back = go / run;
		vec2 across = vec2(-back.y, back.x);
		int steps = max(1, int(ceil(run / p.glass.z)));
		int lanes = clamp(int(ceil(wide / p.glass.z)), 0, 6);
		float per = thick * run / float(steps) * p.glass.z * PER;
		int spent = 0;
		int most = d.vol / 3;
		for (int a = 0; a < min(steps, 24); a++) for (int b = -lanes; b <= lanes; b++) {
			float o = float(b) * p.glass.z;
			float shape = 1.5 * max(0.0, 1.0 - o * o / (wide * wide + 0.6));
			vec2 at = was + go * (float(a) + 0.5) / float(steps) - back * R * 0.9 + across * o;
			int give = int(per * shape);
			int c = cell_of(at);
			if (give <= 0 || spent + give > most || c < 0 || !on_glass(at)) continue;
			atomicAdd(film[c], give); spent += give;
		}
		d.vol -= spent;
	}
	drops[i] = d;
}

void bin_drop(int i) {
	drops[i].target = -1;
	if (drops[i].vol <= 0) return;
	ivec2 b = clamp(ivec2(drops[i].pos / BIN), ivec2(0), p.bins.xy - 1);
	links[i] = atomicExchange(heads[b.y * p.bins.x + b.x], i + 1) - 1;
}
// The biggest drop this one touches takes it in.
void find_bigger(int i) {
	if (drops[i].vol <= 0) return;
	vec2 q = drops[i].pos;
	int mine = drops[i].vol;
	float R = radius(mine);
	ivec2 b = ivec2(q / BIN);
	int best = -1, best_vol = 0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		ivec2 c = b + ivec2(x, y);
		if (c.x < 0 || c.y < 0 || c.x >= p.bins.x || c.y >= p.bins.y) continue;
		int j = heads[c.y * p.bins.x + c.x] - 1;
		for (int n = 0; j >= 0 && n < 48; n++) {
			int v = drops[j].vol;
			if (j != i && (v > mine || (v == mine && j > i)) && (v > best_vol || (v == best_vol && j > best))) {
				float reach = (R + radius(v)) * 0.93;
				vec2 o = drops[j].pos - q;
				if (dot(o, o) < reach * reach) { best = j; best_vol = v; }
			}
			j = links[j];
		}
	}
	drops[i].target = best;
}
void join(int i) {
	int t = drops[i].target;
	if (t < 0 || drops[i].vol <= 0) return;
	atomicAdd(gains[t], drops[i].vol);
	drops[i].vol = 0;
}

// The roof's standing water thrown forward down the glass as the train brakes: heavy runs from a few
// places along the top edge, more of them the more there is.
void roof_pours(int i) {
	uint s = hash(uint(i) * 2654435761u) ^ hash(uint(p.grid.w) * 9176u + 5u);
	int places = max(int(4.5 * p.glass.x * 0.001 * (0.35 + 0.65 * p.tune.z)), 1);
	float place = floor(rnd(s) * float(places) * 0.9999);
	vec2 q = vec2(fract(place * 0.618 + 0.13) * p.glass.x + 24.0 * (rnd(s) - 0.5), p.glass.y - 15.0);
	// (The glass's outline may stand lower there.)
	for (int k = 0; k < 24 && !on_glass(q); k++) q.y -= 20.0;
	if (!on_glass(q)) return;
	float R = 4.2 + 2.4 * rnd(s);
	int units = int(CAP * R * R * R * PER);
	book(LANDED, units);
	birth(q, units, vec2(0.0, -0.45), rnd(s));
}
void rain_lands(int i) {
	if (i < int(p.tune.y)) { roof_pours(i); return; }
	if (i >= p.bins.w) return;
	uint s = hash(uint(i) * 2654435761u) ^ hash(uint(p.grid.w) * 40503u + 17u);
	vec2 q = vec2(rnd(s) * p.glass.x, rnd(s) * p.glass.y);
	float size = -log(1.0 - 0.985 * rnd(s));
	// The heaviest rain has a few great drops among the rest.
	if (rnd(s) < p.rain.w) size *= 3.0;
	int units = int(p.rain.x * size * PER);
	if (!on_glass(q) || units <= 0) return;
	book(LANDED, units);
	int lost = int(float(units) * p.rain.y);
	book(SPLASHED, lost);
	units -= lost;
	// Hitting hard it does not land as a bead: it smashes out into a thin ragged patch several times its
	// width (as the fourth root of its Weber number), most of the water in the fingers of its rim.
	float hit = p.air.x * cos(p.air.z) + (size > 2.0 ? 9.0 : 7.0) * sin(p.air.z);
	// (A downpour brings its own gusts, that throw it at an upright glass even at a stand.)
	hit += p.rain.w * 60.0 * (0.4 + 1.2 * rnd(s));
	float wide = 1.24 * pow(float(units) * UNIT, 1.0 / 3.0);
	float We = hit * hit * wide / 0.072;
	float R = 0.5 * wide * clamp(0.75 * pow(We, 0.25), 1.0, 8.0);
	float smash = 0.8 * smoothstep(120.0, 3000.0, We);
	// (Only the great ones are seen to burst, fewer the faster they come: the rest go into the haze.)
	if (p.tune.x > 0.01 && size > mix(3.4, 4.7, smoothstep(5.0, 14.0, hit)) - p.tune.x && R > 2.5) {
		Hit h;
		h.pos = q; h.reach = R * 1.1; h.born = p.front.w; h.seed = rnd(s); h.force = clamp(We / 3000.0, 0.0, 1.0); h.spare = vec2(0.0);
		hits[atomicAdd(hit_count, 1) & (HITS - 1)] = h;
		// Droplets thrown out of the rim land round about.
		int thrown = We < 90.0 ? 0 : (hit < 16.0 ? 4 : 2);
		int small = units / 16;
		for (int k = 0; k < thrown; k++) {
			float a = TAU * rnd(s);
			vec2 way = vec2(cos(a), sin(a));
			vec2 to = q + way * R * (1.3 + 1.6 * rnd(s));
			int v = int(float(small) * (0.4 + rnd(s)));
			if (!on_glass(to) || v <= 0) continue;
			birth(to, v, vec2(0.0), rnd(s)); units -= v;
		}
	}
	if (smash > 0.01) {
		int bits = clamp(int(R * 6.0), 6, 48);
		int each = int(float(units) * smash) / bits;
		if (each > 0) for (int k = 0; k < bits; k++) {
			float a = TAU * (float(k) + 0.8 * rnd(s)) / float(bits);
			float out_ = R * (k % 2 == 0 ? sqrt(rnd(s)) * 0.85 : 0.8 + 0.45 * rnd(s) * rnd(s));
			vec2 to = q + out_ * vec2(cos(a), sin(a));
			if (!on_glass(to)) continue;
			pour(to, each); units -= each;
		}
	}
	// Into a drop that is there?
	float r = radius(units);
	ivec2 b = ivec2(q / BIN);
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		ivec2 c = b + ivec2(x, y);
		if (c.x < 0 || c.y < 0 || c.x >= p.bins.x || c.y >= p.bins.y) continue;
		int j = heads[c.y * p.bins.x + c.x] - 1;
		for (int n = 0; j >= 0 && n < 48; n++) {
			float reach = radius(drops[j].vol) + r * 0.7;
			vec2 o = drops[j].pos - q;
			if (drops[j].vol > 0 && dot(o, o) < reach * reach) { atomicAdd(gains[j], units); return; }
			j = links[j];
		}
	}
	// Into standing water, or a bead of its own.
	if (depth_at(q) > 0.06) { pour(q, units); return; }
	birth(q, units, vec2(0.0), rnd(s));
}

// The film: only deep water runs (speed with the square of the depth under gravity, with the depth
// in the wind); shallow water stays where it is, and an edge holds until enough stands behind it.
void flow(ivec2 c) {
	int i = c.y * p.grid.x + c.x;
	int have = film[i];
	if (have <= 0) return;
	float h = float(have) / per_mm();
	if (h < 0.018) return;
	vec2 q = (vec2(c) + 0.5) * p.glass.z;
	float hh = min(h, 0.6);
	vec2 wind = air_at(q);
	float wu = length(wind);
	vec2 v = vec2(0.0, (-9.81 * cos(p.air.z) + p.extra.x) * hh * hh * 333.0) * 0.001;
	v += wind * wu * 0.003 * hh * 0.5;
	v *= 1.5 - 0.6 * dirt(q);
	vec2 x = v * (p.glass.w * 0.5) * 1000.0 / p.glass.z;
	x = clamp(x, vec2(-0.45), vec2(0.45));
	for (int k = 0; k < 2; k++) {
		float share = k == 0 ? x.x : x.y;
		if (abs(share) < 1e-4) continue;
		ivec2 o = k == 0 ? ivec2(share > 0.0 ? 1 : -1, 0) : ivec2(0, share > 0.0 ? 1 : -1);
		ivec2 t = c + o;
		int out_ = int(abs(share) * float(have));
		if (out_ <= 0) continue;
		vec2 tq = (vec2(t) + 0.5) * p.glass.z;
		if (t.x < 0 || t.y < 0 || t.x >= p.grid.x || t.y >= p.grid.y || !on_glass(tq)) {
			atomicAdd(change[i], -out_); book(RAN_OFF, out_); continue;
		}
		int ti = t.y * p.grid.x + t.x;
		if (depth(ti) < 0.003 && h < 0.11 * dirt(tq)) continue;
		atomicAdd(change[i], -out_);
		atomicAdd(change[ti], out_);
	}
}
// (A cell dries every DRY_EVERY steps, that much more at a time, and each group of cells books its loss
// as one sum: every cell of the glass writing to the one account line took longer than all the rest.)
const int DRY_EVERY = 8;
shared uint dried_here;
void settle(int n, int cells) {
	bool drying = pc.a == 1 && (int(gl_WorkGroupID.x) + p.grid.w) % DRY_EVERY == 0;
	if (gl_LocalInvocationIndex == 0u) dried_here = 0u;
	if (drying) barrier();
	if (n < cells) {
		int d = change[n];
		if (d != 0) { change[n] = 0; film[n] += d; }
		int had = drying ? film[n] : 0;
		if (had > 0) {
			uint s = hash(uint(n)) ^ hash(uint(p.grid.w) * 71u);
			int gone = min(had, int(p.rain.z * p.glass.w * float(DRY_EVERY) * per_mm() + rnd(s)));
			film[n] = had - gone; atomicAdd(dried_here, uint(gone));
		}
	}
	if (drying) { barrier(); if (gl_LocalInvocationIndex == 0u) book(DRIED, int(dried_here)); }
}
// A film does not lie even on glass that is not clean: it draws together into beads. One cell in each
// small block, now and then, gathers what lies round it if it is the deepest there.
void gather(ivec2 block) {
	uint s = hash(uint(block.x) * 7351u + uint(block.y) * 91193u) ^ hash(uint(p.grid.w) * 6151u);
	const int B = 3;
	if (rnd(s) > p.glass.w * 5.0) return;
	ivec2 c = block * B + ivec2(int(rnd(s) * float(B)), int(rnd(s) * float(B)));
	if (c.x >= p.grid.x || c.y >= p.grid.y) return;
	int i = c.y * p.grid.x + c.x;
	float h = depth(i);
	// (Thinner than this it clings where it is, as a mist, till it is wiped, rained into or dries.)
	if (h < 0.026) return;
	vec2 q = (vec2(c) + 0.5) * p.glass.z;
	for (int w = 0; w < p.bins.z; w++) {
		// Not in the ridge a blade is pushing.
		vec2 d = q - p.wiper[w].xy;
		vec3 r;
		if (p.swing[w].w == 0.0) continue;
		under_blade(w, q, r);
		if (r.z < p.wiper[w].w + 10.0 && r.x > 0.0 && r.x < r.y + 45.0 / max(r.z, 30.0)) return;
	}
	int reach = h > 0.12 ? 3 : 2;
	for (int y = -reach; y <= reach; y++) for (int x = -reach; x <= reach; x++) {
		ivec2 o = c + ivec2(x, y);
		if (o.x < 0 || o.y < 0 || o.x >= p.grid.x || o.y >= p.grid.y) continue;
		if (film[o.y * p.grid.x + o.x] > film[i]) return;
	}
	int sum = 0;
	vec2 mid = vec2(0.0);
	for (int y = -reach; y <= reach; y++) for (int x = -reach; x <= reach; x++) {
		if (x * x + y * y > reach * reach + 1) continue;
		ivec2 o = c + ivec2(x, y);
		if (o.x < 0 || o.y < 0 || o.x >= p.grid.x || o.y >= p.grid.y) continue;
		int g = take(o.y * p.grid.x + o.x, int(0.002 * per_mm()));
		sum += g; mid += vec2(x, y) * float(g);
	}
	if (sum <= 0) return;
	birth(q + mid / float(sum) * p.glass.z, sum, vec2(0.0), rnd(s));
}

// The drops into the height map: each a cap whose height goes on falling below nought outside its
// edge, so the edge is found between cells, sharp at any distance.
void splat(int i) {
	Drop d = drops[i];
	if (d.vol <= 0) return;
	float R = radius(d.vol);
	float v = length(d.vel);
	float lean = min(length(d.lean), 1.3);
	vec2 dir = v > 0.01 ? d.vel / v : (lean > 0.05 ? d.lean / length(d.lean) : vec2(0.0, -1.0));
	vec2 across = vec2(-dir.y, dir.x);
	// Just landed it is spread flat; running it is drawn out; hanging it sags.
	float flat_ = 1.0 + 0.9 * exp(-d.age * 14.0);
	float longer = 1.0 + 0.10 * lean + min(v * 1.6, 0.9);
	float Rs = R * flat_ / sqrt(longer);
	float H = CREST * R / (flat_ * flat_);
	float tail = min(v * 5.0, 0.55);
	float reach = Rs * longer * 1.25 + 2.5 * p.glass.z;
	int k = min(int(ceil(reach / p.glass.z)), 14);
	ivec2 home = ivec2(d.pos / p.glass.z);
	float a1 = d.seed * 40.0, a2 = d.seed * 91.0;
	float rough = 0.05 + 0.10 * smoothstep(1.2, 3.0, R) + 0.12 * (flat_ - 1.0);
	for (int y = -k; y <= k; y++) for (int x = -k; x <= k; x++) {
		ivec2 c = home + ivec2(x, y);
		if (c.x < 0 || c.y < 0 || c.x >= p.grid.x || c.y >= p.grid.y) continue;
		vec2 o = (vec2(c) + 0.5) * p.glass.z - d.pos;
		vec2 e = vec2(dot(o, dir) / longer, dot(o, across));
		// A running drop narrows to its tail.
		e.y /= 1.0 - tail * clamp(-e.x / Rs, 0.0, 1.0);
		float t = dot(e, e) > 1e-6 ? atan(e.y, e.x) : 0.0;
		float edge = Rs * (1.0 + rough * (sin(2.0 * t + a1) * 0.6 + sin(3.0 * t + a2) * 0.4));
		float n = dot(e, e) / (edge * edge);
		// Water stands deeper on the side it is pulled to.
		float S = H * (1.0 - n) * (1.0 + 0.45 * min(lean, 1.0) * clamp(e.x / Rs, -1.0, 1.0));
		if (S < -0.9) continue;
		atomicMax(caps[c.y * p.grid.x + c.x], int((S + 1.0) * 10000.0));
	}
}
// The burst of a raindrop as it is seen for a moment: a sheet flung out flat, lopsided, with a raised
// lip along parts of its edge that tears into a few blobs. Only a shape: its water is already counted
// where it lands (rain_lands).
// One group of 64 draws one burst, a share of its cells each, the latest first.
void burst() {
	int back = int(gl_WorkGroupID.x);
	if (back >= hit_count) return;
	Hit h = hits[(hit_count - 1 - back) & (HITS - 1)];
	float t = p.front.w - h.born;
	float life = 0.05 + 0.005 * h.reach;
	if (h.reach <= 0.0 || t < 0.0 || t > life) return;
	float u = t / life;
	float r = h.reach * (0.4 + 0.6 * (1.0 - exp(-t / 0.012)));
	ivec2 home = ivec2(h.pos / p.glass.z);
	// On a leaning glass at speed it is driven on up the slope.
	float longer = 1.0 + 0.8 * sin(p.air.z) * smoothstep(6.0, 28.0, p.air.x);
	float shown = (0.35 + 0.5 * smoothstep(4.0, 13.0, h.reach)) * (0.5 + 0.5 * p.tune.x);
	float w = max(0.24 * r, 1.2 * p.glass.z);
	int k = min(int(ceil((r * 1.6 + 2.0 * w) * longer / p.glass.z)) + 1, 28);
	int wide = 2 * k + 1;
	vec2 own = vec2(h.seed * 371.0, h.seed * 153.0);
	// Thrown more to one side than the other.
	vec2 side = r * 0.3 * vec2(cos(h.seed * 40.0), sin(h.seed * 40.0));
	for (int m = int(gl_LocalInvocationIndex); m < wide * wide; m += 64) {
		int x = m % wide - k, y = m / wide - k;
		ivec2 c = home + ivec2(x, y);
		if (c.x < 0 || c.y < 0 || c.x >= p.grid.x || c.y >= p.grid.y) continue;
		vec2 o = (vec2(c) + 0.5) * p.glass.z - h.pos;
		o.y = o.y / longer - (longer - 1.0) * 0.4 * r;
		o -= side;
		float d = length(o);
		if (d > r * 1.3 + 2.0 * w) continue;   // (past the furthest its edge can stand)
		vec2 way = d > 1e-3 ? o / d : vec2(1.0, 0.0);
		// (Noise round a circle: no two sides alike, and no even points.)
		float edge = r * (0.55 + 0.75 * noise(way * 1.1 + own));
		if (d > edge + 1.9 * w) continue;
		float lip = smoothstep(0.35 + 0.3 * u, 0.75, noise(way * 1.7 + own + 57.0));
		float torn = mix(1.0, noise(o / (2.2 + 0.12 * r) + own), smoothstep(0.1, 0.6, u));
		float S = (0.40 + 0.075 * h.reach) * (0.5 + 0.5 * p.tune.x) * lip * torn * (1.0 - u) * (1.0 - pow((d - edge) / w, 2.0)) - 0.06 * u;
		if (d < edge) S = max(S, 0.10 * (1.0 - d / edge) + 0.02 - 0.16 * u);
		if (S < -0.9) continue;
		int cell = c.y * p.grid.x + c.x;
		atomicMax(caps[cell], int((S + 1.0) * 10000.0));
		if (S > 0.0) atomicMax(churn[cell], int(1000.0 * shown * (1.0 - u)));
	}
}
void resolve(ivec2 c) {
	int i = c.y * p.grid.x + c.x;
	float S = float(caps[i]) / 10000.0 - 1.0;
	caps[i] = 0;
	float sum = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		ivec2 o = clamp(c + ivec2(x, y), ivec2(0), p.grid.xy - 1);
		sum += depth(o.y * p.grid.x + o.x) * float((2 - abs(x)) * (2 - abs(y)));
	}
	sum /= 16.0;
	// Deep film stands up as a body of water of its own; a thin one only wets.
	float F = min(sum, 1.2) * 1.5 - 0.035;
	float k = clamp(0.5 + 0.5 * (S - F) / 0.05, 0.0, 1.0);
	float all = mix(F, S, k) + 0.05 * k * (1.0 - k);
	imageStore(height_map, ivec2(c.x, p.grid.y - 1 - c.y), vec4(all, sum, S, float(churn[i]) * 0.001));
	churn[i] = 0;
}
void tally_drop(int i) {
	int v = drops[i].vol + gains[i];
	if (v <= 0) return;
	book(ON_DROPS, v); book(COUNT, 1);
	if (drops[i].moving == 1) {
		book(RUNNING, 1);
		if (drops[i].vel.y > 0.0) book(UP, 1); else book(DOWN, 1);
	}
}

void main() {
	int n = int(gl_GlobalInvocationID.x) + pc.b;
	int cells = p.grid.x * p.grid.y;
	ivec2 c = ivec2(n % p.grid.x, n / p.grid.x);
#if STAGE == 0
	if (n < cells) wipe_film(c);
#elif STAGE == 1
	if (n < p.grid.z) wipe_drop(n);
#elif STAGE == 2
	if (n < p.grid.z) move(n);
#elif STAGE == 3
	if (n < p.grid.z) bin_drop(n);
#elif STAGE == 4
	if (n < p.grid.z) find_bigger(n);
#elif STAGE == 5
	if (n < p.grid.z) join(n);
#elif STAGE == 6
	rain_lands(n);
#elif STAGE == 7
	if (n < cells) flow(c);
#elif STAGE == 8
	settle(n, cells);
#elif STAGE == 9
	int bw = (p.grid.x + 2) / 3; int bh = (p.grid.y + 2) / 3; if (n < bw * bh) gather(ivec2(n % bw, n / bw));
#elif STAGE == 10
	if (n < p.grid.z) splat(n);
#elif STAGE == 11
	if (n < cells) resolve(c);
#elif STAGE == 12
	if (n < p.grid.z) tally_drop(n);
#elif STAGE == 13
	if (n < cells) book(ON_FILM, film[n]);
#elif STAGE == 14
	burst();
#endif
}
