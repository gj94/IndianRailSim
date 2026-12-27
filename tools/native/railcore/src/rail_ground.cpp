#include "rail_ground.h"

#include <godot_cpp/classes/geometry2d.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/math.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <cmath>
#include <limits>

using namespace godot;

namespace {

const double INF = std::numeric_limits<double>::infinity();
const double NOT_YET = std::numeric_limits<double>::quiet_NaN();

inline int64_t down(double v) { return int64_t(std::floor(v)); }
inline double clampd(double v, double lo, double hi) { return v < lo ? lo : (v > hi ? hi : v); }
inline double mix(double a, double b, double t) { return a + (b - a) * t; }
inline double maxd(double a, double b) { return a > b ? a : b; }
inline double mind(double a, double b) { return a < b ? a : b; }
inline double smooth(double a, double b, double v) { return Math::smoothstep(a, b, v); }
// The engine's own sine and cosine: another C library differs in the last bit.
inline double sn(double v) { return UtilityFunctions::sin(v); }
inline double cs(double v) { return UtilityFunctions::cos(v); }

// Vector2 p's distance to a..b as the scripts write it, with `least` under the division.
inline double segment_distance(const Vector2 &p, const Vector2 &a, const Vector2 &b, double least, double &along) {
	const Vector2 ab = b - a;
	along = clampd(double((p - a).dot(ab)) / maxd(least, double(ab.length_squared())), 0.0, 1.0);
	return double(p.distance_to(a.lerp(b, real_t(along))));
}

double relief(double x, double z, double h) {
	const double weight = smooth(1.5, 6.0, h);
	if (weight <= 0.0) {
		return 0.0;
	}
	const double broad = sn(x * .051 + sn(z * .013) * 2.1) * cs(z * .047 + sn(x * .017) * 1.9);
	const double swell = sn((x * .70 + z * .71) * .11 + sn(x * .031) * 1.3) * cs((x * .69 - z * .72) * .13 + cs(z * .027) * 1.1);
	const double fine = sn(x * .37 + cs(z * .29) * 1.7) * sn(z * .41 + cs(x * .23) * 1.5);
	return (broad * .85 + swell * .4 + fine * .12) * weight;
}

inline int16_t at16(const PackedByteArray &bytes, int64_t offset) {
	const uint8_t *p = bytes.ptr() + offset;
	return int16_t(uint16_t(p[0]) | uint16_t(p[1]) << 8);
}

const double RUNNING_HALF_WIDTH = 14.0;
const double STATION_TAPER = 280.0;
const double SETBACK = 12.0;
const double COVER = 9.5;
const double SPRING = 4.3;
const double DRAIN_WIDTH = 1.6;
const double DRAIN_DEPTH = .55;
const double UNDERPASS_DEPTH = 6.4;
const double UNDERPASS_REACH = 160.0;
const double UNDERPASS_TRACK_BED = 4.5;

double cutting(double formation, double natural, double offset) {
	const double depth = natural - formation;
	if (offset < DRAIN_WIDTH) {
		return formation - DRAIN_DEPTH * sn(3.14159265358979323846 * offset / DRAIN_WIDTH);
	}
	const double slope = mix(1.5, .5, smooth(3.0, 8.0, depth));
	const double t = clampd((offset - DRAIN_WIDTH) / maxd(.01, depth * slope), 0.0, 1.0);
	return mix(formation, natural, mix(t, 1.0 - (1.0 - t) * (1.0 - t), .25));
}

} // namespace

void RailGround::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_segments", "a", "b", "s", "e", "flags"), &RailGround::set_segments);
	ClassDB::bind_method(D_METHOD("set_roads", "a", "b", "s", "e", "grow"), &RailGround::set_roads);
	ClassDB::bind_method(D_METHOD("set_spans", "start", "end"), &RailGround::set_spans);
	ClassDB::bind_method(D_METHOD("set_regions", "rows"), &RailGround::set_regions);
	ClassDB::bind_method(D_METHOD("set_tunnels", "rows"), &RailGround::set_tunnels);
	ClassDB::bind_method(D_METHOD("share", "from"), &RailGround::share);
	ClassDB::bind_method(D_METHOD("set_tile", "key", "bytes"), &RailGround::set_tile);
	ClassDB::bind_method(D_METHOD("drop_tile", "key"), &RailGround::drop_tile);
	ClassDB::bind_method(D_METHOD("set_coarse", "key", "bytes"), &RailGround::set_coarse);
	ClassDB::bind_method(D_METHOD("drop_coarse", "key"), &RailGround::drop_coarse);
	ClassDB::bind_method(D_METHOD("nearest_rail", "x", "z"), &RailGround::nearest_rail);
	ClassDB::bind_method(D_METHOD("rail_distance", "x", "z"), &RailGround::rail_distance);
	ClassDB::bind_method(D_METHOD("nearest_road", "p"), &RailGround::nearest_road);
	ClassDB::bind_method(D_METHOD("on_bridge", "s"), &RailGround::on_bridge);
	ClassDB::bind_method(D_METHOD("height_at", "x", "z"), &RailGround::height_at);
	ClassDB::bind_method(D_METHOD("ground_at", "x", "z"), &RailGround::ground_at);
	ClassDB::bind_method(D_METHOD("formation_width", "s"), &RailGround::formation_width);
	ClassDB::bind_method(D_METHOD("cut_width", "s"), &RailGround::cut_width);
}

void RailGround::set_segments(const PackedVector3Array &a, const PackedVector3Array &b, const PackedFloat64Array &s, const PackedFloat64Array &e, const PackedByteArray &flags) {
	auto made = std::make_shared<Index>();
	made->segments.reserve(a.size());
	for (int64_t i = 0; i < a.size(); i++) {
		const Vector3 p = a[i], q = b[i];
		made->segments.push_back({ p, q, s[i], e[i], flags[i] });
		const int64_t x1 = down(mind(p.x, q.x) / 256.0) - 1, x2 = down(maxd(p.x, q.x) / 256.0) + 1;
		const int64_t z1 = down(mind(p.z, q.z) / 256.0) - 1, z2 = down(maxd(p.z, q.z) / 256.0) + 1;
		for (int64_t x = x1; x <= x2; x++) {
			for (int64_t z = z1; z <= z2; z++) {
				made->bins[cell_key(x, z)].push_back(int32_t(i));
			}
		}
	}
	index = made;
}

void RailGround::set_roads(const PackedVector3Array &a, const PackedVector3Array &b, const PackedFloat64Array &s, const PackedFloat64Array &e, double grow) {
	auto made = std::make_shared<Index>();
	made->cell = 64.0;
	made->segments.reserve(a.size());
	for (int64_t i = 0; i < a.size(); i++) {
		const Vector3 p = a[i], q = b[i];
		made->segments.push_back({ p, q, s[i], e[i], 0 });
		const Rect2 bounds = Rect2(Vector2(p.x, p.z), Vector2()).expand(Vector2(q.x, q.z)).grow(real_t(grow));
		const Vector2 end = bounds.get_end();
		for (int64_t x = down(bounds.position.x / 64.0); x <= down(end.x / 64.0); x++) {
			for (int64_t z = down(bounds.position.y / 64.0); z <= down(end.y / 64.0); z++) {
				made->bins[cell_key(x, z)].push_back(int32_t(i));
			}
		}
	}
	index = made;
}

void RailGround::set_spans(const PackedFloat64Array &start, const PackedFloat64Array &end) {
	auto made = std::make_shared<Spans>();
	for (int64_t i = 0; i < start.size(); i++) {
		made->start.push_back(start[i]);
		made->end.push_back(end[i]);
		for (int64_t key = down(start[i] / 500.0); key <= down(end[i] / 500.0); key++) {
			made->bins[key].push_back(int32_t(i));
		}
	}
	spans = made;
}

void RailGround::set_regions(const PackedFloat64Array &rows) {
	auto made = std::make_shared<Regions>();
	for (int64_t i = 0; i + 5 < rows.size(); i += 6) {
		const Region r{ rows[i], rows[i + 1], rows[i + 2], rows[i + 3], rows[i + 4], rows[i + 5] != 0.0 };
		for (int64_t key = down((r.start - STATION_TAPER) / 500.0); key <= down((r.end + STATION_TAPER) / 500.0); key++) {
			made->bins[key].push_back(int32_t(made->list.size()));
		}
		made->list.push_back(r);
	}
	regions = made;
}

void RailGround::set_tunnels(const PackedFloat64Array &rows) {
	tunnels.clear();
	for (int64_t i = 0; i + 2 < rows.size(); i += 3) {
		tunnels.push_back({ rows[i], rows[i + 1], rows[i + 2] });
	}
}

void RailGround::share(const Ref<RailGround> &from) {
	if (from.is_null()) {
		return;
	}
	index = from->index;
	spans = from->spans;
	regions = from->regions;
	tunnels = from->tunnels;
}

void RailGround::set_tile(const Vector2i &key, const PackedByteArray &bytes) { tiles[cell_key(key.x, key.y)] = bytes; }
void RailGround::drop_tile(const Vector2i &key) { tiles.erase(cell_key(key.x, key.y)); }
void RailGround::set_coarse(const Vector2i &key, const PackedByteArray &bytes) { coarse[cell_key(key.x, key.y)] = bytes; }
void RailGround::drop_coarse(const Vector2i &key) { coarse.erase(cell_key(key.x, key.y)); }

bool RailGround::bridged(double s) const {
	if (!spans) {
		return false;
	}
	const auto bin = spans->bins.find(down(s / 500.0));
	if (bin != spans->bins.end()) {
		for (const int32_t i : bin->second) {
			if (s >= spans->start[i] && s <= spans->end[i]) {
				return true;
			}
		}
	}
	return false;
}

RailGround::Rail RailGround::find(double x, double z) const {
	Rail best;
	best.distance = INF;
	if (index) {
		const Vector2 p = Vector2(real_t(x), real_t(z));
		const auto bin = index->bins.find(cell_key(down(x / 256.0), down(z / 256.0)));
		int32_t chosen = -1;
		double chosen_along = 0.0;
		if (bin != index->bins.end()) {
			for (const int32_t i : bin->second) {
				const Segment &seg = index->segments[i];
				double along;
				const double d = segment_distance(p, Vector2(seg.a.x, seg.a.z), Vector2(seg.b.x, seg.b.z), .001, along);
				if (d < best.distance) {
					best.distance = d;
					chosen = i;
					chosen_along = along;
				}
			}
		}
		if (chosen >= 0) {
			const Segment &seg = index->segments[chosen];
			best.found = true;
			best.height = mix(seg.a.y, seg.b.y, chosen_along);
			best.s = mix(seg.s, seg.e, chosen_along);
			best.depot = seg.flags & 1;
			best.yard = seg.flags & 2;
		}
	}
	best.bridge = !best.depot && bridged(best.s);
	return best;
}

Dictionary RailGround::nearest_rail(double x, double z) const {
	static const StringName distance("distance"), height_name("height"), s_name("s"), bridge("bridge"), depot("depot"), yard("yard");
	const Rail rail = find(x, z);
	Dictionary result;
	result[distance] = rail.distance;
	result[height_name] = rail.height;
	result[s_name] = rail.s;
	result[bridge] = rail.bridge;
	if (rail.found) {
		result[depot] = rail.depot;
		result[yard] = rail.yard;
	}
	return result;
}

double RailGround::rail_distance(double x, double z) const { return find(x, z).distance; }
bool RailGround::on_bridge(double s) const { return bridged(s); }

Dictionary RailGround::nearest_road(const Vector2 &p) const {
	static const StringName distance("distance"), height_name("height"), chain("chain");
	double best = INF, height_there = 0.0, chain_there = 0.0;
	if (index) {
		const auto bin = index->bins.find(cell_key(down(p.x / 64.0), down(p.y / 64.0)));
		if (bin != index->bins.end()) {
			for (const int32_t i : bin->second) {
				const Segment &seg = index->segments[i];
				double along;
				const double d = segment_distance(p, Vector2(seg.a.x, seg.a.z), Vector2(seg.b.x, seg.b.z), .0001, along);
				if (d < best) {
					best = d;
					height_there = mix(seg.a.y, seg.b.y, along);
					chain_there = mix(seg.s, seg.e, along);
				}
			}
		}
	}
	Dictionary result;
	result[distance] = best;
	result[height_name] = height_there;
	result[chain] = chain_there;
	return result;
}

bool RailGround::height(double x, double z, double &out) const {
	const int64_t kx = down(x / 4096.0), kz = down(z / 4096.0);
	const auto tile = tiles.find(cell_key(kx, kz));
	if (tile == tiles.end()) {
		return false;
	}
	const PackedByteArray *bytes = &tile->second;
	int64_t side = 129, last = 127;
	double span = 4096.0;
	int64_t cx = kx, cz = kz;
	real_t metres = 32.0;
	const bool fine = !bytes->is_empty();
	if (!fine) {
		cx = down(x / 8192.0);
		cz = down(z / 8192.0);
		const auto far = coarse.find(cell_key(cx, cz));
		if (far == coarse.end()) {
			return false;
		}
		bytes = &far->second;
		if (bytes->is_empty()) {
			out = 0.0;
			return true;
		}
		side = 65;
		last = 63;
		span = 8192.0;
		metres = 128.0;
	}
	const Vector2 local = Vector2(real_t(x - double(cx) * span), real_t(z - double(cz) * span)) / metres;
	const int64_t col = CLAMP(down(local.x), int64_t(0), last), row = CLAMP(down(local.y), int64_t(0), last);
	const auto sample = [&](int64_t c, int64_t r) -> double {
		const int16_t value = at16(*bytes, 4 + (r * side + c) * 2);
		return (!fine && value == -32768) ? 0.0 : value * .1;
	};
	const double a = sample(col, row), b = sample(col + 1, row), c = sample(col, row + 1), d = sample(col + 1, row + 1);
	const double across = double(local.x) - double(col);
	const double h = mix(mix(a, b, across), mix(c, d, across), double(local.y) - double(row));
	out = h + relief(x, z, h);
	return true;
}

double RailGround::height_at(double x, double z) const {
	double h;
	return height(x, z, h) ? h : NOT_YET;
}

double RailGround::half_width(double s) const {
	double width = RUNNING_HALF_WIDTH;
	if (!regions) {
		return width;
	}
	const auto bin = regions->bins.find(down(s / 500.0));
	if (bin != regions->bins.end()) {
		for (const int32_t i : bin->second) {
			const Region &r = regions->list[i];
			const double weight = 1.0 - smooth(0, STATION_TAPER, maxd(r.start - s, s - r.end));
			width = maxd(width, mix(RUNNING_HALF_WIDTH, r.width, weight));
		}
	}
	return width;
}

double RailGround::cut_half_width(double s) const {
	double width = RUNNING_HALF_WIDTH;
	if (!regions) {
		return width;
	}
	const auto bin = regions->bins.find(down(s / 500.0));
	if (bin != regions->bins.end()) {
		for (const int32_t i : bin->second) {
			const Region &r = regions->list[i];
			const double weight = 1.0 - smooth(0, STATION_TAPER, maxd(r.start - s, s - r.end));
			double full = r.width;
			if (r.station) {
				full = mix(full, r.outer + 9.0, smooth(340.0, 340.0 + 100.0, std::fabs(s - r.centre)));
			}
			width = maxd(width, mix(RUNNING_HALF_WIDTH, full, weight));
		}
	}
	return width;
}

double RailGround::formation_width(double s) const { return half_width(s); }
double RailGround::cut_width(double s) const { return cut_half_width(s); }

double RailGround::grade(double natural, const Rail &rail, double width, double cut_width) const {
	const double formation = rail.height - .15;
	const double d = rail.distance;
	if (rail.bridge) {
		return mind(natural, mix(rail.height - .8, natural, smooth(width, width + 58, d)));
	}
	if (cut_width >= 0.0 && cut_width < width) {
		width = mix(width, cut_width, smooth(.5, 2.5, natural - formation));
	}
	double shaped;
	if (d <= width) {
		shaped = formation;
	} else {
		const bool plain = rail.depot || rail.yard;
		double run = clampd(12.0 + std::fabs(natural - formation) * 2.5, 18.0, 90.0);
		if (plain) {
			run = 58.0;
		}
		const double gentle = mix(formation, natural, smooth(width, width + run, d));
		const double depth = natural - formation;
		if (plain) {
			shaped = gentle;
		} else if (depth > 0) {
			shaped = mix(gentle, cutting(formation, natural, d - width), smooth(1.0, 2.5, depth));
		} else {
			const double t = clampd((d - width) / (-depth * 2.0), 0.0, 1.0);
			const double bank = mix(formation, natural, mix(t, smooth(0.0, 1.0, t), .4));
			shaped = mix(gentle, bank, smooth(.8, 2.0, -depth));
		}
	}
	for (const Tunnel &t : tunnels) {
		if (rail.s >= t.start && rail.s <= t.end) {
			if (rail.s < t.start + SETBACK || rail.s > t.end - SETBACK) {
				return shaped;
			}
			const double crown = SPRING + t.half * .95;
			const double roof = maxd(natural, formation + maxd(COVER, crown + 2.0));
			return maxd(shaped, mix(roof, natural, smooth(t.half + 4.0, t.half + 20.0, d)));
		}
	}
	return shaped;
}

bool RailGround::near_bridge(double s) const {
	if (!spans) {
		return false;
	}
	for (int64_t key = down(s / 500.0) - 1; key <= down(s / 500.0) + 1; key++) {
		const auto bin = spans->bins.find(key);
		if (bin == spans->bins.end()) {
			continue;
		}
		for (const int32_t i : bin->second) {
			if (s >= spans->start[i] - UNDERPASS_REACH && s <= spans->end[i] + UNDERPASS_REACH) {
				return true;
			}
		}
	}
	return bridged(s - UNDERPASS_REACH) || bridged(s) || bridged(s + UNDERPASS_REACH);
}

double RailGround::ground_at(double x, double z) const {
	double natural;
	if (!height(x, z, natural)) {
		return NOT_YET;
	}
	const Rail rail = find(x, z);
	const bool plain = rail.depot || rail.yard;
	const double width = plain ? 12.0 : half_width(rail.s);
	const double ground = grade(natural, rail, width, plain ? -1.0 : cut_half_width(rail.s));
	// A road cut under a bridge (geographic_earthworks.gd underpass) reads the map tiles:
	// the script's work, asked for only where one could be.
	if (rail.distance > UNDERPASS_REACH || ground <= rail.height - UNDERPASS_DEPTH) {
		return ground;
	}
	if (!rail.bridge && rail.distance < maxd(UNDERPASS_TRACK_BED, width)) {
		return ground;
	}
	return near_bridge(rail.s) ? INF : ground;
}

// --- RailClear ----------------------------------------------------------------

void RailClear::_bind_methods() {
	ClassDB::bind_method(D_METHOD("add_polygon", "ring", "margin", "owner"), &RailClear::add_polygon);
	ClassDB::bind_method(D_METHOD("add_road", "a", "b", "half_width", "owner"), &RailClear::add_road);
	ClassDB::bind_method(D_METHOD("add_line", "points", "half_width"), &RailClear::add_line);
	ClassDB::bind_method(D_METHOD("clear", "p", "radius"), &RailClear::clear);
	ClassDB::bind_method(D_METHOD("clear_polygon", "ring", "margin", "ignore"), &RailClear::clear_polygon);
	ClassDB::bind_method(D_METHOD("size"), &RailClear::size);
	ClassDB::bind_method(D_METHOD("state"), &RailClear::state);
	ClassDB::bind_method(D_METHOD("set_state", "from"), &RailClear::set_state);
}

Array RailClear::state() const {
	PackedVector2Array points;
	PackedInt32Array sides;
	PackedFloat64Array margins;
	PackedStringArray owners;
	for (const Item &item : items) {
		sides.push_back(int32_t(item.ring.size()));
		margins.push_back(item.margin);
		owners.push_back(item.owner);
		if (item.ring.is_empty()) {
			points.push_back(item.a);
			points.push_back(item.b);
		} else {
			points.append_array(item.ring);
		}
	}
	Array out;
	out.push_back(points);
	out.push_back(sides);
	out.push_back(margins);
	out.push_back(owners);
	return out;
}

void RailClear::set_state(const Array &from) {
	items.clear();
	cells.clear();
	if (from.size() != 4) {
		return;
	}
	const PackedVector2Array points = from[0];
	const PackedInt32Array sides = from[1];
	const PackedFloat64Array margins = from[2];
	const PackedStringArray owners = from[3];
	int64_t at = 0;
	for (int64_t i = 0; i < sides.size(); i++) {
		if (sides[i] == 0) {
			add_road(points[at], points[at + 1], margins[i], owners[i]);
			at += 2;
		} else {
			add_polygon(points.slice(at, at + sides[i]), margins[i], owners[i]);
			at += sides[i];
		}
	}
}

void RailClear::insert(Item &item, const Rect2 &bounds) {
	item.query = bounds;
	const int32_t at = int32_t(items.size());
	const Vector2 end = bounds.get_end();
	for (int64_t x = down(bounds.position.x / 32.0); x <= down(end.x / 32.0); x++) {
		for (int64_t z = down(bounds.position.y / 32.0); z <= down(end.y / 32.0); z++) {
			cells[cell_key(x, z)].push_back(at);
		}
	}
	items.push_back(item);
}

void RailClear::add_polygon(const PackedVector2Array &ring, double margin, const String &owner) {
	if (ring.size() < 3) {
		return;
	}
	Item item;
	item.ring = ring;
	item.bounds = Rect2(ring[0], Vector2());
	for (int64_t i = 0; i < ring.size(); i++) {
		item.bounds = item.bounds.expand(ring[i]);
	}
	item.margin = margin;
	item.owner = owner;
	insert(item, item.bounds.grow(real_t(margin + 6)));
}

void RailClear::add_road(const Vector2 &a, const Vector2 &b, double half_width, const String &owner) {
	Item item;
	item.a = a;
	item.b = b;
	item.margin = half_width;
	item.owner = owner;
	insert(item, Rect2(a, Vector2()).expand(b).grow(real_t(half_width + 6)));
}

void RailClear::add_line(const PackedVector3Array &points, double half_width) {
	for (int64_t i = 1; i < points.size(); i++) {
		const Vector3 a = points[i - 1], b = points[i];
		add_road(Vector2(a.x, a.z), Vector2(b.x, b.z), half_width, String());
	}
}

static inline double apart(const Vector2 &p, const Vector2 &a, const Vector2 &b) {
	double along;
	return segment_distance(p, a, b, .000001, along);
}

bool RailClear::clear(const Vector2 &p, double radius) const {
	const auto cell = cells.find(cell_key(down(p.x / 32.0), down(p.y / 32.0)));
	if (cell == cells.end()) {
		return true;
	}
	for (const int32_t at : cell->second) {
		const Item &item = items[at];
		if (item.ring.is_empty()) {
			if (apart(p, item.a, item.b) < radius + item.margin) {
				return false;
			}
			continue;
		}
		const Rect2 near = item.bounds.grow(real_t(radius + item.margin));
		if (near.size.x < 0 || near.size.y < 0 || !near.has_point(p)) {
			continue;
		}
		if (Geometry2D::get_singleton()->is_point_in_polygon(p, item.ring)) {
			return false;
		}
		const int64_t n = item.ring.size();
		const Vector2 *ring = item.ring.ptr();
		for (int64_t i = 0; i < n; i++) {
			if (apart(p, ring[i], ring[(i + 1) % n]) < radius + item.margin) {
				return false;
			}
		}
	}
	return true;
}

static bool touches(const Vector2 &a, const Vector2 &b, const PackedVector2Array &ring, double radius) {
	Geometry2D *geometry = Geometry2D::get_singleton();
	if (geometry->is_point_in_polygon(a, ring) || geometry->is_point_in_polygon(b, ring)) {
		return true;
	}
	const int64_t n = ring.size();
	const Vector2 *points = ring.ptr();
	for (int64_t i = 0; i < n; i++) {
		const Vector2 p = points[i], q = points[(i + 1) % n];
		if (geometry->segment_intersects_segment(a, b, p, q).get_type() != Variant::NIL) {
			return true;
		}
		if (mind(mind(apart(a, p, q), apart(b, p, q)), mind(apart(p, a, b), apart(q, a, b))) <= radius) {
			return true;
		}
	}
	return false;
}

bool RailClear::clear_polygon(const PackedVector2Array &ring, double margin, const Array &ignore) const {
	if (ring.size() < 3) {
		return false;
	}
	Rect2 bounds = Rect2(ring[0], Vector2());
	for (int64_t i = 0; i < ring.size(); i++) {
		bounds = bounds.expand(ring[i]);
	}
	bounds = bounds.grow(real_t(margin));
	const Vector2 end = bounds.get_end();
	std::vector<int32_t> seen;
	Geometry2D *geometry = Geometry2D::get_singleton();
	for (int64_t x = down(bounds.position.x / 32.0); x <= down(end.x / 32.0); x++) {
		for (int64_t z = down(bounds.position.y / 32.0); z <= down(end.y / 32.0); z++) {
			const auto cell = cells.find(cell_key(x, z));
			if (cell == cells.end()) {
				continue;
			}
			for (const int32_t at : cell->second) {
				const Item &item = items[at];
				if (!bounds.intersects(item.query, true)) {
					continue;
				}
				bool again = false;
				for (const int32_t other : seen) {
					if (other == at) {
						again = true;
						break;
					}
				}
				if (again) {
					continue;
				}
				seen.push_back(at);
				if (!item.owner.is_empty() && ignore.has(item.owner)) {
					continue;
				}
				if (item.ring.is_empty()) {
					if (touches(item.a, item.b, ring, margin + item.margin)) {
						return false;
					}
					continue;
				}
				if (geometry->is_point_in_polygon(ring[0], item.ring) || geometry->is_point_in_polygon(item.ring[0], ring)) {
					return false;
				}
				const int64_t n = item.ring.size();
				for (int64_t i = 0; i < n; i++) {
					if (touches(item.ring[i], item.ring[(i + 1) % n], ring, margin + item.margin)) {
						return false;
					}
				}
			}
		}
	}
	return true;
}

// --- RailTracks ---------------------------------------------------------------

void RailTracks::_bind_methods() {
	ClassDB::bind_method(D_METHOD("add_line", "points"), &RailTracks::add_line);
	ClassDB::bind_method(D_METHOD("segment", "index"), &RailTracks::segment);
	ClassDB::bind_method(D_METHOD("cell", "key"), &RailTracks::cell);
	ClassDB::bind_method(D_METHOD("candidates", "area"), &RailTracks::candidates);
	ClassDB::bind_method(D_METHOD("clear_point", "point", "metres"), &RailTracks::clear_point);
	ClassDB::bind_method(D_METHOD("size"), &RailTracks::size);
}

void RailTracks::add_line(const PackedVector3Array &points) {
	for (int64_t i = 1; i < points.size(); i++) {
		const Vector2 a = Vector2(points[i - 1].x, points[i - 1].z), b = Vector2(points[i].x, points[i].z);
		const int32_t at = int32_t(pieces.size());
		pieces.push_back({ a, b });
		for (int64_t x = down(mind(a.x, b.x) / 64.0); x <= down(maxd(a.x, b.x) / 64.0); x++) {
			for (int64_t z = down(mind(a.y, b.y) / 64.0); z <= down(maxd(a.y, b.y) / 64.0); z++) {
				cells[cell_key(x, z)].push_back(at);
			}
		}
	}
}

PackedVector2Array RailTracks::segment(int index) const {
	PackedVector2Array out;
	if (index >= 0 && index < int(pieces.size())) {
		out.push_back(pieces[index].a);
		out.push_back(pieces[index].b);
	}
	return out;
}

PackedInt32Array RailTracks::cell(const Vector2i &key) const {
	PackedInt32Array out;
	const auto found = cells.find(cell_key(key.x, key.y));
	if (found != cells.end()) {
		for (const int32_t at : found->second) {
			out.push_back(at);
		}
	}
	return out;
}

void RailTracks::gather(const Rect2 &area, std::vector<int32_t> &out) const {
	const Vector2 end = area.get_end();
	bool several = false;
	for (int64_t x = down(area.position.x / 64.0); x <= down(end.x / 64.0); x++) {
		for (int64_t z = down(area.position.y / 64.0); z <= down(end.y / 64.0); z++) {
			const auto found = cells.find(cell_key(x, z));
			if (found == cells.end()) {
				continue;
			}
			for (const int32_t at : found->second) {
				bool again = false;
				if (several) {
					for (const int32_t other : out) {
						if (other == at) {
							again = true;
							break;
						}
					}
				}
				if (!again) {
					out.push_back(at);
				}
			}
			several = true;
		}
	}
}

PackedInt32Array RailTracks::candidates(const Rect2 &area) const {
	std::vector<int32_t> found;
	gather(area, found);
	PackedInt32Array out;
	out.resize(int64_t(found.size()));
	for (size_t i = 0; i < found.size(); i++) {
		out.set(int64_t(i), found[i]);
	}
	return out;
}

bool RailTracks::clear_point(const Vector3 &point, double metres) const {
	const Vector2 p = Vector2(point.x, point.z);
	const Rect2 area = Rect2(p - Vector2(1, 1) * real_t(metres), Vector2(1, 1) * real_t(metres) * real_t(2));
	const Vector2 end = area.get_end();
	Geometry2D *geometry = Geometry2D::get_singleton();
	for (int64_t x = down(area.position.x / 64.0); x <= down(end.x / 64.0); x++) {
		for (int64_t z = down(area.position.y / 64.0); z <= down(end.y / 64.0); z++) {
			const auto found = cells.find(cell_key(x, z));
			if (found == cells.end()) {
				continue;
			}
			for (const int32_t at : found->second) {
				if (double(p.distance_squared_to(geometry->get_closest_point_to_segment(p, pieces[at].a, pieces[at].b))) < metres * metres) {
					return false;
				}
			}
		}
	}
	return true;
}
