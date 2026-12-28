// Native mirror of the track for the "walk the track ahead of a train" work
// (Phase 1 of the native core, 30 Nov 2026). See README.md.
//
// Static data (topology, lengths, speed limits, signal positions) is handed over
// once. Dynamic data is kept in step by sim/rail_world.gd:
//   - signal state (cleared, owned, locked route) at every script change;
//   - block occupancy whenever the script rebuilds or moves its own occupancy;
//   - route direction claims whenever the script rebuilds its route index.
// Point positions are NOT copied: each switch keeps a handle to the script's own
// switch Dictionary and reads `reversed` from it, so they can never be stale.
//
// Every query repeats the script's arithmetic in the same order on doubles, so
// results are bit-identical to sim/rail_world.gd and sim/automatic_control.gd.
#pragma once

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/templates/hash_map.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/string.hpp>
#include <godot_cpp/variant/variant.hpp>

#include <cstdint>
#include <functional>
#include <map>
#include <mutex>
#include <unordered_map>
#include <utility>
#include <vector>

namespace godot {

class TrainView; // rail_track.cpp: one train's properties during its turn

// One train's properties kept from one turn to the next (TrainView, perf): the
// first COUNT slots of a TrainView, as read while the train's core_revision was
// `revision` (`known`: those read so far). Train.core_revision grows with every
// assignment of these properties, so while it holds each is still the value
// read (a Dictionary, Array or object held is the same one, changed in place or
// not). Kept by the train's instance id; on the stepping thread only.
struct TrainKept {
	static constexpr int COUNT = 18;
	int64_t revision = -1;
	uint64_t known = 0;
	Variant values[COUNT];
};

// The passenger-exchange status text, kept by the half-second interval of the
// seconds left and the count aboard (rail_track.cpp, door_hold).
struct ExchangeTextKey {
	int64_t half = 0;
	int64_t onboard = 0;
	bool operator==(const ExchangeTextKey &p_other) const { return half == p_other.half && onboard == p_other.onboard; }
};
struct ExchangeTextKeyHash {
	size_t operator()(const ExchangeTextKey &p_key) const { return std::hash<uint64_t>()((uint64_t)p_key.half * 0x9E3779B97F4A7C15ull ^ (uint64_t)p_key.onboard); }
};

class RailTrack : public RefCounted {
	GDCLASS(RailTrack, RefCounted);

	struct RouteEntry {
		int32_t edge;
		int32_t point; // switch index, -1 when the entry holds no point
		int8_t dir;
		bool reversed;
	};
	struct Point {
		int32_t trunk, normal, reverse;
		int32_t node;
		double clearance;
		double standing; // the same for a train on the trunk (a loop that leads to both mains)
		Dictionary state; // the script's own switch Dictionary
	};
	struct Step {
		int32_t edge;
		int32_t dir;
		bool against;
	};

	// --- static ---
	std::vector<int32_t> edge_a, edge_b;
	std::vector<double> edge_length, edge_speed;
	std::vector<int8_t> edge_allowed;
	std::vector<int64_t> edge_hash;
	std::vector<int32_t> node_offsets, node_edges, node_point;
	std::vector<Point> points;
	std::vector<int32_t> signal_edge;
	std::vector<int8_t> signal_dir;
	std::vector<double> signal_s;
	std::vector<int64_t> signal_hash;
	std::vector<int32_t> on_offsets, on_signals; // signals on (edge, dir), in script order
	HashMap<String, int32_t> edge_index, signal_index, point_index;
	PackedStringArray edge_ids, signal_ids, point_ids;
	std::vector<Variant> edge_keys; // edge_ids[i] as a Variant, for dictionary keys and values
	std::vector<Variant> signal_keys; // signal_ids[i] as a StringName Variant, for dictionary lookups
	std::vector<Variant> signal_names; // signal_ids[i] as a String Variant, for dictionary keys

	// --- dynamic ---
	std::vector<uint8_t> signal_cleared, signal_owned, signal_cancel;
	// Who owns each locked route and where it leads (signal index, -1 for a
	// buffer or none): for dispatch_planner.approach_signals.
	std::vector<String> signal_owner;
	std::vector<int32_t> signal_destination;
	std::vector<std::vector<RouteEntry>> signal_route;
	std::vector<int32_t> routed, routed_slot;
	std::vector<int32_t> occupant; // edge -> train index, -1 when free
	std::vector<std::vector<int32_t>> train_path;
	std::vector<std::vector<int8_t>> train_dirs; // travel direction on each path edge
	std::vector<double> train_head, train_length;
	HashMap<String, int32_t> train_index;
	std::vector<uint8_t> claims; // edge -> 1 (dir +1 locked) | 2 (dir -1 locked)
	std::vector<int32_t> claimed;
	// The rest of RailWorld's route index (_edge_claims, _point_claims,
	// _section_claims, _section_directions), built in the script's own order.
	std::vector<int32_t> edge_section; // single-line section of an edge, -1 none
	PackedStringArray section_names;
	std::vector<uint8_t> signal_automatic;
	std::vector<int32_t> listed; // RailWorld._route_signals, in its order
	std::vector<uint8_t> is_listed;
	std::vector<int32_t> edge_claim, point_claim; // -> signal index, -1 none
	std::vector<int32_t> point_claimed;
	std::vector<int8_t> section_dir; // 0 = no entry
	std::vector<int32_t> section_order;
	std::vector<std::vector<int32_t>> section_claims; // [section * 2 + (dir > 0)]
	inline int64_t route_stamp(int32_t p_signal) const;

	// trains_through: marked states (edge * 2 + (dir > 0)) by mask number; and the
	// states of each train's path and of every route that may be committed to it,
	// made once for a stamp.
	std::vector<std::vector<uint8_t>> masks;
	std::vector<int32_t> gate_signals;
	std::vector<std::vector<int32_t>> train_ways, train_chain; // (the signals of its approach chain)
	std::vector<int32_t> gate_ways;
	int64_t ways_stamp = -1;
	void collect_ways(double p_range);

	// sim/route_distances.gd: reverse shortest paths over directed track states
	// (edge * 2 + (dir > 0)), by topology alone. One solve per stop, kept.
	mutable bool stops_indexed = false;
	mutable std::vector<int32_t> incoming_offsets, incoming_from, outgoing_offsets, outgoing_to;
	std::vector<int32_t> edge_place; // set_places
	mutable std::vector<double> incoming_length;
	mutable std::mutex stop_mutex;
	// Finished solves by their exact question (block, direction and the marker's
	// bits): solve_stop is a pure function of these and of the layout, and the
	// script's own cache of 96, emptied whenever it is full, asked nine of ten again
	// (26 Dec 2026). Two generations of SOLVES_KEPT: the older one goes when the
	// newer is full. An array is shared, not copied.
	struct SolveKey {
		int32_t target = -1;
		uint64_t s_bits = 0;
		bool operator==(const SolveKey &p_other) const { return target == p_other.target && s_bits == p_other.s_bits; }
	};
	struct SolveKeyHash {
		size_t operator()(const SolveKey &p_key) const { return std::hash<uint64_t>()(p_key.s_bits ^ ((uint64_t)(uint32_t)p_key.target * 0x9E3779B97F4A7C15ull)); }
	};
	static const size_t SOLVES_KEPT = 384;
	mutable std::unordered_map<SolveKey, PackedFloat64Array, SolveKeyHash> solves, solves_older;
	mutable int64_t solves_asked = 0, solves_made = 0;
	// Whether a state (edge * 2 + (dir > 0)) reaches a stop's block in its direction:
	// where solve_stop is finite, wherever on the block the stop is. By target state.
	mutable std::unordered_map<int32_t, std::vector<bool>> reaching;
	// way_kind's answers for every state, by target state; made for one detour.
	mutable std::unordered_map<int32_t, std::vector<uint8_t>> kinds;
	mutable double kinds_detour = -1.0;
	void index_stops() const;
	int32_t edge_of(const String &p_edge) const;
	inline bool point_reversed(int32_t p_point) const;
	inline bool next(int32_t p_edge, int32_t p_dir, Step &r_step) const;
	inline double exit_s(int32_t p_edge, int32_t p_dir) const { return p_dir > 0 ? edge_length[p_edge] : 0.0; }
	inline double entry_s(int32_t p_edge, int32_t p_dir) const { return p_dir > 0 ? 0.0 : edge_length[p_edge]; }
	inline int32_t on_key(int32_t p_edge, int32_t p_dir) const { return p_edge * 2 + (p_dir > 0 ? 1 : 0); }
	bool red(int32_t p_signal) const;
	void store_signal(int32_t p_signal, bool p_cleared, bool p_owned, bool p_cancel, const Array &p_route);
	double walk_buffer(int32_t p_edge, int32_t p_dir, double p_head_s, double p_max) const;
	int32_t walk_signal(int32_t p_edge, int32_t p_dir, double p_head_s, double p_max, double &r_distance) const;
	double walk_red(int32_t p_edge, int32_t p_dir, double p_head_s, double p_horizon) const;
	double walk_obstruction(int32_t p_edge, int32_t p_dir, double p_head_s, double p_horizon, int32_t p_train) const;
	void convert_path(const Array &p_path, std::vector<int32_t> &r_edges, std::vector<int8_t> &r_dirs) const;
	bool near_point(int32_t p_train, int32_t p_point) const;
	bool release_quiet(int32_t p_signal, const Dictionary &p_signals, const Dictionary &p_occupancy) const;

protected:
	static void _bind_methods();

public:
	// Static hand-over, in this order.
	// Edges whose speed limit changed with the time of day; nothing here is kept from a limit.
	void set_limits(const PackedStringArray &p_ids, const PackedFloat64Array &p_speeds);
	void set_edges(const PackedStringArray &p_ids, const PackedInt32Array &p_a, const PackedInt32Array &p_b, const PackedFloat64Array &p_lengths, const PackedFloat64Array &p_speeds, const PackedInt32Array &p_allowed, const PackedInt64Array &p_hashes);
	void set_nodes(const PackedInt32Array &p_offsets, const PackedInt32Array &p_edges);
	void set_points(const PackedStringArray &p_ids, const PackedInt32Array &p_nodes, const PackedInt32Array &p_trunk, const PackedInt32Array &p_normal, const PackedInt32Array &p_reverse, const PackedFloat64Array &p_clearances, const Array &p_states);
	void set_standing(const PackedFloat64Array &p_standing);
	void set_signals(const PackedStringArray &p_ids, const PackedInt32Array &p_edges, const PackedInt32Array &p_dirs, const PackedFloat64Array &p_s, const PackedInt64Array &p_hashes, const PackedInt32Array &p_order);

	// Dynamic state.
	void sync_signals(const Dictionary &p_signals);
	void set_signal(const String &p_id, bool p_cleared, bool p_owned, bool p_cancel, const Array &p_route);
	// Listed signals RailWorld._release_routes has anything to do for, in order.
	PackedInt32Array release_candidates() const;
	// Those of them its loop would change, from the script's own signals and
	// occupancy (see release_quiet), in the same order.
	PackedInt32Array release_changes(const Dictionary &p_signals, const Dictionary &p_occupancy) const;
	void set_signal_flags(const String &p_id, bool p_cleared, bool p_owned);
	void set_signal_link(const String &p_id, const String &p_owner, const String &p_destination);
	// dispatch_planner.approach_signals: the chain of signals ahead of a train
	// through clear automatic routes, as (signal index, distance) pairs.
	PackedFloat64Array approach_signals(const String &p_edge, int p_dir, double p_head_s, double p_range, const String &p_train) const;
	// The trains a question about one place can concern (dispatch_planner's walks
	// over every train's path and committed routes). `add_mask` marks edges and
	// directions once and gives their number; `trains_through` lists, in order, the
	// trains with any of them on their path or on a route that may be committed to
	// them. It may name a train the script then finds not concerned, never fewer:
	// the script's own walk still decides. `p_stamp`: the script's signal-write
	// count; nothing else it reads changes while that is the same.
	int add_mask(const PackedStringArray &p_edges, const PackedInt32Array &p_dirs);
	void set_gates(const PackedStringArray &p_signals);
	PackedInt32Array trains_through(int p_mask, int64_t p_stamp, double p_range);
	// The listed routes' roads that a mask marks, in the order of the routes and then
	// along each: (signal, edge) pairs. And the first train with a signal in its
	// approach chain, -1 for none (dispatch_planner._road_owners).
	PackedInt32Array routes_over(int p_mask) const;
	int first_approaching(int p_signal, int64_t p_stamp, double p_range);
	PackedInt64Array solve_counts() const;
	int64_t signal_stamp() const;
	// RailWorld.step's fingerprint over the script's own signal dictionaries:
	// [sum of _route_stamp, routed signals, sum of the cleared/owned/cancel terms].
	PackedInt64Array script_route_stamp(const Dictionary &p_signals) const;
	// RailWorld.step's relisting: `p_target` is cleared and given every signal
	// with a route, id -> the signal's own dictionary, in the order of `p_signals`.
	void list_routed(const Dictionary &p_signals, Dictionary p_target) const;
	// script_route_stamp and then list_routed, in one pass over the signals (for
	// a step that lists the routes again whatever the fingerprint).
	PackedInt64Array stamp_and_list(const Dictionary &p_signals, Dictionary p_target) const;
	PackedInt64Array stamp_values(const Array &values, Dictionary p_target) const;
	// stamp_and_list's list and list_routes of it from the mirror's own routed signals; answers
	// signal_stamp. No signal is read, and an unchanged list is left as it is (rail_track.cpp).
	int64_t list_from_mirror(const Dictionary &p_signals, Dictionary p_target);
	// RailWorld.step's first pass (also active_trains() then occupancy() outside a
	// step): the trains whose lifecycle is "active", in the order of `p_trains`,
	// and in `p_occupancy` (empty) each edge of their paths -> the train's id.
	Array list_active(const Dictionary &p_trains, Dictionary p_occupancy) const;
	// list_active, and sync_trains of its list in the same pass.
	Array list_active_sync(const Dictionary &p_trains, Dictionary p_occupancy);
	// ServiceLifecycle.update's walk, read only: the scheduled trains, and the
	// active ones the walk might change (see rail_track.cpp), each in order.
	bool lifecycle_scan(const Dictionary &p_trains, Array p_scheduled, Array p_attention) const;
	void rebuild_claims();
	void set_sections(const PackedStringArray &p_names, const PackedInt32Array &p_edge_sections, const PackedInt32Array &p_automatic);
	void list_routes(const PackedStringArray &p_signals);
	void list_route(const String &p_signal);
	void unlist_route(const String &p_signal);
	// RailWorld._index_route_claims. `p_plain`: every signal in signal order (the
	// script outside a step); otherwise the listed signals in listed order.
	// Returns the sum of the script's route stamps.
	int64_t rebuild_index(bool p_plain);
	int claim_conflict(const String &p_edge, const String &p_point) const;
	PackedInt32Array conflicting(const String &p_edge, const String &p_point, int p_dir, const String &p_excluded) const;
	Dictionary single_line_directions() const;
	// Writes the index into RailWorld's own claim dictionaries, as the script
	// would have left them at its last rebuild.
	void export_index(Dictionary p_edges, Dictionary p_points, Dictionary p_directions, Dictionary p_sections, Dictionary p_section_directions) const;
	bool index_matches(const Dictionary &p_edges, const Dictionary &p_points, const Dictionary &p_sections, const Dictionary &p_section_directions, const Array &p_listed) const;
	void sync_trains(const Array &p_trains);
	void move_train(int p_train, const Array &p_path, double p_head_s);

	// Queries.
	bool is_red(const String &p_signal) const;
	double distance_to_buffer(const String &p_edge, int p_dir, double p_head_s, double p_max) const;
	int next_signal(const String &p_edge, int p_dir, double p_head_s, double p_max) const;
	double last_distance() const;
	int last_signal() const;
	double distance_to_red(const String &p_edge, int p_dir, double p_head_s, double p_horizon) const;
	double distance_to_obstruction(const String &p_edge, int p_dir, double p_head_s, double p_horizon, const String &p_train) const;
	PackedFloat64Array drive_scan(const String &p_edge, int p_dir, double p_head_s, const String &p_train, double p_speed, double p_max_speed, double p_service_decel, double p_signal_range) const;
	// RailWorld._train_near_switch: 1 near, 0 clear, -1 train or point unknown.
	int train_near_point(const String &p_train, const String &p_point) const;
	// Active trains (indices, in order) inside the clearance zone of a point.
	PackedInt32Array trains_near_point(const String &p_point) const;
	// RouteDistances._solve and one lookup in its result.
	PackedFloat64Array solve_stop(const String &p_block, int p_stop_dir, double p_stop_s) const;
	bool reaches(const String &p_edge, int p_dir, const String &p_block, int p_stop_dir) const;
	int way_kind(const String &p_edge, int p_dir, const String &p_block, int p_stop_dir, double p_detour) const;
	void set_places(const PackedInt32Array &p_places);
	PackedInt32Array places_on_way(const String &p_edge, int p_dir, const String &p_block, int p_stop_dir) const;
	bool knows_edge(const String &p_edge) const;
	double solved_entry(const PackedFloat64Array &p_solved, const String &p_edge, int p_dir) const;
	double step_probe(const String &p_edge, int p_dir, double p_head_s, double p_distance, const String &p_train, bool p_geographic) const;

	// Checks against the script state (test aid).
	bool occupancy_matches(const Dictionary &p_occupancy, const Array &p_trains) const;
	bool claims_match(const Dictionary &p_directions) const;
	bool signals_match(const Dictionary &p_signals) const;

	// Arrival estimates (DispatchPrediction.arrival_seconds) for every active
	// train against one target, for priority_dispatch.conflict. `p_rows` holds
	// eight values a train: its chainage as the estimate reads it, its chainage
	// as conflict reads it, direction, length, speed, cruise speed, acceleration
	// and the wait before it can leave (below zero: no timetable). `p_offsets`
	// bounds each train's remaining calls in `p_places` / `p_adds`. `p_frame` is
	// empty, the second line's base, length, north and south, or the compiled
	// link network of several lines (LineFrames.packed / LineFrames.network).
	void set_arrivals(const PackedFloat64Array &p_rows, const PackedInt32Array &p_offsets, const PackedFloat64Array &p_places, const PackedFloat64Array &p_adds, const PackedFloat64Array &p_frame);
	// For each train its estimate to `p_target`, then for each train its
	// chainage as seen from `p_from` (LineFrames.seen).
	PackedFloat64Array arrivals(double p_target, double p_from) const;
	// DispatchForecastInput.claims: the platform roads on the listed routes, in
	// the order the script first meets them, each with the last listed signal
	// (index) whose route holds it.
	Dictionary platform_claims() const;

	// The automatic driver and the move of a train, natively (Kerala Round the
	// Clock fast-forward job, 4 Dec 2026). Both read and write the script's own
	// Train (properties, its path Array, lookahead_cache and station_approach
	// Dictionaries) with the script's arithmetic in the script's order, so the
	// railway is the same to the bit; see sim/rail_world.gd.
	//
	// RailWorld._drive_automatic after its early checks (timetable, dwell, holds,
	// horns): the look-ahead reuse, the track scan, the stop distance, the status
	// and AutomaticControl.drive. `p_stop` is the scheduled stop ({} without a
	// timetable), `p_call` the timetable index (-1 without), `p_timetable` -1 no
	// timetable, 0 running, 1 at a stop, `p_distances` RouteDistances' own cache
	// (after its version check). Returns 1 decision reused, 2 computed, 6
	// computed and kept for reuse, 8 next call unreachable, 0 when the train, its
	// head edge or its stop is unknown here (the caller then runs the script;
	// nothing was changed but the look-ahead the script would clear anyway).
	int drive_tail(Object *p_train, double p_dt, int p_reuse_slices, double p_decide_within, const Dictionary &p_stop, int p_call, int p_timetable, double p_signal_range, Dictionary p_distances);
	// RailWorld._step_train after its departure-blocked check, with the occupancy
	// update RailWorld.step makes after it when `p_moving` (speed or handle above
	// zero before the step), to the mirror and to the script's own occupancy
	// `p_occupancy`. Returns what only the script can do, in its order:
	// [0] flags (-1: unknown train, nothing changed): 1 a safety stop event, 2 a
	// protection stop at a red signal (signal in [1]), 4 the train passed the
	// signal in [1] (8: it was red), 16 it hit a buffer above 1.5 m/s (speed in
	// [2]); [3] the number of edges the tail left, then their indices; then the
	// number of edges entered, then for each: edge, direction, point (-1 none),
	// 1 if run through against the point.
	PackedFloat64Array step_train(Object *p_train, int p_index, double p_dt, bool p_moving, bool p_protection, bool p_geographic, Dictionary p_occupancy);
	String edge_id(int p_edge) const;
	String point_id(int p_point) const;
	// RailWorld.step's turn of each train in `p_trains` (its active trains),
	// from `p_from`, for every automatic train out of emergency in one of these
	// states. In service: running between its calls (no missed one) or from
	// its depot to its origin (DepotStarts); at a call before its release
	// (Timetable.release_time against `p_now`, the clock, with the status the
	// script keeps in `p_dwell_status`), its doors shut or in a passenger
	// exchange in which no door event begins or ends; at a call after its
	// release, doors shut, and a signal on its head's road: held by the
	// dispatcher (`p_holds`; its status is `p_hold_status`, the script's
	// PriorityDispatch.hold_reason, asked at the same point of the turn), or
	// waiting for its starter or sounding the departure horns (the slice they
	// finish in is the script's). After the service
	// (`p_depots`: the world has depots): unloading at its terminus before the
	// release of its depot working, at a call of that working before its
	// release or waiting for its starter, running empty to its stabling road, or
	// stabled. For such a train Passengers.update and Depot.update change only
	// the door slice and the status; this does that, cancels or sounds its
	// departure horns and drives it (drive_tail, the decision counted in
	// `p_stats`, lookahead_stats) or holds it, applies the door hold, then moves
	// it (step_train), as the script does. It stops at the first train the
	// script must finish: [0] its index (the count when none), [1] trains
	// finished here before it, [2] stage: -1 nothing done (the script's whole
	// turn), 1 driven or held only (the script moves it), 2 moved as well; then
	// for stage 2: [3] the drive code (0 held), [4] 1 when Timetable.observe may
	// act (running on its call's block, or leaving its stop), [5] 1 when the
	// train moved, [6] 1 when step_train has events for the script, [7...]
	// step_train's result.
	PackedFloat64Array run_trains(Array p_trains, int p_from, double p_dt, int p_reuse_slices, double p_decide_within, double p_signal_range, Dictionary p_distances, bool p_protection, bool p_geographic, Dictionary p_occupancy, Dictionary p_stats, double p_now, Dictionary p_dwell_status, bool p_depots, Dictionary p_holds, Callable p_hold_status);

private:
	// One train of run_trains; writes the stage and what follows it.
	void run_train(TrainView &p_train, int p_index, double p_dt, int p_reuse_slices, double p_decide_within, double p_signal_range, const Dictionary &p_distances, bool p_protection, bool p_geographic, const Dictionary &p_occupancy, Dictionary &p_stats, double p_now, const Dictionary &p_dwell_status, bool p_depots, const Dictionary &p_holds, const Callable &p_hold_status, std::vector<double> &r_out);
	// run_train's wait at a call after its release (see run_trains).
	bool released_wait(TrainView &p_train, double p_now, double p_signal_range, const Dictionary &p_holds, const Callable &p_hold_status, bool p_horns);
	// drive_tail and step_train (its result into `r_out`) on a train's view.
	int drive_view(TrainView &p_train, double p_dt, int p_reuse_slices, double p_decide_within, const Dictionary &p_stop, int p_call, int p_timetable, double p_signal_range, Dictionary p_distances);
	void step_view(TrainView &p_train, int p_index, double p_dt, bool p_moving, bool p_protection, bool p_geographic, Dictionary p_occupancy, std::vector<double> &r_out);
	int32_t mirror_index(TrainView &p_train) const;
	void view_head(TrainView &p_train) const;
	// The train's kept properties, current for its core_revision (emptied when
	// that changed), or null for an object without one (then all is read).
	std::unordered_map<uint64_t, TrainKept> train_kept;
	TrainKept *kept_for(Object *p_train, const Variant &p_self);
	std::vector<double> step_scratch; // run_train's step_view result
	std::vector<int32_t> step_held; // step_view's edges held before the move
	// RouteDistances.distance for drive_tail, in the script's own cache.
	double stop_distance(Dictionary &p_cache, int32_t p_edge, int32_t p_dir, double p_from_s, const Dictionary &p_stop, int32_t p_block, int32_t p_stop_dir, double p_stop_s, Variant &r_target, bool &r_known) const;
	mutable std::vector<uint8_t> edge_platform; // 0 unknown, 1 no, 2 a platform road
	// RouteDistances' cache key of a stop ("%s|%d|%.6f" of its block, direction
	// and marker), by block index, direction and the marker's bits.
	struct StopKey {
		int32_t block = -1;
		int64_t dir = 0;
		uint64_t s_bits = 0;
		bool operator==(const StopKey &p_other) const { return block == p_other.block && dir == p_other.dir && s_bits == p_other.s_bits; }
	};
	struct StopKeyHash {
		size_t operator()(const StopKey &p_key) const { return std::hash<uint64_t>()(p_key.s_bits ^ ((uint64_t)(uint32_t)p_key.block << 32) ^ (uint64_t)p_key.dir * 0x9E3779B97F4A7C15ull); }
	};
	mutable std::unordered_map<StopKey, Variant, StopKeyHash> stop_keys;
	// AutomaticControl.arrival_target's key text, by call, block index and direction.
	struct ApproachKey {
		int64_t call = 0;
		int32_t block = -1;
		int32_t dir = 0;
		bool operator==(const ApproachKey &p_other) const { return call == p_other.call && block == p_other.block && dir == p_other.dir; }
	};
	struct ApproachKeyHash {
		size_t operator()(const ApproachKey &p_key) const { return std::hash<uint64_t>()((uint64_t)p_key.call * 0x9E3779B97F4A7C15ull ^ ((uint64_t)(uint32_t)p_key.block << 8) ^ (uint64_t)(uint32_t)p_key.dir); }
	};
	mutable std::unordered_map<ApproachKey, String, ApproachKeyHash> approach_keys;
	const String &approach_key(int64_t p_call, int32_t p_block, int32_t p_stop_dir, const String &p_block_id) const;
	std::unordered_map<ExchangeTextKey, String, ExchangeTextKeyHash> exchange_texts; // door_hold's status texts
	PackedFloat64Array arrival_rows, arrival_places, arrival_adds, arrival_frame;
	PackedInt32Array arrival_offsets;
	double frame_seen(double p_x, double p_from) const;
	static double network_seen(const double *p_net, int64_t p_size, double p_x, double p_from);
	static double network_links(const double *p_net, double p_x, double p_from);
};

} // namespace godot
