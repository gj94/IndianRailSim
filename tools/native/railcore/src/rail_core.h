// Feasibility prototype (30 Nov 2026): two pieces of the railway simulation in
// native code, to measure what a port would gain. Not part of the game.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

#include <vector>

namespace godot {

class RailCore : public RefCounted {
	GDCLASS(RailCore, RefCounted);

	// Reverse adjacency in compressed rows: predecessors of state s are
	// from[offsets[s] .. offsets[s + 1]) with matching edge lengths.
	std::vector<int32_t> offsets;
	std::vector<int32_t> from;
	std::vector<double> lengths;

protected:
	static void _bind_methods();

public:
	// Pure number work: data handed over once, then no Godot types in the loop.
	void set_graph(const PackedInt32Array &p_offsets, const PackedInt32Array &p_from, const PackedFloat64Array &p_lengths);
	PackedFloat64Array solve(int p_target, double p_initial) const;
	// The same work for many targets in one call (no per-call overhead).
	int solve_many(const PackedInt32Array &p_targets, const PackedFloat64Array &p_initial) const;

	// Script data left where it is: walks script Train objects and their path
	// dictionaries through the Variant interface, as occupancy() does.
	Dictionary occupancy(const Array &p_trains) const;
};

} // namespace godot
