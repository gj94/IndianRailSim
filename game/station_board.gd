extends RefCounted
## Station departure and arrival boards (read-only, kept out of sim/ so the
## prepared-day source fingerprint is unchanged): which services call at a station, at
## which platform, booked and expected times and a passenger-facing status.
## Pure data from the world's timetables; renderers and menus read it.
const Clock := preload("res://sim/world_clock.gd")
const DEPARTED_HOLD := 90.0   # seconds a departed train stays on the board
const ARRIVED_HOLD := 240.0   # seconds a terminated arrival stays on the board
const HORIZON := 4.0 * 3600.0 # look ahead four hours

## Station dictionary by code (or {} if unknown).
static func station(world, code: String) -> Dictionary:
	for st in world.stations:
		if st.code==code:return st
	return {}

## The station whose platform roads include this block, or {}.
static func station_for_block(world, block: String) -> Dictionary:
	for st in world.stations:
		if block in st.platform_tracks:return st
	return {}

## Platform number as shown on the platform's own number boards.
static func platform_number(st: Dictionary, road: String) -> int:
	# A real yard names its platforms (station_overrides: `platform_numbers`, the
	# first face's number when a road has two).
	var numbers: Array=st.get("platform_details",{}).get(road,{}).get("platform_numbers",[])
	if not numbers.is_empty():return int(numbers[0])
	return st.platform_tracks.find(road)+1

static func schedule(t: Train):
	return t.timetable if t.timetable!=null else t.completed_timetable

## Latest known lateness in seconds (never negative): the last recorded
## arrival/departure, or the time already lost waiting for an overdue event.
static func delay(t: Train, now: float) -> float:
	var tt=schedule(t)
	if tt==null:return 0.0
	var late:=0.0
	for i in tt.stops.size():
		if tt.actual_departures[i]>=0:late=tt.actual_departures[i]-tt.planned_departure(i)
		elif tt.actual_arrivals[i]>=0:late=tt.actual_arrivals[i]-tt.planned_arrival(i)
	# The next event has not happened yet: it is at least as late as now.
	var next: int=tt.index
	if not tt.at_stop and next<tt.stops.size():late=maxf(late,now-tt.planned_arrival(next))
	elif tt.at_stop and next<tt.stops.size()-1 and tt.actual_departures[next]<0:late=maxf(late,now-tt.planned_departure(next))
	return maxf(0.0,late)

## Which calls of which trains are at a station: {roads (a set of its platform roads),
## calls (train id -> the indices of its calls there)}. Reading every call of every
## train took 5 ms a time on the 463-service day, and the boards and the announcer
## asked four times in one frame every two seconds near a station (a 25 ms hitch,
## 13 Dec 2026). On the 733-service day reading them all again every CALLS_FOR seconds was
## most of a frame of up to 111 ms. So the list is kept up a share at a time: what each
## question re-reads is that part of the trains whose turn has come since the last, and no
## train is older than CALLS_FOR seconds of the railway's clock. All at once only at first, for
## another world, or after a longer pause; trains that come or go are read or dropped when
## they do. A call moved to another platform of the same station stays on it, and each
## call's road is read at the time.
const CALLS_FOR := 30.0
static var _found := {}
static func _calls(world, st: Dictionary, now: float) -> Dictionary:
	var key: String=st.code
	var had: Dictionary=_found.get(key,{})
	if had.is_empty() or had.world!=world.get_instance_id() or now<had.at or now-had.at>=CALLS_FOR:
		if _found.size()>8:_found.clear()
		had={world=world.get_instance_id(),at=now,owed=0.0,turn=0,ids=world.trains.keys(),roads={},calls={}}
		for road in st.platform_tracks:had.roads[road]=true
		for id in had.ids:_read_calls(world,had,id)
		_found[key]=had
		return had
	var now_there: Array=world.trains.keys()
	if now_there!=had.ids:
		var known:={}
		for id in had.ids:
			known[id]=true
			if not world.trains.has(id):had.calls.erase(id)
		for id in now_there:
			if not known.has(id):_read_calls(world,had,id)
		had.ids=now_there
	if now>had.at and not had.ids.is_empty():
		had.owed+=(now-had.at)/CALLS_FOR*had.ids.size();had.at=now
		var share:=mini(ceili(had.owed),had.ids.size());had.owed-=share
		for k in share:_read_calls(world,had,had.ids[(had.turn+k)%had.ids.size()])
		had.turn=(had.turn+share)%had.ids.size()
	return had

static func _read_calls(world,had: Dictionary,id) -> void:
	had.calls.erase(id)
	var tt=schedule(world.trains[id])
	if tt==null or preload("res://sim/stock/ported_stock.gd").light_engine(world.trains[id].stock_kind):return # nobody can board an engine alone
	var here:=PackedInt32Array()
	for i in tt.stops.size():
		if had.roads.has(tt.stops[i].block):here.append(i)
	if not here.is_empty():had.calls[id]=here

## What a board says when it has no rows: a station no train of the day calls at (every
## station of the Dindigul and Pollachi lines) says so, not "in the next four hours".
static func empty_text(world, code: String, now: float) -> String:
	var st:=station(world,code)
	if st.is_empty() or _calls(world,st,now).calls.is_empty():return "No trains call at this station today"
	return "No trains in the next four hours"

## Board rows. kind is "departures" or "arrivals". Sorted by expected time.
## Each row: {id, name, category, other (destination or origin), platform,
## road, booked, expected, status, calls (remaining calling points after this
## station: [{name, booked, expected}]), stop (index in the timetable)}.
static func rows(world, code: String, kind: String, now: float, platform: int=0) -> Array:
	var st:=station(world,code)
	if st.is_empty():return []
	var departures:=kind=="departures"
	var result:=[]
	var found:=_calls(world,st,now)
	for id in found.calls:
		var t: Train=world.trains.get(id)
		if t==null:continue
		var tt=schedule(t)
		if tt==null:continue
		var late:=-1.0
		for i: int in found.calls[id]:
			if i>=tt.stops.size() or not found.roads.has(tt.stops[i].block):continue
			if departures and i==tt.stops.size()-1:continue
			if not departures and i==0:continue
			# (Whether it is listed at all first: lateness and calling points take most of the time.)
			if not _listed(t,tt,i,departures,now):continue
			if platform>0 and platform_number(st,_road(st,t,tt,i))!=platform:continue
			if late<0.0:late=delay(t,now)
			var row:=_row(world,st,t,tt,i,departures,late,now)
			if row.is_empty():continue
			result.append(row)
	result.sort_custom(func(a,b):return a.expected<b.expected if a.expected!=b.expected else a.id.naturalnocasecmp_to(b.id)<0)
	return result

## Finished calls drop off after a short hold, and those far ahead are not shown yet.
static func _listed(t: Train, tt, i: int, departures: bool, now: float) -> bool:
	var booked: float=tt.planned_departure(i) if departures else tt.planned_arrival(i)
	var arrived: float=tt.actual_arrivals[i]
	var departed: float=tt.actual_departures[i]
	if departed>=0 and now-departed>DEPARTED_HOLD:return false
	if not departures and arrived>=0 and (i==tt.stops.size()-1 and now-arrived>ARRIVED_HOLD):return false
	if not departures and departed>=0:return false
	if tt.stops[i].get("skipped",false) and now-booked>DEPARTED_HOLD:return false
	if booked-now>HORIZON:return false
	return not (t.lifecycle=="stored" and departed<0 and arrived<0)

## The road of a call: a train standing in this station shows the platform it actually used.
static func _road(st: Dictionary, t: Train, tt, i: int) -> String:
	if t.lifecycle=="active" and not t.path.is_empty() and t.path[0].edge in st.platform_tracks and tt.index==i and tt.at_stop:
		return t.path[0].edge
	return tt.stops[i].block

## The row of a call that is `_listed`; {} for one that has become overdue off the board.
static func _row(world, st: Dictionary, t: Train, tt, i: int, departures: bool, late: float, now: float) -> Dictionary:
	var booked: float=tt.planned_departure(i) if departures else tt.planned_arrival(i)
	var arrived: float=tt.actual_arrivals[i]
	var departed: float=tt.actual_departures[i]
	var skipped: bool=tt.stops[i].get("skipped",false)
	var road:=_road(st,t,tt,i)
	var expected: float
	var status: String
	if departures:
		if departed>=0:
			expected=departed;status="Departed"
		elif skipped:
			expected=booked;status="Not stopping"
		elif arrived>=0 or (i==0 and t.lifecycle=="active" and tt.index==0):
			expected=maxf(booked,tt.release_time()) if tt.index==i else booked
			status="Boarding" if expected-now<=120 else "At platform"
		else:
			expected=maxf(booked+late,now) if late>0 else booked
			status=_lateness(expected-booked)
	else:
		if arrived>=0:
			expected=arrived;status="Arrived"
		elif skipped:
			expected=booked;status="Not stopping"
		else:
			expected=maxf(booked+late,now) if late>0 else booked
			status=_lateness(expected-booked)
			if t.lifecycle=="active" and tt.index==i and not tt.at_stop and expected-now<=120:status="Approaching"
	if not departures and arrived<0 and expected<now-DEPARTED_HOLD:return {}
	var journey: Dictionary=t.journey
	var other: String
	if departures:other=str(journey.get("destination",tt.stops[-1].name))
	else:other=str(journey.get("origin",tt.stops[0].name))
	if other=="Boundary":other=tt.stops[-1 if departures else 0].name
	var calls:=[]
	var shift: float=expected-booked
	for j in range(i+1,tt.stops.size()):
		var later: Dictionary=tt.stops[j]
		if later.get("boundary","")!="":continue
		calls.append({name=later.name,booked=tt.planned_arrival(j),expected=tt.planned_arrival(j)+maxf(0,shift) if tt.actual_arrivals[j]<0 else tt.actual_arrivals[j]})
	return {id=t.id,name=t.service_name,category=str(journey.get("category","")),other=other,
		platform=platform_number(st,road),road=road,booked=booked,expected=expected,status=status,calls=calls,stop=i}

static func _lateness(seconds: float) -> String:
	var minutes:=roundi(seconds/60.0)
	if minutes<=1:return "On time"
	return "Late %d min" % minutes

## HH:MM for board display.
static func hhmm(seconds: float) -> String:
	return Clock.format_time(seconds).substr(0,5)
