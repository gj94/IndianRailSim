#include "rail_track.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/string_name.hpp>
#include <godot_cpp/variant/variant.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <algorithm>
#include <cmath>
#include <cstring>
#include <limits>
#include <new>
#include <queue>


// The script's results must be reproduced bit for bit: no fused multiply-add,
// no reordering.
#pragma fp_contract(off)

using namespace godot;

namespace {

const double INF = std::numeric_limits<double>::infinity();

// sim/automatic_control.gd
const double COMFORT_FRACTION = .45;
const double ANTICIPATION_SECONDS = 4.0;
const double LIMIT_MARGIN = .4;

// Godot's minf / maxf / absf.
inline double minf(double a, double b) { return a < b ? a : b; }
inline double maxf(double a, double b) { return a > b ? a : b; }
inline double absf(double a) { return std::fabs(a); }

thread_local double tl_distance = 0.0;
thread_local int32_t tl_signal = -1;
thread_local std::vector<uint32_t> tl_visited;
thread_local uint32_t tl_visit = 0;

struct Keys {
	// Dictionary keys, only ever looked up (never inserted): StringNames, whose
	// hash is made once. A String key and a StringName key with the same text
	// are the same key of a Dictionary, so every lookup finds the same entry.
	Variant edge = StringName("edge");
	Variant dir = StringName("dir");
	Variant point = StringName("switch");
	Variant reversed = StringName("reversed");
	Variant id = StringName("id");
	Variant cleared = StringName("cleared");
	Variant owner = StringName("owner");
	Variant destination = StringName("destination");
	Variant route = StringName("route");
	Variant cancel = StringName("cancel_pending");
	Variant seen = StringName("seen");
	Variant empty = String("");
	Variant active = String("active");
	Variant scheduled = String("scheduled");
	Variant phase = StringName("phase");
	Variant nil; // Dictionary.get's default, made once
	StringName path = StringName("path");
	StringName train_id = StringName("id");
	StringName head_s = StringName("head_s");
	StringName length = StringName("length");
	StringName lifecycle = StringName("lifecycle");
	StringName service_complete = StringName("service_complete");
	StringName depot = StringName("depot");
	String stabled = String("stabled");
};

const Keys &keys() {
	static const Keys instance;
	return instance;
}

// Object::get(p_name) of the object `p_self` holds, through Variant::get_named
// (the same Object::get, without the method bind's Variant copies). `r_valid`
// false: no valid object (or no such property).
inline Variant named(const Variant &p_self, const StringName &p_name, bool *r_valid = nullptr) {
	union Raw {
		Variant value;
		Raw() {}
		~Raw() {}
	} raw;
	GDExtensionBool valid;
	gdextension_interface::variant_get_named(p_self._native_ptr(), p_name._native_ptr(), &raw.value, &valid);
	if (r_valid) {
		*r_valid = valid;
	}
	// The move leaves `raw` holding a nil Variant's zero bytes: nothing to free.
	return Variant(std::move(raw.value));
}

// A String or a StringName, as GDScript compares text.
inline bool text_variant(const Variant &p_value) {
	return p_value.get_type() == Variant::STRING || p_value.get_type() == Variant::STRING_NAME;
}

} // namespace

void RailTrack::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_limits", "ids", "speeds"), &RailTrack::set_limits);
	ClassDB::bind_method(D_METHOD("set_edges", "ids", "a", "b", "lengths", "speeds", "allowed", "hashes"), &RailTrack::set_edges);
	ClassDB::bind_method(D_METHOD("set_nodes", "offsets", "edges"), &RailTrack::set_nodes);
	ClassDB::bind_method(D_METHOD("set_points", "ids", "nodes", "trunk", "normal", "reverse", "clearances", "states"), &RailTrack::set_points);
	ClassDB::bind_method(D_METHOD("set_standing", "standing"), &RailTrack::set_standing);
	ClassDB::bind_method(D_METHOD("set_signals", "ids", "edges", "dirs", "s", "hashes", "order"), &RailTrack::set_signals);
	ClassDB::bind_method(D_METHOD("sync_signals", "signals"), &RailTrack::sync_signals);
	ClassDB::bind_method(D_METHOD("set_signal", "id", "cleared", "owned", "cancel", "route"), &RailTrack::set_signal);
	ClassDB::bind_method(D_METHOD("release_candidates"), &RailTrack::release_candidates);
	ClassDB::bind_method(D_METHOD("release_changes", "signals", "occupancy"), &RailTrack::release_changes);
	ClassDB::bind_method(D_METHOD("set_signal_flags", "id", "cleared", "owned"), &RailTrack::set_signal_flags);
	ClassDB::bind_method(D_METHOD("set_signal_link", "id", "owner", "destination"), &RailTrack::set_signal_link);
	ClassDB::bind_method(D_METHOD("approach_signals", "edge", "dir", "head_s", "range", "train"), &RailTrack::approach_signals);
	ClassDB::bind_method(D_METHOD("add_mask", "edges", "dirs"), &RailTrack::add_mask);
	ClassDB::bind_method(D_METHOD("set_gates", "signals"), &RailTrack::set_gates);
	ClassDB::bind_method(D_METHOD("trains_through", "mask", "stamp", "range"), &RailTrack::trains_through);
	ClassDB::bind_method(D_METHOD("routes_over", "mask"), &RailTrack::routes_over);
	ClassDB::bind_method(D_METHOD("first_approaching", "signal", "stamp", "range"), &RailTrack::first_approaching);
	ClassDB::bind_method(D_METHOD("reaches", "edge", "dir", "block", "stop_dir"), &RailTrack::reaches);
	ClassDB::bind_method(D_METHOD("way_kind", "edge", "dir", "block", "stop_dir", "detour"), &RailTrack::way_kind);
	ClassDB::bind_method(D_METHOD("set_places", "places"), &RailTrack::set_places);
	ClassDB::bind_method(D_METHOD("places_on_way", "edge", "dir", "block", "stop_dir"), &RailTrack::places_on_way);
	ClassDB::bind_method(D_METHOD("knows_edge", "edge"), &RailTrack::knows_edge);
	ClassDB::bind_method(D_METHOD("solve_counts"), &RailTrack::solve_counts);
	ClassDB::bind_method(D_METHOD("signal_stamp"), &RailTrack::signal_stamp);
	ClassDB::bind_method(D_METHOD("script_route_stamp", "signals"), &RailTrack::script_route_stamp);
	ClassDB::bind_method(D_METHOD("list_routed", "signals", "target"), &RailTrack::list_routed);
	ClassDB::bind_method(D_METHOD("stamp_and_list", "signals", "target"), &RailTrack::stamp_and_list);
	ClassDB::bind_method(D_METHOD("list_from_mirror", "signals", "target"), &RailTrack::list_from_mirror);
	ClassDB::bind_method(D_METHOD("list_active", "trains", "occupancy"), &RailTrack::list_active);
	ClassDB::bind_method(D_METHOD("list_active_sync", "trains", "occupancy"), &RailTrack::list_active_sync);
	ClassDB::bind_method(D_METHOD("lifecycle_scan", "trains", "scheduled", "attention"), &RailTrack::lifecycle_scan);
	ClassDB::bind_method(D_METHOD("rebuild_claims"), &RailTrack::rebuild_claims);
	ClassDB::bind_method(D_METHOD("set_sections", "names", "edge_sections", "automatic"), &RailTrack::set_sections);
	ClassDB::bind_method(D_METHOD("list_routes", "signals"), &RailTrack::list_routes);
	ClassDB::bind_method(D_METHOD("list_route", "signal"), &RailTrack::list_route);
	ClassDB::bind_method(D_METHOD("unlist_route", "signal"), &RailTrack::unlist_route);
	ClassDB::bind_method(D_METHOD("rebuild_index", "plain"), &RailTrack::rebuild_index);
	ClassDB::bind_method(D_METHOD("claim_conflict", "edge", "point"), &RailTrack::claim_conflict);
	ClassDB::bind_method(D_METHOD("conflicting", "edge", "point", "dir", "excluded"), &RailTrack::conflicting);
	ClassDB::bind_method(D_METHOD("single_line_directions"), &RailTrack::single_line_directions);
	ClassDB::bind_method(D_METHOD("export_index", "edges", "points", "directions", "sections", "section_directions"), &RailTrack::export_index);
	ClassDB::bind_method(D_METHOD("index_matches", "edges", "points", "sections", "section_directions", "listed"), &RailTrack::index_matches);
	ClassDB::bind_method(D_METHOD("sync_trains", "trains"), &RailTrack::sync_trains);
	ClassDB::bind_method(D_METHOD("move_train", "train", "path", "head_s"), &RailTrack::move_train);
	ClassDB::bind_method(D_METHOD("train_near_point", "train", "point"), &RailTrack::train_near_point);
	ClassDB::bind_method(D_METHOD("trains_near_point", "point"), &RailTrack::trains_near_point);
	ClassDB::bind_method(D_METHOD("set_arrivals", "rows", "offsets", "places", "adds", "frame"), &RailTrack::set_arrivals);
	ClassDB::bind_method(D_METHOD("arrivals", "target", "from"), &RailTrack::arrivals);
	ClassDB::bind_method(D_METHOD("platform_claims"), &RailTrack::platform_claims);
	ClassDB::bind_method(D_METHOD("is_red", "signal"), &RailTrack::is_red);
	ClassDB::bind_method(D_METHOD("distance_to_buffer", "edge", "dir", "head_s", "max"), &RailTrack::distance_to_buffer);
	ClassDB::bind_method(D_METHOD("next_signal", "edge", "dir", "head_s", "max"), &RailTrack::next_signal);
	ClassDB::bind_method(D_METHOD("last_distance"), &RailTrack::last_distance);
	ClassDB::bind_method(D_METHOD("last_signal"), &RailTrack::last_signal);
	ClassDB::bind_method(D_METHOD("distance_to_red", "edge", "dir", "head_s", "horizon"), &RailTrack::distance_to_red);
	ClassDB::bind_method(D_METHOD("distance_to_obstruction", "edge", "dir", "head_s", "horizon", "train"), &RailTrack::distance_to_obstruction);
	ClassDB::bind_method(D_METHOD("drive_scan", "edge", "dir", "head_s", "train", "speed", "max_speed", "service_decel", "signal_range"), &RailTrack::drive_scan);
	ClassDB::bind_method(D_METHOD("solve_stop", "block", "stop_dir", "stop_s"), &RailTrack::solve_stop);
	ClassDB::bind_method(D_METHOD("solved_entry", "solved", "edge", "dir"), &RailTrack::solved_entry);
	ClassDB::bind_method(D_METHOD("step_probe", "edge", "dir", "head_s", "distance", "train", "geographic"), &RailTrack::step_probe);
	ClassDB::bind_method(D_METHOD("occupancy_matches", "occupancy", "trains"), &RailTrack::occupancy_matches);
	ClassDB::bind_method(D_METHOD("claims_match", "directions"), &RailTrack::claims_match);
	ClassDB::bind_method(D_METHOD("signals_match", "signals"), &RailTrack::signals_match);
	ClassDB::bind_method(D_METHOD("drive_tail", "train", "dt", "reuse_slices", "decide_within", "stop", "call", "timetable", "signal_range", "distances"), &RailTrack::drive_tail);
	ClassDB::bind_method(D_METHOD("step_train", "train", "index", "dt", "moving", "protection", "geographic", "occupancy"), &RailTrack::step_train);
	ClassDB::bind_method(D_METHOD("edge_id", "edge"), &RailTrack::edge_id);
	ClassDB::bind_method(D_METHOD("point_id", "point"), &RailTrack::point_id);
	ClassDB::bind_method(D_METHOD("run_trains", "trains", "from", "dt", "reuse_slices", "decide_within", "signal_range", "distances", "protection", "geographic", "occupancy", "stats", "now", "dwell_status", "depots", "holds", "hold_status"), &RailTrack::run_trains);
}

// --- static hand-over --------------------------------------------------------

void RailTrack::set_edges(const PackedStringArray &p_ids, const PackedInt32Array &p_a, const PackedInt32Array &p_b, const PackedFloat64Array &p_lengths, const PackedFloat64Array &p_speeds, const PackedInt32Array &p_allowed, const PackedInt64Array &p_hashes) {
	edge_platform.clear();
	const int count = p_ids.size();
	edge_ids = p_ids;
	edge_keys.assign(count, Variant());
	for (int i = 0; i < count; i++) {
		edge_keys[i] = p_ids[i];
	}
	edge_index.clear();
	edge_a.assign(p_a.ptr(), p_a.ptr() + count);
	edge_b.assign(p_b.ptr(), p_b.ptr() + count);
	edge_length.assign(p_lengths.ptr(), p_lengths.ptr() + count);
	edge_speed.assign(p_speeds.ptr(), p_speeds.ptr() + count);
	edge_hash.assign(p_hashes.ptr(), p_hashes.ptr() + count);
	edge_allowed.resize(count);
	for (int i = 0; i < count; i++) {
		edge_allowed[i] = (int8_t)p_allowed[i];
		edge_index.insert(p_ids[i], i);
	}
	occupant.assign(count, -1);
	claims.assign(count, 0);
	claimed.clear();
	stops_indexed = false;
}

void RailTrack::set_limits(const PackedStringArray &p_ids, const PackedFloat64Array &p_speeds) {
	for (int i = 0; i < p_ids.size() && i < p_speeds.size(); i++) {
		const int32_t edge = edge_of(p_ids[i]);
		if (edge >= 0) {
			edge_speed[edge] = p_speeds[i];
		}
	}
}

void RailTrack::set_nodes(const PackedInt32Array &p_offsets, const PackedInt32Array &p_edges) {
	node_offsets.assign(p_offsets.ptr(), p_offsets.ptr() + p_offsets.size());
	node_edges.assign(p_edges.ptr(), p_edges.ptr() + p_edges.size());
	node_point.assign(node_offsets.empty() ? 0 : node_offsets.size() - 1, -1);
	stops_indexed = false;
}

void RailTrack::set_points(const PackedStringArray &p_ids, const PackedInt32Array &p_nodes, const PackedInt32Array &p_trunk, const PackedInt32Array &p_normal, const PackedInt32Array &p_reverse, const PackedFloat64Array &p_clearances, const Array &p_states) {
	points.clear();
	point_ids = p_ids;
	point_index.clear();
	points.resize(p_ids.size());
	for (int i = 0; i < p_ids.size(); i++) {
		points[i].trunk = p_trunk[i];
		points[i].normal = p_normal[i];
		points[i].reverse = p_reverse[i];
		points[i].node = p_nodes[i];
		points[i].clearance = p_clearances[i];
		points[i].standing = p_clearances[i];
		points[i].state = p_states[i];
		node_point[p_nodes[i]] = i;
		point_index.insert(p_ids[i], i);
	}
	stops_indexed = false;
}

// After set_points: how far a body on the trunk of each point keeps it (Berth.short_of).
void RailTrack::set_standing(const PackedFloat64Array &p_standing) {
	for (size_t i = 0; i < points.size() && (int64_t)i < p_standing.size(); i++) {
		points[i].standing = p_standing[i];
	}
}

void RailTrack::set_signals(const PackedStringArray &p_ids, const PackedInt32Array &p_edges, const PackedInt32Array &p_dirs, const PackedFloat64Array &p_s, const PackedInt64Array &p_hashes, const PackedInt32Array &p_order) {
	const int count = p_ids.size();
	signal_ids = p_ids;
	signal_keys.assign(count, Variant());
	signal_names.assign(count, Variant());
	for (int i = 0; i < count; i++) {
		// Only looked up (release_quiet): as a StringName, the same key with its
		// hash made once.
		signal_keys[i] = StringName(p_ids[i]);
		signal_names[i] = p_ids[i];
	}
	signal_index.clear();
	signal_edge.assign(p_edges.ptr(), p_edges.ptr() + count);
	signal_s.assign(p_s.ptr(), p_s.ptr() + count);
	signal_hash.assign(p_hashes.ptr(), p_hashes.ptr() + count);
	signal_dir.resize(count);
	for (int i = 0; i < count; i++) {
		signal_dir[i] = (int8_t)p_dirs[i];
		signal_index.insert(p_ids[i], i);
	}
	signal_cleared.assign(count, 0);
	signal_owned.assign(count, 0);
	signal_owner.assign(count, String());
	signal_destination.assign(count, -1);
	signal_cancel.assign(count, 0);
	signal_route.assign(count, std::vector<RouteEntry>());
	routed.clear();
	routed_slot.assign(count, -1);
	// Signals on each (edge, dir), keeping the order the script lists them in.
	const size_t slots = edge_a.size() * 2;
	on_offsets.assign(slots + 1, 0);
	for (int i = 0; i < p_order.size(); i++) {
		const int32_t sig = p_order[i];
		on_offsets[on_key(signal_edge[sig], signal_dir[sig]) + 1]++;
	}
	for (size_t i = 0; i < slots; i++) {
		on_offsets[i + 1] += on_offsets[i];
	}
	on_signals.assign(p_order.size(), -1);
	std::vector<int32_t> fill(on_offsets.begin(), on_offsets.end() - 1);
	for (int i = 0; i < p_order.size(); i++) {
		const int32_t sig = p_order[i];
		on_signals[fill[on_key(signal_edge[sig], signal_dir[sig])]++] = sig;
	}
}

// --- helpers -----------------------------------------------------------------

int32_t RailTrack::edge_of(const String &p_edge) const {
	const int32_t *found = edge_index.getptr(p_edge);
	return found ? *found : -1;
}

inline bool RailTrack::point_reversed(int32_t p_point) const {
	const Dictionary &state = points[p_point].state;
	return (bool)state[keys().reversed];
}

// TrackGraph.next: the edge after `p_edge` in `p_dir`, following the points.
inline bool RailTrack::next(int32_t p_edge, int32_t p_dir, Step &r_step) const {
	const int32_t node = p_dir > 0 ? edge_b[p_edge] : edge_a[p_edge];
	int32_t out = -1;
	bool against = false;
	const int32_t point = node_point[node];
	if (point >= 0) {
		const Point &sw = points[point];
		const bool reversed = point_reversed(point);
		if (p_edge == sw.trunk) {
			out = reversed ? sw.reverse : sw.normal;
		} else {
			out = sw.trunk;
			against = (p_edge == sw.normal && reversed) || (p_edge == sw.reverse && !reversed);
		}
	} else {
		for (int32_t i = node_offsets[node]; i < node_offsets[node + 1]; i++) {
			if (node_edges[i] != p_edge) {
				out = node_edges[i];
				break;
			}
		}
	}
	if (out < 0) {
		return false;
	}
	const int32_t travel = edge_a[out] == node ? 1 : -1;
	if (edge_allowed[out] != 0 && edge_allowed[out] != travel) {
		return false;
	}
	r_step.edge = out;
	r_step.dir = travel;
	r_step.against = against;
	return true;
}

// RailWorld.is_red.
bool RailTrack::red(int32_t p_signal) const {
	const std::vector<RouteEntry> &route = signal_route[p_signal];
	if (!signal_cleared[p_signal] || route.empty() || signal_owned[p_signal]) {
		return true;
	}
	for (const RouteEntry &entry : route) {
		if (entry.edge >= 0 && occupant[entry.edge] >= 0) {
			return true;
		}
		if (entry.point >= 0 && point_reversed(entry.point) != entry.reversed) {
			return true;
		}
	}
	return false;
}

// --- dynamic state -----------------------------------------------------------

void RailTrack::store_signal(int32_t p_signal, bool p_cleared, bool p_owned, bool p_cancel, const Array &p_route) {
	signal_cleared[p_signal] = p_cleared;
	signal_owned[p_signal] = p_owned;
	signal_cancel[p_signal] = p_cancel;
	std::vector<RouteEntry> &route = signal_route[p_signal];
	route.clear();
	const Keys &k = keys();
	for (int i = 0; i < p_route.size(); i++) {
		const Dictionary entry = p_route[i];
		RouteEntry stored;
		stored.edge = edge_of(String(entry.get(k.edge, k.empty)));
		stored.dir = (int8_t)(int)entry.get(k.dir, 0);
		const String point = entry.get(k.point, k.empty);
		const int32_t *found = point.is_empty() ? nullptr : point_index.getptr(point);
		stored.point = found ? *found : -1;
		stored.reversed = (bool)entry.get(k.reversed, false);
		route.push_back(stored);
	}
	const int32_t slot = routed_slot[p_signal];
	if (!route.empty() && slot < 0) {
		routed_slot[p_signal] = (int32_t)routed.size();
		routed.push_back(p_signal);
	} else if (route.empty() && slot >= 0) {
		const int32_t moved = routed.back();
		routed[slot] = moved;
		routed_slot[moved] = slot;
		routed.pop_back();
		routed_slot[p_signal] = -1;
	}
}

void RailTrack::sync_signals(const Dictionary &p_signals) {
	for (int32_t sig : routed) {
		signal_route[sig].clear();
		routed_slot[sig] = -1;
	}
	routed.clear();
	std::fill(signal_cleared.begin(), signal_cleared.end(), (uint8_t)0);
	std::fill(signal_owned.begin(), signal_owned.end(), (uint8_t)0);
	std::fill(signal_owner.begin(), signal_owner.end(), String());
	std::fill(signal_destination.begin(), signal_destination.end(), -1);
	std::fill(signal_cancel.begin(), signal_cancel.end(), (uint8_t)0);
	const Keys &k = keys();
	const Array values = p_signals.values();
	for (int i = 0; i < values.size(); i++) {
		const Dictionary sig = values[i];
		const String sig_id = sig.get(k.id, k.empty);
		const int32_t *found = signal_index.getptr(sig_id);
		if (!found) {
			continue;
		}
		const String owner = sig.get(k.owner, k.empty);
		store_signal(*found, (bool)sig.get(k.cleared, false), !owner.is_empty(), (bool)sig.get(k.cancel, false), sig.get(k.route, Array()));
		signal_owner[*found] = owner;
		const String destination = sig.get(k.destination, k.empty);
		const int32_t *leads = signal_index.getptr(destination);
		signal_destination[*found] = leads ? *leads : -1;
	}
}

void RailTrack::set_signal(const String &p_id, bool p_cleared, bool p_owned, bool p_cancel, const Array &p_route) {
	const int32_t *found = signal_index.getptr(p_id);
	if (found) {
		store_signal(*found, p_cleared, p_owned, p_cancel, p_route);
	}
}

PackedInt32Array RailTrack::release_candidates() const {
	PackedInt32Array result;
	for (int32_t sig : listed) {
		if (signal_route[sig].empty() || signal_owned[sig] || signal_cancel[sig]) {
			result.push_back(sig);
		}
	}
	return result;
}

// Whether RailWorld._release_routes' loop leaves `p_signal` exactly as it is,
// read from the script's own dictionaries: a locked route with no owner and no
// pending cancellation (passed over), or an owned route none of whose entries
// becomes seen (the owner on an entry not yet seen), gives up its point (seen,
// the owner clear of it: RailWorld._train_near_switch, from the mirror as the
// script asks it) or is released (seen and no train on it), and that is not
// released as a whole (every entry seen without a point and the owner off the
// entrance road). False for anything else, or anything this cannot read.
// Read as the loop reads: an entry's point only once it is seen (the loop and
// its all() test stop at `r.seen` before `r.switch`), and the owner's train only
// for a seen entry with a point (_train_near_switch(trains[sig.owner], ...)).
bool RailTrack::release_quiet(int32_t p_signal, const Dictionary &p_signals, const Dictionary &p_occupancy) const {
	const Keys &k = keys();
	const Variant sig_value = p_signals.get(signal_keys[p_signal], k.nil);
	if (sig_value.get_type() != Variant::DICTIONARY) {
		return false;
	}
	const Dictionary sig = sig_value;
	const Variant route_value = sig.get(k.route, k.nil);
	const Variant owner_value = sig.get(k.owner, k.nil);
	const Variant cancel_value = sig.get(k.cancel, k.nil);
	if (route_value.get_type() != Variant::ARRAY || !text_variant(owner_value) || cancel_value.get_type() != Variant::BOOL) {
		return false;
	}
	const Array route = route_value;
	if (route.is_empty()) {
		return false; // unlisted
	}
	const String owner = owner_value;
	if (owner.is_empty()) {
		return !(bool)cancel_value; // a pending cancellation asks for the approach
	}
	const int32_t *train = nullptr;
	bool train_read = false;
	bool all_clear = true;
	const int64_t count = route.size();
	for (int64_t n = 0; n < count; n++) {
		const Variant &entry_value = route[n];
		if (entry_value.get_type() != Variant::DICTIONARY) {
			return false;
		}
		const Dictionary entry = entry_value;
		const Variant edge = entry.get(k.edge, k.nil);
		const Variant seen = entry.get(k.seen, k.nil);
		if (!text_variant(edge) || seen.get_type() != Variant::BOOL) {
			return false;
		}
		const Variant holder = p_occupancy.get(edge, k.nil);
		if (holder.get_type() != Variant::NIL && !text_variant(holder)) {
			return false;
		}
		if (!(bool)seen) {
			if (holder.get_type() != Variant::NIL && String(holder) == owner) {
				return false; // seen now
			}
			all_clear = false; // kept, unseen
			continue;
		}
		const Variant point = entry.get(k.point, k.nil);
		if (!text_variant(point)) {
			return false;
		}
		const String point_id = point;
		if (!point_id.is_empty()) {
			if (!train_read) {
				train = train_index.getptr(owner);
				train_read = true;
			}
			if (!train) {
				return false;
			}
			const int32_t *found = point_index.getptr(point_id);
			if (!found || !near_point(*train, *found)) {
				return false; // the point is released
			}
			all_clear = false;
		}
		if (holder.get_type() == Variant::NIL) {
			return false; // seen and clear: released
		}
	}
	if (all_clear) {
		const Variant entrance = sig.get(k.edge, k.nil);
		if (!text_variant(entrance)) {
			return false;
		}
		const Variant holder = p_occupancy.get(entrance, k.nil);
		if (!text_variant(holder) || String(holder) != owner) {
			return false; // released as a whole
		}
	}
	return true;
}

PackedInt32Array RailTrack::release_changes(const Dictionary &p_signals, const Dictionary &p_occupancy) const {
	PackedInt32Array result;
	for (int32_t sig : listed) {
		if ((signal_route[sig].empty() || signal_owned[sig] || signal_cancel[sig]) && !release_quiet(sig, p_signals, p_occupancy)) {
			result.push_back(sig);
		}
	}
	return result;
}

void RailTrack::set_signal_link(const String &p_id, const String &p_owner, const String &p_destination) {
	const int32_t *found = signal_index.getptr(p_id);
	if (found) {
		signal_owner[*found] = p_owner;
		const int32_t *destination = signal_index.getptr(p_destination);
		signal_destination[*found] = destination ? *destination : -1;
	}
}

int RailTrack::add_mask(const PackedStringArray &p_edges, const PackedInt32Array &p_dirs) {
	std::vector<uint8_t> mask(edge_a.size() * 2, 0);
	for (int i = 0; i < p_edges.size() && i < p_dirs.size(); i++) {
		const int32_t edge = edge_of(p_edges[i]);
		if (edge < 0) {
			continue;
		}
		// 0: both ways.
		if (p_dirs[i] >= 0) {
			mask[edge * 2 + 1] = 1;
		}
		if (p_dirs[i] <= 0) {
			mask[edge * 2] = 1;
		}
	}
	masks.push_back(std::move(mask));
	return (int)masks.size() - 1;
}

void RailTrack::set_gates(const PackedStringArray &p_signals) {
	gate_signals.clear();
	for (int i = 0; i < p_signals.size(); i++) {
		const int32_t *found = signal_index.getptr(p_signals[i]);
		if (found) {
			gate_signals.push_back(*found);
		}
	}
	ways_stamp = -1;
}

// What DispatchPlanner._committed_routes may give each train, or more: the routes
// of its approach chain, the routes it owns, and (for every train) the routes set
// from junction gates, of which hardly ever one is set.
void RailTrack::collect_ways(double p_range) {
	const size_t count = train_path.size();
	train_ways.resize(count);
	train_chain.resize(count);
	const auto add_route = [this](std::vector<int32_t> &r_way, int32_t p_signal) {
		for (const RouteEntry &entry : signal_route[p_signal]) {
			if (entry.edge >= 0) {
				r_way.push_back(entry.edge * 2 + (entry.dir > 0 ? 1 : 0));
			}
		}
	};
	std::vector<const String *> ids(count, nullptr);
	for (const KeyValue<String, int32_t> &entry : train_index) {
		if (entry.value >= 0 && (size_t)entry.value < count) {
			ids[entry.value] = &entry.key;
		}
	}
	for (size_t i = 0; i < count; i++) {
		std::vector<int32_t> &way = train_ways[i];
		way.clear();
		train_chain[i].clear();
		for (size_t j = 0; j < train_path[i].size(); j++) {
			way.push_back(train_path[i][j] * 2 + (train_dirs[i][j] > 0 ? 1 : 0));
		}
		if (train_path[i].empty() || ids[i] == nullptr) {
			continue;
		}
		const PackedFloat64Array chain = approach_signals(edge_ids[train_path[i][0]], train_dirs[i][0], train_head[i], p_range, *ids[i]);
		for (int64_t n = 0; n < chain.size(); n += 2) {
			train_chain[i].push_back((int32_t)chain[n]);
			add_route(way, (int32_t)chain[n]);
		}
	}
	for (int32_t signal : routed) {
		if (signal_owner[signal].is_empty()) {
			continue;
		}
		const int32_t *owner = train_index.getptr(signal_owner[signal]);
		if (owner && *owner >= 0 && (size_t)*owner < count) {
			add_route(train_ways[*owner], signal);
		}
	}
	gate_ways.clear();
	for (int32_t signal : gate_signals) {
		add_route(gate_ways, signal);
	}
}

PackedInt32Array RailTrack::trains_through(int p_mask, int64_t p_stamp, double p_range) {
	PackedInt32Array result;
	if (p_mask < 0 || (size_t)p_mask >= masks.size()) {
		return result;
	}
	if (p_stamp != ways_stamp || train_ways.size() != train_path.size()) {
		collect_ways(p_range);
		ways_stamp = p_stamp;
	}
	const std::vector<uint8_t> &mask = masks[p_mask];
	bool everyone = false;
	for (int32_t state : gate_ways) {
		if (mask[state]) {
			everyone = true;
			break;
		}
	}
	for (size_t i = 0; i < train_ways.size(); i++) {
		bool through = everyone;
		for (size_t n = 0; !through && n < train_ways[i].size(); n++) {
			through = mask[train_ways[i][n]] != 0;
		}
		if (through) {
			result.push_back((int32_t)i);
		}
	}
	return result;
}

PackedInt32Array RailTrack::routes_over(int p_mask) const {
	PackedInt32Array result;
	if (p_mask < 0 || (size_t)p_mask >= masks.size()) {
		return result;
	}
	const std::vector<uint8_t> &mask = masks[p_mask];
	for (int32_t signal : listed) {
		for (const RouteEntry &entry : signal_route[signal]) {
			if (entry.edge >= 0 && mask[entry.edge * 2 + (entry.dir > 0 ? 1 : 0)]) {
				result.push_back(signal);
				result.push_back(entry.edge);
			}
		}
	}
	return result;
}

int RailTrack::first_approaching(int p_signal, int64_t p_stamp, double p_range) {
	if (p_stamp != ways_stamp || train_ways.size() != train_path.size()) {
		collect_ways(p_range);
		ways_stamp = p_stamp;
	}
	for (size_t i = 0; i < train_chain.size(); i++) {
		for (int32_t signal : train_chain[i]) {
			if (signal == p_signal) {
				return (int)i;
			}
		}
	}
	return -1;
}

bool RailTrack::knows_edge(const String &p_edge) const {
	return edge_of(p_edge) >= 0;
}

bool RailTrack::reaches(const String &p_edge, int p_dir, const String &p_block, int p_stop_dir) const {
	const int32_t edge = edge_of(p_edge);
	const int32_t block = edge_of(p_block);
	if (edge < 0 || block < 0) {
		return false;
	}
	std::lock_guard<std::mutex> lock(stop_mutex);
	if (!stops_indexed) {
		index_stops();
	}
	const int32_t target = block * 2 + (p_stop_dir > 0 ? 1 : 0);
	auto found = reaching.find(target);
	if (found == reaching.end()) {
		std::vector<bool> from(edge_a.size() * 2, false);
		std::vector<int32_t> open;
		from[target] = true;
		open.push_back(target);
		while (!open.empty()) {
			const int32_t state = open.back();
			open.pop_back();
			for (int32_t n = incoming_offsets[state]; n < incoming_offsets[state + 1]; n++) {
				if (!from[incoming_from[n]]) {
					from[incoming_from[n]] = true;
					open.push_back(incoming_from[n]);
				}
			}
		}
		found = reaching.emplace(target, std::move(from)).first;
	}
	return found->second[edge * 2 + (p_dir > 0 ? 1 : 0)];
}

// How a state reaches a stop's block: 0 not at all, 1 by a way that is its own, 2 only by
// one more than `p_detour` metres longer than the track between the two places, turning
// round allowed (sim/route_distances.gd, WAY_ROUND). Both ways are measured between the
// nodes, so it does not matter where on the block the stop is.
int RailTrack::way_kind(const String &p_edge, int p_dir, const String &p_block, int p_stop_dir, double p_detour) const {
	const int32_t edge = edge_of(p_edge);
	const int32_t block = edge_of(p_block);
	if (edge < 0 || block < 0) {
		return 0;
	}
	std::lock_guard<std::mutex> lock(stop_mutex);
	if (!stops_indexed) {
		index_stops();
	}
	if (p_detour != kinds_detour) {
		kinds.clear();
		kinds_detour = p_detour;
	}
	const int32_t target = block * 2 + (p_stop_dir > 0 ? 1 : 0);
	auto found = kinds.find(target);
	if (found == kinds.end()) {
		typedef std::pair<double, int32_t> Entry;
		std::priority_queue<Entry, std::vector<Entry>, std::greater<Entry>> heap;
		const size_t states = edge_a.size() * 2;
		std::vector<double> way(states, INF);
		way[target] = 0.0;
		heap.push(Entry(0.0, target));
		while (!heap.empty()) {
			const Entry best = heap.top();
			heap.pop();
			if (best.first > way[best.second]) {
				continue;
			}
			for (int32_t n = incoming_offsets[best.second]; n < incoming_offsets[best.second + 1]; n++) {
				const double candidate = best.first + incoming_length[n];
				if (candidate < way[incoming_from[n]]) {
					way[incoming_from[n]] = candidate;
					heap.push(Entry(candidate, incoming_from[n]));
				}
			}
		}
		// The track between the places: every rail either way, turning anywhere.
		std::vector<double> track(node_point.size(), INF);
		track[edge_a[block]] = 0.0;
		track[edge_b[block]] = 0.0;
		heap.push(Entry(0.0, edge_a[block]));
		heap.push(Entry(0.0, edge_b[block]));
		while (!heap.empty()) {
			const Entry best = heap.top();
			heap.pop();
			if (best.first > track[best.second]) {
				continue;
			}
			for (int32_t n = node_offsets[best.second]; n < node_offsets[best.second + 1]; n++) {
				const int32_t rail = node_edges[n];
				const int32_t other = edge_a[rail] == best.second ? edge_b[rail] : edge_a[rail];
				const double candidate = best.first + edge_length[rail];
				if (candidate < track[other]) {
					track[other] = candidate;
					heap.push(Entry(candidate, other));
				}
			}
		}
		std::vector<uint8_t> kind(states, 0);
		for (size_t state = 0; state < states; state++) {
			if (way[state] < INF) {
				const int32_t rail = (int32_t)(state / 2);
				const double near = track[state % 2 ? edge_a[rail] : edge_b[rail]];
				kind[state] = way[state] > near + p_detour ? 2 : 1;
			}
		}
		found = kinds.emplace(target, std::move(kind)).first;
	}
	return found->second[edge * 2 + (p_dir > 0 ? 1 : 0)];
}

// A number for every edge that is a place on a train's way (a station's road, a single
// line), -1 for the rest: DispatchPlanner's numbering.
void RailTrack::set_places(const PackedInt32Array &p_places) {
	edge_place.assign(p_places.ptr(), p_places.ptr() + p_places.size());
}

// The places on the shortest way from an edge run in a direction (it is the first) to a
// stop's block, in order, each once for as long as the way stays on it: place * 2, + 1 where
// the edge is run upwards. Empty when there is no way.
PackedInt32Array RailTrack::places_on_way(const String &p_edge, int p_dir, const String &p_block, int p_stop_dir) const {
	PackedInt32Array result;
	const int32_t edge = edge_of(p_edge);
	const int32_t block = edge_of(p_block);
	if (edge < 0 || block < 0 || edge_place.size() != edge_a.size()) {
		return result;
	}
	const PackedFloat64Array solved = solve_stop(p_block, p_stop_dir, entry_s(block, p_stop_dir));
	const double *way = solved.ptr();
	const int32_t target = block * 2 + (p_stop_dir > 0 ? 1 : 0);
	int32_t state = edge * 2 + (p_dir > 0 ? 1 : 0);
	if (way[state] == INF) {
		return result;
	}
	int32_t last = -1;
	for (size_t i = 0; i < edge_a.size() * 2; i++) {
		const int32_t place = edge_place[state / 2];
		if (place >= 0 && place * 2 + state % 2 != last) {
			last = place * 2 + state % 2;
			result.push_back(last);
		}
		if (state == target) {
			break;
		}
		int32_t best = -1;
		for (int32_t n = outgoing_offsets[state]; n < outgoing_offsets[state + 1]; n++) {
			if (best < 0 || way[outgoing_to[n]] < way[best]) {
				best = outgoing_to[n];
			}
		}
		if (best < 0 || way[best] == INF) {
			break;
		}
		state = best;
	}
	return result;
}

PackedInt64Array RailTrack::solve_counts() const {
	PackedInt64Array result;
	result.push_back(solves_asked);
	result.push_back(solves_made);
	return result;
}

PackedFloat64Array RailTrack::approach_signals(const String &p_edge, int p_dir, double p_head_s, double p_range, const String &p_train) const {
	PackedFloat64Array result;
	const int32_t edge = edge_of(p_edge);
	if (edge < 0) {
		return result;
	}
	double distance = 0.0;
	int32_t next = walk_signal(edge, p_dir, p_head_s, p_range, distance);
	int32_t seen[64];
	int count = 0;
	for (int i = 0; i < 64; i++) {
		if (next < 0) {
			break;
		}
		bool repeated = false;
		for (int n = 0; n < count; n++) {
			if (seen[n] == next) {
				repeated = true;
				break;
			}
		}
		if (repeated) {
			break;
		}
		seen[count++] = next;
		const String &owner = signal_owner[next];
		if (!owner.is_empty() && owner != p_train) {
			break;
		}
		result.push_back(next);
		result.push_back(distance);
		if (!signal_automatic[next]) {
			break;
		}
		const std::vector<RouteEntry> &route = signal_route[next];
		if (!signal_cleared[next] || route.empty() || !owner.is_empty()) {
			break;
		}
		bool blocked = false;
		for (const RouteEntry &entry : route) {
			if ((entry.edge >= 0 && occupant[entry.edge] >= 0) || (entry.point >= 0 && point_reversed(entry.point) != entry.reversed)) {
				blocked = true;
				break;
			}
		}
		if (blocked) {
			break;
		}
		const int32_t destination = signal_destination[next];
		if (destination < 0) {
			break;
		}
		// Signals sit before edge ends. Include that remaining distance too.
		const int32_t sig_edge = signal_edge[next];
		const int32_t sig_dir = signal_dir[next];
		double onward = distance + absf(exit_s(sig_edge, sig_dir) - signal_s[next]);
		if (signal_edge[destination] == sig_edge) {
			onward = distance + (signal_s[destination] - signal_s[next]) * sig_dir;
		} else {
			for (const RouteEntry &entry : route) {
				if (entry.edge < 0) {
					continue;
				}
				const bool last = entry.edge == signal_edge[destination];
				onward += absf((last ? signal_s[destination] : exit_s(entry.edge, entry.dir)) - entry_s(entry.edge, entry.dir));
				if (last) {
					break;
				}
			}
		}
		if (onward <= distance) {
			break;
		}
		next = destination;
		distance = onward;
	}
	return result;
}

void RailTrack::set_signal_flags(const String &p_id, bool p_cleared, bool p_owned) {
	const int32_t *found = signal_index.getptr(p_id);
	if (found) {
		signal_cleared[*found] = p_cleared;
		signal_owned[*found] = p_owned;
	}
}

// The script's fingerprint of every locked route (RailWorld._route_stamp) plus
// its cleared and owned flags, computed from the mirror. RailWorld compares it
// with the same sum over the script signals at the start of every step.
int64_t RailTrack::signal_stamp() const {
	uint64_t total = 0;
	for (int32_t sig : routed) {
		const std::vector<RouteEntry> &route = signal_route[sig];
		const int64_t last = route.back().edge >= 0 ? edge_hash[route.back().edge] : 0;
		const int64_t stamp = (signal_hash[sig] ^ ((int64_t)route.size() * 7919)) + last * 31 + ((int64_t)route[0].dir + 2) * 131;
		total += (uint64_t)stamp;
		if (signal_cleared[sig]) {
			total += 5308455;
		}
		if (signal_owned[sig]) {
			total += 39083849;
		}
		if (signal_cancel[sig]) {
			total += 7481;
		}
	}
	return (int64_t)total;
}

// The loop at the top of RailWorld.step, the same integers: for every signal with
// a route, (str(id).hash() ^ (size * 7919)) + str(last edge).hash() * 31 +
// (int(first dir) + 2) * 131, and its cleared/owned/cancel terms. Read from the
// script's dictionaries, not the mirror, so a route changed behind the world's
// back is still seen. Wrapping 64-bit sums, as GDScript's int.
// Read without copying: each signal through the array's own Variant, and its
// route as a Variant (an Array is "true" when it is not empty). Copying every
// dictionary and route into godot-cpp objects cost about 450 us a call.
PackedInt64Array RailTrack::script_route_stamp(const Dictionary &p_signals) const {
	const Keys &k = keys();
	uint64_t route_total = 0;
	uint64_t flag_total = 0;
	int64_t routed_count = 0;
	const Array values = p_signals.values();
	const int64_t n = values.size();
	for (int64_t i = 0; i < n; i++) {
		const Variant &sig = values[i];
		const Variant route_value = sig.get(k.route);
		if (!route_value.booleanize()) {
			continue;
		}
		const Array route = route_value;
		routed_count++;
		const Variant &first = route[0];
		const Variant &last = route[route.size() - 1];
		const uint64_t id_hash = (uint64_t)String(sig.get(k.id)).hash();
		const uint64_t last_hash = (uint64_t)String(last.get(k.edge)).hash();
		const int64_t dir = (int64_t)first.get(k.dir);
		route_total += (id_hash ^ ((uint64_t)route.size() * 7919u)) + last_hash * 31u + (uint64_t)(dir + 2) * 131u;
		if (sig.get(k.cleared).booleanize()) {
			flag_total += 5308455;
		}
		if (sig.get(k.owner).booleanize()) {
			flag_total += 39083849;
		}
		if (sig.get(k.cancel).booleanize()) {
			flag_total += 7481;
		}
	}
	PackedInt64Array result;
	result.append((int64_t)route_total);
	result.append(routed_count);
	result.append((int64_t)flag_total);
	return result;
}

void RailTrack::list_routed(const Dictionary &p_signals, Dictionary p_target) const {
	const Keys &k = keys();
	p_target.clear();
	const Array values = p_signals.values();
	const int64_t n = values.size();
	for (int64_t i = 0; i < n; i++) {
		const Variant &sig = values[i];
		if (sig.get(k.route).booleanize()) {
			p_target[sig.get(k.id)] = sig;
		}
	}
}

// script_route_stamp's sums over the same signals in the same order, and
// list_routed's listing made as it goes: the target is cleared first, then given
// each signal with a route, in order. Neither reads what the other writes.
PackedInt64Array RailTrack::stamp_and_list(const Dictionary &p_signals, Dictionary p_target) const {
	return stamp_values(p_signals.values(), p_target);
}

// stamp_and_list's list, for a step that lists the routes again after its own writes. While
// every signal written since the last copy was copied here too (RailWorld.trust_signal_writes)
// the sums are the mirror's (signal_stamp) and the list is its routed signals in the signals'
// order, so no signal is read: reading the 1,400 with a route took 3 ms in one step in seven
// at the evening's peak (27 Dec 2026). `listed` is the script's list as it stands
// (list_routes, list_route, unlist_route): if that is this list already, as when a route only
// grew shorter, nothing is written.
int64_t RailTrack::list_from_mirror(const Dictionary &p_signals, Dictionary p_target) {
	std::vector<int32_t> order(routed);
	std::sort(order.begin(), order.end());
	if (order != listed || p_target.size() != (int64_t)order.size()) {
		p_target.clear();
		for (const int32_t sig : listed) {
			is_listed[sig] = 0;
		}
		for (const int32_t sig : order) {
			is_listed[sig] = 1;
			p_target[signal_names[sig]] = p_signals.get(signal_keys[sig], Variant());
		}
		listed.swap(order);
	}
	return signal_stamp();
}

PackedInt64Array RailTrack::stamp_values(const Array &values, Dictionary p_target) const {
	const Keys &k = keys();
	p_target.clear();
	uint64_t route_total = 0;
	uint64_t flag_total = 0;
	int64_t routed_count = 0;
	const int64_t n = values.size();
	for (int64_t i = 0; i < n; i++) {
		const Variant &sig = values[i];
		const Variant route_value = sig.get(k.route);
		if (!route_value.booleanize()) {
			continue;
		}
		const Array route = route_value;
		routed_count++;
		const Variant &first = route[0];
		const Variant &last = route[route.size() - 1];
		const Variant id = sig.get(k.id);
		const uint64_t id_hash = (uint64_t)String(id).hash();
		const uint64_t last_hash = (uint64_t)String(last.get(k.edge)).hash();
		const int64_t dir = (int64_t)first.get(k.dir);
		route_total += (id_hash ^ ((uint64_t)route.size() * 7919u)) + last_hash * 31u + (uint64_t)(dir + 2) * 131u;
		if (sig.get(k.cleared).booleanize()) {
			flag_total += 5308455;
		}
		if (sig.get(k.owner).booleanize()) {
			flag_total += 39083849;
		}
		if (sig.get(k.cancel).booleanize()) {
			flag_total += 7481;
		}
		p_target[id] = sig;
	}
	PackedInt64Array result;
	result.append((int64_t)route_total);
	result.append(routed_count);
	result.append((int64_t)flag_total);
	return result;
}

// The loop at the top of RailWorld.step: every train whose lifecycle is not
// "active" is passed over; the others are listed in order, and every edge of
// their paths is given the train's id in `p_occupancy`, in the same order (an
// edge already there keeps its place and takes the later train's id).
Array RailTrack::list_active(const Dictionary &p_trains, Dictionary p_occupancy) const {
	const Keys &k = keys();
	Array active;
	const Array values = p_trains.values();
	const int64_t n = values.size();
	for (int64_t i = 0; i < n; i++) {
		// Read through named(): a value that is no object, or no valid one, is
		// passed over as before (its lifecycle is not "active").
		const Variant &value = values[i];
		if (value.get_type() != Variant::OBJECT) {
			continue;
		}
		if (named(value, k.lifecycle) != k.active) {
			continue;
		}
		active.push_back(value);
		const Array path = named(value, k.path);
		const Variant id = named(value, k.train_id);
		const int64_t segments = path.size();
		for (int64_t j = 0; j < segments; j++) {
			const Variant &segment = path[j];
			p_occupancy[segment.get(k.edge)] = id;
		}
	}
	return active;
}

// list_active, and sync_trains of the list it makes, in the same pass: each
// listed train's id and path read once for both, its head_s and length as
// sync_trains reads them, its edges taken in the list's order. The mirror ends
// as sync_trains(list) leaves it.
Array RailTrack::list_active_sync(const Dictionary &p_trains, Dictionary p_occupancy) {
	const Keys &k = keys();
	Array active;
	std::fill(occupant.begin(), occupant.end(), -1);
	train_index.clear();
	train_head.clear();
	train_length.clear();
	int count = 0;
	const Array values = p_trains.values();
	const int64_t n = values.size();
	for (int64_t i = 0; i < n; i++) {
		// Read through named(), as list_active.
		const Variant &value = values[i];
		if (value.get_type() != Variant::OBJECT) {
			continue;
		}
		if (named(value, k.lifecycle) != k.active) {
			continue;
		}
		active.push_back(value);
		const Array path = named(value, k.path);
		const Variant id = named(value, k.train_id);
		if (train_path.size() <= (size_t)count) {
			train_path.resize(count + 1);
			train_dirs.resize(count + 1);
		}
		std::vector<int32_t> &edges = train_path[count];
		std::vector<int8_t> &dirs = train_dirs[count];
		edges.clear();
		dirs.clear();
		train_index.insert(String(id), count);
		const int64_t segments = path.size();
		for (int64_t j = 0; j < segments; j++) {
			const Variant &segment = path[j];
			const Variant edge_value = segment.get(k.edge);
			p_occupancy[edge_value] = id;
			// convert_path.
			const int32_t edge = edge_of(String(edge_value));
			if (edge >= 0) {
				edges.push_back(edge);
				dirs.push_back((int8_t)(int)segment.get(k.dir));
			}
		}
		train_head.push_back((double)named(value, k.head_s));
		train_length.push_back((double)named(value, k.length));
		for (int32_t edge : edges) {
			occupant[edge] = count;
		}
		count++;
	}
	train_path.resize(count);
	train_dirs.resize(count);
	return active;
}

// ServiceLifecycle.update's walk over the trains, read only: every scheduled
// train, in order, into `p_scheduled` (the walk appends them, and nothing it
// does to another train changes a lifecycle), and into `p_attention`, in order,
// every active train the walk might change: its service complete (retire looks
// further) or its depot phase "stabled" (offstage storage). For any other active
// train retire() is false at `not t.service_complete` (cleared() and has_exit()
// only read) and the stabled test fails; any other lifecycle is passed over.
// False, both lists emptied, for a value that is not an object or a phase that
// is not text (the script walks them all).
bool RailTrack::lifecycle_scan(const Dictionary &p_trains, Array p_scheduled, Array p_attention) const {
	const Keys &k = keys();
	const Array values = p_trains.values();
	const int64_t n = values.size();
	for (int64_t i = 0; i < n; i++) {
		const Variant &value = values[i];
		// Read through named(): no valid object, or one without a lifecycle, is
		// what a null object or a lifecycle that is not text was before.
		bool valid = false;
		const Variant lifecycle = value.get_type() == Variant::OBJECT ? named(value, k.lifecycle, &valid) : Variant();
		if (!valid || lifecycle.get_type() != Variant::STRING) {
			p_scheduled.clear();
			p_attention.clear();
			return false;
		}
		if (lifecycle == k.scheduled) {
			p_scheduled.push_back(value);
			continue;
		}
		if (lifecycle != k.active) {
			continue;
		}
		if ((bool)named(value, k.service_complete)) {
			p_attention.push_back(value);
			continue;
		}
		const Variant depot = named(value, k.depot);
		const Variant phase = depot.get_type() == Variant::DICTIONARY ? Dictionary(depot).get(k.phase, k.empty) : Variant();
		if (phase.get_type() != Variant::STRING && phase.get_type() != Variant::STRING_NAME) {
			p_scheduled.clear();
			p_attention.clear();
			return false;
		}
		if (String(phase) == k.stabled) {
			p_attention.push_back(value);
		}
	}
	return true;
}

void RailTrack::set_sections(const PackedStringArray &p_names, const PackedInt32Array &p_edge_sections, const PackedInt32Array &p_automatic) {
	section_names = p_names;
	edge_section.assign(p_edge_sections.ptr(), p_edge_sections.ptr() + p_edge_sections.size());
	signal_automatic.assign(signal_edge.size(), 0);
	for (int i = 0; i < p_automatic.size(); i++) {
		signal_automatic[p_automatic[i]] = 1;
	}
	listed.clear();
	is_listed.assign(signal_edge.size(), 0);
	edge_claim.assign(edge_a.size(), -1);
	point_claim.assign(points.size(), -1);
	point_claimed.clear();
	section_dir.assign(p_names.size(), 0);
	section_order.clear();
	section_claims.assign(p_names.size() * 2, std::vector<int32_t>());
}

void RailTrack::list_routes(const PackedStringArray &p_signals) {
	for (int32_t sig : listed) {
		is_listed[sig] = 0;
	}
	listed.clear();
	for (int i = 0; i < p_signals.size(); i++) {
		const int32_t *found = signal_index.getptr(p_signals[i]);
		if (found && !is_listed[*found]) {
			is_listed[*found] = 1;
			listed.push_back(*found);
		}
	}
}

void RailTrack::list_route(const String &p_signal) {
	const int32_t *found = signal_index.getptr(p_signal);
	if (found && !is_listed[*found]) {
		is_listed[*found] = 1;
		listed.push_back(*found);
	}
}

void RailTrack::unlist_route(const String &p_signal) {
	const int32_t *found = signal_index.getptr(p_signal);
	if (found && is_listed[*found]) {
		is_listed[*found] = 0;
		for (size_t i = 0; i < listed.size(); i++) {
			if (listed[i] == *found) {
				listed.erase(listed.begin() + i);
				break;
			}
		}
	}
}

// RailWorld._route_stamp.
inline int64_t RailTrack::route_stamp(int32_t p_signal) const {
	const std::vector<RouteEntry> &route = signal_route[p_signal];
	if (route.empty()) {
		return 0;
	}
	const int64_t last = route.back().edge >= 0 ? edge_hash[route.back().edge] : 0;
	return (signal_hash[p_signal] ^ ((int64_t)route.size() * 7919)) + last * 31 + ((int64_t)route[0].dir + 2) * 131;
}

int64_t RailTrack::rebuild_index(bool p_plain) {
	for (int32_t edge : claimed) {
		claims[edge] = 0;
		edge_claim[edge] = -1;
	}
	claimed.clear();
	for (int32_t point : point_claimed) {
		point_claim[point] = -1;
	}
	point_claimed.clear();
	for (int32_t section : section_order) {
		section_dir[section] = 0;
		section_claims[section * 2].clear();
		section_claims[section * 2 + 1].clear();
	}
	section_order.clear();
	uint64_t stamp = 0;
	const size_t count = p_plain ? signal_route.size() : listed.size();
	for (size_t n = 0; n < count; n++) {
		const int32_t sig = p_plain ? (int32_t)n : listed[n];
		const std::vector<RouteEntry> &route = signal_route[sig];
		if (route.empty()) {
			continue;
		}
		stamp += (uint64_t)route_stamp(sig);
		for (const RouteEntry &entry : route) {
			if (entry.edge < 0) {
				continue;
			}
			if (!claims[entry.edge]) {
				claimed.push_back(entry.edge);
			}
			edge_claim[entry.edge] = sig;
			claims[entry.edge] |= entry.dir > 0 ? 1 : 2;
			if (entry.point >= 0) {
				if (point_claim[entry.point] < 0) {
					point_claimed.push_back(entry.point);
				}
				point_claim[entry.point] = sig;
			}
			const int32_t section = edge_section[entry.edge];
			if (section >= 0 && !signal_automatic[sig]) {
				if (section_dir[section] == 0) {
					section_order.push_back(section);
				}
				section_dir[section] = entry.dir;
				std::vector<int32_t> &holders = section_claims[section * 2 + (entry.dir > 0 ? 1 : 0)];
				bool present = false;
				for (int32_t holder : holders) {
					if (holder == sig) {
						present = true;
						break;
					}
				}
				if (!present) {
					holders.push_back(sig);
				}
			}
		}
	}
	return (int64_t)stamp;
}

// The lookup in RailWorld.route_reason: the signal holding the edge, else the
// one holding the point, else -1.
int RailTrack::claim_conflict(const String &p_edge, const String &p_point) const {
	const int32_t edge = edge_of(p_edge);
	if (edge >= 0 && edge_claim[edge] >= 0) {
		return edge_claim[edge];
	}
	if (p_point.is_empty()) {
		return -1;
	}
	const int32_t *point = point_index.getptr(p_point);
	return point ? point_claim[*point] : -1;
}

// RailWorld.conflicting_signals, as signal indices in the script's order.
PackedInt32Array RailTrack::conflicting(const String &p_edge, const String &p_point, int p_dir, const String &p_excluded) const {
	PackedInt32Array result;
	const int32_t *excluded_found = signal_index.getptr(p_excluded);
	const int32_t excluded = excluded_found ? *excluded_found : -1;
	const int32_t edge = edge_of(p_edge);
	const int32_t *point = p_point.is_empty() ? nullptr : point_index.getptr(p_point);
	int32_t first[2] = { edge >= 0 ? edge_claim[edge] : -1, point ? point_claim[*point] : -1 };
	for (int32_t sig : first) {
		if (sig >= 0 && sig != excluded && !result.has(sig)) {
			result.push_back(sig);
		}
	}
	const int32_t section = edge >= 0 ? edge_section[edge] : -1;
	if (section >= 0) {
		for (int32_t sig : section_claims[section * 2 + (-p_dir > 0 ? 1 : 0)]) {
			if (sig != excluded && !result.has(sig)) {
				result.push_back(sig);
			}
		}
	}
	return result;
}

// RailWorld.single_line_directions: the locked direction of every single-line
// section, from the route index and then from the trains standing on it.
Dictionary RailTrack::single_line_directions() const {
	Dictionary result;
	for (int32_t section : section_order) {
		result[section_names[section]] = (int64_t)section_dir[section];
	}
	for (size_t train = 0; train < train_path.size(); train++) {
		const std::vector<int32_t> &edges = train_path[train];
		for (size_t i = 0; i < edges.size(); i++) {
			const int32_t section = edge_section[edges[i]];
			if (section >= 0) {
				result[section_names[section]] = (int64_t)train_dirs[train][i];
			}
		}
	}
	return result;
}

void RailTrack::export_index(Dictionary p_edges, Dictionary p_points, Dictionary p_directions, Dictionary p_sections, Dictionary p_section_directions) const {
	p_edges.clear();
	p_points.clear();
	p_directions.clear();
	p_sections.clear();
	p_section_directions.clear();
	for (int32_t edge : claimed) {
		p_edges[edge_ids[edge]] = signal_ids[edge_claim[edge]];
		p_directions[edge_ids[edge]] = (int64_t)claims[edge];
	}
	for (int32_t point : point_claimed) {
		p_points[point_ids[point]] = signal_ids[point_claim[point]];
	}
	for (int32_t section : section_order) {
		p_section_directions[section_names[section]] = (int64_t)section_dir[section];
		for (int side = 0; side < 2; side++) {
			const std::vector<int32_t> &holders = section_claims[section * 2 + side];
			if (holders.empty()) {
				continue;
			}
			Dictionary held;
			for (int32_t sig : holders) {
				held[signal_ids[sig]] = true;
			}
			p_sections[section_names[section] + String(":") + String::num_int64(side ? 1 : -1)] = held;
		}
	}
}

bool RailTrack::index_matches(const Dictionary &p_edges, const Dictionary &p_points, const Dictionary &p_sections, const Dictionary &p_section_directions, const Array &p_listed) const {
	if ((int64_t)listed.size() != p_listed.size()) {
		return false;
	}
	for (size_t i = 0; i < listed.size(); i++) {
		const int32_t *found = signal_index.getptr(String(p_listed[(int)i]));
		if (!found || *found != listed[i]) {
			return false;
		}
	}
	if ((int64_t)claimed.size() != p_edges.size() || (int64_t)point_claimed.size() != p_points.size() || (int64_t)section_order.size() != p_section_directions.size()) {
		return false;
	}
	const Array edges = p_edges.keys();
	for (int i = 0; i < edges.size(); i++) {
		const int32_t edge = edge_of(String(edges[i]));
		const int32_t *sig = signal_index.getptr(String(p_edges[edges[i]]));
		if (edge < 0 || !sig || edge_claim[edge] != *sig) {
			return false;
		}
	}
	const Array held = p_points.keys();
	for (int i = 0; i < held.size(); i++) {
		const int32_t *point = point_index.getptr(String(held[i]));
		const int32_t *sig = signal_index.getptr(String(p_points[held[i]]));
		if (!point || !sig || point_claim[*point] != *sig) {
			return false;
		}
	}
	const Array sections = p_section_directions.keys();
	for (int i = 0; i < sections.size(); i++) {
		const int32_t section = section_order[i];
		if (section_names[section] != String(sections[i]) || section_dir[section] != (int)p_section_directions[sections[i]]) {
			return false;
		}
	}
	int64_t groups = 0;
	for (size_t slot = 0; slot < section_claims.size(); slot++) {
		const std::vector<int32_t> &holders = section_claims[slot];
		if (holders.empty()) {
			continue;
		}
		groups++;
		const String key = section_names[(int)(slot / 2)] + String(":") + String::num_int64(slot % 2 ? 1 : -1);
		if (!p_sections.has(key)) {
			return false;
		}
		const Dictionary expected = p_sections[key];
		const Array ids = expected.keys();
		if ((int64_t)holders.size() != ids.size()) {
			return false;
		}
		for (size_t i = 0; i < holders.size(); i++) {
			const int32_t *sig = signal_index.getptr(String(ids[(int)i]));
			if (!sig || *sig != holders[i]) {
				return false;
			}
		}
	}
	return groups == p_sections.size();
}

// RailWorld._direction_claims, rebuilt when the script rebuilds its route index.
void RailTrack::rebuild_claims() {
	for (int32_t edge : claimed) {
		claims[edge] = 0;
	}
	claimed.clear();
	for (int32_t sig : routed) {
		for (const RouteEntry &entry : signal_route[sig]) {
			if (entry.edge < 0) {
				continue;
			}
			if (!claims[entry.edge]) {
				claimed.push_back(entry.edge);
			}
			claims[entry.edge] |= entry.dir > 0 ? 1 : 2;
		}
	}
}

void RailTrack::convert_path(const Array &p_path, std::vector<int32_t> &r_edges, std::vector<int8_t> &r_dirs) const {
	r_edges.clear();
	r_dirs.clear();
	const Keys &k = keys();
	for (int i = 0; i < p_path.size(); i++) {
		const Dictionary segment = p_path[i];
		const int32_t edge = edge_of(String(segment[k.edge]));
		if (edge >= 0) {
			r_edges.push_back(edge);
			r_dirs.push_back((int8_t)(int)segment[k.dir]);
		}
	}
}

// RailWorld.occupancy over the active trains, in their order: the last train
// listed on an edge holds it.
void RailTrack::sync_trains(const Array &p_trains) {
	std::fill(occupant.begin(), occupant.end(), -1);
	train_index.clear();
	train_path.resize(p_trains.size());
	train_dirs.resize(p_trains.size());
	train_head.assign(p_trains.size(), 0.0);
	train_length.assign(p_trains.size(), 0.0);
	const Keys &k = keys();
	for (int i = 0; i < p_trains.size(); i++) {
		Object *train = p_trains[i];
		train_path[i].clear();
		train_dirs[i].clear();
		if (train == nullptr) {
			continue;
		}
		train_index.insert(String(train->get(k.train_id)), i);
		convert_path(train->get(k.path), train_path[i], train_dirs[i]);
		train_head[i] = train->get(k.head_s);
		train_length[i] = train->get(k.length);
		for (int32_t edge : train_path[i]) {
			occupant[edge] = i;
		}
	}
}

// The occupancy update in RailWorld.step after a train moved: free the edges it
// held, then take every edge it is on now.
void RailTrack::move_train(int p_train, const Array &p_path, double p_head_s) {
	if (p_train < 0 || (size_t)p_train >= train_path.size()) {
		return;
	}
	train_head[p_train] = p_head_s;
	std::vector<int32_t> &held = train_path[p_train];
	for (int32_t edge : held) {
		if (occupant[edge] == p_train) {
			occupant[edge] = -1;
		}
	}
	// A path is contiguous from its head: the same head edge and the same
	// number of edges is the same set of edges.
	bool same = !held.empty() && (size_t)p_path.size() == held.size();
	if (same) {
		const Dictionary head = p_path[0];
		same = edge_of(String(head[keys().edge])) == held[0];
	}
	if (!same) {
		convert_path(p_path, held, train_dirs[p_train]);
	}
	for (int32_t edge : held) {
		occupant[edge] = p_train;
	}
}

// RailWorld._train_near_switch: does any part of the train stand inside the
// clearance zone of the point?
bool RailTrack::near_point(int32_t p_train, int32_t p_point) const {
	const std::vector<int32_t> &edges = train_path[p_train];
	const std::vector<int8_t> &dirs = train_dirs[p_train];
	const int32_t node = points[p_point].node;
	const double head = train_head[p_train];
	double remaining = train_length[p_train];
	for (size_t i = 0; i < edges.size(); i++) {
		const int32_t edge = edges[i];
		const int32_t dir = dirs[i];
		const double start = i == 0 ? head : exit_s(edge, dir);
		const double available = i == 0 ? absf(head - entry_s(edge, dir)) : edge_length[edge];
		const double covered = minf(remaining, available);
		const double end = start - dir * covered;
		const double zone = edge == points[p_point].trunk ? points[p_point].standing : points[p_point].clearance;
		if ((edge_a[edge] == node && minf(start, end) < zone) || (edge_b[edge] == node && maxf(start, end) > edge_length[edge] - zone)) {
			return true;
		}
		remaining -= covered;
	}
	return false;
}

int RailTrack::train_near_point(const String &p_train, const String &p_point) const {
	const int32_t *train = train_index.getptr(p_train);
	const int32_t *point = point_index.getptr(p_point);
	if (!train || !point) {
		return -1;
	}
	return near_point(*train, *point) ? 1 : 0;
}

PackedInt32Array RailTrack::trains_near_point(const String &p_point) const {
	PackedInt32Array result;
	const int32_t *point = point_index.getptr(p_point);
	if (!point) {
		return result;
	}
	for (size_t train = 0; train < train_path.size(); train++) {
		if (near_point((int32_t)train, *point)) {
			result.push_back((int32_t)train);
		}
	}
	return result;
}

Dictionary RailTrack::platform_claims() const {
	Dictionary result;
	if ((int64_t)edge_platform.size() != edge_ids.size()) {
		edge_platform.assign((size_t)edge_ids.size(), 0);
	}
	for (int32_t sig : listed) {
		for (const RouteEntry &part : signal_route[sig]) {
			uint8_t &kind = edge_platform[part.edge];
			if (kind == 0) {
				kind = edge_ids[part.edge].get_slice("_P", 1).is_valid_int() ? 2 : 1;
			}
			if (kind == 2) {
				result[edge_ids[part.edge]] = sig;
			}
		}
	}
	return result;
}

// --- arrival estimates ---------------------------------------------------------

void RailTrack::set_arrivals(const PackedFloat64Array &p_rows, const PackedInt32Array &p_offsets, const PackedFloat64Array &p_places, const PackedFloat64Array &p_adds, const PackedFloat64Array &p_frame) {
	arrival_rows = p_rows;
	arrival_offsets = p_offsets;
	arrival_places = p_places;
	arrival_adds = p_adds;
	arrival_frame = p_frame;
}

// LineFrames.seen: the Kottayam frame's four numbers, or the compiled link
// network of several lines (LineFrames.network: the same layout and arithmetic).
static int64_t frame_slot(double p_s) {
	return p_s < 380000.0 ? 0 : (int64_t)std::floor((p_s + 20000.0) / 400000.0);
}

static const double TURN_SLACK = 700.0; // LineFrames.TURN_SLACK
static const double WAY_MARGIN = 40000.0; // LineFrames.WAY_MARGIN

// LineFrames._route, _way and _seen_links.
double RailTrack::network_links(const double *n, double p_x, double p_from) {
	const int64_t o = frame_slot(p_from), t = frame_slot(p_x);
	if (o == t) {
		return p_x;
	}
	const int64_t slots = (int64_t)n[1];
	if (o >= slots || t >= slots) {
		return p_x;
	}
	const int64_t r = (int64_t)n[2 + 3 * slots + o * slots + t];
	if (r < 0) {
		return p_x;
	}
	const int64_t hops = (int64_t)n[r + 1];
	int64_t p = r + 2, near_at = -1, far_at = -1;
	bool runs = true; // a train runs over the hops without turning back
	double inner = 0.0;
	for (int64_t h = 0; h < hops; h++) {
		const int64_t m = (int64_t)n[p];
		int64_t record = p + 2;
		if (m > 1) {
			const int64_t decide = (int64_t)n[p + 1];
			const double y = decide == 1 ? p_from : p_x;
			const int64_t at = decide == 1 ? 1 : 4;
			int64_t chosen = 0;
			for (int64_t j = 0; j < m; j++) {
				if (y >= n[record + 6 * j + at]) {
					chosen = j;
				}
			}
			record += 6 * chosen;
		}
		if (h == 0) {
			near_at = record;
		} else {
			inner += std::fabs(n[far_at + 4] - n[record + 1]);
			runs = runs && n[far_at + 5] * n[record + 2] < 0.0 && (n[record + 1] - n[far_at + 4]) * n[record + 2] >= -TURN_SLACK;
		}
		far_at = record;
		p += 2 + 6 * m;
	}
	// LineFrames._way, no direction given: the other ways round a ring.
	const int64_t w = (int64_t)n[r];
	const int64_t usable = w < 0 ? 0 : (int64_t)n[w + 1];
	if (usable > 0) {
		double length = std::fabs(n[near_at + 1] - p_from) + inner + std::fabs(p_x - n[far_at + 4]);
		runs = runs && (n[near_at + 1] - p_from) * n[near_at + 2] >= -TURN_SLACK && (n[far_at + 4] - p_x) * n[far_at + 5] >= -TURN_SLACK;
		if (runs) {
			length = (n[near_at + 1] - p_from) * n[near_at + 2] + inner + (n[far_at + 4] - p_x) * n[far_at + 5];
		}
		const double slack = runs ? 0.0 : TURN_SLACK;
		double limit = runs ? length - WAY_MARGIN : length + WAY_MARGIN;
		int64_t best = -1;
		for (int64_t j = 0; j < usable; j++) {
			const int64_t at = w + 2 + 5 * j;
			const double before = (n[at] - p_from) * n[at + 1];
			const double beyond = (p_x - n[at + 3]) * n[at + 4];
			if (before < -slack || beyond < -slack) {
				continue;
			}
			const double cost = before + n[at + 2] + beyond;
			if (cost < limit) {
				limit = cost;
				best = at;
			}
		}
		if (best >= 0) {
			return n[best] + n[best + 1] * (n[best + 2] + n[best + 4] * (p_x - n[best + 3]));
		}
	}
	const int64_t kind = (int64_t)n[far_at + 3];
	double d;
	if (kind == 0) {
		d = std::fabs(p_x - n[far_at + 4]);
	} else if (kind == 1) {
		d = p_x - n[2 + 2 * t];
	} else {
		d = n[3 + 2 * t] - (p_x - n[2 + 2 * t]);
	}
	if (hops > 1) {
		d = inner + d;
	}
	return n[near_at + 1] + n[near_at + 2] * d;
}

// LineFrames._member and _delta: a split leg's record in a group, and the legs'
// deltas below a host position.
static int64_t frame_member(const double *n, int64_t g, int64_t k) {
	const int64_t m = (int64_t)n[g + 1];
	for (int64_t j = 0; j < m; j++) {
		if ((int64_t)n[g + 3 + 7 * j] == k) {
			return g + 3 + 7 * j;
		}
	}
	return -1;
}

static double frame_delta(const double *n, int64_t g, double y) {
	const int64_t m = (int64_t)n[g + 1];
	double acc = 0.0;
	for (int64_t j = 0; j < m; j++) {
		if (y >= n[g + 3 + 7 * j + 4]) {
			acc += n[g + 3 + 7 * j + 5];
		}
	}
	return acc;
}

// LineFrames._seen_net and _seen_split: split legs (n[0] == -2) are seen on their
// lane's chain, everything else through the links.
double RailTrack::network_seen(const double *n, int64_t p_size, double p_x, double p_from) {
	const int64_t o = frame_slot(p_from), t = frame_slot(p_x);
	if (n[0] == -2.0 && o != t) {
		int64_t g = (int64_t)n[p_size - 1] + 1;
		const int64_t groups = (int64_t)n[g - 1];
		for (int64_t q = 0; q < groups; q++) {
			const int64_t m = (int64_t)n[g + 1];
			const int64_t h = (int64_t)n[g];
			const int64_t i = frame_member(n, g, o), j = frame_member(n, g, t);
			if (i >= 0 || j >= 0) {
				if (i < 0 && o != h) {
					return network_links(n, p_x - n[j + 6], p_from);
				}
				double cx;
				if (j >= 0) {
					cx = p_x - n[j + 6];
				} else if (t == h) {
					cx = p_x + frame_delta(n, g, p_x);
				} else {
					const double y = network_links(n, p_x, i >= 0 ? p_from - n[i + 6] : n[g + 2]);
					cx = y + frame_delta(n, g, y);
				}
				if (i >= 0) {
					return cx + n[i + 6];
				}
				return cx - frame_delta(n, g, p_from);
			}
			g += 3 + 7 * m;
		}
	}
	return network_links(n, p_x, p_from);
}

double RailTrack::frame_seen(double p_x, double p_from) const {
	if (arrival_frame.size() < 4) {
		return p_x;
	}
	const double *f = arrival_frame.ptr();
	if (arrival_frame.size() > 4 && (f[0] == -1.0 || f[0] == -2.0)) {
		return network_seen(f, arrival_frame.size(), p_x, p_from);
	}
	const double base = f[0], length = f[1], north = f[2], south = f[3];
	const double limit = base - 20000.0;
	const bool x_on = p_x >= limit;
	if (x_on == (p_from >= limit)) {
		return p_x;
	}
	if (!x_on) {
		if (p_x >= south) {
			return base + length + (p_x - south);
		}
		return base - std::fabs(p_x - north);
	}
	const double along = p_x - base;
	if (p_from >= south) {
		return south - (length - along);
	}
	return north - along;
}

// DispatchPrediction.travel_seconds.
static double travel_seconds(double p_distance, double p_speed, double p_limit, double p_accel) {
	if (!std::isfinite(p_distance)) {
		return std::numeric_limits<double>::infinity();
	}
	if (p_distance <= 0) {
		return 0.0;
	}
	const double v = p_limit > 1.0 ? p_limit : 1.0;
	const double initial = p_speed < 0.0 ? 0.0 : (p_speed > v ? v : p_speed);
	const double scaled = p_accel * .65;
	const double a = scaled > .08 ? scaled : .08;
	const double ramp = (v * v - initial * initial) / (2 * a);
	if (p_distance <= ramp) {
		return (std::sqrt(initial * initial + 2 * a * p_distance) - initial) / a;
	}
	return (v - initial) / a + (p_distance - ramp) / v;
}

PackedFloat64Array RailTrack::arrivals(double p_target, double p_from) const {
	PackedFloat64Array result;
	const int64_t count = arrival_rows.size() / 8;
	if (arrival_offsets.size() != count + 1) {
		return result;
	}
	result.resize(count * 2);
	double *out = result.ptrw();
	const double *rows = arrival_rows.ptr();
	const int32_t *offsets = arrival_offsets.ptr();
	const double *places = arrival_places.ptr();
	const double *adds = arrival_adds.ptr();
	for (int64_t i = 0; i < count; i++) {
		const double *row = rows + i * 8;
		const double at = row[0], direction = row[2];
		out[count + i] = frame_seen(row[1], p_from);
		const double target = frame_seen(p_target, at);
		const double distance = (target - at) * direction;
		if (distance < -row[3] - 500) {
			out[i] = std::numeric_limits<double>::infinity();
			continue;
		}
		if (std::fabs(target - at) < 500) {
			out[i] = 0.0;
			continue;
		}
		double seconds = travel_seconds(distance > 0 ? distance : 0.0, row[4], row[5], row[6]);
		if (row[7] >= 0) {
			seconds += row[7];
			for (int32_t k = offsets[i]; k < offsets[i + 1]; k++) {
				if ((target - places[k]) * direction <= 500) {
					break;
				}
				if ((places[k] - at) * direction <= 100) {
					continue;
				}
				seconds += adds[k];
			}
		}
		out[i] = seconds;
	}
	return result;
}

// --- walks -------------------------------------------------------------------

// RailWorld.distance_to_buffer.
double RailTrack::walk_buffer(int32_t p_edge, int32_t p_dir, double p_head_s, double p_max) const {
	int32_t edge = p_edge, dir = p_dir;
	double d = absf(exit_s(edge, dir) - p_head_s);
	Step step;
	while (d < p_max) {
		if (!next(edge, dir, step)) {
			return d;
		}
		edge = step.edge;
		dir = step.dir;
		d += edge_length[edge];
	}
	return INF;
}

// RailWorld.next_signal. Returns the signal index or -1.
int32_t RailTrack::walk_signal(int32_t p_edge, int32_t p_dir, double p_head_s, double p_max, double &r_distance) const {
	double travelled = 0.0;
	int32_t edge = p_edge, dir = p_dir;
	double from_s = p_head_s;
	Step step;
	for (int i = 0; i < 64; i++) {
		int32_t best = -1;
		double best_d = INF;
		const int32_t key = on_key(edge, dir);
		for (int32_t n = on_offsets[key]; n < on_offsets[key + 1]; n++) {
			const int32_t sig = on_signals[n];
			const double d = (signal_s[sig] - from_s) * dir;
			if (d >= 0.0 && d < best_d && travelled + d <= p_max) {
				best = sig;
				best_d = d;
			}
		}
		if (best >= 0) {
			r_distance = travelled + best_d;
			return best;
		}
		travelled += absf(exit_s(edge, dir) - from_s);
		if (travelled > p_max) {
			return -1;
		}
		if (!next(edge, dir, step)) {
			return -1;
		}
		edge = step.edge;
		dir = step.dir;
		from_s = entry_s(edge, dir);
	}
	return -1;
}

// RailWorld._distance_to_red.
double RailTrack::walk_red(int32_t p_edge, int32_t p_dir, double p_head_s, double p_horizon) const {
	int32_t edge = p_edge, dir = p_dir;
	double from_s = p_head_s;
	double distance = 0.0;
	Step step;
	const size_t limit = edge_a.size();
	for (size_t i = 0; i < limit; i++) {
		const int32_t key = on_key(edge, dir);
		for (int32_t n = on_offsets[key]; n < on_offsets[key + 1]; n++) {
			const int32_t sig = on_signals[n];
			const double ahead = (signal_s[sig] - from_s) * dir;
			if (ahead >= 0 && red(sig)) {
				return distance + ahead;
			}
		}
		distance += absf(exit_s(edge, dir) - from_s);
		if (!next(edge, dir, step) || distance > p_horizon) {
			return INF;
		}
		edge = step.edge;
		dir = step.dir;
		from_s = entry_s(edge, dir);
	}
	return INF;
}

// RailWorld._distance_to_obstruction (the walking branch).
double RailTrack::walk_obstruction(int32_t p_edge, int32_t p_dir, double p_head_s, double p_horizon, int32_t p_train) const {
	int32_t edge = p_edge, dir = p_dir;
	double distance = absf(exit_s(edge, dir) - p_head_s);
	Step step;
	const size_t limit = edge_a.size();
	for (size_t i = 0; i < limit; i++) {
		if (distance > p_horizon) {
			return INF;
		}
		if (!next(edge, dir, step)) {
			return INF;
		}
		const int32_t holder = occupant[step.edge];
		if (holder >= 0 && holder != p_train) {
			return distance;
		}
		if (step.against) {
			return distance;
		}
		if (claims[step.edge] & (step.dir > 0 ? 2 : 1)) {
			return distance;
		}
		edge = step.edge;
		dir = step.dir;
		distance += edge_length[edge];
	}
	return INF;
}

// --- queries -----------------------------------------------------------------

bool RailTrack::is_red(const String &p_signal) const {
	const int32_t *found = signal_index.getptr(p_signal);
	return found ? red(*found) : true;
}

double RailTrack::distance_to_buffer(const String &p_edge, int p_dir, double p_head_s, double p_max) const {
	const int32_t edge = edge_of(p_edge);
	return edge < 0 ? INF : walk_buffer(edge, p_dir, p_head_s, p_max);
}

int RailTrack::next_signal(const String &p_edge, int p_dir, double p_head_s, double p_max) const {
	const int32_t edge = edge_of(p_edge);
	tl_signal = edge < 0 ? -1 : walk_signal(edge, p_dir, p_head_s, p_max, tl_distance);
	return tl_signal;
}

double RailTrack::last_distance() const {
	return tl_distance;
}

int RailTrack::last_signal() const {
	return tl_signal;
}

double RailTrack::distance_to_red(const String &p_edge, int p_dir, double p_head_s, double p_horizon) const {
	const int32_t edge = edge_of(p_edge);
	return edge < 0 ? INF : walk_red(edge, p_dir, p_head_s, p_horizon);
}

double RailTrack::distance_to_obstruction(const String &p_edge, int p_dir, double p_head_s, double p_horizon, const String &p_train) const {
	const int32_t edge = edge_of(p_edge);
	if (edge < 0) {
		return INF;
	}
	const int32_t *train = train_index.getptr(p_train);
	return walk_obstruction(edge, p_dir, p_head_s, p_horizon, train ? *train : -1);
}

// Everything RailWorld._drive_automatic reads from the track ahead, in one call:
// [0] horizon  [1] distance to buffer  [2] next signal index (-1 none)
// [3] its distance  [4] 1 if it is red  [5] distance to the first red signal
// [6] distance to an obstruction  [7] envelope target speed  [8] 1 if must brake.
// Empty when the train or its head edge is unknown: the caller uses the script.
PackedFloat64Array RailTrack::drive_scan(const String &p_edge, int p_dir, double p_head_s, const String &p_train, double p_speed, double p_max_speed, double p_service_decel, double p_signal_range) const {
	PackedFloat64Array result;
	const int32_t head = edge_of(p_edge);
	const int32_t *found = train_index.getptr(p_train);
	if (head < 0 || !found) {
		return result;
	}
	const int32_t train = *found;
	// RailWorld.speed_limit_for.
	double line_limit = INF;
	for (int32_t edge : train_path[train]) {
		line_limit = minf(line_limit, edge_speed[edge]);
	}
	// AutomaticControl.horizon.
	const double fastest = maxf(p_speed, minf(p_max_speed, line_limit));
	const double lookahead = maxf(1000.0, fastest * fastest / (2.0 * p_service_decel * COMFORT_FRACTION) + fastest * ANTICIPATION_SECONDS + 100.0);
	// AutomaticControl.speed_envelope.
	double target = maxf(0.0, minf(line_limit, p_max_speed) - LIMIT_MARGIN);
	bool must_brake = false;
	{
		if (tl_visited.size() != edge_a.size() * 2) {
			tl_visited.assign(edge_a.size() * 2, 0);
			tl_visit = 0;
		}
		if (++tl_visit == 0) {
			std::fill(tl_visited.begin(), tl_visited.end(), 0u);
			tl_visit = 1;
		}
		int32_t edge = head, dir = p_dir;
		double distance = absf(exit_s(edge, dir) - p_head_s);
		Step step;
		while (distance <= lookahead) {
			if (!next(edge, dir, step)) {
				break;
			}
			const int32_t key = on_key(step.edge, step.dir);
			if (tl_visited[key] == tl_visit) {
				break;
			}
			tl_visited[key] = tl_visit;
			const double posted_limit = edge_speed[step.edge];
			const double limit = maxf(0.0, posted_limit - LIMIT_MARGIN);
			const double before_board = maxf(0.0, distance - 12.0);
			// curve(t, before_board, limit)
			const double usable = maxf(0.0, before_board - p_speed * ANTICIPATION_SECONDS);
			target = minf(target, std::sqrt(limit * limit + 2.0 * p_service_decel * COMFORT_FRACTION * usable));
			// urgent(t, distance, posted_limit)
			const double required = maxf(0.0, p_speed * p_speed - posted_limit * posted_limit);
			must_brake = must_brake || required > 2.0 * p_service_decel * .8 * maxf(.01, distance);
			edge = step.edge;
			dir = step.dir;
			distance += edge_length[edge];
		}
	}
	double signal_distance = 0.0;
	const int32_t signal = walk_signal(head, p_dir, p_head_s, p_signal_range, signal_distance);
	result.resize(9);
	double *out = result.ptrw();
	out[0] = lookahead;
	out[1] = walk_buffer(head, p_dir, p_head_s, lookahead);
	out[2] = signal;
	out[3] = signal_distance;
	out[4] = signal >= 0 && red(signal) ? 1.0 : 0.0;
	out[5] = walk_red(head, p_dir, p_head_s, lookahead);
	out[6] = walk_obstruction(head, p_dir, p_head_s, lookahead, train);
	out[7] = target;
	out[8] = must_brake ? 1.0 : 0.0;
	return result;
}

// The two probes RailWorld._step_train makes before moving a train `p_distance`
// metres: the obstruction within reach (returned), then the next signal within
// the distance it may still move (last_signal / last_distance).
double RailTrack::step_probe(const String &p_edge, int p_dir, double p_head_s, double p_distance, const String &p_train, bool p_geographic) const {
	const int32_t edge = edge_of(p_edge);
	if (edge < 0) {
		tl_signal = -1;
		return INF;
	}
	const int32_t *train = train_index.getptr(p_train);
	const double obstruction = walk_obstruction(edge, p_dir, p_head_s, p_distance + 1.0, train ? *train : -1);
	double d = p_distance;
	if (d >= obstruction - 0.1) {
		d = maxf(0.0, obstruction - 0.1);
	}
	double range = d + 1.0;
	if (p_geographic && range == 5000.0) {
		range = 25000.0;
	}
	tl_signal = walk_signal(edge, p_dir, p_head_s, range, tl_distance);
	return obstruction;
}

// RouteDistances._index: for every state, the states that lead onto it.
void RailTrack::index_stops() const {
	const size_t edges = edge_a.size();
	std::vector<std::vector<std::pair<int32_t, double>>> incoming(edges * 2);
	std::vector<std::vector<int32_t>> outgoing(edges * 2);
	for (size_t id = 0; id < edges; id++) {
		for (int direction = -1; direction <= 1; direction += 2) {
			if (edge_allowed[id] != 0 && edge_allowed[id] != direction) {
				continue;
			}
			const int32_t node = direction > 0 ? edge_b[id] : edge_a[id];
			int32_t exits[2] = { -1, -1 };
			const int32_t *begin = nullptr, *end = nullptr;
			const int32_t point = node_point[node];
			if (point >= 0) {
				if ((int32_t)id == points[point].trunk) {
					exits[0] = points[point].normal;
					exits[1] = points[point].reverse;
					begin = exits;
					end = exits + 2;
				} else {
					exits[0] = points[point].trunk;
					begin = exits;
					end = exits + 1;
				}
			} else {
				begin = node_edges.data() + node_offsets[node];
				end = node_edges.data() + node_offsets[node + 1];
			}
			for (const int32_t *other = begin; other != end; other++) {
				if (*other == (int32_t)id) {
					continue;
				}
				const int32_t travel = edge_a[*other] == node ? 1 : -1;
				if (edge_allowed[*other] != 0 && edge_allowed[*other] != travel) {
					continue;
				}
				outgoing[id * 2 + (direction > 0 ? 1 : 0)].push_back(*other * 2 + (travel > 0 ? 1 : 0));
				incoming[*other * 2 + (travel > 0 ? 1 : 0)].push_back(std::make_pair((int32_t)(id * 2 + (direction > 0 ? 1 : 0)), edge_length[id]));
			}
		}
	}
	outgoing_offsets.assign(edges * 2 + 1, 0);
	outgoing_to.clear();
	for (size_t state = 0; state < edges * 2; state++) {
		outgoing_to.insert(outgoing_to.end(), outgoing[state].begin(), outgoing[state].end());
		outgoing_offsets[state + 1] = (int32_t)outgoing_to.size();
	}
	incoming_offsets.assign(edges * 2 + 1, 0);
	incoming_from.clear();
	incoming_length.clear();
	for (size_t state = 0; state < edges * 2; state++) {
		for (const std::pair<int32_t, double> &entry : incoming[state]) {
			incoming_from.push_back(entry.first);
			incoming_length.push_back(entry.second);
		}
		incoming_offsets[state + 1] = (int32_t)incoming_from.size();
	}
	stops_indexed = true;
}

// RouteDistances._solve for one stop: the distance from the entry of every
// state to the stop, INF where it cannot be reached. Empty when the block is
// unknown. The script keeps the result in its own cache.
PackedFloat64Array RailTrack::solve_stop(const String &p_block, int p_stop_dir, double p_stop_s) const {
	PackedFloat64Array result;
	const int32_t block = edge_of(p_block);
	if (block < 0) {
		return result;
	}
	{
		std::lock_guard<std::mutex> lock(stop_mutex);
		if (!stops_indexed) {
			index_stops();
		}
	}
	const int32_t target = block * 2 + (p_stop_dir > 0 ? 1 : 0);
	SolveKey question;
	question.target = target;
	std::memcpy(&question.s_bits, &p_stop_s, sizeof(p_stop_s));
	{
		std::lock_guard<std::mutex> lock(stop_mutex);
		solves_asked++;
		const auto found = solves.find(question);
		if (found != solves.end()) {
			return found->second;
		}
		const auto older = solves_older.find(question);
		if (older != solves_older.end()) {
			result = older->second;
			if (solves.size() < SOLVES_KEPT) {
				solves.emplace(question, result);
			}
			return result;
		}
		solves_made++;
	}
	result.resize(edge_a.size() * 2);
	double *distances = result.ptrw();
	for (size_t i = 0; i < edge_a.size() * 2; i++) {
		distances[i] = INF;
	}
	const double initial = absf(p_stop_s - entry_s(block, p_stop_dir));
	distances[target] = initial;
	typedef std::pair<double, int32_t> Entry;
	std::priority_queue<Entry, std::vector<Entry>, std::greater<Entry>> heap;
	heap.push(Entry(initial, target));
	while (!heap.empty()) {
		const Entry best = heap.top();
		heap.pop();
		if (best.first > distances[best.second]) {
			continue;
		}
		for (int32_t n = incoming_offsets[best.second]; n < incoming_offsets[best.second + 1]; n++) {
			const double candidate = best.first + incoming_length[n];
			if (candidate < distances[incoming_from[n]]) {
				distances[incoming_from[n]] = candidate;
				heap.push(Entry(candidate, incoming_from[n]));
			}
		}
	}
	{
		std::lock_guard<std::mutex> lock(stop_mutex);
		if (solves.size() >= SOLVES_KEPT) {
			solves_older.swap(solves);
			solves.clear();
		}
		solves[question] = result;
	}
	return result;
}

// One entry of a solve_stop result: the script's cache[target].get(key, INF).
double RailTrack::solved_entry(const PackedFloat64Array &p_solved, const String &p_edge, int p_dir) const {
	const int32_t edge = edge_of(p_edge);
	const int64_t state = (int64_t)edge * 2 + (p_dir > 0 ? 1 : 0);
	if (edge < 0 || state >= p_solved.size()) {
		return INF;
	}
	return p_solved[state];
}

// --- checks ------------------------------------------------------------------

bool RailTrack::occupancy_matches(const Dictionary &p_occupancy, const Array &p_trains) const {
	int64_t held = 0;
	for (int32_t holder : occupant) {
		if (holder >= 0) {
			held++;
		}
	}
	if (held != p_occupancy.size()) {
		return false;
	}
	const Array edges = p_occupancy.keys();
	for (int i = 0; i < edges.size(); i++) {
		const int32_t edge = edge_of(String(edges[i]));
		if (edge < 0 || occupant[edge] < 0 || occupant[edge] >= p_trains.size()) {
			return false;
		}
		Object *train = p_trains[occupant[edge]];
		if (train == nullptr || String(train->get(keys().train_id)) != String(p_occupancy[edges[i]])) {
			return false;
		}
	}
	return true;
}

bool RailTrack::claims_match(const Dictionary &p_directions) const {
	if ((int64_t)claimed.size() != p_directions.size()) {
		return false;
	}
	const Array edges = p_directions.keys();
	for (int i = 0; i < edges.size(); i++) {
		const int32_t edge = edge_of(String(edges[i]));
		if (edge < 0 || claims[edge] != (int)p_directions[edges[i]]) {
			return false;
		}
	}
	return true;
}

bool RailTrack::signals_match(const Dictionary &p_signals) const {
	const Keys &k = keys();
	const Array values = p_signals.values();
	int64_t with_route = 0;
	for (int i = 0; i < values.size(); i++) {
		const Dictionary sig = values[i];
		const String sig_id = sig.get(k.id, k.empty);
		const int32_t *found = signal_index.getptr(sig_id);
		if (!found) {
			return false;
		}
		const Array route = sig.get(k.route, Array());
		const std::vector<RouteEntry> &stored = signal_route[*found];
		if ((size_t)route.size() != stored.size()) {
			return false;
		}
		if (route.is_empty()) {
			continue; // red whatever its flags say; the mirror need not follow them
		}
		with_route++;
		const String owner = sig.get(k.owner, k.empty);
		if ((bool)sig.get(k.cleared, false) != (bool)signal_cleared[*found] || !owner.is_empty() != (bool)signal_owned[*found] || (bool)sig.get(k.cancel, false) != (bool)signal_cancel[*found]) {
			return false;
		}
		const String leads_to = sig.get(k.destination, k.empty);
		const int32_t *lead = signal_index.getptr(leads_to);
		if (owner != signal_owner[*found] || signal_destination[*found] != (lead ? *lead : -1)) {
			return false;
		}
		for (int n = 0; n < route.size(); n++) {
			const Dictionary entry = route[n];
			const String point = entry.get(k.point, k.empty);
			const int32_t *point_found = point.is_empty() ? nullptr : point_index.getptr(point);
			if (stored[n].edge != edge_of(String(entry.get(k.edge, k.empty))) || stored[n].dir != (int)entry.get(k.dir, 0) || stored[n].point != (point_found ? *point_found : -1)) {
				return false;
			}
			if (stored[n].point >= 0 && stored[n].reversed != (bool)entry.get(k.reversed, false)) {
				return false;
			}
		}
	}
	return with_route == (int64_t)routed.size();
}

// --- the automatic driver and the move of a train ---------------------------
//
// sim/rail_world.gd _drive_automatic (after its early checks) and _step_train,
// sim/automatic_control.gd drive, sim/train.gd update_speed / advance /
// _trim_tail, natively, on the script's own Train. Same arithmetic, same order.
// Values compared as GDScript compares them (a String equals a StringName).

namespace {

const double RESPONSE_SECONDS = 2.0;
const double HANDLE_RATE = .35;

// Godot's clampf, SIGN, move_toward and roundi.
inline double clampd(double p_v, double p_lo, double p_hi) { return p_v < p_lo ? p_lo : (p_v > p_hi ? p_hi : p_v); }
inline double sign_of(double p_v) { return p_v == 0 ? 0.0 : (p_v < 0 ? -1.0 : 1.0); }
inline double move_toward(double p_from, double p_to, double p_delta) {
	return std::fabs(p_to - p_from) <= p_delta ? p_to : p_from + sign_of(p_to - p_from) * p_delta;
}
inline int64_t roundi(double p_v) { return (int64_t)std::round(p_v); }

struct Driver {
	// Train properties.
	StringName id = StringName("id");
	StringName path = StringName("path");
	StringName speed = StringName("speed");
	StringName controller = StringName("controller");
	StringName emergency = StringName("emergency");
	StringName max_speed = StringName("max_speed");
	StringName mass = StringName("mass");
	StringName max_power = StringName("max_power");
	StringName max_accel = StringName("max_accel");
	StringName service_decel = StringName("service_decel");
	StringName emergency_decel = StringName("emergency_decel");
	StringName drag_factor = StringName("drag_factor");
	StringName length = StringName("length");
	StringName odometer = StringName("odometer");
	StringName head_s = StringName("head_s");
	StringName status = StringName("status");
	StringName lookahead_cache = StringName("lookahead_cache");
	StringName station_approach = StringName("station_approach");
	StringName service_complete = StringName("service_complete");
	StringName depot = StringName("depot");
	StringName destination = StringName("destination");
	StringName automatic = StringName("automatic");
	StringName timetable = StringName("timetable");
	StringName completed_timetable = StringName("completed_timetable");
	StringName passengers = StringName("passengers");
	StringName horn_sequence = StringName("horn_sequence");
	StringName horn_pending_at = StringName("horn_pending_at");
	StringName horn_emitted_at = StringName("horn_emitted_at");
	StringName horn_ready_at = StringName("horn_ready_at");
	StringName core_revision = StringName("core_revision");
	// Timetable properties.
	StringName at_stop = StringName("at_stop");
	StringName missed_stop = StringName("missed_stop");
	StringName index = StringName("index");
	StringName stops = StringName("stops");
	StringName departure = StringName("departure");
	StringName passenger_release = StringName("passenger_release");
	StringName actual_arrivals = StringName("actual_arrivals");
	Variant dwell_minutes = StringName("dwell_minutes");
	Variant minutes_from_origin = StringName("minutes_from_origin");
	Variant visit = StringName("visit");
	// Passengers.update's door slice.
	Variant elapsed = StringName("elapsed");
	Variant duration = StringName("duration");
	Variant door_open = StringName("door_open");
	Variant road = StringName("road");
	Variant revision = StringName("revision");
	Variant events = StringName("events");
	Variant onboard = StringName("onboard");
	StringName passenger_events_seen = StringName("passenger_events_seen");
	StringName passenger_ordered = StringName("passenger_ordered");
	StringName passenger_next_due = StringName("passenger_next_due");
	StringName passenger_lanes = StringName("passenger_lanes");
	StringName passenger_begun = StringName("passenger_begun");
	StringName passenger_ended = StringName("passenger_ended");
	// Passengers.update's door events and coaches.
	Variant cars = StringName("cars");
	Variant seats = StringName("seats");
	Variant ids = StringName("ids");
	Variant boarded = StringName("boarded");
	Variant alighted = StringName("alighted");
	Variant e_state = StringName("state");
	Variant e_begin = StringName("begin");
	Variant e_end = StringName("end");
	Variant e_kind = StringName("kind");
	Variant e_car = StringName("car");
	Variant e_seat = StringName("seat");
	Variant e_destination = StringName("destination");
	Variant e_id = StringName("id");
	String text_alight = String("alight");
	String text_board = String("board");
	// Depot working keys.
	Variant release = StringName("release");
	Variant waiting = StringName("waiting");
	// What the script writes, as its String literals make it.
	Variant opening = String("opening");
	Variant exchange = String("exchange");
	Variant closing = String("closing");
	Variant ready = String("ready");
	Variant exchange_status = String::utf8("Passenger exchange \xC2\xB7 %.0f s \xC2\xB7 %d aboard");
	Variant waiting_status = String::utf8("Service complete \xC2\xB7 waiting for a reachable depot berth");
	Variant unloading_status = String::utf8("Service complete \xC2\xB7 unloading before depot");
	Variant awaiting_route = String("Awaiting route");
	String waiting_for = String("Waiting for ");
	// Text compared with or joined, made once (`text == "literal"` and
	// String("literal") make the literal again at every use).
	String text_opening = String("opening");
	String text_exchange = String("exchange");
	String text_closing = String("closing");
	String text_positioning = String("positioning");
	String text_working = String("working");
	String text_stabled = String("stabled");
	String text_unloading = String("unloading");
	String text_exit = String("exit");
	String text_running_to = String("Running to ");
	String text_empty_stock_to = String("Empty stock to ");
	String text_colon = String(":");
	Variant horns_status = String::utf8("Departure horns \xC2\xB7 brakes held");
	// RailWorld.lookahead_stats keys.
	Variant reused = StringName("reused");
	Variant computed = StringName("computed");
	Variant cached = StringName("cached");
	// Dictionary keys, as GDScript's literal and dot syntax make them (StringName),
	// held as Variants: a StringName passed as a key is made into one at every use.
	Variant edge = StringName("edge");
	Variant dir = StringName("dir");
	Variant block = StringName("block");
	Variant direction = StringName("direction");
	Variant s = StringName("s");
	Variant boundary = StringName("boundary");
	Variant reverse = StringName("reverse"); // sim/reversal.gd
	Variant reversed = StringName("reversed");
	Variant phase = StringName("phase");
	Variant name = StringName("name");
	Variant c_odometer = StringName("odometer");
	Variant c_stop_at = StringName("stop_at");
	Variant c_station_distance = StringName("station_distance");
	Variant c_station_zone = StringName("station_zone");
	Variant c_status = StringName("status");
	Variant c_slices = StringName("slices");
	Variant c_edge = StringName("edge");
	Variant c_call = StringName("call");
	Variant c_request = StringName("request");
	Variant a_key = StringName("key");
	Variant a_ceiling = StringName("ceiling");
	Variant a_restarting = StringName("restarting");
	Variant a_held = StringName("held");
	// Dictionary.get's defaults, made once: the same types and values as the
	// literals they stand for (Variant(), 0, 0.0, String(), false, 1).
	Variant nil;
	Variant zero = (int64_t)0;
	Variant zero_real = 0.0;
	Variant no_text = String();
	Variant no = false;
	Variant one = (int64_t)1;
	// RouteDistances' cache key.
	Variant stop_format = String("%s|%d|%.6f");
};

const Driver &driver() {
	static const Driver instance;
	return instance;
}

// Train.running_resistance and Train.traction_acceleration.
inline double running_resistance(double p_speed, double p_drag) {
	return 0.006 + 0.00004 * p_drag * p_speed * p_speed;
}
inline double traction_acceleration(double p_speed, double p_mass, double p_max_accel, double p_max_power) {
	return minf(p_mass * p_max_accel, p_max_power / maxf(p_speed, 1.0)) / p_mass;
}

// AutomaticControl.curve / urgent / station_curve.
inline double control_curve(double p_speed, double p_decel, double p_distance, double p_end) {
	const double usable = maxf(0.0, p_distance - p_speed * ANTICIPATION_SECONDS);
	return std::sqrt(p_end * p_end + 2.0 * p_decel * COMFORT_FRACTION * usable);
}
inline bool control_urgent(double p_speed, double p_decel, double p_distance, double p_end) {
	const double required = maxf(0.0, p_speed * p_speed - p_end * p_end);
	return required > 2.0 * p_decel * .8 * maxf(.01, p_distance);
}
inline double station_curve(double p_speed, double p_decel, double p_distance) {
	const double comfort = p_decel * COMFORT_FRACTION;
	const double final_decel = minf(.18, comfort);
	const double final_speed = 2.5;
	const double final_distance = final_speed * final_speed / (2.0 * final_decel);
	const double usable = maxf(0.0, p_distance - .35 - p_speed * 1.6);
	return usable < final_distance ? std::sqrt(2.0 * final_decel * usable) : std::sqrt(final_speed * final_speed + 2.0 * comfort * (usable - final_distance));
}

// RailWorld._decide_rarely.
inline bool decide_rarely(double p_speed, double p_stop_at, double p_station_distance, double p_within, int p_reuse) {
	if (p_speed <= 2.0) {
		return false;
	}
	const double margin = p_within + p_speed * p_reuse * .05;
	return p_stop_at > margin && p_station_distance > margin;
}

} // namespace

namespace godot {

// One train's properties as its turn reads and writes them (run_train,
// drive_view, step_view and their helpers): each read from the train once;
// a write keeps the value written where the property keeps it as given (a
// float, a bool, an int, a Dictionary, by the type the turn writes), else the
// next read asks the train again. Nothing else touches the train during a turn
// (no script runs but PriorityDispatch.hold_reason, which only reads), so every
// read returns what Object::get would. Slots are
// constructed on first use: a godot-cpp Variant is made and freed by the engine.
// Reads and writes go through Variant::get_named / set_named on the Variant
// holding the train (`self`): for an object both are Object::get / Object::set
// with the same name and value, as the method binds Object::get and Object::set
// call them, without the binds' Variant copies; the value is made in place.
// The first KEPT slots are also kept from turn to turn (`kept`, RailTrack's
// TrainKept for the train, current for its core_revision when the view is
// made): one read there is the value a read of the train gives, so it is read
// once while the train's core_revision holds (perf). A write of one of them (its
// setter grows core_revision) ends that for the rest of the turn and for the
// next: the kept entry is left as it is for the reads it already answered.
class TrainView {
public:
	enum Slot {
		ID, PATH, EMERGENCY, AUTOMATIC, TIMETABLE, COMPLETED_TIMETABLE, SERVICE_COMPLETE, DEPOT, PASSENGERS, DESTINATION, MAX_SPEED, MASS, MAX_POWER, MAX_ACCEL, SERVICE_DECEL, EMERGENCY_DECEL, DRAG_FACTOR, LENGTH,
		SPEED, CONTROLLER, ODOMETER, HEAD_S, STATUS, LOOKAHEAD_CACHE, STATION_APPROACH, HORN_SEQUENCE, HORN_PENDING_AT, HORN_EMITTED_AT, HORN_READY_AT, PASSENGER_EVENTS_SEEN, PASSENGER_ORDERED, PASSENGER_NEXT_DUE, PASSENGER_LANES, PASSENGER_BEGUN, PASSENGER_ENDED,
		SLOT_COUNT
	};
	// The slots kept from turn to turn: Train's fields whose setters grow its
	// core_revision (see sim/train.gd).
	static constexpr int KEPT = LENGTH + 1;
	static_assert(KEPT == TrainKept::COUNT, "TrainKept holds the kept slots");
	static constexpr int32_t UNKNOWN = -2;
	// The train's mirror index (RailTrack::mirror_index) and, while the path is
	// unchanged, its head edge and direction (RailTrack::view_head).
	int32_t mirror = UNKNOWN;
	int32_t head = UNKNOWN;
	int32_t head_dir = 0;

	TrainView(Object *p_object, const Variant *p_self, TrainKept *p_kept) :
			object(p_object), self(p_self), kept(p_kept) {}
	const Variant &holder() const { return *self; }
	Object *owner() const { return object; }
	~TrainView() {
		for (int i = 0; i < SLOT_COUNT; i++) {
			if (known & (uint64_t(1) << i)) {
				slot(i).~Variant();
			}
		}
	}
	TrainView(const TrainView &) = delete;
	TrainView &operator=(const TrainView &) = delete;

	const Variant &get(Slot p_slot) {
		const uint64_t bit = uint64_t(1) << p_slot;
		if (!(known & bit)) {
			if (p_slot < KEPT && kept != nullptr && (kept->known & bit)) {
				return kept->values[p_slot];
			}
			GDExtensionBool valid;
			gdextension_interface::variant_get_named(self->_native_ptr(), name(p_slot)._native_ptr(), &storage[p_slot * sizeof(Variant)], &valid);
			known |= bit;
			if (p_slot < KEPT && kept != nullptr) {
				kept->values[p_slot] = slot(p_slot);
				kept->known |= bit;
			}
		}
		return slot(p_slot);
	}
	void set(Slot p_slot, const Variant &p_value) {
		GDExtensionBool valid;
		gdextension_interface::variant_set_named(self->_native_ptr(), name(p_slot)._native_ptr(), p_value._native_ptr(), &valid);
		const uint64_t bit = uint64_t(1) << p_slot;
		if (p_slot < KEPT && kept != nullptr) {
			kept->revision = -1;
			kept = nullptr;
		}
		if (p_value.get_type() == kept_type(p_slot)) {
			if (known & bit) {
				slot(p_slot) = p_value;
			} else {
				new (&storage[p_slot * sizeof(Variant)]) Variant(p_value);
				known |= bit;
			}
		} else if (known & bit) {
			slot(p_slot).~Variant();
			known &= ~bit;
		}
	}
	// set(STATUS, p_value), but text equal to the text the train holds is not
	// written again: Train.status is a String, so the write would leave the same
	// text (and its setter does nothing for equal text).
	void set_status(const Variant &p_value) {
		const Variant &current = get(STATUS);
		if (current.get_type() == Variant::STRING && p_value.get_type() == Variant::STRING && current == p_value) {
			return;
		}
		set(STATUS, p_value);
	}

private:
	Object *object;
	const Variant *self;
	TrainKept *kept;
	uint64_t known = 0;
	alignas(Variant) unsigned char storage[SLOT_COUNT * sizeof(Variant)];
	Variant &slot(int p_slot) { return *reinterpret_cast<Variant *>(&storage[p_slot * sizeof(Variant)]); }
	static const StringName &name(Slot p_slot) {
		const Driver &k = driver();
		static const StringName *const names[SLOT_COUNT] = {
		&k.id,
		&k.path,
		&k.emergency,
		&k.automatic,
		&k.timetable,
		&k.completed_timetable,
		&k.service_complete,
		&k.depot,
		&k.passengers,
		&k.destination,
		&k.max_speed,
		&k.mass,
		&k.max_power,
		&k.max_accel,
		&k.service_decel,
		&k.emergency_decel,
		&k.drag_factor,
		&k.length,
		&k.speed,
		&k.controller,
		&k.odometer,
		&k.head_s,
		&k.status,
		&k.lookahead_cache,
		&k.station_approach,
		&k.horn_sequence,
		&k.horn_pending_at,
		&k.horn_emitted_at,
		&k.horn_ready_at,
		&k.passenger_events_seen,
		&k.passenger_ordered,
		&k.passenger_next_due,
		&k.passenger_lanes,
		&k.passenger_begun,
		&k.passenger_ended,
		};
		return *names[p_slot];
	}
	// The type a write is kept in: what the property holds after it.
	static Variant::Type kept_type(Slot p_slot) {
		switch (p_slot) {
		case SPEED:
			return Variant::FLOAT;
		case CONTROLLER:
			return Variant::FLOAT;
		case EMERGENCY:
			return Variant::BOOL;
		case ODOMETER:
			return Variant::FLOAT;
		case HEAD_S:
			return Variant::FLOAT;
		case LOOKAHEAD_CACHE:
			return Variant::DICTIONARY;
		case STATION_APPROACH:
			return Variant::DICTIONARY;
		case HORN_SEQUENCE:
			return Variant::INT;
		case HORN_PENDING_AT:
			return Variant::FLOAT;
		case HORN_EMITTED_AT:
			return Variant::FLOAT;
		case HORN_READY_AT:
			return Variant::FLOAT;
		default:
			return Variant::VARIANT_MAX;
		}
	}
};

} // namespace godot

String RailTrack::edge_id(int p_edge) const {
	return p_edge >= 0 && p_edge < edge_ids.size() ? edge_ids[p_edge] : String();
}

String RailTrack::point_id(int p_point) const {
	return p_point >= 0 && p_point < point_ids.size() ? point_ids[p_point] : String();
}

// The train's index in the mirror (sync_trains), -1 when it has none.
int32_t RailTrack::mirror_index(TrainView &p_train) const {
	if (p_train.mirror == TrainView::UNKNOWN) {
		const int32_t *found = train_index.getptr(String(p_train.get(TrainView::ID)));
		p_train.mirror = found ? *found : -1;
	}
	return p_train.mirror;
}

// The head edge of the train's path (index, -1 unknown) and its direction.
void RailTrack::view_head(TrainView &p_train) const {
	if (p_train.head == TrainView::UNKNOWN) {
		const Array path = p_train.get(TrainView::PATH);
		const Dictionary head_segment = path[0];
		p_train.head = edge_of(String(head_segment.get(driver().edge, driver().no_text)));
		p_train.head_dir = (int)head_segment.get(driver().dir, driver().zero);
	}
}

// What is kept of the train from its earlier turns (TrainKept), emptied when its
// core_revision changed since, keyed by its instance id (a restore makes new
// trains); null when it has no core_revision. Made before its view, when no
// view holds anything of the map (all are made and gone within one call).
TrainKept *RailTrack::kept_for(Object *p_train, const Variant &p_self) {
	if (p_train == nullptr) {
		return nullptr;
	}
	alignas(Variant) unsigned char storage[sizeof(Variant)];
	GDExtensionBool valid = false;
	gdextension_interface::variant_get_named(p_self._native_ptr(), driver().core_revision._native_ptr(), storage, &valid);
	Variant &revision_value = *reinterpret_cast<Variant *>(storage);
	const bool tracked = valid && revision_value.get_type() == Variant::INT;
	const int64_t revision = tracked ? (int64_t)revision_value : -1;
	revision_value.~Variant();
	if (!tracked) {
		return nullptr;
	}
	if (train_kept.size() >= 4096) {
		train_kept.clear(); // trains long gone: kept by id, never reused
	}
	TrainKept &kept = train_kept[(uint64_t)gdextension_interface::object_get_instance_id(p_train->_owner)];
	if (kept.revision != revision) {
		kept.known = 0;
		kept.revision = revision;
	}
	return &kept;
}

namespace {

PackedFloat64Array packed(const std::vector<double> &p_values) {
	PackedFloat64Array result;
	result.resize((int64_t)p_values.size());
	if (!p_values.empty()) {
		std::memcpy(result.ptrw(), p_values.data(), p_values.size() * sizeof(double));
	}
	return result;
}

} // namespace

// RouteDistances.distance, in the script's own cache (`p_cache`, its `cache`):
// the same keys, the same eviction at 96 stops and a native solve on a miss, as
// the script makes while the mirror is live. The caller has run its version
// check. `r_target` keeps the stop's key between calls for the same stop.
// `r_known` false: a kept entry this cannot read (the caller runs the script).
double RailTrack::stop_distance(Dictionary &p_cache, int32_t p_edge, int32_t p_dir, double p_from_s, const Dictionary &p_stop, int32_t p_block, int32_t p_stop_dir, double p_stop_s, Variant &r_target, bool &r_known) const {
	r_known = true;
	if (p_edge == p_block && p_dir == p_stop_dir) {
		const double ahead = (p_stop_s - p_from_s) * p_dir;
		return ahead >= -1.1 ? maxf(0.0, ahead) : INF;
	}
	const Driver &k = driver();
	if (r_target.get_type() == Variant::NIL) {
		// The key formats the block (its text is edge_ids[p_block]), an integer
		// direction and a float marker: the same three give the same text, so
		// it is formatted once and kept (main thread only, as drive_tail).
		const Variant direction = p_stop.get(k.direction, k.nil);
		const Variant marker = p_stop.get(k.s, k.nil);
		const bool plain = direction.get_type() == Variant::INT && marker.get_type() == Variant::FLOAT;
		StopKey memo;
		if (plain) {
			memo.block = p_block;
			memo.dir = (int64_t)direction;
			const double marker_s = marker;
			std::memcpy(&memo.s_bits, &marker_s, sizeof(marker_s));
			const auto found = stop_keys.find(memo);
			if (found != stop_keys.end()) {
				r_target = found->second;
			}
		}
		if (r_target.get_type() == Variant::NIL) {
			Array values;
			values.push_back(p_stop.get(k.block, k.nil));
			values.push_back(direction);
			values.push_back(marker);
			bool valid = false;
			Variant::evaluate(Variant::OP_MODULE, k.stop_format, values, r_target, valid);
			if (!valid || r_target.get_type() != Variant::STRING) {
				r_target = Variant();
				r_known = false;
				return INF;
			}
			if (plain) {
				if (stop_keys.size() >= 65536) {
					stop_keys.clear();
				}
				stop_keys.emplace(memo, r_target);
			}
		}
	}
	Variant kept = p_cache.get(r_target, k.nil);
	if (kept.get_type() == Variant::NIL) {
		if (p_cache.size() >= 96) {
			p_cache.clear();
		}
		kept = solve_stop(edge_ids[p_block], p_stop_dir, p_stop_s);
		p_cache[r_target] = kept;
	} else if (kept.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
		// A stop only asked whether it can be reached (RouteDistances.reaches): one
		// number, where it stands, to solve now that the distance is wanted.
		const PackedFloat64Array asked = kept;
		if (asked.size() == 1) {
			kept = solve_stop(edge_ids[p_block], p_stop_dir, asked[0]);
			p_cache[r_target] = kept;
		}
	}
	double entry_distance = INF;
	if (kept.get_type() == Variant::PACKED_FLOAT64_ARRAY) {
		const PackedFloat64Array solved = kept;
		const int64_t state = (int64_t)p_edge * 2 + (p_dir > 0 ? 1 : 0);
		entry_distance = state < solved.size() ? solved[state] : INF;
	} else if (kept.get_type() == Variant::DICTIONARY) {
		// Solved by the script (outside a step): keyed "edge|direction".
		const Dictionary solved = kept;
		entry_distance = solved.get(edge_ids[p_edge] + String("|") + String::num_int64(p_dir), INF);
	} else {
		r_known = false;
		return INF;
	}
	return entry_distance - absf(p_from_s - entry_s(p_edge, p_dir));
}

// AutomaticControl.arrival_target's key "call:block:direction", kept by call,
// block index and direction: `p_block_id` is the text that names the block
// (edge_of found the block by it), so the same three make the same text (main
// thread only, as drive_tail).
const String &RailTrack::approach_key(int64_t p_call, int32_t p_block, int32_t p_stop_dir, const String &p_block_id) const {
	const ApproachKey memo{ p_call, p_block, p_stop_dir };
	const auto found = approach_keys.find(memo);
	if (found != approach_keys.end()) {
		return found->second;
	}
	if (approach_keys.size() >= 65536) {
		approach_keys.clear();
	}
	const Driver &k = driver();
	return approach_keys.emplace(memo, String::num_int64(p_call) + k.text_colon + p_block_id + k.text_colon + String::num_int64(p_stop_dir)).first->second;
}

int RailTrack::drive_tail(Object *p_train, double p_dt, int p_reuse_slices, double p_decide_within, const Dictionary &p_stop, int p_call, int p_timetable, double p_signal_range, Dictionary p_distances) {
	if (p_train == nullptr) {
		return 0;
	}
	const Variant self(p_train);
	TrainView view(p_train, &self, kept_for(p_train, self));
	return drive_view(view, p_dt, p_reuse_slices, p_decide_within, p_stop, p_call, p_timetable, p_signal_range, p_distances);
}

int RailTrack::drive_view(TrainView &p_train, double p_dt, int p_reuse_slices, double p_decide_within, const Dictionary &p_stop, int p_call, int p_timetable, double p_signal_range, Dictionary p_distances) {
	const Driver &k = driver();
	const int32_t train = mirror_index(p_train);
	if (train < 0) {
		return 0;
	}
	const Array path = p_train.get(TrainView::PATH);
	if (path.is_empty()) {
		return 0;
	}
	const Dictionary head_segment = path[0];
	const Variant head_edge_value = head_segment.get(k.edge, k.nil);
	const String head_edge = head_edge_value;
	const int32_t head = edge_of(head_edge);
	if (head < 0 || train_path[train].empty() || train_path[train][0] != head) {
		return 0;
	}
	const int32_t dir = (int)head_segment.get(k.dir, k.zero);
	p_train.head = head;
	p_train.head_dir = dir;
	const bool has_stop = !p_stop.is_empty();
	int32_t block = -1, stop_dir = 0;
	double stop_s = 0.0;
	String block_id;
	if (has_stop) {
		block_id = p_stop.get(k.block, k.no_text);
		block = edge_of(block_id);
		if (block < 0) {
			return 0;
		}
		stop_dir = (int)p_stop.get(k.direction, k.zero);
		stop_s = p_stop.get(k.s, k.zero_real);
	}
	const double speed = p_train.get(TrainView::SPEED);
	double controller = p_train.get(TrainView::CONTROLLER);
	const double odometer = p_train.get(TrainView::ODOMETER);
	const double head_s = p_train.get(TrainView::HEAD_S);
	const double service_decel = p_train.get(TrainView::SERVICE_DECEL);
	const Dictionary depot = p_train.get(TrainView::DEPOT);
	// Depot.active(t).
	const bool depot_active = String(depot.get(k.phase, k.no_text)) == k.text_working;
	const bool hold_brake = (bool)p_train.get(TrainView::SERVICE_COMPLETE) && !depot_active;

	// The look-ahead reuse.
	if (p_reuse_slices > 1) {
		Dictionary c = p_train.get(TrainView::LOOKAHEAD_CACHE);
		const int64_t reuse_limit = (int64_t)p_reuse_slices * std::max<int64_t>(1, roundi(.05 / maxf(p_dt, .001)));
		if (!c.is_empty() && (int64_t)c.get(k.c_slices, k.zero) < reuse_limit && (int64_t)c.get(k.c_call, k.zero) == p_call && String(c.get(k.c_edge, k.no_text)) == head_edge && speed > 2.0) {
			const double moved = odometer - (double)c.get(k.c_odometer, k.zero_real);
			const double reused_stop = (double)c.get(k.c_stop_at, k.zero_real) - moved;
			const double reused_station = (double)c.get(k.c_station_distance, k.zero_real) - moved;
			if (decide_rarely(speed, reused_stop, reused_station, p_decide_within, p_reuse_slices)) {
				c[k.c_slices] = (int64_t)c.get(k.c_slices, k.zero) + 1;
				p_train.set_status(c.get(k.c_status, k.no_text));
				// Hold the decision, but keep moving the handle at its normal rate.
				controller = move_toward(controller, (double)c.get(k.c_request, k.zero_real), HANDLE_RATE * p_dt);
				if (hold_brake) {
					controller = -1.0;
				}
				p_train.set(TrainView::CONTROLLER, controller);
				return 1;
			}
		}
		p_train.set(TrainView::LOOKAHEAD_CACHE, Dictionary());
	}

	// RailTrack.drive_scan.
	const double max_speed = p_train.get(TrainView::MAX_SPEED);
	double line_limit = INF;
	for (int32_t edge : train_path[train]) {
		line_limit = minf(line_limit, edge_speed[edge]);
	}
	const double fastest = maxf(speed, minf(max_speed, line_limit));
	const double lookahead = maxf(1000.0, fastest * fastest / (2.0 * service_decel * COMFORT_FRACTION) + fastest * ANTICIPATION_SECONDS + 100.0);
	double envelope_target = maxf(0.0, minf(line_limit, max_speed) - LIMIT_MARGIN);
	bool envelope_brake = false;
	{
		if (tl_visited.size() != edge_a.size() * 2) {
			tl_visited.assign(edge_a.size() * 2, 0);
			tl_visit = 0;
		}
		if (++tl_visit == 0) {
			std::fill(tl_visited.begin(), tl_visited.end(), 0u);
			tl_visit = 1;
		}
		int32_t edge = head, edge_dir = dir;
		double distance = absf(exit_s(edge, edge_dir) - head_s);
		Step step;
		while (distance <= lookahead) {
			if (!next(edge, edge_dir, step)) {
				break;
			}
			const int32_t key = on_key(step.edge, step.dir);
			if (tl_visited[key] == tl_visit) {
				break;
			}
			tl_visited[key] = tl_visit;
			const double posted_limit = edge_speed[step.edge];
			const double limit = maxf(0.0, posted_limit - LIMIT_MARGIN);
			const double before_board = maxf(0.0, distance - 12.0);
			envelope_target = minf(envelope_target, control_curve(speed, service_decel, before_board, limit));
			envelope_brake = envelope_brake || control_urgent(speed, service_decel, distance, posted_limit);
			edge = step.edge;
			edge_dir = step.dir;
			distance += edge_length[edge];
		}
	}
	double signal_distance = 0.0;
	const int32_t signal = walk_signal(head, dir, head_s, p_signal_range, signal_distance);
	const bool signal_red = signal >= 0 && red(signal);
	const double buffer = walk_buffer(head, dir, head_s, lookahead);
	const double red_distance = walk_red(head, dir, head_s, lookahead);
	const double obstruction = walk_obstruction(head, dir, head_s, lookahead, train);

	// RailWorld._drive_automatic.
	const bool caching = p_reuse_slices > 1 && speed > 2.0;
	double stop_at = buffer - 7.0;
	String status = depot_active ? k.text_empty_stock_to + String(depot.get(k.name, k.no_text)) : k.text_running_to + String(p_train.get(TrainView::DESTINATION));
	stop_at = minf(stop_at, red_distance - 6.0);
	if (signal >= 0 && signal_red) {
		stop_at = minf(stop_at, signal_distance - 6.0);
		if (speed < 0.1) {
			status = k.waiting_for + signal_ids[signal];
		}
	}
	stop_at = minf(stop_at, obstruction - 3.0);
	double station_distance = INF;
	double station_zone = 0.0;
	if (has_stop) {
		Variant target;
		bool known = true;
		const double to_stop = stop_distance(p_distances, head, dir, head_s, p_stop, block, stop_dir, stop_s, target, known);
		if (!known) {
			return 0;
		}
		if (std::isinf(to_stop)) {
			p_train.set(TrainView::CONTROLLER, -1.0);
			p_train.set_status(String("Cannot reach stop: ") + block_id);
			return 8;
		}
		if (String(p_stop.get(k.boundary, k.no_text)) != k.text_exit) {
			stop_at = minf(stop_at, to_stop);
			station_distance = to_stop;
			station_zone = maxf(900.0, edge_length[block] + 250.0);
		}
		// A cleared route to the wrong platform is still wrong for this
		// working. Stop at its entrance; never move points on the AI's behalf.
		if (signal >= 0 && signal_cleared[signal]) {
			const std::vector<RouteEntry> &route = signal_route[signal];
			if (!route.empty()) {
				const RouteEntry &last = route.back();
				bool contains_stop = false;
				for (const RouteEntry &entry : route) {
					if (entry.edge == block && entry.dir == stop_dir) {
						contains_stop = true;
						break;
					}
				}
				if (!contains_stop) {
					if (last.edge < 0) {
						return 0;
					}
					const double onward = stop_distance(p_distances, last.edge, last.dir, entry_s(last.edge, last.dir), p_stop, block, stop_dir, stop_s, target, known);
					if (!known) {
						return 0;
					}
					if (std::isinf(onward)) {
						stop_at = minf(stop_at, signal_distance - 6.0);
						status = String("Route must serve ") + block_id;
					}
				}
			}
		}
	}
	int result = 2;
	Dictionary cache;
	if (caching && decide_rarely(speed, minf(stop_at, lookahead), station_distance, p_decide_within, p_reuse_slices)) {
		result = 6;
		cache[k.c_odometer] = odometer;
		cache[k.c_stop_at] = minf(stop_at, lookahead);
		cache[k.c_station_distance] = station_distance;
		cache[k.c_station_zone] = station_zone;
		cache[k.c_status] = status;
		cache[k.c_slices] = (int64_t)1;
		cache[k.c_edge] = head_edge_value;
		cache[k.c_call] = (int64_t)p_call;
		p_train.set(TrainView::LOOKAHEAD_CACHE, cache);
	}
	p_train.set_status(status);

	// AutomaticControl.drive with the scanned envelope.
	const bool station_is_nearest = std::isfinite(station_distance) && absf(stop_at - station_distance) < .01;
	double target_speed = minf(envelope_target, station_is_nearest ? station_curve(speed, service_decel, stop_at) : control_curve(speed, service_decel, stop_at, 0.0));
	// AutomaticControl.arrival_target.
	{
		Dictionary approach = p_train.get(TrainView::STATION_APPROACH);
		if (p_timetable != 0 || !std::isfinite(station_distance)) {
			if (!approach.is_empty()) {
				approach.clear();
			}
		} else {
			const String &key = approach_key(p_call, block, stop_dir, block_id);
			if (String(approach.get(k.a_key, k.no_text)) != key) {
				approach.clear();
			}
			// SHORT_OF_STOP: braking for a signal or a train short of the platform.
			const bool short_of_stop = stop_at < station_distance - 60.0;
			if (station_distance <= station_zone && !short_of_stop && approach.is_empty() && speed > 2.5 && (controller < -.015 || head_edge == block_id)) {
				approach = Dictionary();
				approach[k.a_key] = key;
				approach[k.a_ceiling] = maxf(2.0, speed);
				p_train.set(TrainView::STATION_APPROACH, approach);
			} else if (station_distance <= station_zone && short_of_stop && approach.is_empty() && controller < -.015) {
				// Braking for or held at that signal: noted, or the train would take the speed at which
				// it comes onto the platform's track, still gathering way, for its ceiling.
				approach = Dictionary();
				approach[k.a_key] = key;
				approach[k.a_ceiling] = max_speed;
				approach[k.a_restarting] = true;
				p_train.set(TrainView::STATION_APPROACH, approach);
			}
			if (!approach.is_empty()) {
				// A complete stand short of the berth ends the uninterrupted arrival.
				if (short_of_stop || (speed < .08 && station_distance > 60)) {
					approach[k.a_restarting] = true;
					approach[k.a_ceiling] = max_speed;
				}
				if (short_of_stop) {
					approach[k.a_held] = true;
				}
				if ((bool)approach.get(k.a_restarting, k.no)) {
					// The brake put on for that signal is not the braking for the stop: it has to come off first.
					if (!short_of_stop && controller >= -.015) {
						approach.erase(k.a_held);
					}
					if (!short_of_stop && !(bool)approach.get(k.a_held, k.no) && speed > 2.5 && controller < -.015) {
						approach.erase(k.a_restarting);
						approach[k.a_ceiling] = speed;
					}
				} else {
					const double ceiling = minf((double)approach.get(k.a_ceiling, k.zero_real), maxf(2.0, speed));
					approach[k.a_ceiling] = ceiling;
					target_speed = minf(target_speed, ceiling);
				}
			}
			target_speed = minf(target_speed, station_curve(speed, service_decel, station_distance));
		}
	}
	const bool must_brake = envelope_brake || control_urgent(speed, service_decel, stop_at, 0.0);
	double request;
	if (must_brake || (stop_at < .7 && speed < .08)) {
		controller = -1.0;
		request = -1.0;
	} else {
		if (stop_at < .7) {
			target_speed = 0.0;
		}
		const double acceleration = (target_speed - speed) / RESPONSE_SECONDS;
		const double effort = acceleration + running_resistance(speed, p_train.get(TrainView::DRAG_FACTOR));
		request = 0.0;
		if (effort >= 0) {
			request = clampd(effort / maxf(.001, traction_acceleration(speed, p_train.get(TrainView::MASS), p_train.get(TrainView::MAX_ACCEL), p_train.get(TrainView::MAX_POWER))), 0.0, 1.0);
		} else {
			request = clampd(effort / service_decel, -1.0, 0.0);
		}
		// Release the stationary holding brake before ramping traction.
		if (speed == 0.0 && controller < 0.0 && request > 0.0) {
			controller = 0.0;
		}
		controller = move_toward(controller, request, HANDLE_RATE * p_dt);
	}
	if (result == 6) {
		cache[k.c_request] = request;
	} else {
		// The script writes into whatever look-ahead the train holds.
		Dictionary current = p_train.get(TrainView::LOOKAHEAD_CACHE);
		if (!current.is_empty()) {
			current[k.c_request] = request;
		}
	}
	if (hold_brake) {
		controller = -1.0;
	}
	p_train.set(TrainView::CONTROLLER, controller);
	return result;
}

PackedFloat64Array RailTrack::step_train(Object *p_train, int p_index, double p_dt, bool p_moving, bool p_protection, bool p_geographic, Dictionary p_occupancy) {
	std::vector<double> out;
	if (p_train == nullptr) {
		out.push_back(-1.0);
	} else {
		const Variant self(p_train);
		TrainView view(p_train, &self, kept_for(p_train, self));
		step_view(view, p_index, p_dt, p_moving, p_protection, p_geographic, p_occupancy, out);
	}
	return packed(out);
}

void RailTrack::step_view(TrainView &p_train, int p_index, double p_dt, bool p_moving, bool p_protection, bool p_geographic, Dictionary p_occupancy, std::vector<double> &r_out) {
	const Driver &k = driver();
	if (p_index < 0 || (size_t)p_index >= train_path.size() || train_path[p_index].empty()) {
		r_out.push_back(-1.0);
		return;
	}
	const int32_t found = mirror_index(p_train);
	std::vector<int32_t> &edges = train_path[p_index];
	std::vector<int8_t> &dirs = train_dirs[p_index];
	// The mirror's path must be the script's: a path is contiguous from its
	// head, so the same head and the same number of edges is the same path.
	Array path = p_train.get(TrainView::PATH);
	bool same = found == p_index && path.size() == (int64_t)edges.size();
	if (same) {
		view_head(p_train);
		same = p_train.head == edges[0] && p_train.head_dir == dirs[0];
	}
	if (!same) {
		r_out.push_back(-1.0);
		return;
	}
	// The path may change below.
	p_train.head = TrainView::UNKNOWN;
	double speed = p_train.get(TrainView::SPEED);
	const double controller = p_train.get(TrainView::CONTROLLER);
	bool emergency = p_train.get(TrainView::EMERGENCY);
	double head_s = p_train.get(TrainView::HEAD_S);
	double odometer = p_train.get(TrainView::ODOMETER);
	int flags = 0;
	int32_t flagged_signal = -1;
	double hit_speed = 0.0;
	std::vector<int32_t> &held = step_held;
	held.assign(edges.begin(), edges.end());
	std::vector<int32_t> removed;
	struct Entered {
		int32_t edge, dir, point;
		bool against;
	};
	std::vector<Entered> entered;
	bool moved_head = false;

	// Train.update_speed.
	{
		double a = 0.0;
		if (emergency) {
			a -= (double)p_train.get(TrainView::EMERGENCY_DECEL);
		} else if (controller > 0.0) {
			const double max_speed = p_train.get(TrainView::MAX_SPEED);
			if (speed < max_speed) {
				a += controller * traction_acceleration(speed, p_train.get(TrainView::MASS), p_train.get(TrainView::MAX_ACCEL), p_train.get(TrainView::MAX_POWER));
			}
		} else if (controller < 0.0) {
			a += controller * (double)p_train.get(TrainView::SERVICE_DECEL);
		}
		a -= running_resistance(speed, p_train.get(TrainView::DRAG_FACTOR));
		speed = maxf(0.0, speed + a * p_dt);
	}
	double d = speed * p_dt;
	if (d > 0.0) {
		moved_head = true;
		const int32_t head = edges[0];
		const int32_t dir = dirs[0];
		// RailTrack.step_probe: an obstruction within reach.
		const double obstruction = walk_obstruction(head, dir, head_s, d + 1.0, p_index);
		if (d >= obstruction - 0.1) {
			d = maxf(0.0, obstruction - 0.1);
			if (!emergency) {
				flags |= 1;
			}
			emergency = true;
			speed = 0.0;
		}
		// Then the next signal within the distance it may still move.
		double range = d + 1.0;
		if (p_geographic && range == 5000.0) {
			range = 25000.0;
		}
		double probe_distance = 0.0;
		const int32_t probe = walk_signal(head, dir, head_s, range, probe_distance);
		if (probe >= 0 && probe_distance <= d) {
			const bool was_red = red(probe);
			flagged_signal = probe;
			if (was_red && p_protection) {
				if (!emergency) {
					flags |= 2;
				}
				emergency = true;
				speed = 0.0;
				d = maxf(0.0, probe_distance - 0.05);
			} else {
				// RailWorld._on_pass_signal, by the script, with the colour it had.
				flags |= 4 | (was_red ? 8 : 0);
			}
		}
		hit_speed = speed;
		// Train.advance.
		double remaining = d;
		odometer += d;
		while (remaining > 0.0) {
			const int32_t edge = edges[0];
			const int32_t edge_dir = dirs[0];
			const double end_s = exit_s(edge, edge_dir);
			const double to_end = absf(end_s - head_s);
			if (remaining <= to_end) {
				head_s += edge_dir * remaining;
				remaining = 0.0;
			} else {
				remaining -= to_end;
				Step step;
				if (!next(edge, edge_dir, step)) {
					head_s = end_s;
					speed = 0.0;
					odometer -= remaining; // didn't actually travel past the buffer
					if (hit_speed > 1.5) {
						flags |= 16;
					}
					break;
				}
				const int32_t node = edge_dir > 0 ? edge_b[edge] : edge_a[edge];
				edges.insert(edges.begin(), step.edge);
				dirs.insert(dirs.begin(), (int8_t)step.dir);
				Dictionary segment;
				segment[k.edge] = edge_keys[step.edge];
				segment[k.dir] = (int64_t)step.dir;
				path.push_front(segment);
				head_s = entry_s(step.edge, step.dir);
				entered.push_back({ step.edge, step.dir, node_point[node], step.against });
			}
		}
		// Train._trim_tail.
		double rest = p_train.get(TrainView::LENGTH);
		for (size_t i = 0; i < edges.size(); i++) {
			const double available = i == 0 ? absf(head_s - entry_s(edges[0], dirs[0])) : edge_length[edges[i]];
			if (rest <= available) {
				if (i + 1 < edges.size()) {
					removed.assign(edges.begin() + i + 1, edges.end());
					edges.resize(i + 1);
					dirs.resize(i + 1);
					path.resize((int64_t)i + 1);
				}
				break;
			}
			rest -= available;
		}
	}
	p_train.set(TrainView::SPEED, speed);
	if (moved_head) {
		p_train.set(TrainView::HEAD_S, head_s);
		p_train.set(TrainView::ODOMETER, odometer);
		if (emergency) {
			p_train.set(TrainView::EMERGENCY, true);
		}
	}
	// RailWorld.step after a moving train's step: the script's occupancy (free
	// the edges it held, then take every edge it is on) and the mirror's.
	if (p_moving) {
		// The keys and the id as the Variants a String would make (edge_keys).
		const Variant &id_value = p_train.get(TrainView::ID);
		const String train_id = id_value;
		const Variant holder_id = id_value.get_type() == Variant::STRING ? id_value : Variant(train_id);
		for (int32_t edge : held) {
			const Variant holder = p_occupancy.get(edge_keys[edge], k.nil);
			if (holder.get_type() != Variant::NIL && String(holder) == train_id) {
				p_occupancy.erase(edge_keys[edge]);
			}
		}
		for (int32_t edge : edges) {
			p_occupancy[edge_keys[edge]] = holder_id;
		}
		train_head[p_index] = head_s;
		for (int32_t edge : held) {
			if (occupant[edge] == p_index) {
				occupant[edge] = -1;
			}
		}
		for (int32_t edge : edges) {
			occupant[edge] = p_index;
		}
	}
	r_out.push_back(flags);
	r_out.push_back(flagged_signal);
	r_out.push_back(hit_speed);
	r_out.push_back((double)removed.size());
	for (int32_t edge : removed) {
		r_out.push_back(edge);
	}
	r_out.push_back((double)entered.size());
	for (const Entered &e : entered) {
		r_out.push_back(e.edge);
		r_out.push_back(e.dir);
		r_out.push_back(e.point);
		r_out.push_back(e.against ? 1.0 : 0.0);
	}
}

namespace {

// Train.cancel_departure_horns (DepartureCues.cancel), writing only what changes.
void cancel_horns(TrainView &p_train) {
	const Driver &k = driver();
	const double pending = p_train.get(TrainView::HORN_PENDING_AT);
	if (pending >= 0) {
		p_train.set(TrainView::HORN_SEQUENCE, (int64_t)p_train.get(TrainView::HORN_SEQUENCE) + 1);
		p_train.set(TrainView::HORN_EMITTED_AT, -1.0);
	}
	if (pending != -1.0) {
		p_train.set(TrainView::HORN_PENDING_AT, -1.0);
	}
	if ((double)p_train.get(TrainView::HORN_READY_AT) != -1.0) {
		p_train.set(TrainView::HORN_READY_AT, -1.0);
	}
}

// `+= 1` on a lookahead_stats entry, as GDScript adds.
void count_decision(Dictionary &p_stats, const Variant &p_key) {
	const Driver &k = driver();
	Variant result;
	bool valid = false;
	Variant::evaluate(Variant::OP_ADD, p_stats.get(p_key, k.zero), k.one, result, valid);
	p_stats[p_key] = result;
}

inline bool is_number(const Variant &p_value) {
	return p_value.get_type() == Variant::INT || p_value.get_type() == Variant::FLOAT;
}

inline bool is_text(const Variant &p_value) {
	return p_value.get_type() == Variant::STRING || p_value.get_type() == Variant::STRING_NAME;
}

// Timetable.release_time; false when the script would read something else.
bool release_time(const Variant &p_timetable, const Dictionary &p_stop, int64_t p_call, double &r_release) {
	const Driver &k = driver();
	const double departure = named(p_timetable, k.departure);
	const double passenger_release = named(p_timetable, k.passenger_release);
	if (p_call == 0) {
		r_release = maxf(departure, passenger_release);
		return true;
	}
	const Variant minutes = p_stop.get(k.minutes_from_origin, k.nil);
	const Variant dwell = p_stop.get(k.dwell_minutes, k.nil);
	const Array arrivals = named(p_timetable, k.actual_arrivals);
	if (!is_number(minutes) || !is_number(dwell) || p_call >= arrivals.size() || arrivals[p_call].get_type() != Variant::FLOAT) {
		return false;
	}
	const double planned_departure = (departure + (double)minutes * 60.0) + (double)dwell * 60.0;
	r_release = maxf(passenger_release, maxf(planned_departure, (double)arrivals[p_call] + (double)dwell * 60.0));
	return true;
}

// The status _drive_automatic keeps for a dwell to `p_release` (_dwell_status),
// when it is current; false when the script would format it again.
bool dwell_memo(TrainView &p_train, double p_release, int64_t p_call, const Dictionary &p_dwell_status, Variant &r_status) {
	const Driver &k = driver();
	const Variant memo_value = p_dwell_status.get(p_train.get(TrainView::ID), k.nil);
	if (memo_value.get_type() != Variant::ARRAY) {
		return false;
	}
	const Array memo = memo_value;
	if (memo.size() < 3 || memo[0].get_type() != Variant::FLOAT || (double)memo[0] != p_release || memo[1].get_type() != Variant::BOOL || (bool)memo[1] != (p_call == 0)) {
		return false;
	}
	r_status = memo[2];
	return true;
}

// _drive_automatic's hold at a call before its release (`p_now`, the clock),
// with the status the script keeps: false for anything else.
bool dwell_status(TrainView &p_train, const Variant &p_timetable, const Dictionary &p_stop, int64_t p_call, double p_now, const Dictionary &p_dwell_status, Variant &r_status) {
	double release;
	return release_time(p_timetable, p_stop, p_call, release) && p_now + 0.000001 < release && dwell_memo(p_train, release, p_call, p_dwell_status, r_status);
}

// One write of Passengers.update's walk of the door lanes: `p_target` (an
// Array or a Dictionary, shared with the script) at `key` takes `value`.
struct DoorWrite {
	Variant target;
	Variant key;
	Variant value;
};

// One slice of Passengers.update's door phases (OPEN_SECONDS and CLOSE_SECONDS
// 3): the train at rest on its platform road, its events indexed in order. When
// an event begins or ends in it (the next due reached), the walk of the lanes
// the script makes, planned: its writes in its order and the new next due.
struct DoorSlice {
	double elapsed = 0.0;
	double duration = 0.0;
	bool open = false; // still opening, exchanging or closing after the slice
	bool walked = false;
	double next_due = 0.0;
	std::vector<DoorWrite> writes;
};

inline bool is_int(const Variant &p_value) {
	return p_value.get_type() == Variant::INT;
}

// Passengers.update's walk (passenger_ordered, the next due reached), read but
// not written: every value it reads is checked to be what the walk reads
// without an error (an integer state, index, car and seat in range, a number
// for a time, text for a kind, a number for a count), else false and nothing
// planned (the script walks, and fails as it would). States set earlier in the
// walk are read as set (`states`, by the event's dictionary itself, as is_same
// tells it); the counts change in order through Variant arithmetic, as `+=` and
// `-=` do. passenger_begun and passenger_ended are two arrays (_index_events
// makes each anew), else the script reads one lane's begun back as its ended.
bool door_walk(TrainView &p_train, const Dictionary &p_passengers, DoorSlice &r_slice) {
	const Driver &k = driver();
	const Variant &lanes_value = p_train.get(TrainView::PASSENGER_LANES);
	const Variant &begun_value = p_train.get(TrainView::PASSENGER_BEGUN);
	const Variant &ended_value = p_train.get(TrainView::PASSENGER_ENDED);
	const Variant events_value = p_passengers.get(k.events, k.nil);
	if (lanes_value.get_type() != Variant::ARRAY || begun_value.get_type() != Variant::ARRAY || ended_value.get_type() != Variant::ARRAY || events_value.get_type() != Variant::ARRAY || UtilityFunctions::is_same(begun_value, ended_value)) {
		return false;
	}
	const Array lanes = lanes_value;
	const Array begun_list = begun_value;
	const Array ended_list = ended_value;
	const Array events = events_value;
	const int64_t lane_count = lanes.size();
	// Written as the script writes them (no typed or read-only array between).
	if (begun_list.size() < lane_count || ended_list.size() < lane_count || begun_list.is_typed() || ended_list.is_typed() || begun_list.is_read_only() || ended_list.is_read_only()) {
		return false;
	}
	const double elapsed = r_slice.elapsed;
	double due = INF;
	// Room for the writes, so that growing the list never copies them (a Variant
	// is copied, not moved, when a vector grows).
	r_slice.writes.reserve(32);
	Variant counts[3]; // onboard, boarded, alighted, once read
	bool counted = false;
	std::vector<std::pair<Variant, int64_t>> states;
	auto state_of = [&](const Variant &p_event, const Dictionary &p_e, int64_t &r_state) -> bool {
		for (const std::pair<Variant, int64_t> &planned : states) {
			if (UtilityFunctions::is_same(planned.first, p_event)) {
				r_state = planned.second;
				return true;
			}
		}
		const Variant state = p_e.get(k.e_state, k.nil);
		if (!is_int(state)) {
			return false;
		}
		r_state = state;
		return true;
	};
	auto set_state = [&](const Variant &p_event, const Dictionary &p_e, int64_t p_state) {
		for (std::pair<Variant, int64_t> &planned : states) {
			if (UtilityFunctions::is_same(planned.first, p_event)) {
				planned.second = p_state;
				r_slice.writes.push_back({ p_e, k.e_state, p_state });
				return;
			}
		}
		states.push_back({ p_event, p_state });
		r_slice.writes.push_back({ p_e, k.e_state, p_state });
	};
	// events[ids[p_at]], a dictionary.
	auto event_at = [&](const Array &p_ids, int64_t p_at, Variant &r_event, Dictionary &r_e) -> bool {
		if (p_at < 0 || p_at >= p_ids.size()) {
			return false;
		}
		const Variant id = p_ids[p_at];
		if (!is_int(id)) {
			return false;
		}
		const int64_t at = id;
		if (at < 0 || at >= events.size()) {
			return false;
		}
		r_event = events[at];
		if (r_event.get_type() != Variant::DICTIONARY) {
			return false;
		}
		r_e = r_event;
		return true;
	};
	// p.cars[e.car].<p_list> (seats or ids) and e.seat in it.
	auto seat_of = [&](const Dictionary &p_e, const Variant &p_list, Variant &r_list, int64_t &r_seat) -> bool {
		const Variant car = p_e.get(k.e_car, k.nil);
		const Variant seat = p_e.get(k.e_seat, k.nil);
		const Variant cars_value = p_passengers.get(k.cars, k.nil);
		if (!is_int(car) || !is_int(seat) || cars_value.get_type() != Variant::ARRAY) {
			return false;
		}
		const Array cars = cars_value;
		const int64_t c = car;
		if (c < 0 || c >= cars.size() || cars[c].get_type() != Variant::DICTIONARY) {
			return false;
		}
		r_list = Dictionary(cars[c]).get(p_list, k.nil);
		if (r_list.get_type() != Variant::ARRAY) {
			return false;
		}
		const Array list = r_list;
		r_seat = seat;
		return r_seat >= 0 && r_seat < list.size() && !list.is_typed() && !list.is_read_only();
	};
	auto count = [&](int p_which, const Variant &p_key, Variant::Operator p_op) -> bool {
		if (!counted) {
			counts[0] = p_passengers.get(k.onboard, k.nil);
			counts[1] = p_passengers.get(k.boarded, k.nil);
			counts[2] = p_passengers.get(k.alighted, k.nil);
			counted = true;
		}
		if (!is_number(counts[p_which])) {
			return false;
		}
		Variant result;
		bool valid = false;
		Variant::evaluate(p_op, counts[p_which], k.one, result, valid);
		if (!valid) {
			return false;
		}
		counts[p_which] = result;
		r_slice.writes.push_back({ p_passengers, p_key, result });
		return true;
	};
	for (int64_t lane = 0; lane < lane_count; lane++) {
		const Variant ids_value = lanes[lane];
		const Variant begun_at = begun_list[lane];
		const Variant ended_at = ended_list[lane];
		if (ids_value.get_type() != Variant::ARRAY || !is_int(begun_at) || !is_int(ended_at)) {
			return false;
		}
		const Array ids = ids_value;
		const int64_t size = ids.size();
		// The cursors as read: an integer written back unchanged over the same
		// integer changes nothing (an untyped, writable array: checked above), so
		// only a cursor that moved is written.
		const int64_t begun_read = begun_at;
		int64_t begun = begun_read;
		while (begun < size) {
			Variant event;
			Dictionary e;
			int64_t state;
			if (begun < 0 || !event_at(ids, begun, event, e) || !state_of(event, e, state)) {
				return false;
			}
			if (state == 0) {
				const Variant begin = e.get(k.e_begin, k.nil);
				if (!is_number(begin)) {
					return false;
				}
				if (elapsed < (double)begin) {
					due = minf(due, (double)begin);
					break;
				}
				set_state(event, e, 1);
				const Variant kind = e.get(k.e_kind, k.nil);
				if (!is_text(kind)) {
					return false;
				}
				if (String(kind) == k.text_alight) {
					Variant seats;
					int64_t seat;
					if (!seat_of(e, k.seats, seats, seat)) {
						return false;
					}
					r_slice.writes.push_back({ seats, seat, (int64_t)-1 });
				}
			}
			begun++;
		}
		if (begun != begun_read) {
			r_slice.writes.push_back({ begun_list, lane, begun });
		}
		const int64_t ended_read = ended_at;
		int64_t ended = ended_read;
		while (ended < begun) {
			Variant event;
			Dictionary e;
			int64_t state;
			if (ended < 0 || !event_at(ids, ended, event, e) || !state_of(event, e, state)) {
				return false;
			}
			if (state == 1) {
				const Variant end = e.get(k.e_end, k.nil);
				if (!is_number(end)) {
					return false;
				}
				if (elapsed < (double)end) {
					due = minf(due, (double)end);
					break;
				}
				// Passengers._finish.
				set_state(event, e, 2);
				const Variant kind = e.get(k.e_kind, k.nil);
				if (!is_text(kind)) {
					return false;
				}
				if (String(kind) == k.text_board) {
					Variant seats, numbers;
					int64_t seat, number_seat;
					if (!seat_of(e, k.seats, seats, seat) || !seat_of(e, k.ids, numbers, number_seat)) {
						return false;
					}
					r_slice.writes.push_back({ seats, seat, e.get(k.e_destination, k.nil) });
					r_slice.writes.push_back({ numbers, number_seat, e.get(k.e_id, k.nil) });
					if (!e.has(k.e_destination) || !e.has(k.e_id) || !count(0, k.onboard, Variant::OP_ADD) || !count(1, k.boarded, Variant::OP_ADD)) {
						return false;
					}
				} else if (!count(0, k.onboard, Variant::OP_SUBTRACT) || !count(2, k.alighted, Variant::OP_ADD)) {
					return false;
				}
			}
			ended++;
		}
		if (ended != ended_read) {
			r_slice.writes.push_back({ ended_list, lane, ended });
		}
	}
	r_slice.walked = true;
	r_slice.next_due = due;
	return true;
}

// Whether the slice is one of those; nothing is changed.
bool door_slice(TrainView &p_train, const Dictionary &p_passengers, double p_dt, DoorSlice &r_slice) {
	const Driver &k = driver();
	if ((double)p_train.get(TrainView::SPEED) > .05) {
		return false; // Passengers._cancel
	}
	const Array path = p_train.get(TrainView::PATH);
	const Variant road = p_passengers.get(k.road, k.nil);
	if (path.is_empty()) {
		return false;
	}
	const Variant &head_value = path[0];
	if (head_value.get_type() != Variant::DICTIONARY || !is_text(road)) {
		return false;
	}
	const Variant head_edge = Dictionary(head_value).get(k.edge, k.nil);
	if (!is_text(head_edge) || String(head_edge) != String(road)) {
		return false; // Passengers._cancel
	}
	const Variant elapsed = p_passengers.get(k.elapsed, k.nil);
	const Variant duration = p_passengers.get(k.duration, k.nil);
	const Variant next_due = p_train.get(TrainView::PASSENGER_NEXT_DUE);
	if (!is_number(elapsed) || !is_number(duration) || !is_number(next_due) || !(bool)p_train.get(TrainView::PASSENGER_ORDERED)) {
		return false;
	}
	// The event index is current (else the script indexes the events again).
	if (!UtilityFunctions::is_same(p_train.get(TrainView::PASSENGER_EVENTS_SEEN), p_passengers.get(k.events, k.nil))) {
		return false;
	}
	r_slice.elapsed = (double)elapsed + maxf(0.0, p_dt);
	r_slice.duration = duration;
	if (r_slice.elapsed >= (double)next_due && !door_walk(p_train, p_passengers, r_slice)) {
		return false; // an event begins or ends, and the walk is the script's
	}
	r_slice.open = r_slice.elapsed < r_slice.duration;
	// What the slice or the door hold after it reads.
	if (r_slice.open ? !is_number(p_passengers.get(k.onboard, k.nil)) : !p_passengers.has(k.revision)) {
		return false;
	}
	return true;
}

// The slice's changes to the passenger record (and the walk's, in its order).
void door_apply(TrainView &p_train, Dictionary p_passengers, const DoorSlice &p_slice) {
	const Driver &k = driver();
	p_passengers[k.elapsed] = p_slice.elapsed;
	p_passengers[k.door_open] = clampd(minf(p_slice.elapsed / 3.0, (p_slice.duration - p_slice.elapsed) / 3.0), 0.0, 1.0);
	p_passengers[k.phase] = p_slice.elapsed < 3.0 ? k.opening : (p_slice.elapsed >= p_slice.duration - 3.0 ? k.closing : k.exchange);
	if (p_slice.walked) {
		for (const DoorWrite &write : p_slice.writes) {
			if (write.target.get_type() == Variant::ARRAY) {
				Array target = write.target;
				target[(int64_t)write.key] = write.value;
			} else {
				Dictionary target = write.target;
				target[write.key] = write.value;
			}
		}
		p_train.set(TrainView::PASSENGER_NEXT_DUE, p_slice.next_due);
	}
	if (!p_slice.open) {
		p_passengers[k.phase] = k.ready;
		p_passengers[k.door_open] = 0.0;
		Variant revision;
		bool valid = false;
		Variant::evaluate(Variant::OP_ADD, p_passengers.get(k.revision, k.nil), k.one, revision, valid);
		p_passengers[k.revision] = revision;
	}
}

// RailWorld's passenger-door hold before the move, doors still open. Its status
// formats the seconds left with %.0f: a rounding to whole seconds (to nearest,
// whatever its tie rule, or toward zero) changes only at multiples of a half, so
// every value strictly inside the same half-second interval (here at least 1e-6
// from both ends, under 1e8) formats the same digits. The text the format made
// for one such value is kept by that interval and the integer count aboard
// (`p_texts`, main thread only, as drive_tail); anything else is formatted.
void door_hold(TrainView &p_train, const Dictionary &p_passengers, const DoorSlice &p_slice, std::unordered_map<ExchangeTextKey, String, ExchangeTextKeyHash> &p_texts) {
	const Driver &k = driver();
	p_train.set(TrainView::CONTROLLER, -1.0);
	const double remaining = maxf(0.0, p_slice.duration - p_slice.elapsed);
	const Variant onboard = p_passengers.get(k.onboard, k.nil);
	ExchangeTextKey key;
	bool keyed = false;
	if (remaining < 1e8 && onboard.get_type() == Variant::INT) {
		const double twice = remaining * 2.0;
		const double half = std::floor(twice);
		if (twice - half > 2e-6 && (half + 1.0) - twice > 2e-6) {
			key.half = (int64_t)half;
			key.onboard = onboard;
			keyed = true;
			const auto found = p_texts.find(key);
			if (found != p_texts.end()) {
				p_train.set_status(found->second);
				return;
			}
		}
	}
	Array values;
	values.push_back(remaining);
	values.push_back(onboard);
	Variant text;
	bool valid = false;
	Variant::evaluate(Variant::OP_MODULE, k.exchange_status, values, text, valid);
	if (keyed && valid && text.get_type() == Variant::STRING) {
		if (p_texts.size() >= 4096) {
			p_texts.clear();
		}
		p_texts.emplace(key, String(text));
	}
	p_train.set_status(text);
}

} // namespace

// _drive_automatic at a call after its release, doors shut. A dispatcher hold
// on the train (`p_holds`): its status is PriorityDispatch.hold_reason, asked
// of the script (`p_hold_status`, which only reads) where _drive_automatic asks
// it, first; when it says something the train waits with it (DepartureCues
// cancelled), as there. Without a hold, or when it says nothing: a signal on its
// head's road in its direction (else the script looks for a route it holds
// there). The starter (next_signal) at danger or none: the train waits. Clear,
// in service (`p_horns`): the departure horns sound (DepartureCues.update) until
// both calls have finished. The slice they finish in, and after the service the
// departure itself, are the script's: false, nothing changed, as for anything else.
bool RailTrack::released_wait(TrainView &p_train, double p_now, double p_signal_range, const Dictionary &p_holds, const Callable &p_hold_status, bool p_horns) {
	const Driver &k = driver();
	if (p_holds.has(p_train.get(TrainView::ID))) {
		if (!p_hold_status.is_valid()) {
			return false;
		}
		const Variant reason = p_hold_status.call(p_train.holder());
		if (reason.get_type() != Variant::STRING) {
			return false;
		}
		if (!String(reason).is_empty()) {
			cancel_horns(p_train);
			p_train.set_status(reason);
			p_train.set(TrainView::CONTROLLER, -1.0);
			return true;
		}
	}
	const Array path = p_train.get(TrainView::PATH);
	if (path.is_empty()) {
		return false;
	}
	const Variant &head_value = path[0];
	if (head_value.get_type() != Variant::DICTIONARY) {
		return false;
	}
	const Dictionary head = head_value;
	const Variant head_edge = head.get(k.edge, k.nil);
	const Variant head_dir = head.get(k.dir, k.nil);
	if (!is_text(head_edge) || !is_number(head_dir)) {
		return false;
	}
	const int32_t edge = edge_of(String(head_edge));
	const int64_t dir = head_dir;
	if (edge < 0 || (dir != 1 && dir != -1) || (double)head_dir != (double)dir) {
		return false;
	}
	const int32_t key = on_key(edge, (int32_t)dir);
	if (on_offsets[key] == on_offsets[key + 1]) {
		return false;
	}
	// RailWorld.next_signal, natively (it leaves the same last signal).
	tl_signal = walk_signal(edge, (int32_t)dir, (double)p_train.get(TrainView::HEAD_S), p_signal_range, tl_distance);
	const int32_t starter = tl_signal;
	if (starter < 0 || red(starter)) {
		cancel_horns(p_train);
		p_train.set_status(starter < 0 ? k.awaiting_route : Variant(k.waiting_for + signal_ids[starter]));
		p_train.set(TrainView::CONTROLLER, -1.0);
		return true;
	}
	if (!p_horns) {
		return false;
	}
	// The doors are shut and the service not complete: DepartureCues.update(t, now, true).
	const double ready_at = p_train.get(TrainView::HORN_READY_AT);
	const bool begin = ready_at < 0;
	if (p_now >= (begin ? (p_now + 3.5) + 1.15 : ready_at)) {
		return false;
	}
	if (begin) {
		p_train.set(TrainView::HORN_SEQUENCE, (int64_t)p_train.get(TrainView::HORN_SEQUENCE) + 1);
		p_train.set(TrainView::HORN_EMITTED_AT, p_now);
		p_train.set(TrainView::HORN_PENDING_AT, p_now + 3.5);
		p_train.set(TrainView::HORN_READY_AT, (p_now + 3.5) + 1.15);
	} else {
		const double pending = p_train.get(TrainView::HORN_PENDING_AT);
		if (pending >= 0 && p_now >= pending) {
			p_train.set(TrainView::HORN_SEQUENCE, (int64_t)p_train.get(TrainView::HORN_SEQUENCE) + 1);
			p_train.set(TrainView::HORN_EMITTED_AT, pending);
			p_train.set(TrainView::HORN_PENDING_AT, -1.0);
		}
	}
	p_train.set_status(k.horns_status);
	p_train.set(TrainView::CONTROLLER, -1.0);
	return true;
}

void RailTrack::run_train(TrainView &p_train, int p_index, double p_dt, int p_reuse_slices, double p_decide_within, double p_signal_range, const Dictionary &p_distances, bool p_protection, bool p_geographic, const Dictionary &p_occupancy, Dictionary &p_stats, double p_now, const Dictionary &p_dwell_status, bool p_depots, const Dictionary &p_holds, const Callable &p_hold_status, std::vector<double> &r_out) {
	const Driver &k = driver();
	r_out.clear();
	// RailWorld.step's turn, step by step, for an automatic train in one of the
	// states below; anything else is the script's (stage -1, nothing changed).
	if (!(bool)p_train.get(TrainView::AUTOMATIC) || (bool)p_train.get(TrainView::EMERGENCY)) {
		r_out.push_back(-1.0);
		return;
	}
	const Variant timetable_value = p_train.get(TrainView::TIMETABLE);
	Object *timetable = timetable_value.get_type() == Variant::OBJECT ? (Object *)timetable_value : nullptr;
	const Variant finished_value = p_train.get(TrainView::COMPLETED_TIMETABLE);
	const bool completed = finished_value.get_type() != Variant::NIL;
	Object *finished = completed && finished_value.get_type() == Variant::OBJECT ? (Object *)finished_value : nullptr;
	// In service: no completed timetable and the service not complete; after
	// it, both (the completed timetable a Timetable).
	if (timetable == nullptr || (completed && finished == nullptr) || (bool)p_train.get(TrainView::SERVICE_COMPLETE) != completed) {
		r_out.push_back(-1.0);
		return;
	}
	const Dictionary depot = p_train.get(TrainView::DEPOT);
	const Dictionary passengers = p_train.get(TrainView::PASSENGERS);
	if (passengers.is_empty()) {
		r_out.push_back(-1.0); // Passengers.setup
		return;
	}
	const Variant phase_value = passengers.get(k.phase, k.nil);
	if (!is_text(phase_value)) {
		r_out.push_back(-1.0);
		return;
	}
	const String phase = phase_value;
	const bool doors = phase == k.text_opening || phase == k.text_exchange || phase == k.text_closing;
	const Array stops = named(timetable_value, k.stops);
	const int64_t call = named(timetable_value, k.index);
	if (call < 0 || call >= stops.size()) {
		r_out.push_back(-1.0);
		return;
	}
	const Variant &stop_value = stops[call];
	if (stop_value.get_type() != Variant::DICTIONARY) {
		r_out.push_back(-1.0);
		return;
	}
	const Dictionary stop = stop_value;
	const bool at_stop = named(timetable_value, k.at_stop);
	const bool complete = at_stop && call == stops.size() - 1; // Timetable.complete
	// At a reversing call whose change of ends is still to come (sim/reversal.gd:
	// the player's train handed to the AI there), the script's turn changes ends.
	if (at_stop) {
		const Variant reverse = stop.get(k.reverse, k.nil);
		if (reverse.get_type() == Variant::BOOL && (bool)reverse && !(bool)stop.get(k.reversed, k.no)) {
			r_out.push_back(-1.0);
			return;
		}
	}
	enum Kind {
		RUNNING, // between its calls, from its depot to its origin, or empty stock to its stabling road
		DWELLING, // at a call before its release, doors shut
		EXCHANGING, // at a call before its release, doors open
		STABLED, // in its stabling road
		UNLOADING, // at its terminus before the empty-stock working
		STARTING, // at a call of its empty-stock working, before its release or waiting for its starter
	} kind;
	if (!completed) {
		// Depot.update changes nothing with no depot working and the service not
		// complete, nor (DepotStarts.update) while the service runs from its depot
		// to its origin. Doors open only at a call.
		bool positioning = false;
		if (!depot.is_empty()) {
			const Variant depot_phase = depot.get(k.phase, k.nil);
			positioning = is_text(depot_phase) && String(depot_phase) == k.text_positioning;
		}
		if ((!depot.is_empty() && !(positioning && !at_stop)) || complete || (doors && !at_stop)) {
			r_out.push_back(-1.0);
			return;
		}
		kind = !at_stop ? RUNNING : (doors ? EXCHANGING : DWELLING);
	} else {
		// After the service, Passengers.update returns at once in a depot
		// working or stabled, and Depot.update in a working until its timetable
		// is complete, or stabled. A working starts with the doors shut.
		const Variant depot_phase_value = depot.get(k.phase, k.nil);
		if (!is_text(depot_phase_value)) {
			r_out.push_back(-1.0);
			return;
		}
		const String depot_phase = depot_phase_value;
		if (depot_phase == k.text_working && !at_stop && !doors) {
			kind = RUNNING;
		} else if (depot_phase == k.text_stabled && complete && !doors) {
			kind = STABLED;
		} else if (depot_phase == k.text_unloading && complete) {
			kind = UNLOADING;
		} else if (depot_phase == k.text_working && at_stop && !complete && !doors) {
			kind = STARTING;
		} else {
			r_out.push_back(-1.0);
			return;
		}
	}
	int drive = 0;
	if (kind == RUNNING) {
		if ((bool)named(timetable_value, k.missed_stop)) {
			r_out.push_back(-1.0);
			return;
		}
		// Timetable.stop_ahead while running is the call itself; not at a stop
		// (or after the service), so DepartureCues.cancel first.
		cancel_horns(p_train);
		drive = drive_view(p_train, p_dt, p_reuse_slices, p_decide_within, stop, (int)call, 0, p_signal_range, p_distances);
		if (drive == 0) {
			r_out.push_back(-1.0);
			return;
		}
		if (drive == 1) {
			count_decision(p_stats, k.reused);
		} else if (drive != 8) {
			count_decision(p_stats, k.computed);
			if (drive == 6) {
				count_decision(p_stats, k.cached);
			}
		}
	} else if (kind == DWELLING) {
		// Passengers.update returns at once while moving, on a call whose
		// exchange is done, or at the origin more than a minute before departure.
		const double speed = p_train.get(TrainView::SPEED);
		const Variant visit = passengers.get(k.visit, k.nil);
		const bool visited = is_number(visit) && (double)visit == (double)call;
		double release;
		if (!(speed > .001 || visited || (call == 0 && p_now < (double)named(timetable_value, k.departure) - 60.0)) || !release_time(timetable_value, stop, call, release)) {
			r_out.push_back(-1.0);
			return;
		}
		if (p_now + 0.000001 < release) {
			Variant status;
			if (!dwell_memo(p_train, release, call, p_dwell_status, status)) {
				r_out.push_back(-1.0);
				return;
			}
			cancel_horns(p_train);
			p_train.set_status(status);
			p_train.set(TrainView::CONTROLLER, -1.0);
		} else if (!released_wait(p_train, p_now, p_signal_range, p_holds, p_hold_status, true)) {
			r_out.push_back(-1.0);
			return;
		}
	} else if (kind == STARTING) {
		// _drive_automatic after the service (the horns cancelled first) at a
		// call of the depot working: its dwell before the release, or waiting
		// for its starter (its departure is the script's).
		double release;
		if (!release_time(timetable_value, stop, call, release)) {
			r_out.push_back(-1.0);
			return;
		}
		if (p_now + 0.000001 < release) {
			Variant status;
			if (!dwell_memo(p_train, release, call, p_dwell_status, status)) {
				r_out.push_back(-1.0);
				return;
			}
			cancel_horns(p_train);
			p_train.set_status(status);
			p_train.set(TrainView::CONTROLLER, -1.0);
		} else if (!released_wait(p_train, p_now, p_signal_range, p_holds, p_hold_status, false)) {
			r_out.push_back(-1.0);
			return;
		}
	} else if (kind == EXCHANGING) {
		// Passengers.update's door slice, _drive_automatic's dwell, then the
		// door hold while the doors stay open (its status the last written).
		DoorSlice slice;
		Variant status;
		if (!door_slice(p_train, passengers, p_dt, slice) || !dwell_status(p_train, timetable_value, stop, call, p_now, p_dwell_status, status)) {
			r_out.push_back(-1.0);
			return;
		}
		door_apply(p_train, passengers, slice);
		cancel_horns(p_train);
		if (slice.open) {
			door_hold(p_train, passengers, slice, exchange_texts);
		} else {
			p_train.set_status(status);
			p_train.set(TrainView::CONTROLLER, -1.0);
		}
	} else {
		// STABLED and UNLOADING: _drive_automatic's complete timetable (horns
		// cancelled, the brake held, no status with a depot working).
		if (kind == UNLOADING) {
			// Passengers.update on the completed timetable: the door slice, or
			// nothing while moving or on the call whose exchange is done.
			DoorSlice slice;
			if (doors) {
				if (!door_slice(p_train, passengers, p_dt, slice)) {
					r_out.push_back(-1.0);
					return;
				}
			} else {
				const Variant visit = passengers.get(k.visit, k.nil);
				const bool visited = is_number(visit) && (double)visit == (double)(int64_t)named(finished_value, k.index);
				if (!(!(bool)named(finished_value, k.at_stop) || visited || (double)p_train.get(TrainView::SPEED) > .001)) {
					r_out.push_back(-1.0);
					return;
				}
			}
			// Depot.update: nothing for a service leaving the map or without
			// depots; else its status until the release (then the script
			// looks for a stabling road).
			const Variant boundary = stop.get(k.boundary, k.nil);
			const bool exits = is_text(boundary) && String(boundary) == k.text_exit;
			const bool unloading = !exits && p_depots;
			if (unloading) {
				const Variant release = depot.get(k.release, k.nil);
				if (!is_number(release) || !(p_now < (double)release)) {
					r_out.push_back(-1.0);
					return;
				}
			}
			if (doors) {
				door_apply(p_train, passengers, slice);
			}
			cancel_horns(p_train);
			if (doors && slice.open) {
				door_hold(p_train, passengers, slice, exchange_texts);
			} else {
				if (unloading) {
					p_train.set_status((bool)depot.get(k.waiting, k.no) ? k.waiting_status : k.unloading_status);
				}
				p_train.set(TrainView::CONTROLLER, -1.0);
			}
		} else {
			cancel_horns(p_train);
			p_train.set(TrainView::CONTROLLER, -1.0);
		}
	}
	// The move (any door hold applied above).
	const double previous = p_train.get(TrainView::ODOMETER);
	const bool moving = (double)p_train.get(TrainView::SPEED) > 0 || (double)p_train.get(TrainView::CONTROLLER) > 0;
	std::vector<double> &step = step_scratch;
	step.clear();
	step_view(p_train, p_index, p_dt, moving, p_protection, p_geographic, p_occupancy, step);
	if (step[0] < 0.0) {
		r_out.push_back(1.0);
		r_out.push_back(drive);
		return;
	}
	const bool moved = (double)p_train.get(TrainView::ODOMETER) > previous + 0.000001;
	// Timetable.observe: nothing on a complete timetable; at a call, only on
	// leaving it; running, only on its call's block in the call's direction.
	bool observe = false;
	if (kind == DWELLING || kind == EXCHANGING || kind == STARTING) {
		observe = moved;
	} else if (kind == RUNNING) {
		observe = true;
		const Array path = p_train.get(TrainView::PATH);
		const Variant *head_value = path.is_empty() ? nullptr : &path[0];
		if (head_value != nullptr && head_value->get_type() == Variant::DICTIONARY) {
			const Dictionary head_segment = *head_value;
			const Variant head_edge = head_segment.get(k.edge, k.nil);
			const Variant block = stop.get(k.block, k.nil);
			const Variant head_dir = head_segment.get(k.dir, k.nil);
			const Variant stop_dir = stop.get(k.direction, k.nil);
			if (is_number(head_dir) && is_number(stop_dir) && is_text(head_edge) && is_text(block)) {
				observe = String(head_edge) == String(block) && (double)head_dir == (double)stop_dir;
				// On the call's block: Timetable.observe acts only with the head
				// inside the arrival window (RailWorld.arrival_window: 1.1 m either
				// side of the marker for an automatic train), past it, or at or past
				// an exit boundary's marker. More than 2 m short of the marker it
				// changes nothing, and _timetable_turn then rewrites the same
				// service_complete (no status: running, the call is not the last
				// one reached), so the script need not be asked.
				const Variant marker = stop.get(k.s, k.nil);
				if (observe && marker.get_type() == Variant::FLOAT && ((double)marker - (double)p_train.get(TrainView::HEAD_S)) * (double)stop_dir > 2.0) {
					observe = false;
				}
			}
		}
	}
	// step_train's events: flags, or edges entered (routes seen, points run through).
	const int64_t removed = (int64_t)step[3];
	const bool events = step[0] != 0.0 || step[4 + removed] != 0.0;
	r_out.push_back(2.0);
	r_out.push_back(drive);
	r_out.push_back(observe ? 1.0 : 0.0);
	r_out.push_back(moved ? 1.0 : 0.0);
	r_out.push_back(events ? 1.0 : 0.0);
	r_out.insert(r_out.end(), step.begin(), step.end());
}

PackedFloat64Array RailTrack::run_trains(Array p_trains, int p_from, double p_dt, int p_reuse_slices, double p_decide_within, double p_signal_range, Dictionary p_distances, bool p_protection, bool p_geographic, Dictionary p_occupancy, Dictionary p_stats, double p_now, Dictionary p_dwell_status, bool p_depots, Dictionary p_holds, Callable p_hold_status) {
	std::vector<double> one;
	std::vector<double> out;
	const int64_t count = p_trains.size();
	int64_t quiet = 0;
	for (int64_t i = p_from < 0 ? 0 : p_from; i < count; i++) {
		const Variant train = p_trains[i];
		Object *object = train.get_type() == Variant::OBJECT ? (Object *)train : nullptr;
		one.clear();
		if (object == nullptr) {
			one.push_back(-1.0);
		} else {
			TrainView view(object, &train, kept_for(object, train));
			run_train(view, (int)i, p_dt, p_reuse_slices, p_decide_within, p_signal_range, p_distances, p_protection, p_geographic, p_occupancy, p_stats, p_now, p_dwell_status, p_depots, p_holds, p_hold_status, one);
		}
		// Done here: nothing for the script.
		if (one[0] == 2.0 && one[2] == 0.0 && one[4] == 0.0) {
			quiet++;
			continue;
		}
		out.push_back((double)i);
		out.push_back((double)quiet);
		out.insert(out.end(), one.begin(), one.end());
		return packed(out);
	}
	out.push_back((double)count);
	out.push_back((double)quiet);
	return packed(out);
}
