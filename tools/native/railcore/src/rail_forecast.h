// Native twin of the numerical core of sim/dispatch_forecast.gd (Phase 3 of the
// native core): the shortest forward route over the detached forecast topology,
// its sections, and the running-time integration over them. No live railway
// state: one instance belongs to one forecast object, like the script's cache.
//
// Every step repeats the script's arithmetic and its heap, in the same order,
// so the route chosen among equals and every number are identical.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/templates/hash_map.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>

#include <cstdint>
#include <mutex>
#include <unordered_map>
#include <vector>

namespace godot {

class RailForecast : public RefCounted {
	GDCLASS(RailForecast, RefCounted);

	struct Section {
		double length;
		double limit;
		int32_t dir;
	};

	HashMap<String, int32_t> edge_index;
	std::vector<double> edge_length, edge_limit;
	// Successors of state (edge * 2 + (dir == 1)), in the script's order.
	std::vector<int32_t> next_offsets, next_states;
	// One forecast object may serve several worker threads: the topology is
	// read-only after setup and the route cache is guarded. A cached route is
	// the route the script would find afresh, so sharing it changes nothing.
	std::unordered_map<int64_t, std::vector<int32_t>> paths;
	std::mutex paths_mutex;

	const std::vector<int32_t> &route(int32_t p_state, int32_t p_target);

protected:
	static void _bind_methods();

public:
	// `p_next_offsets` has one entry per state plus one; states are
	// edge * 2 for direction -1 and edge * 2 + 1 for direction +1.
	void setup(const PackedStringArray &p_ids, const PackedFloat64Array &p_lengths, const PackedFloat64Array &p_limits, const PackedInt32Array &p_next_offsets, const PackedInt32Array &p_next_states);
	// pieces() then running() of the script, for one leg.
	// Returns [status, seconds, speed, distance, last section direction, tail...]
	// where tail is (behind, limit) pairs and status is 0 = no compatible
	// route, 1 = ran, 2 = nothing to run (no tail limits reported).
	PackedFloat64Array leg(const String &p_edge, int p_direction, double p_from_s, const String &p_target, double p_target_s, double p_start_speed, bool p_stop, bool p_cautious, double p_max_speed, double p_length, double p_decel, double p_accel, double p_power, double p_mass, double p_drag, const PackedFloat64Array &p_tail);
};

} // namespace godot
