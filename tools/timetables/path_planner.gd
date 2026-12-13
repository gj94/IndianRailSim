extends RefCounted
## Offline train-path planner for an authored operating day (26 Nov 2026).
## Trains are inserted in precedence order. A later (lower-ranked) train never
## disturbs an earlier one: it is given booked holds at its own calls so that
## it is overtaken in a loop, crosses opposing trains at crossing stations and
## keeps a headway behind the train ahead. The result is a booked plan only;
## the live dispatcher still decides every route.
##
## Station model (from the railway): roads per direction that can hold the
## train, and whether each inter-station segment is single line. Runs of
## single-line segments between stations with at least two roads are single
## blocks, which hold one train at a time.

const HEADWAY := 180.0       # seconds between same-direction trains at a station
## A Vande Bharat gets a clear road: a lower-ranked train must be this far
## ahead of it at every station, or stand in a loop while it passes (Nov 2026).
const VB_CLEAR := 330.0
const LONG_STAND := 2700.0   # seconds; single booked waits beyond this cost extra
const BLOCK_MARGIN := 60.0   # seconds a single-line block stays protected after clearing
const MAX_ITERATIONS := 400

var stations: Array = []     # {code, s, roads={1:n,-1:n}, total}
var single: Array = []       # single[i] true when station i..i+1 is single line
var speeds: Array = []       # m/s allowance for segment i at its full line speed
var lines: Array = []        # m/s line speed of segment i
## Speed restrictions by running direction: {1: [[from, to, limit m/s]], -1: [...]}.
var restrictions := {1: [], -1: []}
var direction := 1           # running direction of the train being timed
var accel := .3              # m/s² of the train being timed, for restriction losses
var planned: Array = []      # fixed train plans
var axis_limit := INF        # chainages from here on belong to the second line
var unresolved: Array = []
var log: Array = []      # every resolved conflict, for authoring reports
## Terminal platforms (Round the Clock, 4 Dec 2026). Off (empty) for every other
## day. At the stations listed (station index -> most trains present at once),
## a train that starts there holds a platform from `terminal_lead` seconds before
## it leaves (its rake comes out of the depot to board), and a train that ends
## there holds one for `terminal_clear` seconds after it arrives (unloading and
## clearing to the depot); both count in the station's capacity like standing
## trains, and the limit there is never more than the listed number. Without it
## the planner saw a terminal as empty, so departures and arrivals bunched at
## Thiruvananthapuram Central and Ernakulam and their rakes waited for platforms.
var terminal_capacity := {}
var terminal_lead := 720.0
var terminal_clear := 480.0
## Count trains booked to stop against the platform faces (Round the Clock,
## 4 Dec 2026): the dispatcher receives a train with a booked stop, a technical
## one to cross or be overtaken included, only on a road with a platform
## (sim/receiving_berths.gd); a loop without one takes only a passing train.
## Off: every usable road counts, as before. Kumbalam has three roads and one
## face: a mail booked to cross a local standing there waited outside, up to
## 31 minutes.
var face_limits := false
## Several lines (the new day, 5 Dec 2026). Only trains with `general` (built from
## a route over any lines, kerala_overtakes.gd route rows) use these; with none
## planned, the planner is unchanged.
## A general train's nodes are given (`gnodes`), each with `dir`, its running
## direction on its own line's axis; across a junction a node carries `leg_m` and
## `leg_mps` (the run from the node before, timed at that speed and `leg_share`).
## Same-direction rules apply where two trains' nodes run the same way, single
## line blocks by the station pairs they cover, whichever way each train runs.
## Single-line junction sections (station index pair "a|b", a < b) that are not
## neighbours in the station list.
var pair_single := {}
## Time-of-day limits by running direction: [from, to, day m/s, night m/s, length
## factor] (the Walayar ghat: night from 18:00 to 06:00; line B is longer).
var timed := {1: [], -1: []}
var clock := 0.0
## Terminal platforms counted only when a general train is planned (code index ->
## most trains at once), as terminal_capacity.
var general_terminals := {}

## Single legs across a junction that the station model does not carry (the new
## day, 6 Dec 2026): station index pairs [a, b] whose nodes follow each other in
## a train's path, whichever kind it is (Ernakulam Jn-D cabin: every train to or
## from the Kottayam line at Ernakulam Jn; it was booked as double line). A train
## holds the leg from leaving the first to reaching the second. They take no part
## in the planning of any train: separate_legs() looks at the finished plan.
var legs: Array = []
const LEG_MARGIN := 60.0     # seconds the leg stays protected behind a train that ran out over it
const LEG_GIVE_WAY := 600.0  # seconds: the longest stand booked to keep two trains apart on a leg
## Opposing pairs left booked over a leg together by separate_legs(): {leg, into, out, time}.
var legs_left: Array = []
## The refuge road (7 Dec 2026, the dispatcher's rule refuge_road,
## priority_dispatch._refuge_wanted). At a double-line station where a train held
## there has no loop long enough to stand in, on either side, it stands on the
## other line's main, that line's way through the station. The dispatcher drops an
## overtake there while a train of the other line is due; the planner booked such
## overtakes anyway, and the road choice (kerala_overtakes.choose_road) put every
## held train on the other line's main before any loop of that side. With this on:
## a train is passed at such a station only when no opposing train is planned there
## from REFUGE_MARGIN before it arrives to REFUGE_MARGIN after it leaves; each
## stand booked there is recorded (`refuges`) and its node marked `refuge_clear`;
## an opposing train planned later may not pass the station in a recorded stand's
## window (it is held before it), so earlier plans never move. Off: as before.
## Needs each station's `refuge` (kerala_overtakes.world_stations) and each
## train's `length`.
var refuge_road := false
## Parts of the rule, for trials: `refuge_avoid` keeps overtakes away from such a
## station while opposing trains are planned there; `refuge_hold_later` holds an
## opposing train planned later clear of a recorded stand. With both off the plan is
## as without the rule, and only the stands are marked (for the road choice).
var refuge_avoid := true
var refuge_hold_later := true
const REFUGE_MARGIN := 120.0
## Stands booked on the other line's main: {train, station, dir, from, to}.
var refuges: Array = []
## Running times from the trains' own physics (7 Dec 2026, physics_booking.gd). Off
## (null): a train is timed between stations by a share of the line speed with a
## start and a stop allowance, as before. On: a train whose request carries `sim`
## (the Train the sim runs) and `sim_key` (physics_booking.train_key) is timed from
## each stop (or the first station it passes after a portal) to the next stop by
## booker.booked(): its technical minimum plus the booker's recovery allowance, every
## station passed on the way timed with it; a leg to or from a portal, or a run the
## booker cannot route, is timed as before. Times are rounded up to BOOKED_STEP
## from the departure, so the pack's tenths of a minute carry them exactly. With the
## booker's `mode` "floor" the booker's times are a floor under the planner's own
## (_floor_times): only runs booked faster than the train can run them are lengthened.
var booker = null
const BOOKED_STEP := 6.0
## Block signals (7 Dec 2026; needs `booker`, with its signals()): a train following
## another the same way must not reach the sighting point of a block signal of the
## plain line before the train ahead's tail has passed the next signal, so that it
## runs on clear signals (the timetable checks' headway rule, quick.gd
## _headway_checks). Conflicts are of kind "signal" (this train behind a planned
## one) or "caught" (a planned train behind it). Off: HEADWAY at stations only.
var signal_headway := false
## A hold for a train ahead the same way (kinds "headway" and "signal", 7 Dec 2026):
## as long as keeps this train behind that one over the rest of their common way (not
## only at the conflict), booked at this train's last call before the conflict (a
## technical halt only where it has none). Off: the hold for the one conflict, at the
## last station where it can wait, a technical halt if it does not call there.
var hold_once := false
## Seconds a train running out over a single leg (from the leg's first station) leaves
## after one running in has reached that station (7 Dec 2026; separate_legs). The
## timetable checks count a meet until the one running in has its tail off the single
## line. 0: it may leave as the other arrives, as before.
var leg_margin_out := 0.0
## separate_legs: a train starting out over a single leg that may not start as soon as
## the one coming in is in (its new times meet another planned train) is tried a minute
## later each time, up to LEG_GIVE_WAY (8 Dec 2026). Off: that one time only.
var leg_start_search := false
## Seconds a train running in over a single leg follows one that ran out over it, after
## that one reached the far end (8 Dec 2026). LEG_MARGIN as before; the timetable checks
## count the meet until the other's tail is off the single line, 1-2 min more for a
## long train (M052 into Ernakulam Jn 88 s inside M103's tail).
var leg_margin_in := LEG_MARGIN
## separate_legs may also stand a train that runs on beyond the leg's station (its new
## times from the stand on must still meet no planned train). Off: only one ending there.
var leg_stand_through := false
## Seconds a single-line block stays protected for the opposing train after a train has
## left it (crossings). BLOCK_MARGIN (60 s) as before; more gives a crossing the time a
## train can be late by before the other has to wait for it (7 Dec 2026).
var crossing_margin := BLOCK_MARGIN
## Count the trains booked to stop at a station with single line on either side against
## its platform faces (as face_limits, for those stations only; 7 Dec 2026): the
## dispatcher stands every booked stop, a technical one included, at a face, and three
## stopping trains for two faces stood each other off on the coast single line. Off: as
## before.
var single_face_limits := false
## A train waiting for an opposing train on a single line for longer than this (seconds,
## its stand at that station with this wait) waits instead at its last call before the
## single line began (a station with double line on one side), or starts later where it
## began on the single line (7 Dec 2026). A local booked 40-50 min at a crossing station
## kept a road and a face there all that time, and a late train then had none. 0: off.
var single_stand_cap := 0.0
## Every planned train's block signals, by signal: [[head, sighting, clear, id], ...]
## in order of head (signal_headway).
var _signal_index := {}
## Seconds a train holds a block past its last signal when its tail clears the next
## signal only after it leaves its stop there (physics_booking.signals: -1).
const SIGNAL_STAND := 60.0
## Overtakes only where the dispatcher makes them (8 Dec 2026, the overtakes pass): a
## train is passed only at a station marked `pass_loop` (kerala_overtakes.world_stations,
## the dispatcher's next_loop test). The planner counted a two-road double-line
## station as a loop (the held train standing on the other line's main), but the
## dispatcher, deciding at the station before whether a faster train catches a slower
## one before the next loop, looks past it: the slower train was held there, at the
## station before, unbooked, and then stood its booked hold as well (the physics day's
## evening at Angamaly, the plan's overtakes at Karukutty). Crossings and holds for a
## train ahead are not affected. Off: every station with a second road and a face.
var dispatch_loops := false
## A hold for a faster train that catches this one (kind "caught") only at a station
## on the way both run together up to the conflict (8 Dec 2026): before, the search
## went back past where their ways part, and booked a train 59 min at Kayamkulam for a
## Vande Bharat that catches it beyond Ernakulam, having run there by the other line.
## Off: as before.
var shared_run_holds := false
## A train caught by a faster one before any station where it could be passed, and
## where that train does not pass its start (8 Dec 2026): it starts later, behind it,
## by up to CAUGHT_START_MAX, instead of being left unresolved (a branch train joining
## the main line just ahead of an express: L226 and V013 into Thrissur). Off: unresolved.
var caught_start := false
const CAUGHT_START_MAX := 1200.0
## A hold booked at a call drops the holds booked at later calls of the same train
## (8 Dec 2026, the overtakes pass): those were for conflicts met on the times before
## it, and the conflicts on the new times book again what is still needed. Before, they
## stayed: L045 was held 15 min at Murukkampuzha for M041 and V001, then 12 min at a
## halt on the main before it for a full loop, then 53 min at Kadakavur, earlier, for
## the same trains and others, and kept all three (80 min). The value is a priority:
## the rule applies to trains ranked below it (planned both ways, the cheaper kept;
## applied to every train the changed plans of the expresses moved K1). 0: off, holds
## only grow.
var fresh_holds := 0.0
## Caps on one booked stand by kind of station (8 Dec 2026, the halts pass; seconds, 0:
## no cap): a station's `kind` (kerala_overtakes.world_stations: "major", "loop" or
## "wayside"). A hold that would make a stand longer than its station's cap is booked at
## the next place back that can take it (an earlier passing place, an earlier call, or a
## later start, never for a fixed train such as K1); where none can, where it was.
var cap_wayside := 0.0
## The caps as a table (minutes of hold beyond the dwell): kind -> [local, mail,
## superfast and Vande Bharat]; a kind not listed has no cap. When given it replaces
## cap_wayside, cap_loop and cap_major (docs/timetable-realism.md).
var stand_caps := {}
## A capped plan is kept only if it resolves and waits at most this many seconds more in
## all than the train's plan without the caps (else the plan without them).
var cap_tolerance := 600.0
var cap_loop := 0.0
var cap_major := 0.0
## The longest later start the caps may book instead of a stand (seconds).
var cap_start := 1200.0
## The caps may start a fixed train (K1) later too (8 Dec 2026: the user lets K1 move).
var caps_move_fixed := false
## A train with a fixed departure still booked over a cap is tried RETIME_SLOTS minutes
## earlier or later (8 Dec 2026): the departure with the least waiting beyond the caps.
var cap_retime := false
const RETIME_SLOTS := [5, -5, 10, -10, 15, -15, 20, -20, 30, -30]
## cap_retime_wide: 45 and 60 min either way too.
var cap_retime_wide := false
## _cap_excess also counts a journey's holds over 10 min beyond its two longest
## (docs/timetable-realism.md: at most two holds over 10 min a journey).
var cap_journey := false
## Weight of the waiting beyond the caps in the cost that ranks a train's departure slots
## (_choose; trains with slots to choose from, such as new route rows). 0: not counted.
var cap_cost := 0.0
## Leave out an optional train (request `optional`) planned over the caps or unresolved.
var drop_optional := false
## Seconds: a local whose best plan holds it longer than this at one call is not planned
## (13 Dec 2026). Where the line is full of expresses no departure gives a local a path
## within the caps, and the plan without them was taken: 10 locals stood 30 to 55 min at
## one station on the long-haul day, and the dispatcher's way round two of them cost two
## Vande Bharats and two superfasts 25 min each. 0: every train is planned.
var drop_long_hold := 0.0
var dropped_optional: Array = []
## cap_retime: seconds beyond the caps one planned pass is worth (0: passes not counted).
var cap_retime_passes := 0.0
## Seconds of journey per hold over 10 min it may book (cap_journey; at least two). 0:
## two in every journey.
var cap_journey_per := 0.0
## An added (optional) train's budget of booked waiting grows with its journey: the budget of
## its class for every long_budget_per seconds it runs (9 Dec 2026: a local over the whole
## map had the 60 min of any local, so its departure was chosen to dodge the expresses, 2-4
## overtakes in nine hours). 0: every train has its class's budget.
var long_budget_per := 0.0
## A long added local (optional, a local's precedence, six hours and more) is the train the
## expresses pass: each planned pass earns seek_passes seconds in the choice of its departure
## (0: the 900 of any train), every 5 minutes of the hour and a half either way is tried
## (SLOTS_FINE), and it may stand long_cap_tolerance seconds in all beyond the caps (9 Dec
## 2026: departures where ten trains pass a Kozhikode-Nagercoil passenger exist, at 4-6 min
## over the caps in one or two of fourteen stands; they were thrown out for the departure
## that dodges the expresses, 4-6 passes).
var seek_passes := 0.0
var long_cap_tolerance := 0.0
const LONG_RUN := 21600.0
const SLOTS_FINE := [0, 5, -5, 10, -10, 15, -15, 20, -20, 25, -25, 30, -30, 35, -35, 40, -40, 45, -45, 50, -50, 55, -55, 60, -60, 65, -65, 70, -70, 75, -75, 80, -80, 85, -85, 90, -90]
const RETIME_WIDE := [45, -45, 60, -60]
## The attempt's holds and start shift so far, for the caps (_over_cap).
var _holds_now := {}
var _shift_now := 0.0
var _caps_off := false
var _fresh := false
## Nodes of the attempt in hand where dispatch_loops fell back on a station that is not
## the dispatcher's loop (no loop of its was found before the conflict).
var _pass_fallback := {}
## Refuge-road conflicts the attempt in hand gave up on (node index, or "r<k>" for
## refuges[k]): planned as without the rule.
var _waived := {}

func _init(station_rows: Array, single_segments: Array, segment_speeds: Array, line_speeds: Array = []) -> void:
	stations = station_rows
	single = single_segments
	speeds = segment_speeds
	lines = line_speeds

## Departure slots tried around the authored time, nearest first (minutes).
const SLOTS := [0, 5, -5, 10, -10, 15, -15, 20, -20, 30, -30, 45, -45, 60, -60, 75, -75, 90, -90]
## Booked-wait budget per train by precedence (minutes), as the dispatcher's.
static func budget(priority: int) -> float:
	return 10.0 if priority >= 90 else (20.0 if priority >= 70 else (40.0 if priority >= 50 else 60.0))

## train: {id, direction, priority, departure (s), calls: [{station (index or -1), s, dwell, boundary}],
##   accel_s, decel_s}. Returns the plan stored for the train.
func add(train: Dictionary) -> Dictionary:
	_fresh = int(train.get("priority", 0)) < fresh_holds
	var best := _choose(train)
	if refuge_road and not best.resolved:
		# The rule left this train unresolved: planned as without it, if that resolves it.
		_rule_off = true
		var alt := _choose(train)
		_rule_off = false
		if alt.resolved:
			best = alt
			refuge_off.append(train.id)
			best.log.append({train=train.id, kind="refuge_off", at="", where="", other="", delay=0.0})
	if _fresh:
		# Planned both ways, the one that resolves with the least waiting kept: the holds
		# are resolved one conflict at a time, so dropping later ones can also end in more.
		_fresh = false
		var kept := _choose(train)
		_fresh = true
		# Only with the same departure: a later start takes a terminal's platform and
		# road from the trains planned after it.
		# (Not a long added local with a departure the caps allow: it is planned last, and
		# the departure where the expresses pass it is the one wanted, seek_passes.)
		var sought: bool = _long_local(train, best) and best.resolved and _cap_excess(train, best) <= _cap_allowed(train, best)
		if not sought and (best.cost > kept.cost or best.shift != kept.shift):best = kept
	if _capping() and cap_retime and _cap_excess(train, best) > 0.0 and train.get("slots", []) == [0] and (not bool(train.get("fixed", false)) or caps_move_fixed):
		# Still over a cap: tried a little earlier or later (RETIME_SLOTS), the one with
		# the least waiting beyond the caps kept, if it resolves and waits little more.
		var keep := best
		var excess := _cap_excess(train, best)
		if cap_retime_passes > 0.0:excess -= cap_retime_passes * _passes_of(train, best)
		for slot in RETIME_SLOTS + (RETIME_WIDE if cap_retime_wide else []):
			var moved: float = float(train.departure) + slot * 60.0
			if moved < 0.0 or moved >= 86400.0:continue
			var a := _attempt(train, slot * 60.0, budget(train.get("priority", 0)) * 180.0)
			if a.is_empty() or not a.resolved:continue
			var e := _cap_excess(train, a)
			# cap_retime_passes: each planned pass is worth that many seconds beyond the caps,
			# so the departure that keeps clean overtakes wins (and every slot is tried).
			if cap_retime_passes > 0.0:e -= cap_retime_passes * _passes_of(train, a)
			if e < excess and a.waited <= best.waited + cap_tolerance:
				a.passes = 0; a.cost = 0.0
				keep = a; excess = e
				if e <= 0.0 and cap_retime_passes <= 0.0:break
		if keep != best:
			best = keep
			best.log.append({train=train.id, kind="cap_retime", at="", where="", other="", delay=best.slot / 60.0})
	if _capping():
		# Planned without the caps as well: the capped plan is kept if it resolves and
		# waits little more in all (spreading a wait costs a clearance each time).
		_caps_off = true
		var free := _choose(train)
		_caps_off = false
		if free.resolved and (not best.resolved or best.waited > free.waited + cap_tolerance):
			best = free
			best.log.append({train=train.id, kind="caps_off", at="", where="", other="", delay=0.0})
	_fresh = false
	# drop_long_hold: a stopping train (a local's precedence, not a fixed one) whose best plan
	# still stands it longer than that at one call is left out of the day.
	if drop_long_hold > 0.0 and int(train.get("priority", 0)) < 50 and not bool(train.get("fixed", false)) and best.has("holds"):
		var longest := 0.0
		for h in best.holds.values():longest = maxf(longest, float(h))
		if longest > drop_long_hold:
			dropped_optional.append(train.id)
			return {}
	if drop_optional and train.get("optional", false) and (not best.resolved or _cap_excess(train, best) > _cap_allowed(train, best)):
		# An optional train (a capacity variant's added service) that cannot be planned
		# within the caps is not planned at all.
		dropped_optional.append(train.id)
		return {}
	return _store(train, best)

## A long added local (seek_passes): optional, a local's precedence, LONG_RUN of running.
func _long_local(train: Dictionary, attempt: Dictionary) -> bool:
	if seek_passes <= 0.0 or not train.get("optional", false) or int(train.get("priority", 0)) >= 50:return false
	if not attempt.has("plan") or attempt.plan.arr.is_empty():return false
	return float(attempt.plan.arr[-1]) - float(attempt.plan.dep[0]) - float(attempt.waited) >= LONG_RUN

## Seconds beyond the caps an added train may be kept with (drop_optional).
func _cap_allowed(train: Dictionary, attempt: Dictionary) -> float:
	return long_cap_tolerance if _long_local(train, attempt) else 0.0

## stand_caps in force for the train in hand.
func _capping() -> bool:
	return not _caps_off and (cap_wayside > 0.0 or cap_loop > 0.0 or cap_major > 0.0 or not stand_caps.is_empty())

## Trains planned without the refuge road rule (it left them unresolved).
var refuge_off: Array = []
var _rule_off := false

## The cheapest slot for the train (add).
func _choose(train: Dictionary) -> Dictionary:
	var limit := budget(train.get("priority", 0)) * 60.0
	var best := {}
	var fine: bool = seek_passes > 0.0 and train.get("optional", false) and int(train.get("priority", 0)) < 50 and maxi(train.get("calls", []).size(), train.get("gnodes", []).size()) > 40
	var clean := {}
	for slot in train.get("slots", SLOTS.slice(0, 9) if train.get("fixed", false) else (SLOTS_FINE if fine else SLOTS)):
		var moved: float = float(train.departure) + slot * 60.0
		# An attached leg (explicit slots) may start after midnight, following
		# the service it continues.
		if moved < 0.0 or (moved >= 86400.0 and not train.has("slots")):continue
		var attempt := _attempt(train, slot * 60.0, limit * 3.0)
		if attempt.is_empty():continue
		# Overtake-led day: being passed in a loop is the point, so each planned
		# pass earns fifteen minutes, while waits beyond the budget cost double.
		attempt.passes = _passes_general(train, attempt.nodes, attempt.plan) if train.get("general", false) else _passes(train.direction, attempt.nodes, attempt.plan)
		# One very long stand (over 45 min) is penalised on top: a booked
		# sidelining should feel like a wait for a train, not an abandonment.
		var long_stand := 0.0
		for h in attempt.holds.values():long_stand += maxf(0.0, h - LONG_STAND)
		var own_limit := limit
		if long_budget_per > 0.0 and train.get("optional", false) and attempt.has("plan") and not attempt.plan.arr.is_empty():
			own_limit = limit * maxf(1.0, (float(attempt.plan.arr[-1]) - float(attempt.plan.dep[0]) - attempt.waited) / long_budget_per)
		var excess := _cap_excess(train, attempt) if _capping() else 0.0
		var allowed := _cap_allowed(train, attempt)
		attempt.cost = attempt.waited + (cap_cost * maxf(0.0, excess - allowed) if cap_cost > 0.0 and _capping() else 0.0) + 4.0 * maxf(0.0, attempt.waited - own_limit) + 4.0 * long_stand + absf(slot) * 60.0 * .5 - 900.0 * attempt.passes + (0.0 if attempt.resolved else 1e9)
		# A train keeping its departure (`keep`, the new day's own trains): a move
		# costs two minutes of waiting a minute and earns nothing for passes.
		if train.get("keep", false):attempt.cost += absf(slot) * 60.0 * 1.5 + 900.0 * attempt.passes
		# A long added local: each pass earns seek_passes (the 900 above included).
		if _long_local(train, attempt):attempt.cost -= maxf(0.0, seek_passes - 900.0) * attempt.passes
		if best.is_empty() or attempt.cost < best.cost:best = attempt
		# The cheapest departure that drop_optional would keep (resolved, within the caps).
		if attempt.resolved and excess <= allowed and (clean.is_empty() or attempt.cost < clean.cost):clean = attempt
	# An added train with such a departure takes it rather than a cheaper one it would be
	# left out for (the day mail south: left out for 60 s over a cap, six clean slots by).
	if drop_optional and train.get("optional", false) and not clean.is_empty() and not best.is_empty() and _capping() and (not best.resolved or _cap_excess(train, best) > _cap_allowed(train, best)):return clean
	return best

func _store(train: Dictionary, best: Dictionary) -> Dictionary:
	if not best.resolved:unresolved.append({train=train.id, conflict=best.conflict})
	log.append_array(best.log)
	var plan: Dictionary = best.plan
	plan.id = train.id
	plan.direction = train.direction
	plan.priority = train.get("priority", 0)
	plan.holds = best.holds
	plan.start_shift = best.shift
	plan.slot = best.slot
	plan.nodes = best.nodes
	if not best.get("fallback", {}).is_empty():plan.pass_fallback = best.fallback
	if not legs.is_empty():plan.train = train
	if train.get("general", false):plan.general = true
	plan.index = {}
	for i in best.nodes.size():
		if best.nodes[i].station >= 0:plan.index[best.nodes[i].station] = i
	if refuge_road:_record_refuges(train, plan)
	if signal_headway:_index_signals(plan)
	planned.append(plan)
	return plan

## A plan's block signals into the index (signal_headway).
func _index_signals(plan: Dictionary) -> void:
	plan.signal_of = {}
	for x: Array in plan.get("signals", []):
		plan.signal_of[x[0]] = x
		if not _signal_index.has(x[0]):_signal_index[x[0]] = []
		var list: Array = _signal_index[x[0]]
		list.insert(_first_after(list, float(x[1])), [float(x[1]), float(x[2]), float(x[3]), plan.id])

## single_stand_cap: where the train should wait instead of the station the crossing
## would put it at, or -1 to place the wait as usual: the stand there would pass the cap
## and the station has single line on either side; then its last call (or its origin)
## before the run of such stations it is in.
func _before_single_line(train: Dictionary, nodes: Array, plan: Dictionary, conflict: Dictionary) -> int:
	var at := -1
	for i in range(mini(int(conflict.node), nodes.size() - 2), -1, -1):
		var n: Dictionary = nodes[i]
		if i == 0:
			at = 0 if n.call else -1
			break
		if n.station >= 0 and _can_wait(n.station, _dir(train, n)):
			at = i
			break
	if at <= 0 or nodes[at].station < 0 or not _is_single_station(nodes[at].station):return -1
	var stand: float = float(plan.dep[at]) - float(plan.arr[at]) - float(nodes[at].dwell) + float(conflict.delay)
	if stand <= single_stand_cap:return -1
	for i in range(at - 1, -1, -1):
		var n: Dictionary = nodes[i]
		# Not a train whose departure is fixed (`fixed`: K1, held at it on the delayed day).
		if i == 0:return 0 if n.call and n.station >= 0 and not train.get("fixed", false) else -1
		if n.station >= 0 and n.call and not _is_single_station(n.station):return i
	return -1

## Index of the first entry of a signal's list whose head is after `head`.
static func _first_after(list: Array, head: float) -> int:
	var lo := 0; var hi := list.size()
	while lo < hi:
		var mid := (lo + hi) / 2
		if float(list[mid][0]) <= head:lo = mid + 1
		else:hi = mid
	return lo

## The first block-signal conflict of this attempt with the planned trains
## (signal_headway): at a signal, this train's sighting before the tail of the planned
## train just ahead has passed the next signal ("signal"), or the planned train just
## behind sighting it before this one's tail has ("caught", that train's id).
func _signal_conflict(train: Dictionary, plan: Dictionary) -> Dictionary:
	var ignore: Array = train.get("ignore", [])
	for x: Array in plan.get("signals", []):
		var list: Array = _signal_index.get(x[0], [])
		if list.is_empty():continue
		var k := _first_after(list, float(x[1]))
		var ahead := k - 1
		while ahead >= 0 and (list[ahead][3] == train.id or list[ahead][3] in ignore):ahead -= 1
		if ahead >= 0 and float(x[2]) < float(list[ahead][2]):
			return {kind="signal", node=int(x[4]), time=float(x[2]), delay=float(list[ahead][2]) - float(x[2]), other=list[ahead][3]}
		var behind := k
		while behind < list.size() and (list[behind][3] == train.id or list[behind][3] in ignore):behind += 1
		if behind < list.size() and float(list[behind][1]) < float(x[3]):
			return {kind="caught", node=int(x[4]), time=float(x[1]), delay=0.0, other=list[behind][3]}
	return {}

## A held train at node i has no loop long enough here and would stand on the
## other line's main (see refuge_road).
func _refuge_poor(train: Dictionary, node: Dictionary) -> bool:
	if not refuge_road or _rule_off or node.station < 0:return false
	var r: Dictionary = stations[node.station].get("refuge", {})
	if r.is_empty() or not r.get("double", false):return false
	var x: Dictionary = r[_dir(train, node)]
	var length := float(train.get("length", 0.0))
	return length > 0.0 and x.loop < length and x.other_main >= length

## An opposing train planned at `station` in [from, to] (its arrival to its
## departure, or 30 s when it passes): its id, or "".
func _opposing_at(train: Dictionary, station: int, dir: int, from: float, to: float) -> String:
	for o in planned:
		if o.id == train.get("id", "") or o.id in train.get("ignore", []):continue
		var j: int = o.index.get(station, -1)
		if j < 0 or int(o.nodes[j].get("dir", o.direction)) != -dir:continue
		var oa: float = o.arr[j]
		var od: float = o.dep[j] if o.nodes[j].call else oa + 30.0
		if oa < to and od > from:return str(o.id)
	return ""

## Being passed (or standing) at node i from `from` to `to` would put this train on
## the other line's main while a train of that line is due.
func _refuge_blocked(train: Dictionary, nodes: Array, i: int, from: float, to: float) -> bool:
	if not refuge_avoid:return false
	if i <= 0 or i >= nodes.size() - 1 or _waived.has(i) or not _refuge_poor(train, nodes[i]):return false
	var d := _dir(train, nodes[i])
	return not _opposing_at(train, nodes[i].station, d, from - REFUGE_MARGIN, to + REFUGE_MARGIN).is_empty()

## The stands of a finished plan on the other line's main: each held call at a
## station without a long enough loop, where no opposing train is planned in its
## window. Those are booked there (refuge_clear); the others are not (the road
## choice keeps the train on its own main).
func _record_refuges(train: Dictionary, plan: Dictionary) -> void:
	var nodes: Array = plan.nodes
	for i in range(1, nodes.size() - 1):
		var n: Dictionary = nodes[i]
		if not n.call or float(plan.holds.get(i, 0.0)) < 60.0 or not _refuge_poor(train, n):continue
		var d := _dir(train, n)
		if not _opposing_at(train, n.station, d, plan.arr[i] - REFUGE_MARGIN, plan.dep[i] + REFUGE_MARGIN).is_empty():continue
		n.refuge_clear = true
		refuges.append({train=plan.id if plan.has("id") else train.id, station=n.station, dir=d, from=plan.arr[i], to=plan.dep[i]})

## A recorded stand on the main this train runs through, in its window: hold this
## train before the station until the stand (and the margin) is over.
func _refuge_conflict(train: Dictionary, nodes: Array, plan: Dictionary) -> Dictionary:
	var best := {}
	for k in refuges.size():
		var r: Dictionary = refuges[k]
		if r.train == train.get("id", "") or r.train in train.get("ignore", []) or _waived.has("r%d" % k):continue
		for i in range(1, nodes.size()):
			if nodes[i].station != r.station or _dir(train, nodes[i]) != -int(r.dir):continue
			var a: float = plan.arr[i]
			var d: float = plan.dep[i] if nodes[i].call else a + 30.0
			if a < r.to + REFUGE_MARGIN and d > r.from - REFUGE_MARGIN:
				var c := {kind="refuge", node=i - 1, time=a, delay=r.to + REFUGE_MARGIN - a, other=r.train, waive="r%d" % k}
				if best.is_empty() or c.time < best.time:best = c
	return best

## Planned trains that pass this attempt (order change at a shared station).
func _passes(direction: int, nodes: Array, plan: Dictionary) -> int:
	var n := 0
	for other in planned:
		if other.direction != direction:continue
		for i in nodes.size():
			if nodes[i].station < 0:continue
			var j: int = other.index.get(nodes[i].station, -1)
			if j < 0:continue
			if (plan.arr[i] < other.arr[j]) != (plan.dep[i] < other.dep[j]):
				n += 1
				break
	return n

## _passes for a general train: order changes at shared stations run the same way.
func _passes_general(train: Dictionary, nodes: Array, plan: Dictionary) -> int:
	var n := 0
	for other in planned:
		for i in nodes.size():
			if nodes[i].station < 0:continue
			var j: int = other.index.get(nodes[i].station, -1)
			if j < 0 or _dir(train, nodes[i]) != int(other.nodes[j].get("dir", other.direction)):continue
			if (plan.arr[i] < other.arr[j]) != (plan.dep[i] < other.dep[j]):
				n += 1
				break
	return n

## A node's running direction on its own axis (a general train's), else the train's.
static func _dir(train: Dictionary, node: Dictionary) -> int:
	return int(node.get("dir", train.direction))

func _attempt(train: Dictionary, slot: float, give_up: float) -> Dictionary:
	var nodes := _nodes(train)
	var holds := {}
	var shift := slot
	var plan := {}
	var tried := {}
	var entries := []
	var waited := 0.0
	var conflict := {}
	_waived = {}
	_pass_fallback = {}
	for _i in MAX_ITERATIONS:
		plan = _times(train, nodes, holds, shift)
		conflict = _first_conflict(train, nodes, plan)
		if conflict.is_empty():break
		var key := "%s|%d|%d" % [conflict.kind, conflict.node, int(conflict.delay)]
		_holds_now = holds
		_shift_now = shift - slot
		var at := _hold_node(train, nodes, plan, conflict)
		if (at < 0 or tried.get(key, 0) > 6) and conflict.has("waive"):
			# A refuge-road conflict this train cannot be planned around: booked as
			# before (the dispatcher decides there), and listed.
			_waived[conflict.waive] = true
			entries.append({train=train.id, kind="refuge_waived", at=_code(nodes[conflict.node].station), where=_code(nodes[conflict.node].station), other=conflict.other, delay=0.0})
			continue
		if at < 0 or tried.get(key, 0) > 6:break
		tried[key] = tried.get(key, 0) + 1
		if hold_once and conflict.kind in ["headway", "signal"]:conflict.delay = maxf(float(conflict.delay), _behind_for_good(train, nodes, plan, conflict))
		var delay: float = ceilf(maxf(conflict.delay, 60.0) / 60.0) * 60.0
		entries.append({train=train.id, kind=conflict.kind, at=_code(nodes[at].station), where=_code(nodes[conflict.node].station), other=conflict.other, delay=delay / 60.0})
		if _fresh and conflict.kind == "caught" and at > 0:
			# Holds booked further on were for conflicts met on the old times: dropped,
			# booked again below only if a conflict on the new times still asks for one.
			for k in holds.keys():
				if int(k) > at:
					waited -= float(holds[k])
					holds.erase(k)
					if nodes[k].get("technical", false):
						nodes[k].call = false; nodes[k].erase("technical")
		if at == 0 and nodes[0].call:shift += delay
		else:holds[at] = holds.get(at, 0.0) + delay
		waited += delay
		if waited > give_up:
			# Given up: with the booker its times include every hold it is booked
			# (without it, as before, they are those from before the last hold).
			if booker != null:plan = _times(train, nodes, holds, shift)
			break
	return {plan=plan, holds=holds, shift=shift, slot=slot, nodes=nodes, waited=waited, resolved=conflict.is_empty(), conflict=conflict, log=entries, fallback=_pass_fallback.duplicate()}

## hold_once: how long this train must wait at the conflict to stay behind
## conflict.other over the rest of their common way: at each station both pass the
## same way after the conflict, HEADWAY behind it; and at each block signal both
## pass (signal_headway), sighting it only once the other's tail has passed the
## next signal. Seconds (0 when it is not behind the other there).
func _behind_for_good(train: Dictionary, nodes: Array, plan: Dictionary, conflict: Dictionary) -> float:
	var other: Dictionary = {}
	for p in planned:
		if p.id == conflict.other:other = p
	if other.is_empty():return 0.0
	var need := 0.0
	for i in range(maxi(0, int(conflict.node)), nodes.size()):
		var j: int = other.index.get(nodes[i].station, -1) if nodes[i].station >= 0 else -1
		if j < 0 or _dir(train, nodes[i]) != int(other.nodes[j].get("dir", other.direction)):continue
		# Only while it is the one ahead.
		if plan.arr[i] < other.arr[j]:break
		need = maxf(need, other.arr[j] + HEADWAY - plan.arr[i])
		if i < nodes.size() - 1 and j < other.nodes.size() - 1:need = maxf(need, other.dep[j] + HEADWAY - plan.dep[i])
	var theirs: Dictionary = other.get("signal_of", {})
	if not theirs.is_empty():
		for x: Array in plan.get("signals", []):
			if int(x[4]) < int(conflict.node) or not theirs.has(x[0]):continue
			var o: Array = theirs[x[0]]
			if float(o[1]) > float(x[1]):break
			need = maxf(need, float(o[3]) - float(x[2]))
	return need
# Every station passed between the first and last call, in running order.
func _nodes(train: Dictionary) -> Array:
	if train.has("gnodes"):return train.gnodes.duplicate(true)
	var calls: Array = train.calls
	if train.has("path"):
		# A train via the second line names every station it passes, in order.
		var called := {}
		for c in calls:
			if c.station >= 0:called[c.station] = c
		var listed := []
		for p: Dictionary in train.path:
			var c = called.get(p.station)
			var end: bool = p.station == train.path[0].station or p.station == train.path[-1].station
			var node := {station=p.station, s=p.s, call=c != null, dwell=0.0 if c == null or end else float(c.dwell), boundary=""}
			if p.has("s_k"):node.s_k = p.s_k
			if p.get("apart", false):node.apart = true
			listed.append(node)
		return listed
	var first: float = calls[0].s
	var last: float = calls[-1].s
	var low := minf(first, last); var high := maxf(first, last)
	var by_station := {}
	for c in calls:
		if c.station >= 0:by_station[c.station] = c
	var nodes := []
	nodes.append({station=calls[0].station, s=first, call=true, dwell=0.0, boundary=calls[0].get("boundary", "")})
	var order := range(stations.size())
	if train.direction < 0:order.reverse()
	for i in order:
		if i == calls[0].station or i == calls[-1].station:continue
		var st: Dictionary = stations[i]
		if st.s <= low or st.s >= high:continue
		var c = by_station.get(i)
		nodes.append({station=i, s=st.s, call=c != null, dwell=float(c.dwell) if c != null else 0.0, boundary=""})
	nodes.append({station=calls[-1].station, s=last, call=true, dwell=0.0, boundary=calls[-1].get("boundary", "")})
	return nodes

func _segment_seconds(a: float, b: float) -> float:
	var low := minf(a, b); var high := maxf(a, b); var seconds := 0.0; var covered := 0.0
	for i in stations.size() - 1:
		# The last coast station and the second line's first are not neighbours:
		# that entry is the junction section, on the second line's axis only.
		var from: float = stations[i].s
		if from < axis_limit and stations[i + 1].s >= axis_limit:from = axis_limit
		var metres := maxf(0.0, minf(high, stations[i + 1].s) - maxf(low, from))
		covered += metres
		# A train capped below the line speed runs proportionally slower.
		var factor := 1.0 if lines.is_empty() else minf(1.0, cap / lines[i])
		seconds += metres / (speeds[i] * factor)
	# Beyond the last listed station: the second line's final section when
	# the layout has one, otherwise a portal approach at 70 km/h.
	if speeds.size() >= stations.size() and low >= axis_limit:
		seconds += maxf(0.0, high - low - covered) / (speeds[-1] * (1.0 if lines.is_empty() else minf(1.0, cap / lines[-1])))
	else:
		seconds += maxf(0.0, high - low - covered) / (70.0 / 3.6)
	# Curves and work sites: slower running through them, plus the time lost
	# braking down to the limit and accelerating away again.
	for r: Array in restrictions.get(direction, []):
		var overlap := minf(high, r[1]) - maxf(low, r[0])
		if overlap <= 0.0:continue
		var i := _segment_at((maxf(low, r[0]) + minf(high, r[1])) * .5)
		var share: float = speeds[i] / lines[i] if not lines.is_empty() else 1.0
		var top := minf(cap, lines[i] if not lines.is_empty() else cap)
		if r[2] >= top:continue
		seconds += overlap / (share * r[2]) - overlap / (share * top)
		seconds += (top - r[2]) * (top - r[2]) / (2.0 * top) * (1.0 / accel + 1.0 / .6)
	for r: Array in timed.get(direction, []):
		var overlap := minf(high, r[1]) - maxf(low, r[0])
		if overlap <= 0.0:continue
		var night: bool = fposmod(clock, 86400.0) >= 64800.0 or fposmod(clock, 86400.0) < 21600.0
		var limit: float = r[3] if night else r[2]
		var i := _segment_at((maxf(low, r[0]) + minf(high, r[1])) * .5)
		var share: float = speeds[i] / lines[i] if not lines.is_empty() else 1.0
		var top := minf(cap, lines[i] if not lines.is_empty() else cap)
		if limit >= top:continue
		seconds += overlap * float(r[4]) / (share * limit) - overlap / (share * top)
		seconds += (top - limit) * (top - limit) / (2.0 * top) * (1.0 / accel + 1.0 / .6)
	return seconds * pace

func _segment_at(s: float) -> int:
	for i in stations.size() - 1:
		if s <= stations[i + 1].s:
			# Beyond the coast's last station (its south portal approach), not the
			# second line's junction section.
			return i - 1 if s < axis_limit and stations[i + 1].s >= axis_limit else i
	return stations.size() - 2

## Running-time factor for the train being timed (VBs run nearer line speed).
var pace := 1.0
## Speed cap (m/s) of the train being timed.
var cap := INF

## Gap a lower-ranked train must keep ahead of a planned one.
static func clearance(mine: int, theirs: int) -> float:
	return VB_CLEAR if theirs >= 90 and mine < 90 else HEADWAY

## Trains standing a booked hold at a double-line station at once are no more than its
## own side's loops (13 Dec 2026; one where it has none). The capacity count took every
## road a train of that direction can reach, the main and the other line's roads among them: two locals were booked 54 and 55 min at Chalakudi together, both on its
## one Up loop; the dispatcher stood one on the Up main, and two Vande Bharats and two
## superfasts went round it over the Down main at 30 km/h, 25 min late each. A stand over
## LOOP_STAND counts. Off: every road, as before.
var loop_capacity := false
const LOOP_STAND := 180.0

## Seconds more than VB_CLEAR a slower train keeps ahead of a Vande Bharat (12 Dec 2026, the
## long-haul day: Vande Bharat 10 min late at most). 0: VB_CLEAR only.
var vb_clear_more := 0.0

## Seconds more a slower train must keep ahead of a higher-ranked one (8 Dec 2026, the
## overtakes pass): with running times from physics the faster train's booking carries
## its recovery allowance, which it runs early on a clear road, and the dispatcher
## judges a catch by both trains' estimates, not their bookings. 0: clearance() only.
var ahead_margin := 0.0

## A train passed at a double-line station must arrive there this long before its passer
## (11 Dec 2026). The planner let it arrive seconds ahead: on paper the pass is legal, on
## the line the faster train has run up behind it under caution signals (trial day: fast
## trains 20 hours a day close behind a slower one at low speed, two thirds of it running
## up to a booked overtake) and reaches its later booked overtakes late. A pass that cannot
## give the lead is booked a station earlier. 0: off. Not at single-line stations, where
## ahead_margin for every pair booked single-line meetings (trial P3).
var pass_lead := 0.0

## clearance() with ahead_margin for a higher-ranked train behind.
func _gap(mine: int, theirs: int) -> float:
	return clearance(mine, theirs) + (ahead_margin if theirs > mine else 0.0) + (vb_clear_more if theirs >= 90 and mine < 90 else 0.0)

func _times(train: Dictionary, nodes: Array, holds: Dictionary, shift: float) -> Dictionary:
	if booker != null and train.has("sim"):
		return _floor_times(train, nodes, holds, shift) if str(booker.get("mode")) == "floor" else _physics_times(train, nodes, holds, shift)
	return _share_times(train, nodes, holds, shift)

## The timing by a share of the line speed (the planner's own, before the booker).
func _share_times(train: Dictionary, nodes: Array, holds: Dictionary, shift: float) -> Dictionary:
	var arr := []; var dep := []
	var t: float = float(train.departure) + shift
	pace = float(train.get("pace", 1.0))
	cap = float(train.get("cap", INF))
	direction = int(train.direction)
	accel = float(train.get("accel", .3))
	for i in nodes.size():
		var n: Dictionary = nodes[i]
		if i > 0 and n.has("leg_m"):
			# A general train across a junction (or to a portal): the leg as given.
			t += float(n.leg_m) / (minf(cap, float(n.leg_mps)) * float(n.get("leg_share", .856))) * pace
			if nodes[i - 1].call and nodes[i - 1].boundary.is_empty():t += train.accel_s
			if n.call and n.boundary.is_empty():t += train.decel_s
		elif i > 0:
			# Across a junction both ends are measured on the second line's axis.
			var a: float = nodes[i - 1].s; var b: float = n.s
			if (a >= axis_limit) != (b >= axis_limit):
				if a < axis_limit:a = nodes[i - 1].get("s_k", a)
				else:b = n.get("s_k", b)
			if n.has("dir"):direction = int(n.dir)
			clock = t
			t += _segment_seconds(a, b)
			if nodes[i - 1].call and nodes[i - 1].boundary.is_empty():t += train.accel_s
			if n.call and n.boundary.is_empty():t += train.decel_s
		arr.append(t)
		if n.call and i > 0 and i < nodes.size() - 1:t += n.dwell + holds.get(i, 0.0)
		elif i == 0:t += holds.get(0, 0.0)
		dep.append(t)
	return {arr=arr, dep=dep}

## _times with the booker (see `booker`): runs between stations from physics, legs
## to and from portals as before.
func _physics_times(train: Dictionary, nodes: Array, holds: Dictionary, shift: float) -> Dictionary:
	var count := nodes.size()
	var arr := []; var dep := []
	arr.resize(count); dep.resize(count)
	pace = float(train.get("pace", 1.0))
	cap = float(train.get("cap", INF))
	direction = int(train.direction)
	accel = float(train.get("accel", .3))
	var start: float = float(train.departure) + shift
	arr[0] = start
	dep[0] = start + holds.get(0, 0.0)
	var signals := []
	var a := 0
	while a < count - 1:
		var b := a + 1
		if nodes[a].station >= 0 and nodes[b].station >= 0:
			# On to the next stop, or to the last station before a portal.
			while b < count - 1 and not nodes[b].call and nodes[b + 1].station >= 0:b += 1
			var along := []
			for j in range(a, b + 1):along.append(nodes[j].station)
			var offsets: Array = booker.booked(train.sim, train.sim_key, along, nodes[a].call, nodes[b].call, dep[a])
			if not offsets.is_empty():
				for j in range(a + 1, b + 1):
					arr[j] = dep[a] + _step_up(float(offsets[j - a]))
					dep[j] = arr[j] + _stand(nodes, j, holds)
				if signal_headway:
					for x: Array in booker.signals(train.sim, train.sim_key, along, nodes[a].call, nodes[b].call, dep[a]):
						var clear: float = dep[a] + float(x[3]) if float(x[3]) >= 0.0 else dep[b] + SIGNAL_STAND
						signals.append([x[0], dep[a] + float(x[1]), dep[a] + float(x[2]), clear, a + int(x[4])])
				a = b
				continue
			b = a + 1
		arr[b] = dep[a] + _step_up(_leg_seconds(train, nodes, b, dep[a]))
		dep[b] = arr[b] + _stand(nodes, b, holds)
		a = b
	return {arr=arr, dep=dep, signals=signals}

## _times with a booker in mode "floor" (7 Dec 2026, physics_booking.gd): each station
## the share of line speed times later than the booker's technical minimum plus
## allowance allows is booked at that instead; every other time is the planner's own
## (later by what the train lost on the runs before it). Runs the old timing booked
## slower than the train needs keep it, so only the runs booked faster than the train
## can run them change.
func _floor_times(train: Dictionary, nodes: Array, holds: Dictionary, shift: float) -> Dictionary:
	var old := _share_times(train, nodes, holds, shift)
	var count := nodes.size()
	var arr := []; var dep := []
	arr.resize(count); dep.resize(count)
	arr[0] = old.arr[0]
	dep[0] = old.dep[0]
	var signals := []
	var lag := 0.0
	var a := 0
	while a < count - 1:
		var b := a + 1
		if nodes[a].station >= 0 and nodes[b].station >= 0:
			while b < count - 1 and not nodes[b].call and nodes[b + 1].station >= 0:b += 1
			var along := []
			for j in range(a, b + 1):along.append(nodes[j].station)
			var offsets: Array = booker.booked(train.sim, train.sim_key, along, nodes[a].call, nodes[b].call, dep[a])
			if not offsets.is_empty():
				for j in range(a + 1, b + 1):
					var floor_s := float(offsets[j - a])
					arr[j] = old.arr[j] + lag if old.arr[j] - old.dep[a] >= floor_s else dep[a] + _step_up(floor_s)
					dep[j] = arr[j] + _stand(nodes, j, holds)
				if signal_headway:
					# The booker's profile stretched over the run as booked.
					var stretch: float = (arr[b] - dep[a]) / maxf(1.0, float(offsets[-1]))
					for x: Array in booker.signals(train.sim, train.sim_key, along, nodes[a].call, nodes[b].call, dep[a]):
						var clear: float = dep[a] + float(x[3]) * stretch if float(x[3]) >= 0.0 else dep[b] + SIGNAL_STAND
						signals.append([x[0], dep[a] + float(x[1]) * stretch, dep[a] + float(x[2]) * stretch, clear, a + int(x[4])])
				lag = dep[b] - old.dep[b]
				a = b
				continue
			b = a + 1
		arr[b] = old.arr[b] + lag
		dep[b] = arr[b] + _stand(nodes, b, holds)
		lag = dep[b] - old.dep[b]
		a = b
	return {arr=arr, dep=dep, signals=signals}

static func _step_up(seconds: float) -> float:
	return ceilf(seconds / BOOKED_STEP - 1e-6) * BOOKED_STEP

## Dwell and booked hold at node i (a call between the first and the last).
static func _stand(nodes: Array, i: int, holds: Dictionary) -> float:
	var n: Dictionary = nodes[i]
	return float(n.dwell) + float(holds.get(i, 0.0)) if n.call and i > 0 and i < nodes.size() - 1 else 0.0

## The old timing of the leg into node i (from leaving node i - 1 at `from`), for
## portal legs and runs the booker cannot route.
func _leg_seconds(train: Dictionary, nodes: Array, i: int, from: float) -> float:
	var n: Dictionary = nodes[i]
	var seconds := 0.0
	if n.has("leg_m"):
		seconds = float(n.leg_m) / (minf(cap, float(n.leg_mps)) * float(n.get("leg_share", .856))) * pace
	else:
		var a: float = nodes[i - 1].s; var b: float = n.s
		if (a >= axis_limit) != (b >= axis_limit):
			if a < axis_limit:a = nodes[i - 1].get("s_k", a)
			else:b = n.get("s_k", b)
		if n.has("dir"):direction = int(n.dir)
		clock = from
		seconds = _segment_seconds(a, b)
	if nodes[i - 1].call and nodes[i - 1].boundary.is_empty():seconds += train.accel_s
	if n.call and n.boundary.is_empty():seconds += train.decel_s
	return seconds

func _code(station: int) -> String:
	return "portal" if station < 0 else stations[station].code

func _index_of(nodes: Array, station: int) -> int:
	for i in nodes.size():
		if nodes[i].station == station:return i
	return -1

func _roads(station: int, direction: int) -> int:
	if station < 0:return 99
	var st: Dictionary = stations[station]
	return st.total if _is_single_station(station) else st.roads[direction]

## A train can wait here: a second road to pass it and a platform face.
## With dispatch_loops, node `at` of the train in hand may be named to allow a station
## the attempt fell back on (_pass_fallback).
func _holdable(station: int, direction: int, at: int = -1) -> bool:
	if station < 0:return false
	if dispatch_loops and not bool(stations[station].get("pass_loop", true)) and not _pass_fallback.has(at):return false
	return _roads(station, direction) >= 2 and stations[station].loops[direction] >= 1

## stand_caps: a hold of `add` seconds more at node i would make the stand there longer
## than its kind of station takes (or, at the start, would move a fixed train).
func _over_cap(train: Dictionary, nodes: Array, i: int, add: float) -> bool:
	if not _capping():return false
	if i == 0:return (bool(train.get("fixed", false)) and not caps_move_fixed) or _shift_now + ceilf(maxf(add, 60.0) / 60.0) * 60.0 > cap_start + 1.0
	var st: int = nodes[i].station
	if st < 0:return false
	var kind := str(stations[st].get("kind", "loop"))
	var cap := -1.0
	if not stand_caps.is_empty():
		# Minutes beyond the dwell, by kind and class (local, mail, superfast and up).
		if not stand_caps.has(kind):return false
		var row: Array = stand_caps[kind]
		var p := int(train.get("priority", 0))
		cap = float(row[0 if p < 50 else (1 if p < 70 else 2)]) * 60.0
		return float(_holds_now.get(i, 0.0)) + ceilf(maxf(add, 60.0) / 60.0) * 60.0 > cap + 1.0
	cap = {"major": cap_major, "loop": cap_loop, "wayside": cap_wayside, "halt": cap_wayside}.get(kind, cap_loop)
	if cap <= 0.0:return false
	return float(_holds_now.get(i, 0.0)) + float(nodes[i].get("dwell", 0.0)) + ceilf(maxf(add, 60.0) / 60.0) * 60.0 > cap + 1.0

## Seconds a plan's holds stand beyond the caps (stand_caps only; 0 without them).
func _cap_excess(train: Dictionary, attempt: Dictionary) -> float:
	if stand_caps.is_empty():return 0.0
	var out := 0.0
	var p := int(train.get("priority", 0))
	for i in attempt.holds:
		if int(i) <= 0:continue
		var st: int = attempt.nodes[int(i)].station
		if st < 0:continue
		var kind := str(stations[st].get("kind", "loop"))
		if not stand_caps.has(kind):continue
		var cap := float(stand_caps[kind][0 if p < 50 else (1 if p < 70 else 2)]) * 60.0
		out += maxf(0.0, float(attempt.holds[i]) - cap)
	if cap_journey:
		# At most two holds over 10 min in a journey: the rest count beyond 10 min.
		var long := []
		for i in attempt.holds:
			if int(i) > 0 and float(attempt.holds[i]) > 600.0:long.append(float(attempt.holds[i]))
		long.sort()
		var allowed := 2
		if cap_journey_per > 0.0 and attempt.has("plan") and not attempt.plan.arr.is_empty():
			# A long journey may stand a little more often: one more per cap_journey_per
			# seconds of the journey beyond the first two such spans.
			allowed = maxi(2, int((float(attempt.plan.arr[-1]) - float(attempt.plan.dep[0])) / cap_journey_per))
		for k in range(0, maxi(0, long.size() - allowed)):out += long[k] - 600.0
	return out

## Planned trains that pass this attempt (_passes or _passes_general).
func _passes_of(train: Dictionary, attempt: Dictionary) -> int:
	return _passes_general(train, attempt.nodes, attempt.plan) if train.get("general", false) else _passes(train.direction, attempt.nodes, attempt.plan)

## _holdable without dispatch_loops.
func _holdable_plain(station: int, direction: int) -> bool:
	return station >= 0 and _roads(station, direction) >= 2 and stations[station].loops[direction] >= 1

## A train can stand here while nobody needs to pass it in its own direction:
## crossing an opposing train or keeping its distance behind the train ahead.
func _can_wait(station: int, direction: int) -> bool:
	if station < 0:return false
	return stations[station].faces[direction] >= 1 and stations[station].total >= 2

func _is_single_station(station: int) -> bool:
	return (station > 0 and single[station - 1]) or (station < single.size() and single[station])

## Single-line blocks this train crosses: runs of single-line segments
## between stations that have at least two roads.
func _seg_single(nodes: Array, i: int) -> bool:
	var a: int = nodes[i].station; var b: int = nodes[i + 1].station
	if a < 0 or b < 0:return false
	# Stations that are not neighbours are joined through a junction (double),
	# unless it is a further line's single junction section.
	if absi(a - b) != 1:return bool(pair_single.get("%d|%d" % [mini(a, b), maxi(a, b)], false))
	return single[mini(a, b)]

func _blocks(nodes: Array, plan: Dictionary) -> Array:
	var out := []
	var entry := -1
	var keys := []
	for i in nodes.size() - 1:
		if not _seg_single(nodes, i):continue
		if entry < 0:
			entry = i; keys = []
		keys.append("%d|%d" % [mini(nodes[i].station, nodes[i + 1].station), maxi(nodes[i].station, nodes[i + 1].station)])
		var b: int = nodes[i + 1].station
		if i + 1 == nodes.size() - 1 or stations[b].total >= 2 or not _seg_single(nodes, i + 1):
			var x: int = nodes[entry].station; var y: int = b
			out.append({entry=entry, exit=i + 1, lo=mini(x, y), hi=maxi(x, y), start=plan.dep[entry], end=plan.arr[i + 1], keys=keys})
			entry = -1
	return out
func _first_conflict(train: Dictionary, nodes: Array, plan: Dictionary) -> Dictionary:
	var best := {}
	var my_blocks := _blocks(nodes, plan)
	# `ignore` names the other half of the same physical train (a leg attached
	# to an already planned service).
	var others: Array = planned.filter(func(o):return o.id not in train.get("ignore", []))
	for other in others:
		var c := _conflict_with(train, nodes, plan, my_blocks, other)
		if not c.is_empty() and (best.is_empty() or c.time < best.time):best = c
	if refuge_road and refuge_hold_later and not _rule_off and not refuges.is_empty():
		var c := _refuge_conflict(train, nodes, plan)
		if not c.is_empty() and (best.is_empty() or c.time < best.time):best = c
	if signal_headway and plan.has("signals"):
		var c := _signal_conflict(train, plan)
		if not c.is_empty() and (best.is_empty() or c.time < best.time):best = c
	# Station capacity: standing trains at each call (and, at the terminals
	# listed in terminal_capacity, at this train's first and last calls too).
	for i in range(0 if not terminal_capacity.is_empty() else 1, nodes.size() if not terminal_capacity.is_empty() else nodes.size() - 1):
		var n: Dictionary = nodes[i]
		if n.station < 0:continue
		var terminal: bool = terminal_capacity.has(n.station) or (train.get("general", false) and general_terminals.has(n.station))
		var mydir := _dir(train, n)
		if (i == 0 or i == nodes.size() - 1) and not (terminal and n.call):continue
		# Shared roads: a single-line station, or a double-line one whose
		# crossovers let both directions use every road.
		var single_station: bool = _is_single_station(n.station) or bool(stations[n.station].get("shared", false))
		var a: float = plan.arr[i]; var d: float = plan.dep[i] if n.call else plan.arr[i] + 30.0
		if terminal:
			var mine := _occupied(nodes, plan, i)
			a = mine[0]; d = mine[1]
		var present := []
		for other in others:
			var j: int = other.index.get(n.station, -1)
			if j < 0:continue
			var odir := int(other.nodes[j].get("dir", other.direction))
			if not single_station and odir != mydir:continue
			var oa: float = other.arr[j]; var od: float = other.dep[j]
			if not other.nodes[j].call:od = oa + 30.0
			if terminal:
				var theirs := _occupied(other.nodes, other, j)
				oa = theirs[0]; od = theirs[1]
			if oa < d and od > a:present.append([maxf(oa, a), od, odir == mydir, other.nodes[j].call, other.nodes[j].call and od - oa > LOOP_STAND])
		if present.is_empty():continue
		# Most other trains present at once while we are here: same-direction
		# trains share the roads reachable in our direction, and at a
		# single-line station everybody shares the station's roads.
		var limits := [[true, stations[n.station].roads[mydir], false]]
		if single_station:limits.append([false, stations[n.station].total, false])
		if terminal:
			for limit in limits:limit[1] = mini(limit[1], int(terminal_capacity.get(n.station, general_terminals.get(n.station, 99))))
		# loop_capacity: trains standing a hold at once, this one among them, are no more
		# than the loops of their side (the main stays the through road).
		# (A double-line station whose crossovers reach every road is `shared` for the road
		# count above; its sides are still its sides.)
		if loop_capacity and not _is_single_station(n.station) and not terminal and n.call and d - a > LOOP_STAND:
			limits.append([true, maxi(1, int(stations[n.station].get("own_loops", stations[n.station].loops)[mydir])), false, true])
		if (face_limits or (single_face_limits and single_station)) and n.call and not terminal:
			# A train booked to stop needs a platform face, even for a technical
			# stop to cross or be overtaken (receiving_berths.gd): at a
			# single-line station the faces are one pool for both directions.
			var faces: Dictionary = stations[n.station].faces
			var f: int = maxi(faces[1], faces[-1]) if single_station else int(faces[mydir])
			if f < (stations[n.station].total if single_station else stations[n.station].roads[mydir]):limits.append([not single_station, f, true])
		for limit in limits:
			var subset := present.filter(func(p):return (p[2] or not limit[0]) and (p[3] or not limit[2]) and (p[4] or limit.size() < 4))
			var events := []
			for p in subset:
				events.append([p[0], 1]); events.append([p[1], -1])
			events.sort_custom(func(x, y):return x[0] < y[0] or (x[0] == y[0] and x[1] < y[1]))
			var count := 0
			for ev in events:
				count += ev[1]
				if ev[1] > 0 and count + 1 > limit[1]:
					var leaving := INF
					for p in subset:
						if p[0] <= ev[0] and p[1] > ev[0]:leaving = minf(leaving, p[1])
					var c := {kind="capacity", node=i, time=ev[0], delay=leaving + BLOCK_MARGIN - a, other=""}
					if best.is_empty() or c.time < best.time:best = c
					break
	return best

## When a train holds a platform at node j of its plan: from its rake's arrival
## before it starts, until it clears after it ends, or while it stands there.
func _occupied(nodes: Array, plan: Dictionary, j: int) -> Array:
	var a: float = plan.arr[j]; var d: float = plan.dep[j]
	if not nodes[j].call:return [a, a + 30.0]
	if j == 0 and nodes[j].station >= 0:return [d - terminal_lead, d]
	if j == nodes.size() - 1 and nodes[j].station >= 0:return [a, a + terminal_clear]
	return [a, d]

func _conflict_with(train: Dictionary, nodes: Array, plan: Dictionary, my_blocks: Array, other: Dictionary) -> Dictionary:
	if train.get("general", false) or other.get("general", false):return _conflict_general(train, nodes, plan, my_blocks, other)
	if other.direction == train.direction:
		var previous := 0
		var last_i := -1; var last_j := -1
		for i in nodes.size():
			var j: int = other.index.get(nodes[i].station, -1) if nodes[i].station >= 0 else -1
			if j < 0:
				if nodes[i].station < 0 and i in [0, nodes.size() - 1]:
					# Shared portal: same timing point when both use it.
					var oi: int = 0 if i == 0 else other.nodes.size() - 1
					if other.nodes[oi].station == -1 and absf(other.nodes[oi].s - nodes[i].s) < 50.0:j = oi
				if j < 0:continue
			# A train of the second line uses the other end of this station: the
			# two never follow each other through it.
			if nodes[i].get("apart", false) != other.nodes[j].get("apart", false):continue
			var ma: float = plan.arr[i]; var md: float = plan.dep[i]
			var oa: float = other.arr[j]; var od: float = other.dep[j]
			# The two ran by different lines since their last shared station:
			# their order there says nothing about this one.
			if last_i >= 0 and (i - last_i != 1 or absi(j - last_j) != 1):previous = 0
			last_i = i; last_j = j
			# Order is judged by arrival; a stopped train may be passed.
			var order_arr := 1 if ma > oa else -1   # 1: we are behind
			var order_dep := 1 if md > od else -1
			if previous != 0 and order_arr != previous:
				# Order changed between stations: we caught (or were caught by) it.
				if order_arr < 0:
					return {kind="catch", node=i - 1, time=plan.dep[i - 1], delay=oa + HEADWAY - ma, other=other.id}
				return {kind="caught", node=i - 1, time=plan.dep[i - 1], delay=0.0, other=other.id, other_node=j}
			if absf(ma - oa) < HEADWAY and order_arr > 0:
				return {kind="headway", node=i, time=ma, delay=oa + HEADWAY - ma, other=other.id, arrival=true}
			if absf(md - od) < HEADWAY and order_dep > 0 and i < nodes.size() - 1:
				return {kind="headway", node=i, time=md, delay=od + HEADWAY - md, other=other.id}
			# Running just ahead of a planned train: it would be checked by our
			# signals. Stand aside earlier (a faster train) or keep the gap.
			var gap := _gap(int(train.get("priority", 0)), int(other.get("priority", 0)))
			if order_arr < 0 and order_dep < 0 and i > 0 and (oa - ma < gap or (i < nodes.size() - 1 and od - md < gap)):
				return {kind="caught", node=i, time=ma, delay=0.0, other=other.id, need=gap}
			if order_arr != order_dep:
				# In the loop pass_lead before its passer arrives, or passed a station earlier.
				if pass_lead > 0.0 and order_arr < 0 and i > 0 and oa - ma < pass_lead and not _is_single_station(nodes[i].station):
					return {kind="caught", node=i - 1, time=plan.dep[i - 1], delay=0.0, other=other.id, other_node=j}
				# Passed here: we must be standing in a loop at a call.
				if order_arr < 0 and not (nodes[i].call and _holdable(nodes[i].station, train.direction, i)):
					return {kind="caught", node=i, time=ma, delay=0.0, other=other.id}
				# Its refuge here is the other line's main, and that line's trains are due.
				if order_arr < 0 and _refuge_blocked(train, nodes, i, ma, md):
					return {kind="caught", node=i, time=ma, delay=0.0, other=other.id, waive=i}
				if order_arr > 0:
					# We would overtake a planned train: not allowed for a later train.
					return {kind="overtake_earlier", node=i, time=md, delay=od + HEADWAY - md, other=other.id}
			previous = order_dep
		return {}
	# Opposing: exclusive single-line blocks.
	var their := _blocks(other.nodes, other)
	for b in my_blocks:
		for o in their:
			if o.lo >= b.hi or b.lo >= o.hi:continue
			if b.start < o.end + crossing_margin and o.start < b.end + crossing_margin:
				return {kind="block", node=b.entry, time=b.start, delay=o.end + crossing_margin - b.start, other=other.id}
	return {}

## _conflict_with when either train is general: the same-direction rules over the
## stations both pass running the same way, then every single-line block both
## use (by station pairs), whichever way each runs.
func _conflict_general(train: Dictionary, nodes: Array, plan: Dictionary, my_blocks: Array, other: Dictionary) -> Dictionary:
	var previous := 0
	var last_i := -1; var last_j := -1
	for i in nodes.size():
		var j: int = other.index.get(nodes[i].station, -1) if nodes[i].station >= 0 else -1
		if j < 0:
			if nodes[i].station < 0 and i in [0, nodes.size() - 1]:
				var oi: int = 0 if i == 0 else other.nodes.size() - 1
				if other.nodes[oi].station == -1 and absf(other.nodes[oi].s - nodes[i].s) < 50.0:j = oi
			if j < 0:continue
		if _dir(train, nodes[i]) != int(other.nodes[j].get("dir", other.direction)):
			previous = 0; last_i = -1
			continue
		if nodes[i].get("apart", false) != other.nodes[j].get("apart", false):continue
		var ma: float = plan.arr[i]; var md: float = plan.dep[i]
		var oa: float = other.arr[j]; var od: float = other.dep[j]
		if last_i >= 0 and (i - last_i != 1 or absi(j - last_j) != 1):previous = 0
		last_i = i; last_j = j
		var order_arr := 1 if ma > oa else -1
		var order_dep := 1 if md > od else -1
		if previous != 0 and order_arr != previous:
			if order_arr < 0:
				return {kind="catch", node=i - 1, time=plan.dep[i - 1], delay=oa + HEADWAY - ma, other=other.id}
			return {kind="caught", node=i - 1, time=plan.dep[i - 1], delay=0.0, other=other.id, other_node=j}
		if absf(ma - oa) < HEADWAY and order_arr > 0:
			return {kind="headway", node=i, time=ma, delay=oa + HEADWAY - ma, other=other.id, arrival=true}
		if absf(md - od) < HEADWAY and order_dep > 0 and i < nodes.size() - 1:
			return {kind="headway", node=i, time=md, delay=od + HEADWAY - md, other=other.id}
		var gap := _gap(int(train.get("priority", 0)), int(other.get("priority", 0)))
		if order_arr < 0 and order_dep < 0 and i > 0 and (oa - ma < gap or (i < nodes.size() - 1 and od - md < gap)):
			return {kind="caught", node=i, time=ma, delay=0.0, other=other.id, need=gap}
		if order_arr != order_dep:
			if pass_lead > 0.0 and order_arr < 0 and i > 0 and oa - ma < pass_lead and not _is_single_station(nodes[i].station):
				return {kind="caught", node=i - 1, time=plan.dep[i - 1], delay=0.0, other=other.id, other_node=j}
			if order_arr < 0 and not (nodes[i].call and _holdable(nodes[i].station, _dir(train, nodes[i]), i)):
				return {kind="caught", node=i, time=ma, delay=0.0, other=other.id}
			if order_arr < 0 and _refuge_blocked(train, nodes, i, ma, md):
				return {kind="caught", node=i, time=ma, delay=0.0, other=other.id, waive=i}
			if order_arr > 0:
				return {kind="overtake_earlier", node=i, time=md, delay=od + HEADWAY - md, other=other.id}
		previous = order_dep
	var their := _blocks(other.nodes, other)
	for b in my_blocks:
		for o in their:
			if not b.keys.any(func(k):return k in o.keys):continue
			if b.start < o.end + crossing_margin and o.start < b.end + crossing_margin:
				return {kind="block", node=b.entry, time=b.start, delay=o.end + crossing_margin - b.start, other=other.id}
	return {}

# Latest call at or before the conflict where this train can wait.
func _hold_node(train: Dictionary, nodes: Array, plan: Dictionary, conflict: Dictionary) -> int:
	var limit: int = conflict.node
	if conflict.kind == "caught":
		# A faster planned train catches us in the section after node: wait at
		# the latest loop call it reaches after we do, so it passes us there.
		var other: Dictionary = {}
		for p in planned:
			if p.id == conflict.other:other = p
		var blocked := -1; var blocked_need := 0.0
		var seen := -1
		var fallback := -1
		var capped := -1; var capped_need := 0.0
		for i in range(limit, -1, -1):
			var n: Dictionary = nodes[i]
			if shared_run_holds and n.station >= 0 and not other.is_empty():
				# Only back along the way both run together up to the conflict.
				var k: int = other.index.get(n.station, -1)
				if seen >= 0 and (k < 0 or absi(k - seen) != 1):break
				if k >= 0:seen = k
			if n.station < 0 or i == nodes.size() - 1:continue
			if i == 0 and not n.call:continue
			if i > 0 and not _holdable(n.station, _dir(train, n), i):
				# dispatch_loops: a station that is a loop but not the dispatcher's, kept in
				# case there is no other.
				if dispatch_loops and fallback < 0 and other.index.get(n.station, -1) >= 0 and _holdable_plain(n.station, _dir(train, n)):fallback = i
				continue
			var j: int = other.index.get(n.station, -1)
			if j < 0:continue
			var need: float = other.dep[j] + _gap(int(train.get("priority", 0)), int(other.get("priority", 0))) - plan.dep[i]
			# Not where it would stand on the other line's main with that line's trains
			# due, unless there is nowhere else (then as without the rule).
			if need > 0 and _refuge_blocked(train, nodes, i, plan.arr[i], plan.dep[i] + need):
				if blocked < 0:
					blocked = i; blocked_need = need
				continue
			if need > 0 and _over_cap(train, nodes, i, need):
				# stand_caps: longer than its kind of station takes; kept in case no
				# earlier place can take it.
				if capped < 0:
					capped = i; capped_need = need
				continue
			if need > 0:
				conflict.delay = need
				if not n.call:
					n.call = true; n.technical = true; n.dwell = 0.0
				return i
		if capped >= 0:
			conflict.delay = capped_need
			var c: Dictionary = nodes[capped]
			if not c.call:
				c.call = true; c.technical = true; c.dwell = 0.0
			return capped
		if fallback >= 0 and blocked < 0:
			# dispatch_loops found no loop of the dispatcher's: passed where it was before.
			var o: int = other.index.get(nodes[fallback].station, -1)
			var fneed: float = other.dep[o] + _gap(int(train.get("priority", 0)), int(other.get("priority", 0))) - plan.dep[fallback]
			if fneed > 0:
				_pass_fallback[fallback] = true
				conflict.delay = fneed
				var f: Dictionary = nodes[fallback]
				if not f.call:
					f.call = true; f.technical = true; f.dwell = 0.0
				return fallback
		if blocked >= 0 and not conflict.has("waive"):
			conflict.delay = blocked_need
			var b: Dictionary = nodes[blocked]
			if not b.call:
				b.call = true; b.technical = true; b.dwell = 0.0
			return blocked
		if caught_start and nodes[0].call and nodes[0].station >= 0 and not other.is_empty():
			# No loop between its start and the conflict: it starts behind the other,
			# its first station shared with it reached once the other has left it.
			for f in range(0, limit + 1):
				var k: int = other.index.get(nodes[f].station, -1) if nodes[f].station >= 0 else -1
				if k < 0 or _dir(train, nodes[f]) != int(other.nodes[k].get("dir", other.direction)):continue
				var sneed: float = other.dep[k] + _gap(int(train.get("priority", 0)), int(other.get("priority", 0))) - plan.arr[f]
				# CAUGHT_START_MAX bounds the start's move in all, not each time.
				if sneed <= 0.0 or _shift_now + sneed > CAUGHT_START_MAX:break
				conflict.delay = sneed
				return 0
		return -1
	# hold_once (and every signal conflict): at the last call before the conflict
	# (before the station, for a train arriving too close behind another), so a train
	# held for one ahead does not stop where it is not booked to.
	if conflict.kind == "signal" or (hold_once and conflict.kind == "headway"):
		var last := maxi(0, limit - 1) if conflict.get("arrival", false) else limit
		var first_call := -1
		for i in range(mini(last, nodes.size() - 2), -1, -1):
			if i == 0:
				if nodes[0].call and (first_call < 0 or not _over_cap(train, nodes, 0, float(conflict.delay))):return 0
				return first_call
			if nodes[i].station >= 0 and nodes[i].call:
				if not _over_cap(train, nodes, i, float(conflict.delay)):return i
				if first_call < 0:first_call = i
		return first_call
	# A full terminal at the first call: start later (the departure moves).
	if conflict.kind == "capacity" and limit == 0:return 0 if nodes[0].call else -1
	if conflict.kind == "capacity":limit -= 1
	# single_stand_cap: a long wait for a crossing is not booked at a station on the
	# single line; the train waits at its last call before the single line, or starts later.
	if single_stand_cap > 0.0 and conflict.kind == "block":
		var before := _before_single_line(train, nodes, plan, conflict)
		if before >= 0:return before
	# Prefer a call with a loop, so a waiting train never blocks the main line.
	var fallback := -1
	var capped := -1
	for i in range(limit, -1, -1):
		var n: Dictionary = nodes[i]
		if i == 0:
			if n.call and (capped < 0 or not _over_cap(train, nodes, 0, float(conflict.delay))):return 0
			if capped < 0:return -1
			break
		if n.station < 0 or i >= nodes.size() - 1:continue
		if _can_wait(n.station, _dir(train, n)):
			if _over_cap(train, nodes, i, float(conflict.delay)):
				if capped < 0:capped = i
				continue
			# Technical halt for a crossing or headway, as on Indian single lines.
			if not n.call:
				n.call = true; n.technical = true; n.dwell = 0.0
			return i
		if n.call and fallback < 0:fallback = i
	if capped >= 0:
		var c: Dictionary = nodes[capped]
		if not c.call:
			c.call = true; c.technical = true; c.dwell = 0.0
		return capped
	return fallback

## This train's runs over the single legs: {leg, way (1: from the leg's first
## station), entry (the node it leaves), start, end}.
func _leg_uses(nodes: Array, plan: Dictionary) -> Array:
	var out := []
	for i in nodes.size() - 1:
		var a: int = nodes[i].station; var b: int = nodes[i + 1].station
		for k in legs.size():
			if (a == legs[k][0] and b == legs[k][1]) or (a == legs[k][1] and b == legs[k][0]):
				out.append({leg=k, way=1 if a == legs[k][0] else -1, entry=i, start=plan.dep[i], end=plan.arr[i + 1]})
	return out

## Two runs the opposite way over one leg, booked on it together. A train running
## in (to the leg's first station) may follow one running out only LEG_MARGIN
## after that has reached the far end; one running out may leave as the other
## arrives.
func _legs_meet(x: Dictionary, y: Dictionary) -> bool:
	if x.leg != y.leg or x.way == y.way:return false
	return x.start < y.end + (leg_margin_in if y.way == 1 else leg_margin_out) and y.start < x.end + (leg_margin_in if x.way == 1 else leg_margin_out)

## The check and adjust step for the single legs, after every train is planned
## (the new day, 6 Dec 2026). The planner books the Ernakulam Jn-D cabin leg as
## double line, so opposing trains were timed over it together (16 pairs within
## three minutes of each other at Ernakulam Jn in the 445-service day). Planning
## the leg as a single block was tried twice: as a section of `single` it was
## compared by station index range with every single section of the coast, and
## the whole day moved (329 services); as a conflict of its own in add() the
## starters it moved, and the terminal platforms the held trains took later,
## moved 53 to 60 services over the day, K1 among them. So this step changes
## nothing but the trains it names, and of them only the last arrival: where two
## trains are booked over a leg together and the one running in ends its journey
## at the leg's station, that train stands at its last call before the leg until
## the other has cleared it (not longer than LEG_GIVE_WAY), provided its new times
## from that call on meet no planned train: nothing else on the leg, the headways
## and the order of the trains it runs among, the platforms of its terminus. A
## pair that cannot be parted so stays as booked, for the dispatcher (which sends
## one train at once and the other behind it), and is listed in legs_left.
## Returns the log entries of the stands booked.
func separate_legs() -> Array:
	var booked := []
	legs_left = []
	if legs.is_empty():return booked
	var refused := {}
	for _round in 400:
		var runs := []
		for p in planned:
			for u in _leg_uses(p.nodes, p):runs.append([p, u])
		var pairs := []
		for i in runs.size():
			for j in range(i + 1, runs.size()):
				if _legs_meet(runs[i][1], runs[j][1]):
					var into: Array = runs[i] if runs[i][1].way == -1 else runs[j]
					var out: Array = runs[j] if runs[i][1].way == -1 else runs[i]
					pairs.append({into=into[0], use=into[1], out=out[0], other=out[1], time=minf(into[1].start, out[1].start)})
		pairs.sort_custom(func(x, y):return x.time < y.time or (x.time == y.time and str(x.into.id) + str(x.out.id) < str(y.into.id) + str(y.out.id)))
		var moved := false
		for pair in pairs:
			var key := "%s|%s" % [pair.into.id, pair.out.id]
			if refused.has(key):continue
			var entry := _leg_stand(pair.into, pair.use, pair.out, pair.other, runs)
			# Else the one running out waits to start, where it starts at the leg's station.
			if entry.is_empty() and leg_margin_out > 0.0:entry = _leg_start(pair.out, pair.other, pair.into, pair.use, runs)
			if entry.is_empty():
				refused[key] = true
				continue
			booked.append(entry)
			moved = true
			break
		if not moved:
			for pair in pairs:
				legs_left.append({leg=pair.use.leg, into=pair.into.id, out=pair.out.id, time=pair.time})
				log.append({train=pair.into.id, kind="leg_left", at="", where="", other=pair.out.id, delay=0.0})
			break
	log.append_array(booked)
	return booked

## separate_legs: `into` (its run `use` into the leg's station) stands at its last
## call before the leg until `out` has run out over it. {} when it may not.
func _leg_stand(into: Dictionary, use: Dictionary, out: Dictionary, other: Dictionary, runs: Array) -> Dictionary:
	if not into.has("train") or (use.entry + 1 != into.nodes.size() - 1 and not leg_stand_through):return {}
	var at := -1
	for i in range(use.entry, 0, -1):
		var n: Dictionary = into.nodes[i]
		if n.station >= 0 and n.call and _can_wait(n.station, _dir(into.train, n)):
			at = i; break
	if at < 0:return {}
	var delay: float = ceilf((other.end + leg_margin_in - use.start) / 60.0) * 60.0
	if delay <= 0.0 or delay > LEG_GIVE_WAY:return {}
	var holds: Dictionary = into.holds.duplicate()
	holds[at] = holds.get(at, 0.0) + delay
	var times := _times(into.train, into.nodes, holds, into.start_shift)
	# No other train on the leg against it at its new time.
	for u in _leg_uses(into.nodes, times):
		for r in runs:
			if r[0] != into and _legs_meet(u, r[1]):return {}
	# Judged from the call where it stands on: before it nothing moves (and trains
	# planned after it were planned around it there).
	if not _moves_clear(into, at, times):return {}
	into.holds = holds
	_retime(into, times)
	return {train=into.id, kind="leg", at=_code(into.nodes[at].station), where=_code(into.nodes[use.entry + 1].station), other=out.id, delay=delay / 60.0}

## separate_legs with leg_margin_out: `out` (its run `use` out over the leg) starts at
## the leg's station and leaves leg_margin_out after `into` has come in over the leg.
## {} when it may not (as _leg_stand).
func _leg_start(out: Dictionary, use: Dictionary, into: Dictionary, other: Dictionary, runs: Array) -> Dictionary:
	if not out.has("train") or use.entry != 0 or not out.nodes[0].call:return {}
	var first: float = ceilf((other.end + leg_margin_out - use.start) / 60.0) * 60.0
	if first <= 0.0 or first > LEG_GIVE_WAY:return {}
	var holds: Dictionary = {}
	var times: Dictionary = {}
	var delay := first
	# leg_start_search: a minute later each time, up to LEG_GIVE_WAY, until its new
	# times are clear. Off: the first only.
	while delay <= (LEG_GIVE_WAY if leg_start_search else first):
		holds = out.holds.duplicate()
		holds[0] = holds.get(0, 0.0) + delay
		times = _times(out.train, out.nodes, holds, out.start_shift)
		var clear := true
		for u in _leg_uses(out.nodes, times):
			for r in runs:
				if r[0] != out and _legs_meet(u, r[1]):clear = false
		if clear and _moves_clear(out, 0, times):break
		times = {}
		delay += 60.0
	if times.is_empty():return {}
	out.holds = holds
	_retime(out, times)
	return {train=out.id, kind="leg_start", at=_code(out.nodes[0].station), where=_code(out.nodes[1].station), other=into.id, delay=delay / 60.0}

## A planned train's new times from node `at` on meet no other planned train (before
## it nothing moves, and trains planned after it were planned around it there).
func _moves_clear(p: Dictionary, at: int, times: Dictionary) -> bool:
	var index := planned.find(p)
	planned.remove_at(index)
	var part := {arr=times.arr.slice(at), dep=times.dep.slice(at)}
	if times.has("signals"):
		part.signals = []
		for x: Array in times.signals:
			if int(x[4]) >= at:part.signals.append([x[0], x[1], x[2], x[3], int(x[4]) - at])
	var kept := _pass_fallback
	_pass_fallback = {}
	for k in p.get("pass_fallback", {}):
		if int(k) >= at:_pass_fallback[int(k) - at] = true
	var clash := _first_conflict(p.train, p.nodes.slice(at), part)
	_pass_fallback = kept
	planned.insert(index, p)
	return clash.is_empty()

## A planned train's times replaced (separate_legs), its block signals re-indexed.
func _retime(p: Dictionary, times: Dictionary) -> void:
	if signal_headway:
		for x: Array in p.get("signals", []):
			var list: Array = _signal_index.get(x[0], [])
			for k in range(list.size() - 1, -1, -1):
				if list[k][3] == p.id:list.remove_at(k)
	p.arr = times.arr; p.dep = times.dep
	if times.has("signals"):p.signals = times.signals
	if signal_headway:_index_signals(p)

## Same-direction order changes between planned trains: who passed whom where.
func overtakes() -> Array:
	var out := []
	for a in planned.size():
		for b in range(a + 1, planned.size()):
			var x: Dictionary = planned[a]; var y: Dictionary = planned[b]
			if x.direction != y.direction and not (x.get("general", false) or y.get("general", false)):continue
			for i in x.nodes.size():
				var station: int = x.nodes[i].station
				if station < 0:continue
				var j: int = y.index.get(station, -1)
				if j < 0:continue
				if int(x.nodes[i].get("dir", x.direction)) != int(y.nodes[j].get("dir", y.direction)):continue
				var arr_order: bool = x.arr[i] < y.arr[j]
				var dep_order: bool = x.dep[i] < y.dep[j]
				if arr_order != dep_order:
					var passer: Dictionary = x if dep_order else y
					var passed: Dictionary = y if dep_order else x
					out.append({passer=passer.id, passed=passed.id, station=stations[station].code,
						time=minf(x.dep[i], y.dep[j])})
	out.sort_custom(func(p, q):return p.time < q.time)
	return out
