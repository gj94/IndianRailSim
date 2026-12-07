#include "rail_core.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/string_name.hpp>

#include <limits>
#include <queue>
#include <utility>

using namespace godot;

void RailCore::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_graph", "offsets", "from", "lengths"), &RailCore::set_graph);
	ClassDB::bind_method(D_METHOD("solve", "target", "initial"), &RailCore::solve);
	ClassDB::bind_method(D_METHOD("solve_many", "targets", "initial"), &RailCore::solve_many);
	ClassDB::bind_method(D_METHOD("occupancy", "trains"), &RailCore::occupancy);
}

void RailCore::set_graph(const PackedInt32Array &p_offsets, const PackedInt32Array &p_from, const PackedFloat64Array &p_lengths) {
	offsets.assign(p_offsets.ptr(), p_offsets.ptr() + p_offsets.size());
	from.assign(p_from.ptr(), p_from.ptr() + p_from.size());
	lengths.assign(p_lengths.ptr(), p_lengths.ptr() + p_lengths.size());
}

static void solve_into(const std::vector<int32_t> &offsets, const std::vector<int32_t> &from, const std::vector<double> &lengths, int target, double initial, double *distances, size_t states) {
	const double inf = std::numeric_limits<double>::infinity();
	for (size_t i = 0; i < states; i++) {
		distances[i] = inf;
	}
	distances[target] = initial;
	typedef std::pair<double, int32_t> Entry;
	std::priority_queue<Entry, std::vector<Entry>, std::greater<Entry>> heap;
	heap.push(Entry(initial, target));
	while (!heap.empty()) {
		Entry best = heap.top();
		heap.pop();
		if (best.first > distances[best.second]) {
			continue;
		}
		for (int32_t n = offsets[best.second]; n < offsets[best.second + 1]; n++) {
			// Same arithmetic as the script solver: predecessor distance + edge length.
			double candidate = best.first + lengths[n];
			int32_t previous = from[n];
			if (candidate < distances[previous]) {
				distances[previous] = candidate;
				heap.push(Entry(candidate, previous));
			}
		}
	}
}

PackedFloat64Array RailCore::solve(int p_target, double p_initial) const {
	PackedFloat64Array result;
	size_t states = offsets.empty() ? 0 : offsets.size() - 1;
	result.resize(states);
	if (p_target < 0 || (size_t)p_target >= states) {
		return result;
	}
	solve_into(offsets, from, lengths, p_target, p_initial, result.ptrw(), states);
	return result;
}

int RailCore::solve_many(const PackedInt32Array &p_targets, const PackedFloat64Array &p_initial) const {
	size_t states = offsets.empty() ? 0 : offsets.size() - 1;
	std::vector<double> scratch(states);
	int reachable = 0;
	for (int i = 0; i < p_targets.size(); i++) {
		solve_into(offsets, from, lengths, p_targets[i], p_initial[i], scratch.data(), states);
		for (size_t s = 0; s < states; s++) {
			if (scratch[s] != std::numeric_limits<double>::infinity()) {
				reachable++;
			}
		}
	}
	return reachable;
}

Dictionary RailCore::occupancy(const Array &p_trains) const {
	static const StringName path_name("path");
	static const StringName id_name("id");
	static const String edge_key("edge");
	Dictionary occupied;
	for (int i = 0; i < p_trains.size(); i++) {
		Object *train = p_trains[i];
		if (train == nullptr) {
			continue;
		}
		Variant id = train->get(id_name);
		Array path = train->get(path_name);
		for (int j = 0; j < path.size(); j++) {
			Dictionary segment = path[j];
			occupied[segment[edge_key]] = id;
		}
	}
	return occupied;
}
