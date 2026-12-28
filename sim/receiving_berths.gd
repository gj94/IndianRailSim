extends RefCounted
const Reversal := preload("res://sim/reversal.gd")
const Frames := preload("res://sim/line_frames.gd")
## Shared compatibility rule for admission and crossing/overtake predictions.
## A platform must fit this service and permit its following booked call.
## `arrive`: the direction on the station's roads when it differs from the one
## on `edge` (a line that joins with the sense reversed); 0 for the same.
static func roads(w,t: Train,st: Dictionary,edge: String,direction: int,free: Array,arrive: int=0, through: bool=false) -> Array:
	var on_road: int=direction if arrive==0 else arrive
	# Several lines only: with no arrival direction given, the one the track itself
	# gives (a line joining with the sense reversed; callers that pass the edge's own
	# direction found no road at Shoranur for trains off the Nilambur branch, and so
	# held them outside for ever, 5 December 2026).
	var net_frames: Array=w.scenery.get("frames",[])
	if arrive==0 and not net_frames.is_empty() and net_frames[0].has("net"):on_road=arrival_direction(w,st,edge,direction)
	var call:={}
	var final_call:=false
	var following:={}
	if t.timetable!=null:
		for i in range(t.timetable.index+(1 if t.timetable.at_stop else 0),t.timetable.stops.size()):
			var stop: Dictionary=t.timetable.stops[i]
			if Frames.call_code(stop)==st.code:
				call=stop;final_call=i==t.timetable.stops.size()-1
				if not final_call:following=t.timetable.stops[i+1]
				break
		# Non-stop services still need a way out toward their next booked call.
		# Counting an enterable but wrong-direction road as spare capacity can
		# admit a follower into a single line with no usable receiving berth.
		if call.is_empty():
			following=t.timetable.stop_ahead()
			# Several lines only: a call before this station, at a halt inside the single
			# section the train is about to run through (a Nilambur train calling at
			# Vallapuzha but not at Angadippuram), is behind it at this station; the way
			# out must lead on to its first call beyond.
			var frames: Array=w.scenery.get("frames",[])
			# (A map without frames as well: "reached" from beyond a call behind only means round.)
			if (frames.is_empty() or frames[0].has("net")) and not following.is_empty():
				following=_first_call_beyond(w,t,st,edge,direction,on_road)
	var result:=[]
	for road: String in free:
		if not w.graph.allows(road,on_road):continue
		if not call.is_empty() and st.get("platform_details",{}).get(road,{}).get("platform_width",1)<=0:continue
		if final_call and road!=call.block and not (w.scenery.get("geographic",false) and st.get("platform_details",{}).get(call.block,{}).get("platform_width",0)>0):continue
		if final_call and not preload("res://sim/depot_workings.gd").terminal_road_compatible(w,st,road,on_road,[{edge=edge}] if st.has("fan_leads") else []):continue
		if preload("res://sim/berth_clearance.gd").capacity(w,road,not call.is_empty())<t.length:
			# A cabin's running road (no call there): the room towards its own signal.
			if not (call.is_empty() and st.get("cabin",false) and preload("res://sim/berth_clearance.gd").room_toward(w,road,on_road)>=t.length):
				# Rule short_main: an overtaker that runs through on its own line (`through`).
				if not (through and call.is_empty() and preload("res://sim/berth_clearance.gd").passes(w,st,road,on_road,t.length)):continue
		var goal:={block=road,direction=on_road,s=preload("res://sim/berth_clearance.gd").marker(w,t,road,on_road,not call.is_empty())}
		if not w._reaches(edge,direction,w.graph.entry_s(edge,direction),goal):continue
		# A reversing call: the following call the other way (sim/reversal.gd).
		if not following.is_empty() and Reversal.is_reversal(call):
			if not Reversal.serves(w,t,road,on_road,following):continue
		elif not following.is_empty() and not w._leads(t,road,on_road,w.graph.entry_s(road,on_road),following):continue
		result.append(road)
	return result if w.disruptions==null else w.disruptions.reachable(t,result,on_road)

## The direction on st's roads of a movement reaching them from `edge` running
## `direction`: `direction` unless only the other way is reachable. Topology only,
## kept per station, edge and direction.
static var _arrivals := {}
static func arrival_direction(w,st: Dictionary,edge: String,direction: int) -> int:
	var key: String="%s|%s|%d|%d" % [st.code,edge,direction,w.graph.edges.size()]
	var known=_arrivals.get(key)
	if known!=null:return known
	var result: int=direction
	if not edge in st.platform_tracks:
		var entry: float=w.graph.entry_s(edge,direction)
		var same:=false;var other:=false
		for road: String in st.platform_tracks:
			for d in [direction,-direction]:
				if not w.graph.allows(road,d):continue
				if w._reaches(edge,direction,entry,{block=road,direction=d,s=w.graph.edges[road].length*.5}):
					if d==direction:same=true
					else:other=true
		if other and not same:result=-direction
	if _arrivals.size()>4096:_arrivals.clear()
	_arrivals[key]=result
	return result

## The train's first remaining call that lies beyond station st, seen from `edge`
## running `direction`: calls nearer than st's nearest road are passed over.
static func _first_call_beyond(w,t: Train,st: Dictionary,edge: String,direction: int,on_road: int) -> Dictionary:
	var tt=t.timetable
	var entry: float=w.graph.entry_s(edge,direction)
	var to_station:=INF
	for road: String in st.platform_tracks:
		if not w.graph.allows(road,on_road):continue
		to_station=minf(to_station,w._stop_distance(edge,direction,entry,{block=road,direction=on_road,s=w.graph.edges[road].length*.5},[]))
	var first: Dictionary=tt.stop_ahead()
	if is_inf(to_station):return first
	for i in range(tt.index+(1 if tt.at_stop else 0),tt.stops.size()):
		var stop: Dictionary=tt.stops[i]
		var d: float=w._stop_distance(edge,direction,entry,stop,[])
		if is_finite(d) and d<to_station:continue
		return stop
	return first
