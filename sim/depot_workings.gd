extends RefCounted
## Terminal unloading and signalled empty-stock workings. No teleport/removal.
const Berth := preload("res://sim/berth_clearance.gd")
const Timetable := preload("res://sim/timetable.gd")
const UNLOAD_SECONDS := 90.0
## Pause between searches for a stabling road when none can be reached.
const RETRY_SECONDS := 30.0

static func terminal_road_compatible(w, station: Dictionary, road: String, direction: int, via: Array = []) -> bool:
	if w.depots.is_empty() or not w.scenery.get("geographic",false):return true
	if preload("res://sim/line_frames.gd").tracks_beyond(w,station,direction)<2:return true
	# A train that comes in through a junction at the station's fan (Shoranur's
	# Palakkad junction, `anchor: "fan"`) can reach only that lane's roads; it
	# leaves again through the crossovers at the far end. `via`: its route, or
	# the edge it approaches on (on the other line's axis).
	if station.has("fan_leads") and not via.is_empty():
		const Frames := preload("res://sim/line_frames.gd")
		for part in via:
			if str(part.edge) in station.fan_leads:return true
			if Frames.slot(float(w.graph.edges[part.edge].get("chainage_start",0.0)))!=Frames.slot(float(station.s)):return true
	# A road that ends on a turnout of its own (kerala_coast.gd `road_ends`: Shoranur's
	# platform 1 road, which is the Nilambur branch's track at one end and has its own
	# feed to the Palakkad leg at the other) leads on whichever way the train faces.
	if road in station.get("own_roads",[]):return true
	# A road from which a rake that changes ends there goes back to the station's yard (sim/yard_turn.gd).
	if w.scenery.has("turn_starts") and preload("res://sim/yard_turn.gd").leads_back(w,station,road,direction):return true
	# (Or from which it runs on into the yard's headshunt, sim/shunt.gd: the yard leaves the station's own points.)
	if w.scenery.has("shunt_yards") and preload("res://sim/shunt.gd").leads_on(w,station,road,direction):return true
	# A terminal still needs its forward empty-stock exit. Putting a northbound
	# arrival on the D side at TVC traps it against an approaching southbound
	# train on the same lead. Preserve the outgoing lane on a double line;
	# single-line loops and route-boundary terminal alternatives remain usable.
	var lane: String=station.get("platform_details",{}).get(road,{}).get("lane","")
	return lane not in ["D","U"] or lane==("D" if direction>0 else "U")

static func active(t: Train) -> bool:
	return t.depot.get("phase", "") == "working"

static func finished(w, t: Train) -> bool:
	if t.lifecycle=="exited":return preload("res://sim/boundary_services.gd").cleared(w,t)
	return t.service_complete and (w.depots.is_empty() or t.depot.get("phase", "") == "stabled")

static func update(w, t: Train) -> void:
	if t.depot.get("phase","")=="positioning":
		preload("res://sim/depot_starts.gd").update(w,t)
		return
	if preload("res://sim/boundary_services.gd").has_exit(t):return
	if w.depots.is_empty() or t.timetable == null: return
	if active(t):
		if not t.timetable.complete():
			if t.depot.get("by_platforms",false):preload("res://sim/yard_turn.gd").no_waiting(w,t)
			return
		if t.depot.get("aside",false):
			preload("res://sim/yard_turn.gd").aside_reached(w,t);return
		var road: String=t.depot.road
		# The entire rake must be beyond the fouling point; a head arrival alone
		# cannot release the main line or mark a service as safely stabled.
		if t.path.size()!=1 or t.path[0].edge!=road or not Berth.stands_clear(w,t,road,t.head_s,t.path[0].dir):return
		t.depot.phase="stabled";t.depot.stabled_at=w.clock_seconds()
		t.status="Stabled in "+t.depot.name;t.controller=-1.0
		return
	if not t.service_complete or t.depot.get("phase", "")=="stabled":return
	if t.depot.is_empty():
		t.completed_timetable=t.timetable
		t.depot={phase="unloading",release=w.clock_seconds()+UNLOAD_SECONDS}
		t.controller=-1.0
	if w.clock_seconds()<t.depot.release:
		if t.depot.has("stands"):return
		t.status="Service complete · waiting for a reachable depot berth" if t.depot.get("waiting",false) else ("Service complete · going to the depot soon" if preload("res://sim/stock/ported_stock.gd").light_engine(t.stock_kind) else "Service complete · unloading before depot")
		return
	if preload("res://sim/passenger_service.gd").departure_blocked(t):return
	if preload("res://sim/passenger_service.gd").awaiting_doors(w,t):
		t.status="Service complete · open the doors to unload";return
	# It goes out again from here as another service, which takes its place (sim/turnround.gd).
	if t.timetable.stops[-1].has("forms"):
		var next: Train=preload("res://sim/turnround.gd").forms(w,t)
		if next!=null:
			t.status="Service complete · goes on as %s at %s" % [next.id,preload("res://sim/world_clock.gd").format_time(next.timetable.departure).left(5)]
			return
	# A terminus whose rakes stand on its own roads until their next working
	# (`stable_in_place`, Guruvayur: nothing to stable on beyond the buffer stops,
	# docs/guruvayur-line.md): stabled where it stands.
	var here: Dictionary=preload("res://sim/priority_dispatch.gd").station(w,t.path[0].edge)
	if here.get("stable_in_place",false) and t.path.size()==1 and t.path[0].edge in here.get("platform_tracks",[]):
		t.depot.merge({phase="stabled",stabled_at=w.clock_seconds(),road=t.path[0].edge,name=str(here.name)},true)
		t.status="Stabled at "+str(here.name);t.controller=-1.0
		return
	# A yard worked through its headshunt, when the move can be made now (sim/shunt.gd).
	var shunt:=preload("res://sim/shunt.gd").offer(w,t)
	if not shunt.is_empty():
		preload("res://sim/shunt.gd").start(w,t,shunt);return
	if w.scenery.has("shunt_yards") and preload("res://sim/shunt.gd").wait(w,t):
		t.depot.waiting=true;t.depot.release=w.clock_seconds()+preload("res://sim/shunt.gd").WAIT_STEP
		return
	# Standing in its platform for want of a yard road, and still none free (sim/yard_turn.gd).
	if t.depot.has("stands") and preload("res://sim/yard_turn.gd").still_stands(w,t):
		t.depot.waiting=true;t.depot.release=w.clock_seconds()+RETRY_SECONDS
		return
	var choice:=choose(w,t)
	# A station's mapped yard behind the rake: change ends first (sim/yard_turn.gd).
	# Not while a train about to start here has no platform but this one (below).
	var turn:={} if _platform_wanted(w,t,here,choice) else preload("res://sim/yard_turn.gd").offer(w,t,choice)
	if not turn.is_empty():
		preload("res://sim/yard_turn.gd").start(w,t,turn);return
	# No yard for it here: the nearest one elsewhere, if need be changing ends here or at that yard's station.
	if w.scenery.has("turn_starts"):
		choice=preload("res://sim/yard_turn.gd").kept(w,t,choice)
		var away:=preload("res://sim/yard_turn.gd").elsewhere(w,t,choice)
		if away.has("wait"):
			t.depot.waiting=true;t.depot.release=w.clock_seconds()+preload("res://sim/shunt.gd").WAIT_STEP
			return
		# None free, or only one far off: it stands where it is while nobody needs the road.
		if preload("res://sim/yard_turn.gd").stands_by(w,t,choice if away.is_empty() else away,not away.is_empty()):
			if t.depot.has("stands"):
				t.depot.waiting=true;t.depot.release=w.clock_seconds()+RETRY_SECONDS
			return
		if away.get("turn",false):
			preload("res://sim/yard_turn.gd").start(w,t,away);return
		if away.has("calls"):
			preload("res://sim/yard_turn.gd").start_by_platforms(w,t,away);return
		if not away.is_empty():choice=away
	if choice.is_empty():
		# Look again in half a minute, not on every step: the search measures
		# the way to every stabling road on the map (the 30 Nov 2026 Shoranur
		# slowdown, where no depot could be reached at all).
		t.depot.waiting=true;t.depot.release=w.clock_seconds()+RETRY_SECONDS
		t.status="Service complete · waiting for a reachable depot berth"
		return
	# Reserve the final berth before departure. Other empty-stock workings may
	# queue at signals but can never claim the same eventual stabling road.
	for kept in w.depot_reservations.keys():
		if w.depot_reservations[kept]==t.id:w.depot_reservations.erase(kept)
	w.depot_reservations[choice.road]=t.id
	var tt:=Timetable.new()
	tt.departure=w.clock_seconds()
	var dir: int=t.path[0].dir
	tt.stops=[{block=t.path[0].edge,name="Terminal unloading",direction=dir,s=t.head_s,minutes_from_origin=0.0,dwell_minutes=0.0},
		{block=choice.road,name=choice.name,direction=choice.direction,s=choice.s,minutes_from_origin=choice.distance/600.0+2.0,dwell_minutes=0.0}]
	tt.actual_arrivals.assign([w.clock_seconds(),-1.0]);tt.actual_departures.assign([-1.0,-1.0])
	t.timetable=tt;t.depot.merge(choice,true);t.depot.phase="working"
	t.depot.was_automatic=t.automatic;t.automatic=true;t.dispatch_priority=15
	t.status="Empty stock to "+choice.name
	w.dispatch_holds.erase(t.id)
	w.dispatcher().platform_preferences.erase(t.id)

## A rake that has ended at a station with a mapped yard behind it (yard_turn.gd)
## runs on to the free stabling road ahead of it instead, without changing ends,
## while a train about to start there needs the platform it stands on (the new
## day, 6 Dec 2026). Changing ends for the yard keeps the rake at its platform
## for 5 minutes (a unit) or 15 (a locomotive runs round), and at Ernakulam Jn
## only platforms 2 and 3 hold a full-length train for the Kottayam line (4 an
## ICF rake; 1 does not lead there): M046 and M121, ended on platform 3, stood
## there 16:00-16:15 and 16:18-16:40 while the rake of M053 (16:20 to
## Thiruvananthapuram via Kottayam) waited in the depot for it until 16:42, with
## a south depot road free ahead of them all the time. `choice`: the stabling
## road ahead (choose). A train "about to start": one whose rake wants a platform
## (START_NEEDS before its booked departure, depot_starts.gd LEAD) before this
## rake would have changed ends and drawn out, not yet on its way to one, that
## fits this road and can run from it to its next call.
const START_NEEDS := 720.0
static func _platform_wanted(w, t: Train, here: Dictionary, choice: Dictionary) -> bool:
	if choice.is_empty() or here.is_empty() or t.path.size() != 1: return false
	if not w.scenery.get("turn_yards", {}).has(here.code) or str(choice.road) in w.scenery.turn_yards[here.code]: return false
	if str(w.depots[choice.road].get("station", "")) != here.code: return false
	var road: String = t.path[0].edge
	# The platform would be held until the ends are changed and the rake has drawn out.
	var turn_seconds: float = preload("res://sim/reversal.gd").default_minutes(t) * 60.0
	for other: Train in w.trains.values():
		if other == t or other.timetable == null or other.timetable.stops.size() < 2: continue
		if other.lifecycle != "scheduled" and other.depot.get("phase", "") != "positioning": continue
		var origin: Dictionary = other.timetable.stops[0]
		if origin.has("boundary") or preload("res://sim/line_frames.gd").call_code(origin) != here.code: continue
		if other.timetable.departure - w.clock_seconds() > START_NEEDS + turn_seconds + 120.0: continue
		# On its way to a platform already.
		if other.lifecycle != "scheduled" and (other.speed > .1 or other.path.any(func(p): return not w.depots.has(p.edge))): continue
		var dir: int = int(origin.direction)
		if not w.graph.allows(road, dir) or float(here.platform_details.get(road, {}).get("platform_width", 0.0)) <= 0.0: continue
		if not Berth.fits(w, other, road, Berth.marker(w, other, road, dir), dir): continue
		if not w._reaches(road, dir, w.graph.entry_s(road, dir), other.timetable.stops[1]): continue
		return true
	return false

static func choose(w, t: Train) -> Dictionary:
	var selected:={};var shortest:=INF
	var occ: Dictionary=w.occupancy()
	# The nearest road is at the train's own station whenever one there can be
	# reached, so those are measured first; the whole map only if none can.
	# Measuring the way to every stabling road cost half a second a train on
	# the map continued to Kozhikode.
	var here: String=preload("res://sim/priority_dispatch.gd").station(w,t.path[0].edge).get("code","")
	for local in [true,false]:
		for road: String in w.depots:
			# (Its own reservation: the yard road kept for it while it changed ends, yard_turn.gd.)
			if (w.depot_reservations.has(road) and w.depot_reservations[road]!=t.id) or occ.has(road):continue
			var entry: Dictionary=w.depots[road]
			# A yard road behind a headshunt is reached by the shunting move only (sim/shunt.gd).
			if entry.get("shunt",false):continue
			# (A mapped yard's road for the other kind of stock, sim/yard_turn.gd.)
			if entry.has("stock") and not preload("res://sim/yard_turn.gd").takes(entry,t):continue
			if (entry.get("station","")==here and not here.is_empty())!=local:continue
			if Berth.capacity(w,road,false)<t.length:continue
			var stop:={block=road,direction=entry.direction,s=Berth.marker(w,t,road,entry.direction,false)}
			var distance: float=w._stop_distance(t.path[0].edge,t.path[0].dir,t.head_s,stop,[])
			# (Never a depot behind it, reached round the map.)
			if distance<shortest and not w._only_round(t.path[0].edge,t.path[0].dir,stop):
				shortest=distance;selected={road=road,name=entry.name,direction=entry.direction,s=stop.s,distance=distance}
		if not selected.is_empty():break
	return selected
