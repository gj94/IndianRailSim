extends RefCounted
## World-owned traffic control. No scenes, input devices or rendering dependencies.
## Only the interlocking grants authority; planning cannot bypass safety checks.
const Policy := preload("res://sim/priority_dispatch.gd")
const Prediction := preload("res://sim/dispatch_prediction.gd")
const Resources := preload("res://sim/dispatch_resources.gd")
const Planner := preload("res://sim/dispatch_planner.gd")
const Precedence := preload("res://sim/precedence.gd")
## Seconds between dispatcher decision cycles (was 0.5 until 24 Nov 2026;
## a controller reacting within a second is still faster than real practice).
const INTERVAL := 1.0
const JOURNAL_LIMIT := 256
const DEFAULT_SPREAD := 8
var enabled := false
## Diagnostic switches for the 24 Nov 2026 rules (all on in the game). Not
## saved: trials set them from --disable-rule= to compare behaviour.
## Status groups (constants, not literals built on every check).
const WAITING_STATUSES := ["waiting", "held", "blocked"]
const NOTICE_STATUSES := ["waiting", "held", "blocked", "attention"]
var rules := {ends_anywhere=true,own_lead=true,near_call=true,rake_in=false,longer_first=true,own_road=true,start_road=true,start_way_out=true,precedence=true,tier_aging=true,unblocker=false,overtake_road=true,mutual_lock=true,overtake_departs=true,stopper_loop=true,depot_starts=true,crossing_wait_cap=true,run_through=true,overtake_loss=true,crossing_outsider_wait=true,crossing_late_opponent=false,serving_side=true,section_release=true,crossing_opponent_ready=false,stock_escape=true,crossing_queue=false,follow_main=true,overtake_worth=true,hold_limits=true,booked_passers=true,vb_first=true,leg_keep_clear=true,vb_near=true,rake_gap=true,vb_close=true,vb_path=true,vb_not_behind=true,hold_from_home=true,road_given_ahead=true,crossing_vb_wait=true,vb_beside=true,way_out=true,turn_kept=true,crossing_booked=true,room_kept=true,ends_here=true,hold_bound=true,short_main=true,loop_for_hold=true,keep_if_coming=true,another_open=true,open_ring=true,roads_agree=true,loop_between=true,rake_admitted=true,plan_platform=true,plan_stalled=true}
var interval := INTERVAL
var manual_service := ""
var hold_maruthur := false
var operator_holds := {}
var inhibited_signals := {}
var platform_preferences := {}
var states := {}
var journal: Array = []
var alerts: Array = []
var revision := 0
var cycles := 0
var _world: WeakRef
var _planner := Planner.new()
var future_clearances := preload("res://sim/future_clearance.gd").new()
var predictive := preload("res://sim/predictive_dispatch.gd").new()
var _next_tick := 0.0
var _wait_since := {}
var _last_state := {}
var _advisory_release_until := {}
## The trains that start at each station before long (DepotStarts.start_roads); made again, not saved.
var starting_soon := {}
var _seq := 0
var _running := false
## The per-train part of a decision cycle is spread over this many simulation
## slices after its tick, so no single step carries the whole pass. 1 = the
## whole cycle inside the tick's slice, as it was until R73.
var spread := DEFAULT_SPREAD
## The cycle in flight between slices: stage, order of service, progress and
## the states decided so far. Saved, so a restored world resumes it exactly.
var _cycle := {}

func _init(w) -> void:
	_world = weakref(w)

func set_mode(mode: String) -> Dictionary:
	if mode not in ["classic","predictive"]:return {ok=false,reason="Choose Classic or Predictive V2"}
	predictive.configure(mode=="predictive")
	var w=_world.get_ref()
	if w!=null:_record(w,"operator","","Dispatcher: "+("Predictive V2" if predictive.enabled else "Classic")+"; existing authorities retained")
	return {ok=true,reason=""}

func advance() -> void:
	var w = _world.get_ref()
	if w == null: return
	if not _cycle.is_empty():
		_continue_cycle(w)
		return
	if w.time + .000001 < _next_tick: return
	_next_tick = w.time + interval
	if spread <= 1:
		run_cycle(enabled)
		return
	if _running: return
	cycles += 1
	_cycle = {stage=0,route=enabled,ids=[],index=0,per=1,states={}}
	_continue_cycle(w)

## A whole decision cycle now. A spread cycle still in flight is completed first.
func run_cycle(route_trains: bool = true) -> void:
	var w = _world.get_ref()
	if w == null or _running: return
	while not _cycle.is_empty(): _continue_cycle(w,true)
	cycles += 1
	_cycle = {stage=0,route=route_trains,ids=[],index=0,per=1,states={}}
	while not _cycle.is_empty(): _continue_cycle(w,true)

## One simulation slice's share of a decision cycle (all of it when `whole`):
## 0 forecasts, 1 holds and the order of service, 2 a few trains at a time,
## then the results are published together. Interlocking decides each route
## when it is asked for, so a train decided a few slices later is as safe.
## Its repeated questions to the world are answered once for the slice
## (RailWorld.dispatch_memo; perf, exact).
func _continue_cycle(w, whole: bool = false) -> void:
	if _running: return
	w.dispatch_memo(true)
	_cycle_slice(w, whole)
	w.dispatch_memo(false)

func _cycle_slice(w, whole: bool) -> void:
	if _running: return
	_running = true
	var route_trains: bool = _cycle.route
	var stamp: int=Time.get_ticks_usec() if w.profile_enabled else 0
	Planner.one_road = w._fouls.get("as_one", {})
	if _cycle.stage == 0:
		future_clearances.update(w,self,route_trains)
		if w.profile_enabled:stamp=w._profile_phase("d.future_clearances",stamp)
		for id in w.dispatch_holds.keys():
			if not w.trains.has(id) or not w.trains.has(w.dispatch_holds[id].get("other", "")): w.dispatch_holds.erase(id)
		if route_trains:predictive.update(w,self)
		if w.profile_enabled:stamp=w._profile_phase("d.predictive",stamp)
		_cycle.stage = 1
		if not whole:
			_running = false
			return
	if _cycle.stage == 1:
		# The hold policy in two slices: existing holds first, then the scan for new
		# overtakes with the order of service (the step at the 99th percentile, R89).
		if route_trains: Policy.maintain(w)
		if w.profile_enabled:stamp=w._profile_phase("d.policy_update",stamp)
		_cycle.stage = 1.5
		if not whole:
			_running = false
			return
	if _cycle.stage == 1.5:
		if route_trains: Policy.scan(w)
		if w.profile_enabled:stamp=w._profile_phase("d.policy_scan",stamp)
		for id in w.dispatch_holds.keys():
			var hold: Dictionary=w.dispatch_holds[id]
			# A station's ready-to-depart wait is shared across successive expresses.
			# An arrived express still finishes its committed pass with full tail
			# clearance. Never use lateness accumulated before this booked call.
			var waited: float=Policy.ready_wait(w,w.trains[id],hold.get("station",""))
			# (Rule hold_bound: less for any but a Vande Bharat, priority_dispatch.gd.)
			var passer: Train=w.trains.get(str(hold.get("other","")))
			var budget: float=Precedence.hold_budget(w.trains[id].dispatch_priority) if passer!=null and passer.dispatch_priority>=90 else Policy.hold_bound(w,w.trains[id],Policy.Frames.by_code(w,str(hold.get("station",""))))
			var aged: bool=hold.get("kind","")=="overtake" and (waited>=budget or w.time-hold.get("created",w.time)>budget)
			if route_trains and aged and not Policy.overtake_in_progress(w,hold) and not _advisory_release_until.has(id):
				_advisory_release_until[id]=w.time+120
				_record(w,"replan",id,"Station wait budget reached: seek a safe departure before accepting another overtake")
			if w.time<_advisory_release_until.get(id,-1):w.dispatch_holds.erase(id)
		for id in _advisory_release_until.keys():
			if w.time>=_advisory_release_until[id]:_advisory_release_until.erase(id)
		var services: Array = w.active_trains()
		# Each train's priority once, in a row [-priority, id] that the engine's own
		# sort puts in order (perf, exact): rows compare by their first entry, then
		# their second, so the order is by priority, highest first, then by id, as
		# the comparison used to ask, and ids are unique, so no sort can order the
		# rows any other way.
		# Rule longer_first: between the two, how long each has waited. Trains of one category all
		# stand at its top after some minutes, and by id alone L132 left Sasthankotta before L143,
		# which had come 11 min earlier.
		var longer: bool = rules.get("longer_first", false)
		var rows: Array = []
		var several: bool = Planner._network(w)
		for s: Train in services:
			var priority: float = _effective_priority(w, s)
			if several and s.depot.get("phase", "") == "positioning": priority = _rake_priority(w, s, priority)
			rows.append([-priority, -waited_seconds(w, s) if longer else 0.0, s.id])
		rows.sort()
		var ids: Array = []
		ids.resize(rows.size())
		for i: int in rows.size():ids[i] = rows[i][2]
		_cycle.ids = ids
		_cycle.per = maxi(1,ceili(float(services.size())/maxi(1,spread)))
		if w.profile_enabled:stamp=w._profile_phase("d.holds_and_sort",stamp)
		_cycle.stage = 2
		if not whole:
			_running = false
			return
	var ids: Array = _cycle.ids
	var pending: Dictionary = _cycle.states
	var share: int = ids.size() if whole else int(_cycle.per)
	while share > 0 and _cycle.index < ids.size():
		var id: String = ids[_cycle.index]
		_cycle.index += 1
		if not w.trains.has(id): continue
		var t: Train = w.trains[id]
		if t.lifecycle != "active": continue
		share -= 1
		_kept_approach = []
		if route_trains: _prepare_approach(w,t)
		if w.profile_enabled:stamp=w._profile_phase("d.prepare_approach",stamp)
		if route_trains: _prepare_run_through(w,t)
		if w.profile_enabled:stamp=w._profile_phase("d.prepare_run_through",stamp)
		var state := _evaluate(w, t, route_trains)
		_kept_approach = []
		if w.profile_enabled:stamp=w._profile_phase("d.evaluate",stamp)
		state.planned_crossing=future_clearances.advice(w,t)
		state.planned_overtake=predictive.advice(w,t) if predictive.enabled else ""
		if not state.planned_crossing.is_empty() and state.status in ["blocked","waiting"]:
			state.reason=state.planned_crossing+" · "+state.reason
		pending[t.id] = state
		var waiting: bool = state.status in WAITING_STATUSES and not operator_holds.has(t.id)
		if waiting and not _wait_since.has(t.id): _wait_since[t.id] = w.time
		elif not waiting: _wait_since.erase(t.id)
		state.wait_seconds = maxf(0, w.time - _wait_since.get(t.id, w.time))
		var signature: String = state.status + ":" + state.reason + ":" + state.get("destination", "")
		if signature != _last_state.get(t.id, ""):
			_last_state[t.id] = signature
			_record(w, "decision", t.id, state.reason if not state.reason.is_empty() else state.status.capitalize())
	if _cycle.index < ids.size():
		_running = false
		return
	# Publish the whole cycle at once: the desk never sees half of one.
	states.clear()
	for id in pending: states[id] = pending[id]
	var trains: Array = w.trains.values()
	var published: Array = _published_idle
	# The services off the map as the last publish put them, while nothing they
	# were made from has changed (perf; see _published_idle).
	var unchanged: bool = not published.is_empty() and trains == published[0] and pending.has_all(published[3])
	if unchanged:
		var revisions: PackedInt64Array = published[1]
		var i := 0
		for t: Train in trains:
			if t.state_revision != revisions[i]:
				unchanged = false
				break
			i += 1
	if unchanged:
		states.merge(published[2], true)
	else:
		var revisions := PackedInt64Array()
		revisions.resize(trains.size())
		var idle := {}
		var active: Array = []
		var i := 0
		for t: Train in trains:
			revisions[i] = t.state_revision
			i += 1
			# Each train's id and lifecycle read once, and an unchanged idle state taken
			# here without a call (perf; the same tests as _idle_state, the same result).
			var tid: String = t.id
			var lifecycle: String = t.lifecycle
			if lifecycle == "active":
				active.append(tid)
				if states.has(tid): continue
				# Entered service while this cycle was in flight: decided next cycle.
				states[tid] = {id=tid,name=t.service_name,priority=t.dispatch_priority,status="running",reason="",signal_id="",signal_distance=INF,destination="",effective_priority=t.dispatch_priority,hold={},wait_seconds=0.0,blockers=[],alternatives=[]}
				continue
			var kept = _idle_states.get(tid)
			if not (kept != null and kept.name == t.service_name and kept.priority == t.dispatch_priority and kept.status == ("scheduled" if lifecycle == "scheduled" else "complete") and kept.reason == t.status):
				kept = _idle_state(t)
			states[tid] = kept
			idle[tid] = kept
		_published_idle = [trains, revisions, idle, active]
	if w.profile_enabled:stamp=w._profile_phase("d.states",stamp)
	# Only this cycle's own decisions can wait, block, hold or need attention:
	# every other state published above is scheduled, complete or running (just
	# entered), with no wait. They are the first pending.size() entries of
	# `states`, in the same order, so the passes below stop after them (perf).
	_reconcile_waits(w, route_trains, pending.size())
	if w.profile_enabled:stamp=w._profile_phase("d.reconcile",stamp)
	w.dispatch_notices.clear()
	var left: int = pending.size()
	for id in states:
		if left == 0: break
		left -= 1
		var state: Dictionary = states[id]
		if state.status in NOTICE_STATUSES: w.dispatch_notices[id] = state.reason
	revision += 1
	_cycle = {}
	_running = false

## The published state of a service off the map (scheduled, stored or complete):
## the same Dictionary as last cycle while everything in it is unchanged (perf:
## nearly 300 of them were made afresh on every cycle). Nothing writes to a
## published state; each is read, copied or saved, and a kept one holds exactly
## what a new one would.
var _idle_states := {}

## What the last publish put after the cycle's own states (perf: that loop read
## five fields of each of the 356 trains every cycle): [the trains, in the order
## of w.trains, each one's state_revision then, the states it published for the
## services off the map {id: state}, in that order, and the active ones' ids].
## The loop's outcome depends on nothing else: the train objects and their order,
## their id, lifecycle, service_name and dispatch_priority, the status of those
## off the map (Train.state_revision grows with each change of these), whether
## each active one was decided in this cycle, and the states kept in
## _idle_states, which only the loop writes. So while the same trains in the
## same order have the same revisions and every active one is among this cycle's
## decisions, the loop would put the same states in the same order: each one off
## the map taken as kept (its fields still match), no active one placed. Those
## states are merged in instead, overwriting in place as the loop's assignments
## do. Main thread only (the step's), like the rest of the cycle.
var _published_idle: Array = []

func _idle_state(t: Train) -> Dictionary:
	var status: String="scheduled" if t.lifecycle=="scheduled" else "complete"
	# No empty default made for every lookup (perf): a kept state is never empty.
	var kept=_idle_states.get(t.id)
	if kept!=null and kept.name==t.service_name and kept.priority==t.dispatch_priority and kept.status==status and kept.reason==t.status:
		return kept
	var state:={id=t.id,name=t.service_name,priority=t.dispatch_priority,status=status,reason=t.status,signal_id="",signal_distance=INF,destination="",effective_priority=t.dispatch_priority,hold={},wait_seconds=0.0,blockers=[],alternatives=[],call={}}
	_idle_states[t.id]=state
	return state

## Seconds this train has been continuously waiting, held or blocked here,
## at a booked stop or not.
func waited_seconds(w, t: Train) -> float:
	return maxf(0, w.time - _wait_since.get(t.id, w.time))

func _effective_priority(w, t: Train) -> float:
	# Aging acts only on uncommitted requests, never on route/direction locks,
	# and never lifts a train above the next category up (see precedence.gd).
	var waited: float=w.time - _wait_since.get(t.id, w.time)
	if not rules.tier_aging:return t.dispatch_priority + minf(110, maxf(0, waited) / 20.0)
	return Precedence.effective(t.dispatch_priority, waited)

## An empty rake coming out of a depot to start its train, in the order of
## service (several lines only; the new day, 6 Dec 2026). Rakes are empty stock,
## the lowest category, and after 80 s of waiting each stands at the top of it:
## among equals the order is by id. At Thiruvananthapuram Central, whose south
## depot comes out over the single line to Nemom, the rake of M092 (out at 09:23
## for 09:40) stood until 10:13 while the platforms were empty: each time the line
## cleared it went to the trains of the line or to a rake with an earlier id
## (M008, L046, M044, each out of the depot after it). So: among rakes the
## earlier booked departure comes first; and a rake still short of its platform
## at its train's booked departure is that train running late, and takes the
## train's own place in the order, aged by its lateness. Only the order in which
## trains are decided: its priority in every other rule stays the empty stock's.
const RAKE_TOP := 19.0 # the top of the empty-stock category (precedence.gd)
func _rake_priority(w, t: Train, priority: float) -> float:
	if t.timetable == null: return priority
	# (A rake coming out of a yard through its headshunt runs a working of its own; its
	# train's booked departure waits in depot.service, sim/shunt.gd. The working's
	# departure is when it was put on the yard road, so it ranked as a train late.)
	var departure: float = float(t.depot.service.departure) if t.depot.has("service") else float(t.timetable.departure)
	var late: float = w.clock_seconds() - departure
	if late >= 0.0: return maxf(priority, Precedence.effective(int(t.depot.get("priority", t.dispatch_priority)), late))
	return maxf(priority, RAKE_TOP + clampf(.5 + late / 7200.0, 0.0, .5))

## The approach chain _prepare_approach found for the train being decided, with
## the world's signal-write count then: [train, chain, writes, mirror chain], or
## [] (perf). The chain list is null until asked for when the mirror's chain
## (Planner.approach_chain) is kept instead: it is made from that on demand.
var _kept_approach: Array = []

## _planner.approach_signals(w, t), or the chain _prepare_approach just found
## for t when no signal has been written since (a route set in between can
## change it) and nothing else in the slice can (RailWorld.dispatch_memo).
func _approach_of(w, t: Train) -> Array:
	if not _kept_approach.is_empty() and w._memo_on and is_same(_kept_approach[0], t) and _kept_approach[2] == w._memo_writes:
		if _kept_approach[1] == null:_kept_approach[1] = _planner.chain_list(w, _kept_approach[3])
		return _kept_approach[1]
	return _planner.approach_signals(w,t)

## The mirror chain kept for t when _approach_of(w, t) would make its list from
## it (the list not made yet), or null.
func _kept_chain(w, t: Train) -> Variant:
	if not _kept_approach.is_empty() and w._memo_on and is_same(_kept_approach[0], t) and _kept_approach[2] == w._memo_writes and _kept_approach[1] == null:
		return _kept_approach[3]
	return null

func _prepare_approach(w, t: Train) -> void:
	# Plan the station entrance about three running minutes ahead. Traverse only
	# clear automatic routes; never reserve through a leader or an earlier call.
	if not t.automatic and t.id!=manual_service:return
	# Perf (exact): where approach_signals would make its list from the mirror's
	# chain (Planner.approach_chain), the chain itself is read: its last signal and
	# distance, its first signal, each the same value the list holds, and the list
	# is made only if asked for (_approach_of). Most trains read nothing more.
	var chain = _planner.approach_chain(w,t)
	var approach: Array=_planner.approach_signals(w,t) if chain == null else []
	if w._memo_on:_kept_approach=[t,approach if chain == null else null,w._memo_writes,chain]
	var count: int=approach.size() if chain == null else chain.size()/2
	if count<2:return
	var home_id: String=approach[-1].id if chain == null else w._native_signal_ids[int(chain[2*count-2])]
	if w.is_automatic(home_id):return
	var home: Dictionary=w.signals[home_id]
	if not home.route.is_empty():return
	var distance: float=approach[-1].distance if chain == null else chain[2*count-1]
	var horizon:=clampf(maxf(t.braking_distance()+500,t.speed*180),2500,6000)
	if distance>horizon:return
	var call: Dictionary=t.timetable.stop_ahead() if t.timetable!=null else {}
	if not call.is_empty():
		var to_call: float=w._stop_distance(t.path[0].edge,t.path[0].dir,t.head_s,call,[])
		if to_call<distance:return
	var prepared:=_decide_ahead(w,t,{id=home_id,distance=distance})
	if prepared.status=="cleared":_record(w,"approach_route",t.id,"Prepared "+home_id+" ahead of "+(approach[0].id if chain == null else w._native_signal_ids[int(chain[0])]))

## A train running through a station should not meet a yellow at the home when
## the starter beyond could be cleared (3 December 2026). Once it is between the
## green and the yellow - its next signal is a controlled signal that is off and
## leads to a controlled signal still without a route, on double line - ask the dispatcher about
## that signal now, with the same decision it makes on reaching it: priorities,
## planned overtakes and holds, conflicts. A train calling before it is
## "arriving" there and is not routed early.
func _prepare_run_through(w, t: Train) -> void:
	if not rules.get("run_through",false):return
	if not t.automatic and t.id!=manual_service:return
	if t.timetable==null or t.timetable.at_stop:return
	var ns: Dictionary=w.next_signal(t)
	# is_automatic: the same answer as `in w.automatic_signals`, from a set (perf).
	if ns.is_empty() or w.is_automatic(ns.id):return
	var sig: Dictionary=w.signals[ns.id]
	if sig.route.is_empty() or w.is_red(ns.id):return
	var beyond: String=sig.destination
	if not w.signals.has(beyond) or w.is_automatic(beyond):return
	if not w.signals[beyond].route.is_empty():return
	# Not onto a single line: there the starter waits for the line ahead as before,
	# and taking its direction early upsets planned crossings (a first trial, 3 Dec,
	# gridlocked the delayed day at Turavur-Cherthala).
	if _onto_single_line(w,beyond):return
	var distance: float=_distance_to(w,ns,sig,w.signals[beyond])
	var call: Dictionary=t.timetable.stop_ahead()
	if not call.is_empty():
		var to_call: float=w._stop_distance(t.path[0].edge,t.path[0].dir,t.head_s,call,[])
		if to_call<distance:return
	var prepared:=_decide_ahead(w,t,{id=beyond,distance=distance})
	if prepared.status=="cleared":_record(w,"run_through",t.id,"Cleared "+beyond+" ahead of "+ns.id+" for a run through")

## Whether t, which does not call there, is to be overtaken at the station whose road the
## signal `sig_id` stands on.
func _held_at(w, t: Train, sig_id: String) -> bool:
	var hold: Dictionary=w.dispatch_holds.get(t.id,{})
	if hold.get("kind","")!="overtake" or Policy.station(w,str(w.signals[sig_id].edge)).get("code","")!=hold.station:return false
	return Policy.station(w,str(t.timetable.stop_ahead().get("block",""))).get("code","")!=hold.station

## Rule `follow_main` (9 December 2026). A station entrance is prepared about three
## running minutes ahead (_prepare_approach), which can first be done when the signals
## up to the home are clear: just as the train in front has run into the station. Its
## road, the fast one, is then occupied, and the first road to be had at that moment
## was taken: a train following another through a station within those three minutes
## was sent through the loop at 30 km/h, the main clear again long before it arrived
## (M129 behind M076 at Murukkumpuzha, 21:42 on R118's day: route set to the loop 20
## seconds before the Intercity left the main, the Amritha 3.4 km away at 109 km/h).
## So, for a train not calling at the station: while a road with a higher lowest
## speed than the one on offer is refused only for trains running the same way, on
## the move, not calling here and not facing a red, the route is not set yet. It is
## asked again every cycle, and once the train is within its braking distance and 20
## seconds' running (500 m at least) of the home it takes what there is, as before.
## Not when the slower road is the one meant for it: a planned hold or overtake, a
## forecast road, a planned crossing's platform. The id of the train in front, or "".
const FOLLOW_MARGIN_SECONDS := 20.0
const FOLLOW_MARGIN_M := 500.0
const FOLLOW_FASTER := 1.25
func _main_clearing(w, t: Train, ns: Dictionary, options: Array, best: Dictionary) -> String:
	if t.timetable==null or not best.hold.is_empty() or not best.stop.is_empty():return ""
	if float(ns.get("distance",0.0))<=t.braking_distance()+maxf(FOLLOW_MARGIN_M,t.speed*FOLLOW_MARGIN_SECONDS):return ""
	var last: Dictionary=best.option.edges[-1]
	var st: Dictionary=Policy.station(w,last.edge)
	if st.is_empty():return ""
	var call: Dictionary=t.timetable.stop_ahead()
	if not call.is_empty() and Policy.station(w,call.block).get("code","")==st.code:return ""
	if w.dispatch_holds.has(t.id) or not future_clearances.assigned(t,st.code).is_empty():return ""
	if predictive.enabled and predictive.road(w,t,st.code)==last.edge:return ""
	var offered:=_slowest(w,best.option)
	var leader:=""
	for o in options:
		if o.available or not o.eligible or is_same(o,best):continue
		if Policy.station(w,o.option.edges[-1].edge).get("code","")!=st.code:continue
		if _slowest(w,o.option)<offered*FOLLOW_FASTER:continue
		# Refused by the interlocking alone (occupied or conflicting), not by a rule.
		var physical: String=w.route_reason(ns.id,o.destination)
		if physical.is_empty() or o.reason!=physical:continue
		var unused: bool=w._blockers_unused
		w._blockers_unused=false
		var blockers: Array=Resources.blockers(w,ns.id,o.option)
		w._blockers_unused=unused
		var ahead:=""
		for b in blockers:
			var other: Train=w.trains.get(str(b.get("train","")))
			if other==null or other==t or not _running_on(w,t,other,st):
				ahead="";break
			ahead=other.id
		if not ahead.is_empty():
			leader=ahead
			break
	if leader.is_empty():return ""
	# The train is to give way here after all (an overtake or crossing about to be planned).
	if not Policy.giving_way(w,t,st).is_empty():return ""
	return leader

## A train in front of `t` that will be gone: running the same way, on the move, not
## calling at `st` and with its own signal off.
func _running_on(w, t: Train, other: Train, st: Dictionary) -> bool:
	if other.lifecycle!="active" or other.path.is_empty() or other.path[0].dir!=t.path[0].dir:return false
	if other.speed<5.0 or other.emergency:return false
	if other.timetable!=null:
		if other.timetable.at_stop:return false
		var call: Dictionary=other.timetable.stop_ahead()
		if not call.is_empty() and Policy.station(w,call.block).get("code","")==st.code:return false
	var ahead: Dictionary=w.next_signal(other)
	return ahead.is_empty() or not w.is_red(ahead.id)

## The lowest speed limit along a route option (m/s).
func _slowest(w, option: Dictionary) -> float:
	var lowest:=INF
	for entry in option.edges:lowest=minf(lowest,float(w.graph.edges[entry.edge].speed_limit))
	return lowest

## _evaluate(w, t, true, approach) for a signal ahead, by the two callers above,
## which read only the status of the state (and drop it): no blocker list in it
## is read, so none is made (RailWorld._blockers_unused; perf, the same decision:
## blocker lists are kept for the desk and never decide a status or a route).
func _decide_ahead(w, t: Train, approach: Dictionary) -> Dictionary:
	w._blockers_unused = w._memo_on
	var prepared := _evaluate(w, t, true, approach)
	w._blockers_unused = false
	return prepared

## Whether any route from signal `sig_id` runs onto a single line. Kept with the
## list of routes it was found from (perf: on a geographic map that list is fixed,
## the same Array on every call, and was walked edge by edge on every pass); a
## different list is walked afresh.
var _onto_single := {}
func _onto_single_line(w, sig_id: String) -> bool:
	var options: Array=w.route_options(sig_id)
	var known: Array=_onto_single.get(sig_id,[])
	if not known.is_empty() and is_same(known[0],options):return known[1]
	var single:=false
	for option in options:
		if option.edges.any(func(e):return w.single_line_sections.has(e.edge)):
			single=true
			break
	_onto_single[sig_id]=[options,single]
	return single

## Metres from the train to `destination`, along `sig`'s set route (`ahead` is
## the train's view of `sig`: {id, distance}).
func _distance_to(w, ahead: Dictionary, sig: Dictionary, destination: Dictionary) -> float:
	if destination.edge==sig.edge:return ahead.distance+(destination.s-sig.s)*sig.dir
	var distance: float=ahead.distance+absf(w.graph.exit_s(sig.edge,sig.dir)-sig.s)
	for entry in sig.route:
		distance+=absf((destination.s if entry.edge==destination.edge else w.graph.exit_s(entry.edge,entry.dir))-w.graph.entry_s(entry.edge,entry.dir))
		if entry.edge==destination.edge:break
	return distance
func _evaluate(w, t: Train, route_trains: bool, approach: Dictionary = {}) -> Dictionary:
	var ns: Dictionary = w.next_signal(t) if approach.is_empty() else approach
	var state := {id=t.id, name=t.service_name, priority=t.dispatch_priority,
		effective_priority=_effective_priority(w,t), status="running", reason="",
		signal_id=ns.get("id", ""), signal_distance=ns.get("distance", INF),
		destination="", blockers=[], alternatives=[], wait_seconds=0.0,
		call=Prediction.next_call(w,t), hold=w.dispatch_holds.get(t.id,{}).duplicate(true)}
	if t.service_complete and not preload("res://sim/depot_workings.gd").active(t):
		state.status="complete" if t.depot.get("phase","")=="stabled" or w.depots.is_empty() else "dwell"
		state.reason=t.status; return state
	if t.emergency:
		state.status="attention"; state.reason="Emergency brake applied; release at a stand"
		if w.disruptions!=null and not w.disruptions.reason(t.id).is_empty():state.reason=w.disruptions.reason(t.id)
		return state
	if t.timetable != null and t.timetable.missed_stop:
		state.status="attention"; state.reason="Missed stop: %s. Open PROGRESS / F12 to skip this call and continue." % t.timetable.stops[t.timetable.index].name; return state
	if operator_holds.has(t.id):
		state.status="held"; state.reason="Operator hold: no new controlled routes. Existing authority remains valid."
		if w.disruptions!=null and not w.disruptions.reason(t.id).is_empty():state.reason=w.disruptions.reason(t.id)
		return state
	if t.timetable == null:
		state.status="manual"; state.reason="Unscheduled movement: select a signal and set a route"; return state
	if t.timetable.at_stop and w.clock_seconds() < t.timetable.release_time():
		state.status="dwell"; state.reason="Booked departure / dwell until " + preload("res://sim/world_clock.gd").format_time(t.timetable.release_time()); return state
	if rules.get("vb_close",false):
		var vb: String=_start_held_for_vb(w,t)
		if not vb.is_empty():
			state.status="held"; state.reason="Departure held for %s (%s) to pass" % [w.trains[vb].service_name,vb]
			state.blockers=[{train=vb,kind="planned_overtake",resource=""}]
			return state
	if not t.timetable.at_stop and not ns.is_empty():
		# The next signal may already be the starter beyond this booked stop.
		# Its departure hold is not yet a dependency: the arriving train can
		# clear the approach for its overtaker by moving into its own berth.
		# Treating that as a departure wait creates a false circular wait and
		# cancels the promised overtake just before the express arrives.
		var distance: float=state.call.get("distance",INF)
		if distance>=0 and distance<ns.distance:
			state.status="arriving"; state.reason="Arriving at " + state.call.name + "; departure decision after the scheduled stop"; return state
	var es: int=Time.get_ticks_usec() if w.profile_enabled else 0
	var future_hold: String=future_clearances.hold(w,t)
	if w.profile_enabled:es=w._profile_phase("e.future_hold",es)
	if not future_hold.is_empty():
		state.status="held"; state.reason=future_hold; state.blockers=future_clearances.partners(t); return state
	if ns.is_empty():
		if preload("res://sim/boundary_services.gd").on_exit_road(w,t):
			state.reason="Continuing beyond the map to "+str(t.journey.get("destination",t.destination));return state
		state.status="attention"; state.reason="No forward signal; check the working and destination"; return state
	var sig: Dictionary = w.signals[ns.id]
	if not sig.route.is_empty():
		state.destination=sig.destination
		state.reason="Authority to " + sig.destination if sig.cleared else "Signal at red; route locked until safe release"
		state.status="cleared" if not w.is_red(ns.id) else "waiting"
		if state.status=="cleared" and approach.is_empty():
			# Show the full contiguous clearance, including an already-prepared
			# home, while retaining the immediate route destination for the desk.
			var authority: String=sig.destination
			# Perf (exact): the mirror chain _prepare_approach kept for t, while
			# _approach_of would still make its list from it, is read in place: the
			# same signals in the same order, so the list is not made.
			var chain = _kept_chain(w,t)
			if chain != null:
				for i in range(0,chain.size(),2):
					var ahead_id: String=w._native_signal_ids[int(chain[i])]
					if w.is_red(ahead_id):break
					authority=w.signals[ahead_id].destination
			else:
				for ahead in _approach_of(w,t):
					if w.is_red(ahead.id):break
					authority=w.signals[ahead.id].destination
			state.reason="Authority to "+authority
		if state.status=="waiting":
			state.blockers=Resources.blockers(w,ns.id,{edges=sig.route}).filter(func(b):return b.train!=t.id)
			if sig.cleared:state.reason="Waiting for occupied or conflicting authority ahead to clear"
			var names: Array[String]=[]
			for b in state.blockers:
				if w.trains.has(b.train) and b.train not in names:names.append(b.train)
			if not names.is_empty():state.reason+=" · "+", ".join(names.map(func(id):return w.trains[id].service_name+" ("+id+")"))
		return state
	if inhibited_signals.has(ns.id):
		state.status="held"; state.reason="Signal %s held at red by operator; release the signal hold to resume" % ns.id
		if w.disruptions!=null and not w.disruptions.reason(t.id,ns.id).is_empty():state.reason=w.disruptions.reason(t.id,ns.id)
		return state
	if w.profile_enabled:es=w._profile_phase("e.signal_state",es)
	var hold_reason: String = Policy.hold_reason(w,t)
	# Rule hold_from_home (23 Dec 2026): the hold counts from the home signal on. A train
	# that does not call at the station asks for its starter as soon as it has passed the
	# home, its head not yet on the station's road, where the hold is read: it was given
	# the road out, so it had run through the loop at 30 km/h for nothing and went on ahead
	# of the train it was to be overtaken by. Until it stands it is arriving, as at a call
	# (above): its overtaker may be waiting for its tail, which is not a circular wait.
	if rules.get("hold_from_home",false) and _held_at(w,t,ns.id):
		if not t.timetable.at_stop and t.speed>.1:
			state.status="arriving"; state.reason=Policy.hold_reason(w,t,true); return state
		if hold_reason.is_empty():hold_reason=Policy.hold_reason(w,t,true)
	if w.profile_enabled:es=w._profile_phase("e.hold_reason",es)
	if not hold_reason.is_empty():
		state.status="held"; state.reason=hold_reason
		var held: Dictionary = w.dispatch_holds.get(t.id,{})
		if held.has("other"): state.blockers=[{train=held.other,kind="planned_"+held.kind,resource=held.station}]
		return state
	if hold_maruthur and ns.id.begins_with("MRT-") and ns.id not in ["MRT-HE","MRT-HW"]:
		state.status="held"; state.reason="Maruthur exercise: departures held"; return state
	if w.is_automatic(ns.id):
		state.status="running" if not w.is_red(ns.id) else "waiting"
		state.reason="Automatic block ahead" if state.status=="running" else "Waiting for automatic block clearance"
		if state.status=="waiting":
			for option in w.route_options(ns.id): state.blockers.append_array(Resources.blockers(w,ns.id,option))
		return state
	var requested: Dictionary = platform_preferences.get(t.id,{})
	var call_index: int=t.timetable.index+(1 if t.timetable.at_stop else 0)
	if not requested.is_empty() and requested.get("call_index",-1)!=call_index:
		platform_preferences.erase(t.id); requested={}
	var preference: String = requested.get("block","")
	if w.profile_enabled:es=w._profile_phase("e.misc",es)
	var options: Array = _planner.candidates(w,t,ns.id,preference)
	if w.profile_enabled:es=w._profile_phase("e.candidates",es)
	state.alternatives=options
	var best := {}
	for option in options:
		if option.available: best=option; break
	if not best.is_empty():
		# Rule follow_main: an entrance prepared ahead does not settle for a slower road
		# while the faster one is only held by the train running on ahead (_main_clearing).
		if not approach.is_empty() and route_trains and rules.get("follow_main",false):
			var leader: String=_main_clearing(w,t,ns,options,best)
			if not leader.is_empty():
				state.status="ready"; state.reason="Route not set yet: the faster road clears behind "+leader
				return state
		if rules.get("turn_kept",false):
			var first: String=_turn_of(w,t,ns.id,best)
			if first.is_empty() and rules.get("room_kept",false):first=_room_of(w,t,ns.id,best)
			if not first.is_empty():
				state.status="held"; state.reason="Route left for %s (%s), which has waited %d min for it" % [w.trains[first].service_name,first,roundi(waited_seconds(w,w.trains[first])/60.0)]
				state.blockers=[{train=first,kind="turn",resource=best.destination}]
				return state
		if rules.get("rake_gap",false) and preload("res://sim/depot_starts.gd").positioning(t):
			var first: String=_rake_waits(w,t,ns.id,best)
			if not first.is_empty():
				state.status="held"; state.reason="Depot move waits for "+first+" to pass"
				state.blockers=[{train=first,kind="rake_gap",resource=best.destination}]
				return state
		# Rule vb_path (13 Dec 2026): the same for any slower train against a Vande Bharat
		# that can take its road now. A mail arriving at Kollam to end its run had its route
		# across the Down line set while a Vande Bharat stood ready to leave southwards: 12 min.
		# Rule rake_in (28 Dec 2026): and for the rake of an ended service on its way into the
		# depot against every train of a higher priority. See _rake_waits.
		elif rules.get("vb_path",false) and t.dispatch_priority<90:
			var floor: int=t.dispatch_priority+1 if rules.get("rake_in",false) and preload("res://sim/depot_workings.gd").active(t) else 90
			# Double line only: on single line the crossing plans decide who moves.
			var into: String=""
			for option in w.route_options(ns.id):
				if option.destination == best.destination:
					into=str(option.edges[-1].edge); break
			var vb: String="" if _single_line_at(w,t,into) else _rake_waits(w,t,ns.id,best,floor)
			# And never longer than VB_YIELD_MAX at one signal, whatever the reason the
			# Vande Bharat has not come: a yield that cannot end must not exist.
			var since: Dictionary=_vb_yield.get(t.id,{})
			if vb.is_empty():_vb_yield.erase(t.id)
			elif str(since.get("source","")) != ns.id:_vb_yield[t.id]={source=ns.id,since=w.clock_seconds()}
			elif w.clock_seconds()-float(since.since) > VB_YIELD_MAX:vb=""
			if not vb.is_empty():
				state.status="held"; state.reason="Route held for %s (%s) to pass" % [w.trains[vb].service_name,vb]
				state.blockers=[{train=vb,kind="vb_path",resource=best.destination}]
				return state
		if rules.get("leg_keep_clear",false) and _leg_blocked(w,t,ns.id,best):
			state.status="held"; state.reason="Junction leg kept clear: no road on from "+best.destination+" ("+_leg_reason+")"
			state.blockers=_leg_blockers.filter(func(b):return b.train!=t.id)
			return state
		state.destination=best.destination
		state.status="ready"; state.reason="Route available to " + best.destination
		if not route_trains or (not t.automatic and t.id != manual_service): return state
		var result: Dictionary = w.set_route(ns.id,best.destination)
		if result.ok:
			# The junction route onto a single line ahead, set with this one (Planner.gates).
			if best.has("gate"):
				var junction: Dictionary=w.set_route(best.gate.at,best.gate.destination)
				_record(w,"junction_route",t.id,("Set " if junction.ok else "Could not set ")+best.gate.at+" → "+best.gate.destination+("" if junction.ok else ": "+junction.reason))
			if predictive.enabled:predictive.routes_changed()
			if not best.stop.is_empty():
				var stop: Dictionary = t.timetable.stop_ahead()
				stop.block=best.stop.block; stop.s=best.stop.s
				preload("res://sim/reversal.gd").moved(stop,t)
				t.eta_calls={} # its next call moved: arrival estimates start afresh
				t.forecast_calls={}
				platform_preferences.erase(t.id)
			if not best.hold.is_empty() and w.time>=_advisory_release_until.get(t.id,-1): w.dispatch_holds[t.id]=best.hold
			state.status="cleared"; state.reason="Route set to " + best.destination
			state.hold=w.dispatch_holds.get(t.id,{}).duplicate(true)
		else:
			state.status="waiting"; state.reason=result.reason
		return state
	state.status="blocked"
	var eligible: Array = options.filter(func(o): return o.eligible)
	if eligible.is_empty():
		state.status="attention"; state.reason="No reachable route to next call: " + t.timetable.stop_ahead().name
	else:
		state.reason=eligible[0].reason
		for option in eligible:
			for blocker in option.blockers:
				if blocker not in state.blockers: state.blockers.append(blocker)
		var names: Array[String] = []
		for blocker in state.blockers:
			if w.trains.has(blocker.train) and blocker.train not in names: names.append(blocker.train)
		if not names.is_empty(): state.reason += " · " + ", ".join(names.map(func(id):return w.trains[id].service_name+" ("+id+")"))
	return state

## Rule turn_kept (24 Dec 2026). A train ready to leave over a single line that has waited long
## has the next turn. At the Central L073 stood 71 min for the line to Nemom: each time the way
## came clear, for a few seconds, for another train sooner than for it, and that one went:
## empty stock for the depot, rakes out of it, a local booked after it. Nothing bounded the
## sum. So a train standing at a platform beside it, or in the depot there, is not given
## a route across its way out, or onto that line, once it has waited so much of what may be
## asked at a station of its size (WAIT_MAJOR, WAIT_MINOR): TURN_EMPTIES for empty stock and for
## a train of its class going the same way, TURN_EQUAL for others of its class or below and a
## rake not yet due, TURN_ALL for any other.
## Never a Vande Bharat; nor a train that has waited longer itself, or WAIT_MAJOR; nor one whose
## going is what lets the next train off the line come in. Only for a train that waits for the
## way alone: not held, and not refused for want of room beyond, unless the other would take
## that room. Its id, or "".
const WAIT_MAJOR := 1800.0
const WAIT_MINOR := 900.0
const MAJOR_ROADS := Policy.MAJOR_ROADS
const TURN_EMPTIES := .07
const TURN_EQUAL := .33
const TURN_ALL := .67
func _turn_of(w, t: Train, source: String, best: Dictionary) -> String:
	if t.dispatch_priority>=90 or t.timetable==null or t.path.is_empty() or t.speed>.1 or not w.scenery.get("geographic",false):return ""
	var mine: float=waited_seconds(w,t)
	if mine>=WAIT_MAJOR:return ""
	var st: Dictionary=Policy.station(w,str(t.path[0].edge))
	if st.is_empty() and not w.depots.has(t.path[0].edge):return ""
	var empty: bool=preload("res://sim/depot_workings.gd").active(t)
	# A rake coming out of a depot counts as its train, once that is due.
	var rake: bool=preload("res://sim/depot_starts.gd").positioning(t)
	var due: bool=rake and w.clock_seconds()>float(t.depot.service.departure if t.depot.has("service") else t.timetable.departure)-RAKE_MUST_GO
	var way := {}
	for o: Train in w.active_trains():
		if o==t or o.service_complete or o.timetable==null or o.path.is_empty() or o.speed>.1 or not o.timetable.at_stop:continue
		var waited: float=waited_seconds(w,o)
		if waited<=mine or waited<WAIT_MINOR*TURN_EMPTIES:continue
		var at: Dictionary=Policy.station(w,str(o.path[0].edge))
		# Beside it, or out of the depot there: a train at the far end keeps its own order (K1 +15:
		# a local kept at Nemom for a mail at the Central cost three trains half an hour each).
		if at.is_empty() or (not st.is_empty() and st.code!=at.code):continue
		var share: float=TURN_EMPTIES if empty else (TURN_ALL if due or not rake and Precedence.outranks(t.dispatch_priority,o.dispatch_priority) else TURN_EQUAL)
		var limit: float=WAIT_MAJOR if at.platform_tracks.size()>=MAJOR_ROADS else WAIT_MINOR
		# (Two of one class for the same line: in turn from the start, below.)
		var peers: bool=not rake and Precedence.tier(t.dispatch_priority)==Precedence.tier(o.dispatch_priority)
		if waited<(TURN_EMPTIES if peers else share)*limit:continue
		var seen: Dictionary=states.get(o.id,{})
		if str(seen.get("status",""))=="held" or w.dispatch_holds.has(o.id):continue
		var line: String=_planner.onward_section(w,o,at)
		if line.is_empty():continue
		if way.is_empty():way=_way_of(w,source,best.destination)
		var other: Dictionary=w.next_signal(o)
		if other.is_empty():continue
		for option in seen.get("alternatives",[]):
			if not option.get("eligible",false):continue
			var its: Dictionary=_way_of(w,other.id,option.destination)
			if not its.sections.has(line):continue
			var same: bool=way.sections.get(line,0)==its.sections[line]
			if peers and not same and waited<share*limit:continue
			if not way.sections.has(line) and not its.edges.keys().any(func(e):return way.edges.has(e)) and not its.points.keys().any(func(p):return way.points.has(p)):continue
			# With its way free it was asked before this one, and refused for want of room.
			if w.route_reason(other.id,option.destination)=="" and not same:continue
			if not st.is_empty() and not _planner._room_for_another(w,t,st,line):continue
			return o.id
	return ""

## Rule room_kept (24 Dec 2026). The same turn for the last road at the far end of the line. L025
## stood 48 min at Palliyadi: each time Eraniel had a road for it, it went to a train coming
## in from the double line there. A train not on a single line is not given the only free road
## a train that has waited so long (as above) could be received on, one line away. It waits at
## the home, ROOM_YIELD_MAX at most.
const ROOM_YIELD_MAX := 600.0
func _room_of(w, t: Train, source: String, best: Dictionary) -> String:
	if t.dispatch_priority>=90 or t.path.is_empty() or not w.scenery.get("geographic",false) or waited_seconds(w,t)>=ROOM_YIELD_MAX:return ""
	if t.path.any(func(p):return w.single_line_sections.has(p.edge)):return ""
	var road := ""
	for option in w.route_options(source):
		if option.destination==best.destination:road=str(option.edges[-1].edge);break
	var into: Dictionary=Policy.station(w,road)
	if into.is_empty() or Policy.station(w,str(t.path[0].edge)).get("code","")==into.code:return ""
	var mine: float=waited_seconds(w,t)
	for o: Train in w.active_trains():
		if o==t or o.service_complete or o.timetable==null or o.path.is_empty() or o.speed>.1 or not o.timetable.at_stop:continue
		var waited: float=waited_seconds(w,o)
		if waited<=mine or waited<WAIT_MINOR*TURN_EQUAL:continue
		var at: Dictionary=Policy.station(w,str(o.path[0].edge))
		if at.is_empty() or at.code==into.code:continue
		if waited<(TURN_ALL if Precedence.outranks(t.dispatch_priority,o.dispatch_priority) else TURN_EQUAL)*(WAIT_MAJOR if at.platform_tracks.size()>=MAJOR_ROADS else WAIT_MINOR):continue
		if str(states.get(o.id,{}).get("status",""))=="held" or w.dispatch_holds.has(o.id):continue
		var line: String=_planner.onward_section(w,o,at)
		if line.is_empty() or _planner._exit_station(w,line,int(o.path[0].dir)).get("code","")!=into.code:continue
		var occ: Dictionary=w.occupancy()
		var free: Array=into.platform_tracks.filter(func(r):return not occ.has(r) and w.route_holder(r).is_empty() and future_clearances.owner(r) in ["",o.id])
		if _planner._receiving_roads(w,o,into,o.path[0].edge,o.path[0].dir,free)==[road]:return o.id
	return ""

## The edges, points and single sections (with the way they are run) of a route.
func _way_of(w, source: String, destination: String) -> Dictionary:
	var result := {edges={},points={},sections={}}
	for option in w.route_options(source):
		if option.destination!=destination:continue
		for e in option.edges:
			result.edges[e.edge]=true
			if str(e.get("switch",""))!="":result.points[e.switch]=true
			var section: String=w.single_line_sections.get(e.edge,"")
			if not section.is_empty():result.sections[section]=int(e.dir)
		break
	return result

## Rule vb_close (13 Dec 2026). A train about to start is not let out just ahead of a
## Vande Bharat running the same way that is VB_CLOSE or less from the station's home
## signal, or standing at the station to go on. Overtaking holds are decided when a train
## is received; a train that starts at a station was received as an empty rake a quarter
## of an hour before, so nothing asked again when it left: locals left Kollam on time three
## or four minutes ahead of a southbound Vande Bharat, which then ran behind them to
## Thiruvananthapuram (88 of the 136 min the southbound ones lost there in six days; one
## 14 min every day). Not a Vande Bharat that ends its run at the station.
const VB_CLOSE := 420.0
const VB_YIELD_MAX := 240.0
## Single line ahead of the train beyond the station it is at or next comes to. (Not
## "on either side": Thiruvananthapuram, Ernakulam Junction and Shoranur have single
## line one way, and the rules are wanted most on their double-line side.)
func _single_line_at(w, t: Train, into: String = "") -> bool:
	var st: Dictionary=Policy.station(w,str(t.path[0].edge))
	# Between stations: the station its route leads into, not its next call, which may
	# be far down the line (a train for Thiruvananthapuram counted as on single line all
	# the way from Kollam, and a Vande Bharat stood 6 min there behind its route: 27 min late).
	if st.is_empty() and not into.is_empty():st=Policy.station(w,into)
	if st.is_empty() or not st.has("platform_tracks") or not w.scenery.has("route"):return false
	return Policy.Frames.tracks_beyond(w,st,int(t.path[0].dir))==1
var _vb_yield := {}
func _start_held_for_vb(w, t: Train) -> String:
	var tt=t.timetable
	# At most VB_CLOSE past its own departure time: the Vande Bharat it waits for may
	# itself be held (FIN7: a starter stood 24 min for one that was not moving).
	if w.clock_seconds() - tt.departure > VB_CLOSE:return ""
	if _single_line_at(w,t):return ""
	if tt.index != 0 or not tt.at_stop or t.dispatch_priority >= 90 or t.path.is_empty() or not w.scenery.get("geographic",false):return ""
	var here: Dictionary=Policy.station(w,str(tt.stops[0].block))
	if here.is_empty():return ""
	var way: int=int(t.path[0].dir)
	for o: Train in w.active_trains():
		if o == t or o.dispatch_priority < 90 or o.service_complete or o.timetable == null or o.path.is_empty() or int(o.path[0].dir) != way:continue
		var ot=o.timetable
		if ot.index >= ot.stops.size():continue
		if str(states.get(o.id, {}).get("status", "")) == "held":continue
		if ot.at_stop:
			if ot.index < ot.stops.size()-1 and ot.release_time() - w.clock_seconds() < VB_CLOSE and Policy.station(w,str(o.path[0].edge)).get("code","") == here.code:return o.id
			continue
		# Ends here: it does not go on behind this train.
		if ot.index == ot.stops.size()-1 and Policy.station(w,str(ot.stops[-1].block)).get("code","") == here.code:continue
		var chain: Array=_planner.approach_signals(w,o)
		if chain.is_empty():continue
		var home: Dictionary=chain[-1]
		if w.is_automatic(home.id) or float(home.distance)/maxf(o.speed,8.0) > VB_CLOSE:continue
		for option in w.route_options(home.id):
			if Policy.station(w,str(option.edges[-1].edge)).get("code","") == here.code:return o.id
	return ""

## Rule rake_gap (13 Dec 2026). The rake of a starting train comes out of its depot across
## the station throat at the lowest priority, but once its route is set a train arriving a
## minute later waits for it: at Kollam, where 40 trains a day start and the depot lies
## across the mains from the platforms, about 4 h of junction waiting a day, and with
## Kayamkulam over half of the Vande Bharats' lateness. With this the rake's route is not
## set while a train of a higher priority, RAKE_GAP_SECONDS or less from the controlled
## signal ahead of it (or from leaving its platform) and with no route yet, would be
## stopped by it: the road it is booked on, or its cheapest, shares a block or a point with
## the rake's. From RAKE_MUST_GO before its own departure the rake goes anyway.
const RAKE_GAP_SECONDS := 150.0
const RAKE_MUST_GO := 300.0
## Rule rake_in (28 Dec 2026, off until judged on whole windows): that covers a rake coming out only. On the third edition's
## calm day the rakes going in after their run cost the booked trains three times as much:
## 202 min of waiting in signals and stations against 69. They have no departure of their
## own to keep, so they give way as vb_path does: only for a train whose road can be set
## now and that is not held itself, and at most VB_YIELD_MAX at one signal.
## `floor` (vb_path, rake_in): only trains of that priority and more are waited for, and only where
## their road can be set now (so a train never waits for one that is itself waiting for it).
func _rake_waits(w, t: Train, source: String, best: Dictionary, floor: int = -1) -> String:
	if t.timetable == null or (floor < 0 and t.timetable.departure - w.clock_seconds() < RAKE_MUST_GO):return ""
	var mine := {}; var points := {}
	for option in w.route_options(source):
		if option.destination != best.destination:continue
		for e in option.edges:
			mine[e.edge] = true
			if str(e.get("switch","")) != "":points[e.switch] = true
		break
	if mine.is_empty():return ""
	for o: Train in w.active_trains():
		if o == t or o.service_complete or o.timetable == null or o.path.is_empty() or o.dispatch_priority <= t.dispatch_priority:continue
		if preload("res://sim/depot_starts.gd").positioning(o) or o.timetable.index >= o.timetable.stops.size():continue
		if o.dispatch_priority < floor:continue
		# Not for one the dispatcher is itself holding (for a crossing, a platform, this
		# very train): its road may be free to set and still not be set. Six-day trial
		# FIN7, 17:10 at Shoranur: a passenger's route was held for a Vande Bharat that was
		# held for that passenger to cross, and five of six days stopped there.
		if floor >= 0 and str(states.get(o.id, {}).get("status", "")) == "held":continue
		var chain: Array = _planner.approach_signals(w, o)
		if chain.is_empty():continue
		var home: Dictionary = chain[-1]
		if w.is_automatic(home.id) or not w.signals[home.id].route.is_empty():continue
		var seconds: float = float(home.distance) / maxf(o.speed, 8.0)
		if o.timetable.at_stop:seconds = maxf(seconds, o.timetable.release_time() - w.clock_seconds())
		if seconds > RAKE_GAP_SECONDS:continue
		var want := {}
		var stop: Dictionary = o.timetable.stop_ahead()
		for option in w.route_options(home.id):
			if option.edges[-1].edge == stop.block:
				want = option; break
			if want.is_empty() or option.cost < want.cost:want = option
		if want.is_empty():continue
		if floor >= 0 and not str(w.route_reason(home.id, want.destination)).is_empty():continue
		for e in want.edges:
			if mine.has(e.edge) or (str(e.get("switch","")) != "" and points.has(e.switch)):return o.id
	return ""

## Rule leg_keep_clear (12 Dec 2026). A train standing at the far end of a short leg
## between junctions keeps the junction behind it locked for every movement across it.
## At the Shoranur triangle three mails each stood on a leg, each locking the junction
## the next needed, and nothing moved again (the long-haul trial day, 10:42: Coimbatore-
## Mangaluru on the Shoranur-A cabin leg, Madurai-Katra on the chord, Mangaluru-Nagercoil
## on the B cabin leg). With this, a train is not sent over a route shorter than
## LEG_MAX that ends at a controlled signal on a running line unless a road on from that
## signal is free for it now: it waits where it is, on a road, and the junction stays
## open. Nothing names a station.
const LEG_MAX := 3000.0
func _leg_blocked(w, t: Train, source: String, best: Dictionary) -> bool:
	var destination: String=best.destination
	if not w.scenery.get("geographic",false):return false
	if not w.signals.has(destination) or w.is_automatic(destination) or not best.get("stop",{}).is_empty():return false
	var edges: Array=[]
	for option in w.route_options(source):
		if option.destination==destination:edges=option.edges;break
	if edges.is_empty():return false
	var total:=0.0
	for entry in edges:total+=float(w.graph.edges[entry.edge].length)
	if total>=LEG_MAX:return false
	if not preload("res://sim/line_frames.gd").platform_station(w,str(edges[-1].edge)).is_empty():return false
	# Held only where it stands on a station or cabin road: a train already out on a
	# running line is not stopped there by this rule (the Guruvayur branch: a train held
	# on the branch leg stood 105 min, the train it waited for waiting for it).
	if t.path.is_empty() or preload("res://sim/line_frames.gd").platform_station(w,str(t.path[0].edge)).is_empty():return false
	# Only roads the train could take onward count: where its next call lies before that
	# signal (Punkunnam, short of Thrissur's home) none is "eligible" and nothing is held.
	# Whatever the train in the way is doing: held only for one that is itself standing or
	# running up to red, the ring formed again (trial FIN, 12 Dec 2026, 10:40: the train in
	# the way was still moving when this one asked). So two moves over the Shoranur legs that
	# would have fitted now go one after the other (tests/test_shoranur_ends.gd).
	_leg_reason=""; _leg_blockers=[]
	var blocked:=false
	for onward in _planner.candidates(w,t,destination):
		if not onward.get("eligible",false):continue
		if onward.available:return false
		blocked=true
		_leg_blockers.append_array(onward.get("blockers",[]))
		if _leg_reason.is_empty():_leg_reason=str(onward.get("reason",""))
	return blocked
var _leg_reason := ""
var _leg_blockers: Array = []

## `limit`: only the first this many published states are looked at (the
## cycle's own; see _cycle_slice); -1, every state.
func _reconcile_waits(w, can_replan: bool, limit: int = -1) -> void:
	alerts.clear()
	var dependencies := {}
	var left := limit
	for id in states:
		if left == 0: break
		left -= 1
		var state: Dictionary = states[id]
		if state.status not in ["blocked","waiting","held"]: continue
		var ids: Array = []
		for blocker in state.blockers:
			if not blocker.train.is_empty() and blocker.train != id and blocker.train not in ids: ids.append(blocker.train)
		dependencies[id]=ids
	for group in Resources.cycles(dependencies):
		var discretionary: Array = group.filter(func(id): return w.dispatch_holds.has(id))
		if can_replan and not discretionary.is_empty():
			discretionary.sort_custom(func(a,b): return _effective_priority(w,w.trains[a]) > _effective_priority(w,w.trains[b]))
			var release: String = discretionary[0]
			w.dispatch_holds.erase(release)
			_advisory_release_until[release]=w.time+120
			_record(w,"replan",release,"Circular advisory wait removed; interlocking will check the next route")
		alerts.append({kind="conflict", services=group, text="Circular dependency: "+", ".join(group)+(" · reconsidering advisory hold" if not discretionary.is_empty() else " · inspect occupied roads and alternative routes")})
	left = limit
	for id in states:
		if left == 0: break
		left -= 1
		var state: Dictionary = states[id]
		if state.status=="attention": alerts.append({kind="attention",services=[id],text=id+" · "+state.reason})
		elif state.wait_seconds > 180 and state.status=="blocked": alerts.append({kind="delay",services=[id],text=id+" · no route for "+str(roundi(state.wait_seconds/60))+" min · "+state.reason})

func _record(w, kind: String, train: String, text: String) -> void:
	_seq += 1
	journal.append({seq=_seq,time=w.clock_seconds(),kind=kind,train=train,text=text})
	if journal.size()>JOURNAL_LIMIT: journal.pop_front()

func set_enabled(value: bool) -> void:
	enabled=value
	var w = _world.get_ref()
	if w == null: return
	if not value: w.dispatch_holds.clear()
	_record(w,"operator","","Automatic dispatch " + ("enabled" if value else "disabled; existing authorities retained"))
	run_cycle(enabled)

func set_service_hold(id: String, value: bool) -> Dictionary:
	var w = _world.get_ref()
	if w == null or not w.trains.has(id): return {ok=false,reason="Unknown service"}
	if value: operator_holds[id]=true
	else: operator_holds.erase(id)
	_record(w,"operator",id,"Hold at next uncommitted controlled signal" if value else "Operator hold released")
	run_cycle(enabled)
	return {ok=true,reason=""}

func set_priority(id: String, value: int) -> Dictionary:
	var w = _world.get_ref()
	if w == null or not w.trains.has(id) or value<0 or value>100: return {ok=false,reason="Priority must be 0–100 for a known service"}
	w.trains[id].dispatch_priority=value
	_record(w,"operator",id,"Priority changed to "+str(value))
	run_cycle(enabled)
	return {ok=true,reason=""}

func assign_platform(id: String, block: String) -> Dictionary:
	var w = _world.get_ref()
	if w == null or not w.trains.has(id): return {ok=false,reason="Unknown service"}
	var t: Train = w.trains[id]
	if t.timetable==null or t.service_complete: return {ok=false,reason="No next call"}
	var stop: Dictionary = t.timetable.stop_ahead()
	var st: Dictionary = Policy.station(w,stop.block)
	if st.is_empty() or block not in st.get("platform_tracks",[]): return {ok=false,reason="Choose a road at the next scheduled station"}
	if st.get("platform_details",{}).get(block,{}).get("platform_width",1)<=0 or preload("res://sim/berth_clearance.gd").capacity(w,block)<t.length: return {ok=false,reason="Road cannot accommodate the full train clear of signals, points and platform ends"}
	var goal := {block=block,direction=stop.direction,s=preload("res://sim/berth_clearance.gd").marker(w,t,block,stop.direction)}
	if not w._reaches(t.path[0].edge,t.path[0].dir,t.head_s,goal): return {ok=false,reason="Platform is not reachable in this direction"}
	var ns: Dictionary=w.next_signal(t)
	if not ns.is_empty() and w.signals[ns.id].route.any(func(r):return r.edge in st.platform_tracks): return {ok=false,reason="Station entry route already committed; platform cannot change until safe release"}
	goal.call_index=t.timetable.index+(1 if t.timetable.at_stop else 0)
	platform_preferences[id]=goal
	_record(w,"operator",id,"Requested next-call road "+block)
	run_cycle(enabled)
	return {ok=true,reason=""}

func request_route(source: String, destination: String) -> Dictionary:
	var w = _world.get_ref()
	if w == null: return {ok=false,reason="Simulation unavailable"}
	if source in w.automatic_signals: return {ok=false,reason="Automatic block signals are controlled by occupancy"}
	var preview:=route_preview(source,destination)
	if not preview.ok: return preview
	var result: Dictionary=w.set_route(source,destination)
	if result.ok:
		inhibited_signals.erase(source)
		if not preview.get("stop",{}).is_empty():
			var t: Train=w.trains[preview.train]
			var stop: Dictionary=t.timetable.stop_ahead()
			stop.block=preview.stop.block;stop.s=preview.stop.s
			preload("res://sim/reversal.gd").moved(stop,t)
			t.eta_calls={};t.forecast_calls={}
			platform_preferences.erase(t.id)
	_record(w,"operator","",("Set " if result.ok else "Refused ")+source+" → "+destination+("" if result.ok else ": "+result.reason))
	run_cycle(false)
	return result

func route_preview(source: String, destination: String) -> Dictionary:
	var w = _world.get_ref()
	if w == null: return {ok=false,reason="Simulation unavailable"}
	var reason: String=w.route_reason(source,destination)
	if not reason.is_empty():return {ok=false,reason=reason}
	for t: Train in w.active_trains():
		var ns: Dictionary=w.next_signal(t)
		if ns.get("id","")!=source or t.timetable==null:continue
		var planned_hold: String=future_clearances.hold(w,t)
		if not planned_hold.is_empty():return {ok=false,reason=planned_hold}
		future_clearances.record_refusals=false
		var previewed: Array=_planner.candidates(w,t,source)
		future_clearances.record_refusals=true
		for option in previewed:
			if option.destination==destination:
				return {ok=option.available,reason=option.reason,stop=option.stop,train=t.id}
	for option in w.route_options(source):
		if option.destination!=destination:continue
		for entry in option.edges:
			if not future_clearances.owner(entry.edge).is_empty():return {ok=false,reason="Platform reserved for a planned crossing"}
			for plan in future_clearances.plans:
				if w.single_line_sections.get(entry.edge,"") in [plan.approach_section,plan.escape_section]:return {ok=false,reason="Section reserved for a planned crossing"}
	return {ok=true,reason=""}

func put_to_red(source: String) -> Dictionary:
	var w = _world.get_ref()
	if w == null or source in w.automatic_signals: return {ok=false,reason="Select a controlled signal"}
	var result: Dictionary=w.set_signal(source,false)
	if result.ok:
		inhibited_signals[source]=true
		_record(w,"operator","",source+" held at red; approach and occupied route locks retained")
	run_cycle(false)
	return result

func release_signal(source: String) -> void:
	inhibited_signals.erase(source)
	var w = _world.get_ref()
	if w != null: _record(w,"operator","",source+" operator hold released")
	run_cycle(enabled)

func snapshot() -> Dictionary:
	return {revision=revision,enabled=enabled,services=states.duplicate(true),alerts=alerts.duplicate(true),journal=journal.duplicate(true),future_plans=future_clearances.plans.duplicate(true)}

func delete_service(id: String, protected_service: String="") -> Dictionary:
	var w = _world.get_ref()
	if w==null or not w.trains.has(id):return {ok=false,reason="Service no longer exists"}
	if id==manual_service or id==protected_service:return {ok=false,reason="Take control of another service before deleting your assigned train"}
	if w.trains.size()<=1:return {ok=false,reason="Keep at least one service in the scenario"}
	if predictive.enabled:predictive.services_changed()
	var t: Train=w.trains[id]
	if t.lifecycle!="active":
		w.trains.erase(id)
		for state in [operator_holds,platform_preferences,states,_wait_since,_last_state,_advisory_release_until,_vb_yield]:state.erase(id)
		_record(w,"service_deleted",id,"Removed off-network service "+t.service_name)
		run_cycle(enabled)
		return {ok=true,reason=""}
	var next: Dictionary=w.next_signal(t)
	var released: Array=[]
	for sig in w.signals.values():
		if sig.owner!=id and not (sig.owner.is_empty() and sig.id==next.get("id","")):continue
		sig.cleared=false;sig.route=[];sig.owner="";sig.destination="";sig.cancel_pending=false
		w._claims_dirty=true
		w._native_signal(sig)
		released.append(sig.id)
	w.trains.erase(id)
	for road in w.depot_reservations.keys():
		if w.depot_reservations[road]==id:w.depot_reservations.erase(road)
	w.dispatch_notices.erase(id)
	for held in w.dispatch_holds.keys():
		if held==id or w.dispatch_holds[held].get("other","")==id:w.dispatch_holds.erase(held)
	for state in [operator_holds,platform_preferences,states,_wait_since,_last_state,_advisory_release_until,_vb_yield]:state.erase(id)
	for p in future_clearances.plans.duplicate():
		if id in [p.incoming,p.opponent,p.vacater]:
			future_clearances.plans.erase(p)
			_record(w,"crossing_cancelled",id,"Reassess planned crossing at "+p.station+": service deleted")
	_record(w,"service_deleted",id,"Deleted "+t.service_name+"; removed its train and released its own authority")
	run_cycle(enabled)
	return {ok=true,reason="",id=id,released_signals=released}
