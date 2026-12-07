extends RefCounted
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

func _connects(w: RailWorld,other: Dictionary,road: String,d: int,before: bool) -> bool:
	for o in other.platform_tracks:
		if not w.graph.allows(o,d):continue
		var a: String=o if before else road
		var b: String=road if before else o
		if is_finite(w._stop_distance(a,d,w.graph.edges[a].length*.5,{block=b,direction=d,s=w.graph.edges[b].length*.5},[])):return true
	return false

func test_every_passenger_road_serves_both_lines():
	var w:=Kerala.build()
	for i in w.stations.size():
		var st: Dictionary=w.stations[i]
		if st.through_halt:continue
		for road: String in st.platform_tracks:
			if st.platform_details[road].get("platform_width",0)<=0:continue
			for d in [1,-1]:
				var before: Dictionary=preload("res://sim/line_frames.gd").neighbour(w,st,-d)
				var after: Dictionary=preload("res://sim/line_frames.gd").neighbour(w,st,d)
				if not before.is_empty() and not _connects(w,before,road,d,true):return "%s not reachable in direction %d" % [road,d]
				if not after.is_empty() and not _connects(w,after,road,d,false):return "%s cannot leave in direction %d" % [road,d]
	return true

func test_crossovers_have_straight_normal_legs_and_no_diamond():
	var w:=Kerala.build()
	var diagonals:=0
	for id in w.graph.edges:
		if not "_XOVER_" in id:continue
		diagonals+=1
		var e: Dictionary=w.graph.edges[id]
		for node in [e.a,e.b]:
			var sw: Dictionary=w.graph.switches.get(node,{})
			if sw.is_empty() or sw.reverse!=id:return "Diagonal %s is not the reverse leg at %s" % [id,node]
			for leg in [sw.trunk,sw.normal]:
				if "_XOVER_" in leg:return "Straight leg at %s is a diagonal" % node
	return diagonals>=60

func test_opposite_side_road_is_a_costlier_loop_choice():
	return preload("res://sim/priority_dispatch.gd").OTHER_SIDE_COST>20.0

func test_every_single_line_station_can_cross_trains():
	# R62: halts on the single lines became two-road crossing stations; stations
	# that already had two or more roads keep their mapped layout.
	var w: RailWorld=preload("res://sim/layouts/kerala_coast.gd").build()
	var mapped: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://data/routes/kerala_coast/operations.json"))
	var sections: Array=w.scenery.route.sections
	for i in w.stations.size():
		var st: Dictionary=w.stations[i]
		var single: bool=(i>0 and sections[i-1].tracks==1) or (i<sections.size() and sections[i].tracks==1)
		if not single:continue
		var record: Dictionary=mapped.stations.filter(func(m):return m.code==st.code)[0] if not st.get("north",false) and not st.has("line") else {}
		if record.is_empty():continue
		var was_halt: bool=record.through
		var faces: Array=st.platform_tracks.filter(func(r):return st.platform_details[r].get("platform_width",0)>0)
		if st.through_halt or st.platform_tracks.size()<2 or faces.is_empty():return st.code+" cannot cross trains"
		if was_halt and (st.platform_tracks.size()!=2 or faces.size()!=2):return st.code+" should be a two-platform crossing station"
		if not was_halt and st.platform_tracks.size()!=record.roads.size():return st.code+" gained a road it did not have"
	return true
