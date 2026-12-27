// The scenery's ground questions in native code: nearest rail, terrain height, the
// graded ground beside the railway, and what planting must keep clear of. Rendering
// only; the simulation never asks. Every answer is the script's bit for bit
// (game/geographic_data.gd, geographic_formation_support.gd, geographic_earthworks.gd,
// geographic_scenery_occupancy.gd; tests/test_native_ground.gd compares them): the same
// mix of single (Vector2, Vector3) and double (float) arithmetic, in the same order.
#pragma once

#include <godot_cpp/classes/ref.hpp>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include <godot_cpp/variant/vector2i.hpp>

#include <memory>
#include <unordered_map>
#include <vector>

namespace godot {

inline int64_t cell_key(int64_t x, int64_t z) { return (x << 32) ^ (z & 0xffffffffLL); }

class RailGround : public RefCounted {
	GDCLASS(RailGround, RefCounted);

	struct Segment {
		Vector3 a, b;
		double s, e;
		uint8_t flags; // 1 depot, 2 yard, 4 bridge
	};
	struct Index {
		std::vector<Segment> segments;
		std::unordered_map<int64_t, std::vector<int32_t>> bins;
		double cell = 256.0;
	};
	struct Spans {
		std::vector<double> start, end;
		std::unordered_map<int64_t, std::vector<int32_t>> bins; // 500 m
	};
	struct Region {
		double start, end, width, outer, centre;
		bool station;
	};
	struct Regions {
		std::vector<Region> list;
		std::unordered_map<int64_t, std::vector<int32_t>> bins; // 500 m
	};
	struct Tunnel {
		double start, end, half;
	};
	std::shared_ptr<Index> index;
	std::shared_ptr<Spans> spans;
	std::shared_ptr<Regions> regions;
	std::vector<Tunnel> tunnels;
	std::unordered_map<int64_t, PackedByteArray> tiles; // 32 m elevation; empty: none there
	std::unordered_map<int64_t, PackedByteArray> coarse; // 128 m relief

	struct Rail {
		double distance, height = 0.0, s = 0.0;
		bool found = false, bridge = false, depot = false, yard = false;
	};
	Rail find(double x, double z) const;
	bool bridged(double s) const;
	bool near_bridge(double s) const;
	double half_width(double s) const;
	double cut_half_width(double s) const;
	double grade(double natural, const Rail &rail, double width, double cut_width) const;
	bool height(double x, double z, double &out) const;

protected:
	static void _bind_methods();

public:
	void set_segments(const PackedVector3Array &a, const PackedVector3Array &b, const PackedFloat64Array &s, const PackedFloat64Array &e, const PackedByteArray &flags);
	// The formation support's own index: 64 m cells, each segment's box grown by `grow`.
	void set_roads(const PackedVector3Array &a, const PackedVector3Array &b, const PackedFloat64Array &s, const PackedFloat64Array &e, double grow);
	void set_spans(const PackedFloat64Array &start, const PackedFloat64Array &end);
	void set_regions(const PackedFloat64Array &rows); // start, end, width, outer, centre, station
	void set_tunnels(const PackedFloat64Array &rows); // start, end, half width
	void share(const Ref<RailGround> &from);
	void set_tile(const Vector2i &key, const PackedByteArray &bytes);
	void drop_tile(const Vector2i &key);
	void set_coarse(const Vector2i &key, const PackedByteArray &bytes);
	void drop_coarse(const Vector2i &key);

	Dictionary nearest_rail(double x, double z) const;
	double rail_distance(double x, double z) const;
	Dictionary nearest_road(const Vector2 &p) const;
	bool on_bridge(double s) const;
	double height_at(double x, double z) const; // NaN: a tile is wanted first
	double ground_at(double x, double z) const; // NaN: a tile is wanted, INF: the script's own way
	double formation_width(double s) const;
	double cut_width(double s) const;
};

class RailClear : public RefCounted {
	GDCLASS(RailClear, RefCounted);

	struct Item {
		PackedVector2Array ring; // empty: a road
		Vector2 a, b;
		Rect2 bounds, query;
		double margin; // or the road's half width
		String owner;
	};
	std::vector<Item> items;
	std::unordered_map<int64_t, std::vector<int32_t>> cells; // 32 m
	void insert(Item &item, const Rect2 &bounds);

protected:
	static void _bind_methods();

public:
	void add_polygon(const PackedVector2Array &ring, double margin, const String &owner);
	void add_road(const Vector2 &a, const Vector2 &b, double half_width, const String &owner);
	// Every piece between consecutive points of a polyline.
	void add_line(const PackedVector3Array &points, double half_width);
	bool clear(const Vector2 &p, double radius) const;
	bool clear_polygon(const PackedVector2Array &ring, double margin, const Array &ignore) const;
	int size() const { return int(items.size()); }
	// Everything in it as plain arrays, and back (game/prepared_scenery.gd).
	Array state() const;
	void set_state(const Array &from);
};

// The railway's own tracks in 64 m cells (game/scenery_clearance.gd).
class RailTracks : public RefCounted {
	GDCLASS(RailTracks, RefCounted);

	struct Piece {
		Vector2 a, b;
	};
	std::vector<Piece> pieces;
	std::unordered_map<int64_t, std::vector<int32_t>> cells;
	void gather(const Rect2 &area, std::vector<int32_t> &out) const;

protected:
	static void _bind_methods();

public:
	void add_line(const PackedVector3Array &points);
	PackedVector2Array segment(int index) const;
	PackedInt32Array cell(const Vector2i &key) const;
	PackedInt32Array candidates(const Rect2 &area) const; // each once, in the order the cells give them
	bool clear_point(const Vector3 &point, double metres) const;
	int size() const { return int(pieces.size()); }
};

} // namespace godot
