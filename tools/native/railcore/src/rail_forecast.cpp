#include "rail_forecast.h"

#include <godot_cpp/core/class_db.hpp>

#include <cmath>
#include <limits>

#pragma fp_contract(off)

using namespace godot;

namespace {

const double INF = std::numeric_limits<double>::infinity();
const double SAMPLE_METRES = 60.0;
const double MAX_DISTANCE = 60000.0;

inline double minf(double a, double b) { return a < b ? a : b; }
inline double maxf(double a, double b) { return a > b ? a : b; }

struct Entry {
	double cost;
	int32_t state;
};

// dispatch_forecast.gd _push / _pop: the same binary heap, so equal costs
// leave it in the same order as the script.
void heap_push(std::vector<Entry> &heap, Entry value) {
	heap.push_back(value);
	size_t i = heap.size() - 1;
	while (i > 0) {
		const size_t parent = (i - 1) / 2;
		if (heap[parent].cost <= value.cost) {
			break;
		}
		heap[i] = heap[parent];
		i = parent;
	}
	heap[i] = value;
}

Entry heap_pop(std::vector<Entry> &heap) {
	const Entry result = heap[0];
	const Entry last = heap.back();
	heap.pop_back();
	if (heap.empty()) {
		return result;
	}
	size_t i = 0;
	while (i * 2 + 1 < heap.size()) {
		size_t child = i * 2 + 1;
		if (child + 1 < heap.size() && heap[child + 1].cost < heap[child].cost) {
			child += 1;
		}
		if (last.cost <= heap[child].cost) {
			break;
		}
		heap[i] = heap[child];
		i = child;
	}
	heap[i] = last;
	return result;
}

struct Prior {
	double end;
	double limit;
};

} // namespace

void RailForecast::_bind_methods() {
	ClassDB::bind_method(D_METHOD("setup", "ids", "lengths", "limits", "next_offsets", "next_states"), &RailForecast::setup);
	ClassDB::bind_method(D_METHOD("leg", "edge", "direction", "from_s", "target", "target_s", "start_speed", "stop", "cautious", "max_speed", "length", "decel", "accel", "power", "mass", "drag", "tail"), &RailForecast::leg);
}

void RailForecast::setup(const PackedStringArray &p_ids, const PackedFloat64Array &p_lengths, const PackedFloat64Array &p_limits, const PackedInt32Array &p_next_offsets, const PackedInt32Array &p_next_states) {
	edge_index.clear();
	for (int i = 0; i < p_ids.size(); i++) {
		edge_index.insert(p_ids[i], i);
	}
	edge_length.assign(p_lengths.ptr(), p_lengths.ptr() + p_lengths.size());
	edge_limit.assign(p_limits.ptr(), p_limits.ptr() + p_limits.size());
	next_offsets.assign(p_next_offsets.ptr(), p_next_offsets.ptr() + p_next_offsets.size());
	next_states.assign(p_next_states.ptr(), p_next_states.ptr() + p_next_states.size());
	paths.clear();
}

// dispatch_forecast.gd route(): states from the start to the first state
// popped on the target edge; empty when there is none within reach.
const std::vector<int32_t> &RailForecast::route(int32_t p_state, int32_t p_target) {
	const int64_t cache_key = (int64_t)p_state * (int64_t)edge_length.size() + p_target;
	{
		std::lock_guard<std::mutex> lock(paths_mutex);
		auto cached = paths.find(cache_key);
		if (cached != paths.end()) {
			return cached->second;
		}
	}
	const size_t states = edge_length.size() * 2;
	std::vector<double> costs(states, INF);
	std::vector<int32_t> previous(states, -1);
	std::vector<Entry> queue;
	costs[p_state] = 0.0;
	heap_push(queue, Entry{ 0.0, p_state });
	int32_t found = -1;
	while (!queue.empty()) {
		const Entry current = heap_pop(queue);
		if (current.cost > costs[current.state]) {
			continue;
		}
		if (current.state / 2 == p_target) {
			found = current.state;
			break;
		}
		if (current.cost > MAX_DISTANCE) {
			continue;
		}
		for (int32_t n = next_offsets[current.state]; n < next_offsets[current.state + 1]; n++) {
			const int32_t next = next_states[n];
			const double cost = current.cost + edge_length[next / 2];
			if (cost >= costs[next]) {
				continue;
			}
			costs[next] = cost;
			previous[next] = current.state;
			heap_push(queue, Entry{ cost, next });
		}
	}
	std::vector<int32_t> reversed;
	while (found >= 0) {
		reversed.push_back(found);
		found = previous[found];
	}
	// References into an unordered_map stay valid when it grows.
	std::lock_guard<std::mutex> lock(paths_mutex);
	auto stored = paths.find(cache_key);
	if (stored == paths.end()) {
		stored = paths.emplace(cache_key, std::vector<int32_t>(reversed.rbegin(), reversed.rend())).first;
	}
	return stored->second;
}

PackedFloat64Array RailForecast::leg(const String &p_edge, int p_direction, double p_from_s, const String &p_target, double p_target_s, double p_start_speed, bool p_stop, bool p_cautious, double p_max_speed, double p_length, double p_decel, double p_accel, double p_power, double p_mass, double p_drag, const PackedFloat64Array &p_tail) {
	PackedFloat64Array result;
	result.resize(5);
	result.fill(0.0);
	const int32_t *start = edge_index.getptr(p_edge);
	const int32_t *target = edge_index.getptr(p_target);
	if (!start || !target) {
		return result;
	}
	// pieces()
	const std::vector<int32_t> &path = route(*start * 2 + (p_direction == 1 ? 1 : 0), *target);
	if (path.empty()) {
		return result;
	}
	std::vector<Section> sections;
	sections.reserve(path.size());
	for (size_t i = 0; i < path.size(); i++) {
		const int32_t edge = path[i] / 2;
		const int32_t dir = path[i] % 2 ? 1 : -1;
		const double length = edge_length[edge];
		const double a = i == 0 ? p_from_s : (dir == 1 ? 0.0 : length);
		const double b = i == path.size() - 1 ? p_target_s : (dir == 1 ? length : 0.0);
		if ((b - a) * dir < -.01) {
			return result;
		}
		sections.push_back(Section{ std::fabs(b - a), edge_limit[edge], dir });
	}
	result.set(4, sections.back().dir);
	// running()
	std::vector<double> lengths, ceilings;
	double total = 0.0;
	std::vector<Prior> prior;
	for (int i = 0; i + 1 < p_tail.size(); i += 2) {
		prior.push_back(Prior{ -p_tail[i], p_tail[i + 1] });
	}
	for (const Section &section : sections) {
		const double end = total + section.length;
		while (total < end - .001) {
			const double length = minf(SAMPLE_METRES, end - total);
			double limit = minf(p_max_speed, section.limit) - .4;
			for (const Prior &before : prior) {
				if (total - before.end < p_length) {
					limit = minf(limit, before.limit - .4);
				}
			}
			lengths.push_back(length);
			ceilings.push_back(maxf(.5, limit));
			total += length;
		}
		prior.push_back(Prior{ end, section.limit });
		size_t kept = 0;
		for (size_t i = 0; i < prior.size(); i++) {
			if (end - prior[i].end < p_length) {
				prior[kept++] = prior[i];
			}
		}
		prior.resize(kept);
	}
	if (lengths.empty()) {
		result.set(0, 2.0);
		result.set(2, p_stop ? 0.0 : p_start_speed);
		return result;
	}
	const double brake = maxf(.08, p_decel * (p_cautious ? .40 : .50));
	std::vector<double> envelope(lengths.size() + 1);
	envelope[lengths.size()] = p_stop ? 0.0 : ceilings[lengths.size() - 1];
	for (size_t n = lengths.size(); n-- > 0;) {
		envelope[n] = minf(ceilings[n], std::sqrt(envelope[n + 1] * envelope[n + 1] + 2 * brake * lengths[n]));
	}
	double speed = maxf(0, p_start_speed);
	double seconds = 0.0;
	for (size_t i = 0; i < lengths.size(); i++) {
		const double traction = minf(p_accel, p_power / maxf(1.0, p_mass * maxf(speed, 5.0)));
		const double accel = maxf(.02, traction * (p_cautious ? .78 : 1.0) - (.006 + .00004 * p_drag * speed * speed));
		double next = minf(envelope[i + 1], std::sqrt(speed * speed + 2 * accel * lengths[i]));
		next = minf(next, ceilings[i]);
		if (speed + next < .01) {
			const double peak = minf(ceilings[i], std::sqrt(2 * lengths[i] / (1 / accel + 1 / brake)));
			seconds += peak / accel + peak / brake + maxf(0, lengths[i] - peak * peak * .5 * (1 / accel + 1 / brake)) / maxf(.1, peak);
		} else {
			seconds += 2 * lengths[i] / maxf(.01, speed + next);
		}
		speed = next;
	}
	result.resize(5 + (int64_t)prior.size() * 2);
	double *out = result.ptrw();
	out[0] = 1.0;
	out[1] = seconds;
	out[2] = speed;
	out[3] = total;
	out[4] = sections.back().dir;
	for (size_t i = 0; i < prior.size(); i++) {
		out[5 + i * 2] = total - prior[i].end;
		out[6 + i * 2] = prior[i].limit;
	}
	return result;
}
