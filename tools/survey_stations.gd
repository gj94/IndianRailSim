extends SceneTree
## What each station has of what the game expects of one, for every station of the railway as it
## ships: names and boards, platform roads with the length a train may have on them, where the
## platform lies on its road against where the sheds, the people and the lamps are put, signals,
## screens, footbridge, building, staff and crowd. Headless; nothing is drawn or written but --out.
##   <godot> --headless --path . --script res://tools/survey_stations.gd [-- --lines=dindigul,pollachi --pack=res://art/timetables/x.json --out=<json> --table]
## A line in the output begins with GAP for something missing or out of place. With --pack each call
## of the day is checked too: does the train fit there, has the road a platform.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const Civil := preload("res://game/station_platform_civil.gd")
const Crowd := preload("res://game/platform_crowd_plan.gd")
const Life := preload("res://game/platform_life_plan.gd")
const Nav := preload("res://game/platform_navigation.gd")
const Names := preload("res://game/station_board_names.gd")
const Screens := preload("res://game/station_board_screens.gd")
const Board := preload("res://game/station_board.gd")
const Plans := preload("res://game/station_precinct_plan.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")

var gaps: Array = []
var lamps := {}
var bare: Array = []     # calls of the pack on a road without a platform

func _initialize() -> void: call_deferred("run")

func gap(code: String, kind: String, text: String) -> void:
	gaps.append({code = code, kind = kind, text = text})
	print("GAP %-6s %-10s %s" % [code, kind, text])

func run() -> void:
	var only := []; var pack_path := ""; var out_path := ""; var table := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lines="): only = Array(a.get_slice("=", 1).split(","))
		if a.begins_with("--pack="): pack_path = a.get_slice("=", 1)
		if a.begins_with("--out="): out_path = a.get_slice("=", 1)
		if a == "--table": table = true
	Kerala.todays_railway(false)
	var w := Kerala.build(true)
	var rows := []
	var seen := {}
	var hold := Node3D.new(); root.add_child(hold)
	for group: Dictionary in preload("res://game/station_lighting.gd").new(w, hold).groups: lamps[group.code] = group.sites.size()
	for st: Dictionary in w.stations:
		var line := str(st.get("line", ""))
		for key in [str(st.name).to_lower(), str(st.code)]:
			if seen.has(key): gap(st.code, "name", "same name or code as %s: %s" % [seen[key], key])
			seen[key] = st.code
		if not only.is_empty() and line not in only: continue
		if st.get("cabin", false) or st.get("platform_tracks", []).is_empty(): continue
		rows.append(station(w, st))
	if not pack_path.is_empty(): calls(w, pack_path)
	trackside(w, only)
	var kinds := {}
	for g: Dictionary in gaps: kinds[g.kind] = int(kinds.get(g.kind, 0)) + 1
	if table:
		for r: Dictionary in rows:
			print("ROW | %s | %s | %s | %s | %s | %d | %s | %s |" % [r.code, r.name, r.local, r.hindi, " ".join(r.roads.map(func(x): return "%d%s %d m" % [x.number, x.side, x.room])), r.boards, "yes" if r.bridge else ("-" if r.faces < 2 else "NO"), "%d staff, %d waiting" % [r.staff, r.waiting]])
	print("SURVEY %d stations, %d gaps %s" % [rows.size(), gaps.size(), kinds])
	if not bare.is_empty(): print("ERROR: %d calls of the pack are on roads without a platform" % bare.size())
	if not out_path.is_empty(): FileAccess.open(out_path, FileAccess.WRITE).store_string(JSON.stringify({stations = rows, gaps = gaps}, "\t"))
	quit(0 if bare.is_empty() else 1)

func station(w: RailWorld, st: Dictionary) -> Dictionary:
	var code: String = st.code
	var open: bool = st.get("passenger_open", true)
	var local := Names.local(st); var hindi := Names.hindi(st)
	if open and local.is_empty(): gap(code, "board", "no name in the local script")
	if open and hindi.is_empty(): gap(code, "board", "no Hindi name")
	if str(st.get("display_code", code)) != code: gap(code, "board", "shown as %s" % st.display_code)
	var faces: Array = Bands.faces(st).filter(func(f): return Bands.usable(f))
	var row := {code = code, name = st.name, line = str(st.get("line", "")), local = local, hindi = hindi, faces = faces.size(), roads = [], boards = 0, screens = 0, staff = 0, waiting = 0, bridge = false}
	var crowd := Crowd.plan(w.graph, st)
	var numbers := {}
	var served := {1: false, -1: false}
	for road: String in st.platform_tracks:
		var detail: Dictionary = st.platform_details[road]
		if float(detail.platform_width) <= 0.0: continue
		var number := Board.platform_number(st, road)
		if numbers.has(number): gap(code, "number", "roads %s and %s are both platform %d" % [numbers[number], road, number])
		numbers[number] = road
		var span := Berth.platform_span(w, road); var room := Berth.capacity(w, road)
		var middle: float = preload("res://game/station_furniture.gd").middle_of(w.graph.edges[road])
		row.roads.append({road = road, number = number, side = "L" if float(detail.platform_side) < 0 else "R", room = roundi(room), span = [roundi(span.x), roundi(span.y)], middle = roundi(middle), lane = detail.lane})
		if room < 200.0: gap(code, "length", "%s takes %.0f m" % [road, room])
		for d in [1, -1]:
			if not w.graph.allows(road, d): continue
			served[d] = true
			if w._signals_on.get(w._key(road, d), []).is_empty() and not st.get("through_halt", false) and not st.get("halt", false): gap(code, "signal", "%s has no starter towards %+d" % [road, d])
		var drawn := Bands.face(st, road)
		if not Bands.usable(drawn): gap(code, "face", "%s: the drawn platform is %.1f m wide" % [road, float(drawn.get("platform_width", 0.0))]); continue
		# Everything on the platform stands on the platform.
		var off := {}
		for s in Civil.shed_columns(w.graph, st, drawn):
			if s < span.x or s > span.y: off["shed columns"] = int(off.get("shed columns", 0)) + 1
		for item: Dictionary in crowd.get(road, []):
			row.waiting += 1
			if item.s < span.x or item.s > span.y: off["people"] = int(off.get("people", 0)) + 1
		var nav = Nav.new(w, road)
		if nav.edge.is_empty(): gap(code, "walk", road + " cannot be walked")
		if not off.is_empty(): gap(code, "off", "%s: platform %.0f-%.0f m of a road with its middle at %.0f; beyond its ends: %s" % [road, span.x, span.y, middle, off])
	for d in [1, -1]:
		if open and not served[d]: gap(code, "face", "no platform for trains running %+d" % d)
	if not open: return row
	var boards: Array = preload("res://game/geographic_railway_chunk.gd").nameboards(w, st)
	row.boards = boards.size(); row.screens = Screens.sites(w.graph, st, Vector3.ZERO).size()
	if boards.is_empty(): gap(code, "board", "no yellow name board fits")
	if row.screens == 0: gap(code, "screen", "no train information screen")
	var bridge := Civil.bridge_plan(w.graph, st)
	row.bridge = not bridge.is_empty()
	if Civil.has_bridge(st) and bridge.is_empty(): gap(code, "bridge", "wants a footbridge and has no place for it")
	var plans: Array = Plans.plans(w, st)
	if plans.is_empty(): gap(code, "building", "no station building")
	var life := Life.plan(w, st, Vector3.ZERO)
	row.staff = life.actors.size()
	if life.actors.is_empty() and not st.get("through_halt", false): gap(code, "staff", "nobody works here")
	row.lamps = int(lamps.get(code, 0))
	if row.lamps == 0: gap(code, "lamp", "no lamp on its platforms")
	return row

## By line (that of the nearest station): its speed boards, and its level crossings with a gate.
func trackside(w: RailWorld, only: Array) -> void:
	var lines := {}
	var of := func(at: Vector2) -> String:
		var near := INF; var name := ""
		for st: Dictionary in w.stations:
			var d := at.distance_squared_to(Vector2(st.origin.x, st.origin.z))
			if d < near: near = d; name = str(st.get("line", ""))
		if not lines.has(name): lines[name] = {boards = 0, limits = {}, gates = 0}
		return name
	for board: Dictionary in preload("res://game/track_speed_board_view.gd").posted(w).values():
		var p := w.graph.position(board.edge, board.s)
		var line: Dictionary = lines[of.call(Vector2(p.x, p.z))]
		line.boards += 1
		if board.kind == "speed": line.limits[roundi(float(board.limit) * 3.6)] = true
	for site: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/terrain/level_crossings.json")).crossings:
		lines[of.call(Vector2(site.point[0], site.point[2]))].gates += 1
	for name: String in lines:
		if not only.is_empty() and name not in only: continue
		var limits: Array = lines[name].limits.keys(); limits.sort()
		print("LINE %-18s %d speed boards %s, %d level crossings" % [name if name else "main", lines[name].boards, limits, lines[name].gates])

## Does every train of a day fit at each of its calls?
func calls(w: RailWorld, path: String) -> void:
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var lengths := {}
	var checked := 0; var tight := {}
	for s: Dictionary in pack.services:
		var key := "%s/%s" % [s.stock, s.rake]
		if not lengths.has(key):
			var t := Train.new("X", 1); Stock.configure(t, s.stock, s.rake); lengths[key] = t.length
		for stop: Dictionary in s.stops:
			if stop.get("boundary", "") != "": continue
			checked += 1
			var station := preload("res://sim/line_frames.gd").platform_station(w, stop.block)
			if station.is_empty() or float(station.platform_details.get(stop.block, {}).get("platform_width", 0.0)) <= 0.0:
				bare.append("%s calls at %s on %s" % [s.id, stop.name, stop.block]); gap(str(stop.block).get_slice("_", 0), "ERROR", bare[-1] + ", which has no platform"); continue
			var room := Berth.capacity(w, stop.block)
			if room < lengths[key]: gap(str(stop.block).get_slice("_", 0), "fit", "%s (%s, %.0f m) calls on %s, which takes %.0f m" % [s.id, key, lengths[key], stop.block, room])
	for key in lengths: print("LENGTH %-22s %.1f m" % [key, lengths[key]])
	print("CALLS %d checked" % checked)
