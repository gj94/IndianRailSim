extends SceneTree
## Where another track lies under what would be an outer platform's floor (a road of another line, or a ladder, that
## station_platform_bands.gd does not know of, since it asks the station's own roads only): the floor ends at that track's
## coping there. Writes game/platform_cut_table_chennai.gd for the stations of the railway into Chennai:
##   TRAIN_GAME_CHENNAI_LINE=1 godot --headless --path . --script res://tools/bake_platform_cuts.gd
## Run it before bake_platform_backs.gd -- --chennai. With `-- --list` it only prints, for every station of the map.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const Civil := preload("res://game/station_platform_civil.gd")
const OUT := "res://game/platform_cut_table_chennai.gd"
const STEP := 4.0
const LEAST := .1   # metres over the coping, before it counts
var _cells := {}

func _init() -> void:
	Kerala.todays_railway(false)
	var w: RailWorld = Kerala.build(true)
	var only_list := "--list" in OS.get_cmdline_user_args()
	for e: String in w.graph.edges:
		var pts: PackedVector3Array = w.graph.edges[e].points
		for i in range(1, pts.size()):
			var a := Vector2i(floori(minf(pts[i - 1].x, pts[i].x) / 64) , floori(minf(pts[i - 1].z, pts[i].z) / 64))
			var b := Vector2i(floori(maxf(pts[i - 1].x, pts[i].x) / 64), floori(maxf(pts[i - 1].z, pts[i].z) / 64))
			for x in range(a.x, b.x + 1):
				for z in range(a.y, b.y + 1):
					var k := Vector2i(x, z)
					if not _cells.has(k): _cells[k] = []
					_cells[k].append([e, i])
	var Slots = load("res://tools/maps/chennai_crossings.gd"); var slots: Dictionary = Slots.slots()
	var rows := []
	Bands.uncut = true
	for st: Dictionary in w.stations:
		if not only_list and (st.platform_tracks.is_empty() or not slots.has(Slots.slot_of(w.graph.edges[st.platform_tracks[0]].chainage_start))): continue
		for face: Dictionary in Bands.faces(st):
			if face.island or face.platform_width <= 0.0: continue
			var line := cut(w.graph, face, preload("res://sim/berth_clearance.gd").platform_span(w, face.edge))
			if line.is_empty(): continue
			var widest := 0.0; var least := INF; var short := 0
			for at: Array in line: widest = maxf(widest, at[1]); least = minf(least, at[1]); short += int(at[1] < face.platform_width - LEAST)
			print("CUT %s %s side %d: %.2f m wide, room from %.2f to %.2f, short for %d m; line %s" % [st.code, face.edge, face.platform_side, face.platform_width, least, widest, short * int(STEP), st.get("line", "")])
			print("  ", line.map(func(at): return "%.0f:%.1f" % at))
			rows.append(["%s|%d" % [face.edge, face.platform_side], widest, line])
	if only_list: quit(); return
	var text := "extends RefCounted\n## Outer platforms of the railway into Chennai with another track under a part of their usual width: made by\n## tools/bake_platform_cuts.gd, not by hand. \"road|side\": [the widest it is, [[metres along the road, width there], ...]].\nconst CUTS := {\n"
	rows.sort_custom(func(a, b): return a[0] < b[0])
	for row: Array in rows:
		text += "\t\"%s\": [%.2f, [%s]],\n" % [row[0], row[1], ", ".join(slim(row[2]).map(func(at): return "[%.1f, %.2f]" % at))]
	var file := FileAccess.open(OUT, FileAccess.WRITE)
	file.store_string(text + "}\n"); file.close()
	print("CUTS written ", rows.size())
	quit()

## [[s, width], ...] every STEP metres, or [] where nothing is in the way.
func cut(graph, face: Dictionary, span: Vector2) -> Array:
	var out := []; var any := false
	var s := span.x
	while true:
		var p: Vector3 = graph.position(face.edge, s)
		var away: Vector3 = graph.tangent(face.edge, s, 1).cross(Vector3.UP) * float(face.platform_side)
		var dir := Vector2(away.x, away.z).normalized(); var a := Vector2(p.x, p.z)
		var far: float = Civil.EDGE * 2.0 + float(face.platform_width)
		var room: float = far
		for t: float in [0.0, far]:
			var c := a + dir * t
			for seg: Array in _cells.get(Vector2i(floori(c.x / 64), floori(c.y / 64)), []):
				if seg[0] == face.edge: continue
				var pts: PackedVector3Array = graph.edges[seg[0]].points
				if absf(pts[seg[1]].y - p.y) > 3.0: continue # (over or under it)
				var hit = Geometry2D.segment_intersects_segment(a + dir, a + dir * far, Vector2(pts[seg[1] - 1].x, pts[seg[1] - 1].z), Vector2(pts[seg[1]].x, pts[seg[1]].z))
				if hit != null: room = minf(room, a.distance_to(hit))
		out.append([s, clampf(room - Civil.EDGE * 2.0, 0.0, float(face.platform_width))])
		if room - Civil.EDGE * 2.0 < float(face.platform_width) - LEAST: any = true
		if s >= span.y: break
		s = minf(s + STEP, span.y)
	return out if any else []

## The same line with the points left out that lie on it to 3 cm.
func slim(line: Array) -> Array:
	var out := [line[0]]; var from := 0
	for i in range(2, line.size()):
		for k in range(from + 1, i):
			var on := lerpf(line[from][1], line[i][1], (line[k][0] - line[from][0]) / (line[i][0] - line[from][0]))
			if absf(on - line[k][1]) > .03: out.append(line[i - 1]); from = i - 1; break
	out.append(line[-1])
	return out
