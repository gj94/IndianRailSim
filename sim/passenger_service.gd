extends RefCounted
## Deterministic passenger journeys; independent of scene residency and frame rate.
const Stock := preload("res://sim/stock/ported_stock.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const CAPACITY := {"ir_tejas_cc":80,"ir_humsafar_3a":80,"ir_garibrath_3a":80,"ir_antyodaya_gs":80,"ir_vistadome":44,"ir_ddeck":50,"ir_emu_dmc":18,"ir_chn_dmc":76,"ir_chn_tc":108,"ir_chn_tl":108,"ir_memu_dmc":18,"ir_demu_dpc":14,"icf_1a":18,"icf_2a":46,"icf_3a":64,"icf_2s":108,"icf_cc":73,"icf_sl":72,"icf_gs":108,"lhb_1a":24,"lhb_2a":52,"lhb_3a":72,"lhb_2s":102,"lhb_cc":78,"lhb_sl":80,"lhb_gs":100,"vb_dtc":44,"vb_mc":78,"vb_mc2":78,"vb_tc_cc":78,"vb_tc_ec":52,"vb_ndtc_ec":52,"vb_ndtc_ec2":52,"ab2_sl":80,"ab2_gs":80,"ab2_slrd":8}
## How people get through the doors of a coach, by its model. `seats`: how many seats use each doorway of a side, in the order
## of the model's seats and from its last doorway to its first; empty: two doorways, taken in turn. `walk`: seconds from the
## seat to the platform, or the other way. `apart`: seconds between two people at one doorway. `turn`: seconds from the last
## alighter's turn until the first boarder sets out.
const TWO_DOORS := {seats=[],walk=22.0,apart=1.2,turn=22.0}
## The Chennai suburban coaches (docs/chennai/emu.md "Doors and halts"): doorways 1.25 m wide, each used from the seats nearest
## to it, so 12 s is an easy walk. Two abreast, at half the time apart. The first boarder comes to the doorway as the last alighter
## leaves it (ALIGHT_AT_DOOR, BOARD_AT_DOOR and the tenth of the walk that the doorway takes).
const SUBURBAN_MOTOR := {seats=[48,28],walk=12.0,apart=.6,turn=6.0}
const SUBURBAN_TRAILER := {seats=[36,24,24,24],walk=12.0,apart=.6,turn=6.0}
const DOORS := {"ir_chn_dmc":SUBURBAN_MOTOR,"ir_chn_tc":SUBURBAN_TRAILER,"ir_chn_tl":SUBURBAN_TRAILER}
const OPEN_SECONDS := 3.0
const CLOSE_SECONDS := 3.0
## Phases with doors open or opening (constant, not a literal on every check).
const DOOR_PHASES := ["opening","exchange","closing"]
const DEPOT_PHASES := ["working","stabled"]
## Manual doors (docs/doors.md): with RailWorld.door_control_train naming a train
## the player drives, its doors open and close only on open_doors/close_doors, and
## a call counts as served once they have been open this long (seconds, summed
## over every opening at the call). Every other train is untouched by this.
const MIN_DOORS_OPEN := 20.0
## Where along an exchange walk the doorway is (fraction of its time): an
## alighter reaches it 65% of the way, a boarder 25% (the walk game/passenger_crowd.gd
## draws). Closing the doors lets through only those already at or past it.
const ALIGHT_AT_DOOR := .65
const BOARD_AT_DOOR := .25

static func setup(t: Train) -> void:
	if not t.passengers.is_empty() or not t.stock_kind.begins_with("ported:") or Stock.light_engine(t.stock_kind):return
	# Free-drive formations carry riders too; only timetabled calls exchange them.
	var calls: int=t.timetable.stops.size() if t.timetable!=null else 2
	var rng:=RandomNumberGenerator.new();rng.seed=t.id.hash()+731
	var cars:=[];var initial:=0;var serial:=0
	for entry in Stock.formation(t.stock_kind.trim_prefix("ported:"),t.rake_profile):
		var seats:=[];var ids:=[]
		for i in int(CAPACITY.get(entry.model,0)):
			# Leave space to board at the origin. Every occupant has a later call.
			var destination:=_destination(rng,0,calls) if rng.randf()<.34 else -1
			seats.append(destination);ids.append(serial);serial+=1
			initial+=int(destination>=0)
		cars.append({model=entry.model,seats=seats,ids=ids})
	t.passengers={cars=cars,initial=initial,boarded=0,alighted=0,onboard=initial,serial=serial,visit=-1,phase="riding",events=[],elapsed=0.0,duration=0.0,door_open=0.0,road="",side=0,revision=0}

static func commit_release(t: Train, release: float) -> void:
	if release<0:return
	var tt=t.completed_timetable if t.completed_timetable!=null else t.timetable
	tt.passenger_release=release

## Mutates only this train's passenger data. Timetable release is returned for
## ordered commit, so parallel exchange cannot expose a later train's new dwell
## to the dispatcher/driver before the original sequential update would do so.
static func update(w, t: Train, dt: float, defer_release: bool=false) -> float:
	# A moving train with its doors shut has nothing to exchange; every check below
	# would return -1 without a change (perf). setup() runs while passengers are empty.
	if t.speed>.001 and not t.passengers.is_empty() and not t.passengers.phase in DOOR_PHASES:return -1.0
	setup(t)
	if t.passengers.is_empty():return -1.0
	var p:=t.passengers
	if t.completed_timetable!=null and t.depot.get("phase","") in DEPOT_PHASES:return -1.0
	var tt=t.completed_timetable if t.completed_timetable!=null else t.timetable
	if tt==null:return -1.0
	if p.phase in DOOR_PHASES:
		# Defensive against teleports or external train movement: close openings
		# and stop transfers. Ordinary controls are traction-interlocked below.
		if t.speed>.05 or t.path[0].edge!=p.road:
			_cancel(p);return -1.0
		if p.has("held"):_hold(w,t,p,dt)
		p.elapsed+=maxf(0,dt)
		p.door_open=clampf(minf(p.elapsed/OPEN_SECONDS,(p.duration-p.elapsed)/CLOSE_SECONDS),0,1)
		p.phase="opening" if p.elapsed<OPEN_SECONDS else ("closing" if p.elapsed>=p.duration-CLOSE_SECONDS else "exchange")
		# One queue per door: its events are in time order, so only the head of
		# each lane can be due. The index is transient and never saved; it is
		# rebuilt whenever the event list is replaced or after a load.
		if not is_same(t.passenger_events_seen,p.events):
			t.passenger_events_seen=p.events;_index_events(t,p.events)
		var events: Array=p.events
		if t.passenger_ordered:
			if p.elapsed>=t.passenger_next_due:
				# Each lane stops at an event not yet due; the earliest of those times is
				# when a pass can next change anything (Job D: skipped until then).
				var due:=INF
				for lane in t.passenger_lanes.size():
					var ids: Array=t.passenger_lanes[lane]
					var begun: int=t.passenger_begun[lane]
					while begun<ids.size():
						var e: Dictionary=events[ids[begun]]
						if e.state==0:
							if p.elapsed<e.begin:
								due=minf(due,e.begin);break
							e.state=1
							if e.kind=="alight":p.cars[e.car].seats[e.seat]=-1
						begun+=1
					t.passenger_begun[lane]=begun
					var ended: int=t.passenger_ended[lane]
					while ended<begun:
						var e: Dictionary=events[ids[ended]]
						if e.state==1:
							if p.elapsed<e.end:
								due=minf(due,e.end);break
							_finish(p,e)
						ended+=1
					t.passenger_ended[lane]=ended
				t.passenger_next_due=due
		else:
			for e: Dictionary in events:
				if e.state==0 and p.elapsed>=e.begin:
					e.state=1
					if e.kind=="alight":p.cars[e.car].seats[e.seat]=-1
				if e.state==1 and p.elapsed>=e.end:_finish(p,e)
		if p.elapsed>=p.duration:
			p.phase="ready";p.door_open=0.0;p.revision+=1
		return -1.0
	if not tt.at_stop or tt.index==p.visit or t.speed>.001:return -1.0
	if tt.index==0 and w.clock_seconds()<tt.departure-60:return -1.0
	var stop: Dictionary=tt.stops[tt.index]
	if t.path[0].edge!=stop.block or t.path[0].dir!=stop.direction:return -1.0
	var platform:=platform_at(w,stop.block)
	if platform.is_empty() or not Berth.fits(w,t,stop.block,t.head_s,stop.direction):return -1.0
	if manual(w,t):
		p.door_call=tt.index # the player opens these doors (open_doors)
		return -1.0
	if p.has("door_call"):p.erase("door_call") # handed to AI before opening: AI serves the call
	_begin(t,tt.index,tt.stops.size(),platform)
	var release: float=w.clock_seconds()+p.duration
	if not defer_release:tt.passenger_release=release
	return release

static func _finish(p: Dictionary, e: Dictionary) -> void:
	e.state=2
	if e.kind=="board":
		p.cars[e.car].seats[e.seat]=e.destination;p.cars[e.car].ids[e.seat]=e.id
		p.onboard+=1;p.boarded+=1
	else:p.onboard-=1;p.alighted+=1

## Lanes of event numbers by coach and door. `passenger_ordered` is false when a
## lane is not in time order (a foreign save): the caller then scans every event.
static func _index_events(t: Train, events: Array) -> void:
	var lane_of:={}
	var lanes: Array=[]
	var last_begin: Array=[]
	var last_end: Array=[]
	var ordered:=true
	for i in events.size():
		var e: Dictionary=events[i]
		var key: int=int(e.car)*8+int(e.door)
		var lane: int=lane_of.get(key,-1)
		if lane<0:
			lane=lanes.size();lane_of[key]=lane;lanes.append([]);last_begin.append(-INF);last_end.append(-INF)
		if e.begin<last_begin[lane] or e.end<last_end[lane]:ordered=false
		last_begin[lane]=e.begin;last_end[lane]=e.end
		lanes[lane].append(i)
	t.passenger_lanes=lanes if ordered else []
	t.passenger_begun=[];t.passenger_ended=[]
	t.passenger_begun.resize(t.passenger_lanes.size());t.passenger_begun.fill(0)
	t.passenger_ended.resize(t.passenger_lanes.size());t.passenger_ended.fill(0)
	t.passenger_ordered=ordered
	t.passenger_next_due=-INF

static func _destination(rng: RandomNumberGenerator, call: int, calls: int) -> int:
	# Local journeys dominate the stopping service; some riders stay to terminus.
	if rng.randf()<.22:return calls-1
	return mini(calls-1,call+1+floori(-log(maxf(.000001,1.0-rng.randf()))*2.4))

## The doorway a seat's passenger uses, counted from the first of a side.
static func door_of(doors: Dictionary, seat: int) -> int:
	if doors.seats.is_empty():return seat%2
	var door: int=doors.seats.size()-1
	while door>0 and seat>=doors.seats[doors.seats.size()-1-door]:
		seat-=doors.seats[doors.seats.size()-1-door];door-=1
	return door

static func platform_at(w, road: String) -> Dictionary:
	for st in w.stations:
		if road not in st.get("platform_tracks",[]):continue
		var detail: Dictionary=st.get("platform_details",{}).get(road,{})
		if detail.get("platform_width",0)<=0:return {}
		return {road=road,side=detail.platform_side,major=st.get("major",false),name=st.name}
	return {}

## `waiting`, when given, caps each coach's boarders (reopened manual doors: only
## those left on the platform board).
static func _begin(t: Train, call: int, calls: int, platform: Dictionary, waiting: Array=[]) -> void:
	var p:=t.passengers
	p.visit=call;p.phase="opening";p.elapsed=0.0;p.duration=OPEN_SECONDS+CLOSE_SECONDS
	p.road=platform.road;p.side=platform.side;p.station=platform.name;p.events=[];p.revision+=1
	var rng:=RandomNumberGenerator.new();rng.seed=t.id.hash()+call*7907+919
	for car in p.cars.size():
		var c: Dictionary=p.cars[car]
		var doors: Dictionary=DOORS.get(c.model,TWO_DOORS)
		var queue:=[];queue.resize(maxi(2,doors.seats.size()));queue.fill(OPEN_SECONDS)
		var available:=[]
		for seat in c.seats.size():
			if c.seats[seat]>=0 and (c.seats[seat]<=call or call==calls-1):
				var door:=door_of(doors,seat)
				# Each doorway has a queue of its own. Allow time to
				# reach the vestibule before passing its threshold.
				var begin: float=queue[door];var end: float=begin+doors.walk
				p.events.append({kind="alight",car=car,seat=seat,door=door,begin=begin,end=end,id=c.ids[seat],destination=-1,state=0})
				queue[door]+=doors.apart
				available.append(seat)
			elif c.seats[seat]<0:available.append(seat)
		if call<calls-1:
			# Board after the last alighter is through; initial and intermediate
			# demand differs, with more passengers at major stations.
			var demand:=mini(available.size(),rng.randi_range(5,14) if call>0 else rng.randi_range(8,20))
			if platform.major:demand=mini(available.size(),demand+4)
			if not waiting.is_empty():demand=mini(demand,waiting[car])
			for door in queue.size():queue[door]+=doors.turn if queue[door]>OPEN_SECONDS else 0.0
			for i in demand:
				var at:=rng.randi_range(0,available.size()-1);var seat: int=available.pop_at(at);var door:=door_of(doors,seat)
				var begin: float=queue[door];var end: float=begin+doors.walk
				p.events.append({kind="board",car=car,seat=seat,door=door,begin=begin,end=end,id=p.serial,destination=_destination(rng,call,calls),state=0})
				p.serial+=1;queue[door]+=doors.apart
	for e in p.events:p.duration=maxf(p.duration,e.end+CLOSE_SECONDS)

static func _cancel(p: Dictionary) -> void:
	for e in p.events:
		if e.state==1 and e.kind=="alight":p.cars[e.car].seats[e.seat]=p.visit
	p.phase="interrupted";p.door_open=0.0;p.events=[];p.visit=-1;p.revision+=1

static func departure_blocked(t: Train) -> bool:
	return not t.passengers.is_empty() and t.passengers.phase in DOOR_PHASES

static func snapshot(t: Train) -> Dictionary:
	if t.passengers.is_empty():return {}
	var p:=t.passengers
	var seconds: float=maxf(0,p.duration-p.elapsed)
	if p.get("held",false):seconds=maxf(0,p.natural-p.elapsed) # manual doors: until the exchange is done
	return {onboard=p.onboard,boarded=p.boarded,alighted=p.alighted,phase=p.phase,seconds=seconds,doors_open=p.door_open>.001}

# ------------------------------------------------------------------ manual doors

## Whether `t`'s doors are the player's: named by the game and driven by hand.
static func manual(w, t: Train) -> bool:
	return not t.automatic and w.door_control_train==t.id

## Doors held open by the player: the slice counts towards MIN_DOORS_OPEN, and the
## doors stay open (the closing time kept ahead, never before the exchange's own
## end, so AI taking over closes them as it would have). Handed to AI: released.
static func _hold(w, t: Train, p: Dictionary, dt: float) -> void:
	if not p.held:return
	if not manual(w,t):
		p.held=false;return
	p.open_total=float(p.get("open_total",0.0))+maxf(0,dt)
	if p.open_total>=MIN_DOORS_OPEN:p.served=p.visit
	p.duration=maxf(p.duration,p.elapsed+maxf(0,dt)+CLOSE_SECONDS+.01)

static func _timetable_of(t: Train):
	return t.completed_timetable if t.completed_timetable!=null else t.timetable

## Why the player's doors cannot open now ("" when they can).
static func open_reason(w, t: Train) -> String:
	if not manual(w,t):return "The doors are automatic"
	var tt=_timetable_of(t)
	if t.passengers.is_empty() or tt==null:return "No passenger working"
	if t.completed_timetable!=null and t.depot.get("phase","") in DEPOT_PHASES:return "Empty stock: no passengers"
	var p:=t.passengers
	if p.phase in DOOR_PHASES:return "The doors are open" if p.get("held",false) else "Wait for the doors to close"
	if t.speed>.001:return "Stop the train first"
	if not tt.at_stop:return "Not at a booked stop"
	var stop: Dictionary=tt.stops[tt.index]
	if t.path[0].edge!=stop.block or t.path[0].dir!=stop.direction:return "Not at a booked stop"
	if platform_at(w,stop.block).is_empty():return "No platform here"
	if not Berth.fits(w,t,stop.block,t.head_s,stop.direction):return "The whole train must be on the platform"
	return ""

## The player opens the doors (stopped at a booked call, the whole train on its
## platform, on the platform side). Opening again at the same call boards only
## those left on the platform; those who missed their stop get off.
static func open_doors(w, t: Train) -> Dictionary:
	var why:=open_reason(w,t)
	if not why.is_empty():return {ok=false,reason=why}
	var p:=t.passengers;var tt=_timetable_of(t)
	var waiting:=[]
	if p.visit==tt.index:
		waiting.resize(p.cars.size());waiting.fill(0)
		for e: Dictionary in p.get("left",[]):waiting[e.car]+=1
	_begin(t,tt.index,tt.stops.size(),platform_at(w,tt.stops[tt.index].block),waiting)
	p.held=true;p.natural=p.duration;p.left=[];p.door_call=tt.index
	if p.get("open_call",-1)!=tt.index:
		p.open_call=tt.index;p.open_total=0.0
	tt.passenger_release=w.clock_seconds()+p.duration
	return {ok=true,reason=""}

## The player closes the doors. Anyone already at or through a doorway goes on
## through; alighters not yet there sit down again (they get off at the next
## call), and boarders not yet there stay on the platform (`left`).
static func close_doors(w, t: Train) -> Dictionary:
	var p:=t.passengers
	if p.is_empty() or not manual(w,t) or not p.phase in DOOR_PHASES:return {ok=false,reason="The doors are closed"}
	if not p.get("held",false):return {ok=false,reason="The doors are closing"}
	var now: float=p.elapsed
	var kept:=[];var left:=[]
	for e: Dictionary in p.events:
		if e.state==1:
			if (now-e.begin)/(e.end-e.begin)>=(ALIGHT_AT_DOOR if e.kind=="alight" else BOARD_AT_DOOR):
				_finish(p,e)
			elif e.kind=="alight":
				p.cars[e.car].seats[e.seat]=p.visit;continue
			else:
				left.append(e);continue
		elif e.state==0:
			if e.kind=="board":left.append(e)
			continue
		kept.append(e)
	p.events=kept;p.left=left;p.held=false
	# As far shut as they were open: a door still opening closes from where it is.
	p.duration=now+CLOSE_SECONDS*clampf(now/OPEN_SECONDS,0,1)
	p.revision+=1
	var tt=_timetable_of(t)
	if tt!=null:tt.passenger_release=w.clock_seconds()+p.duration-now
	return {ok=true,reason=""}

## The player's doors for the HUD (game/door_control.gd); empty when not manual.
static func door_state(w, t: Train) -> Dictionary:
	var tt=_timetable_of(t)
	if t.passengers.is_empty() or tt==null or not manual(w,t):return {}
	var p:=t.passengers
	var state:="closed"
	if p.phase in DOOR_PHASES:state=("opening" if p.elapsed<OPEN_SECONDS else "open") if p.get("held",false) else "closing"
	var call: int=tt.index
	var remaining:=0
	if state!="closed":
		for e: Dictionary in p.events:remaining+=int(e.state!=2)
	var reason:=open_reason(w,t) if state=="closed" else ""
	var stop: Dictionary=tt.stops[call]
	var side_sign: int=int(p.side)*t.path[0].dir if state!="closed" else int(platform_at(w,stop.block).get("side",0))*int(stop.direction)
	var here: bool=p.get("open_call",-1)==call
	return {state=state,call=call,station=str(stop.name),at_stop=tt.at_stop and t.speed<=.001,can_open=reason.is_empty(),reason=reason,
		open_total=float(p.get("open_total",0.0)) if here else 0.0,minimum=MIN_DOORS_OPEN,served=p.get("served",-1)==call,
		remaining=remaining,left_behind=p.get("left",[]).size() if here else 0,side="right" if side_sign>0 else "left",
		boarded=p.boarded,alighted=p.alighted,onboard=p.onboard}

## A call the player's manual doors left unserved (not open MIN_DOORS_OPEN s).
static func unserved(t: Train, call: int) -> bool:
	var p:=t.passengers
	return not p.is_empty() and p.get("door_call",-1)==call and p.get("served",-1)!=call

## The terminus of a manual-door train not yet opened: unloading waits for the player.
static func awaiting_doors(w, t: Train) -> bool:
	if not manual(w,t) or t.passengers.is_empty():return false
	var tt=_timetable_of(t)
	return tt!=null and t.passengers.visit!=tt.index
