extends RefCounted
## A block is asked what it is, not read by its name. PLI_PGT_D0, the line from Parli to Palakkad, begins like a
## road of Parli (PLI_P1); CLT_PORTAL_D, where a train leaves the map beyond Kozhikode, like one of Kozhikode.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Frames := preload("res://sim/line_frames.gd")
const Policy := preload("res://sim/priority_dispatch.gd")
static var _map: RailWorld

static func _railway() -> RailWorld:
	if _map == null:
		Kerala.todays_railway(false)
		_map = Kerala.build(true)
		Kerala.todays_railway()
	return _map

## [block, station]: the line blocks that begin like a road of a station.
static func _alike(w: RailWorld) -> Array:
	var found := []
	for id: String in w.graph.edges:
		if "_P" in id and Frames.platform_station(w, id).is_empty() and not Frames.by_code(w, id.get_slice("_P", 0)).is_empty(): found.append([id, id.get_slice("_P", 0)])
	return found

func test_a_line_block_is_no_road_of_the_station_behind():
	var w := _railway()
	if _alike(w).is_empty(): return "no block of this map begins so: the test shows nothing"
	for id: String in w.graph.edges:
		if Policy.station(w, id).get("code", "") != Frames.platform_station(w, id).get("code", ""): return "%s is taken for a road of %s" % [id, Policy.station(w, id).get("code", "nothing")]
	return true

func test_an_overtake_is_not_held_for_a_train_on_the_line_beyond():
	var w := _railway()
	var predictive = w.dispatcher().predictive
	for row: Array in _alike(w):
		var st := Frames.by_code(w, row[1])
		var fast := Train.new("FAST", 200.0); fast.id = "FAST"
		w.trains.FAST = fast
		var hold := {kind = "overtake", station = st.code, other = "FAST", chainage = st.s}
		var plan := {other = "FAST", station = "ELSEWHERE", chainage = st.s + 20000.0, direction = 1}
		var told := {}
		for edge: String in [row[0], st.platform_tracks[0]]:
			fast.path = [{edge = edge, dir = 1}]
			told[edge] = predictive.can_defer_plan(w, hold, plan)
		w.trains.erase("FAST")
		if told[st.platform_tracks[0]]: return "a train at %s does not count as there: rework this test" % st.code
		if not told[row[0]]: return "a train on %s counts as standing at %s" % row
	return true

## A train that leaves the map beyond a station does not end there.
func test_a_way_out_of_the_map_is_no_call():
	var w := _railway()
	var seen := 0
	for id: String in w.graph.edges:
		if "_PORTAL" not in id: continue
		var st := Frames.by_code(w, id.get_slice("_P", 0))
		if st.is_empty(): continue
		seen += 1
		var t := Train.new("FAST", 200.0); t.timetable = preload("res://sim/timetable.gd").new()
		t.timetable.stops = [{block = id, direction = 1, s = 10.0, dwell_minutes = 5.0, boundary = true}]
		t.timetable.at_stop = false
		t.path = [{edge = st.platform_tracks[0], dir = 1}]
		if Policy.dwell_left(w, t, st) > 0.0: return "it is said to call at %s" % st.code
		if preload("res://disruptions/platforms.gd")._call(t, st.code) != {}: return "it is offered another platform at %s" % st.code
	return true if seen > 0 else "no way out of this map: the test shows nothing"

## No rule reads a stop's station off its block again.
func test_no_rule_reads_the_name():
	var bad := []
	var by_name := RegEx.create_from_string("block\\)?\\.get_slice\\(\"_P\", ?0\\)|begins_with\\([^)]*\\+ ?\"_P\"")
	for folder: String in ["res://sim", "res://disruptions", "res://disruptions/kinds"]:
		for name: String in DirAccess.get_files_at(folder):
			if name.get_extension() != "gd" or name == "line_frames.gd": continue
			var lines := FileAccess.get_file_as_string(folder.path_join(name)).split("\n")
			for i in lines.size():
				var line := lines[i].get_slice("#", 0)
				if by_name.search(line) != null: bad.append("%s %d" % [name, i + 1])
	return true if bad.is_empty() else "ask LineFrames.call_code or platform_station: " + ", ".join(bad)
