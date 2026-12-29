extends RefCounted
## No level crossing on a railway bridge (docs/road-shifts.md): its road runs below, or its gate stands beyond the
## abutment (tools/maps/gates_at_bridges.py, game/crossing_banks.gd works(), game/subway_works.gd).
const Banks := preload("res://game/crossing_banks.gd")
const Works := preload("res://game/subway_works.gd")
const Gates := preload("res://game/level_crossing_view.gd")

# (the tests run on the railway without its mapped loops, which has none of them)
func _works() -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string(Banks.WORKS))
func _gates() -> Array: return JSON.parse_string(FileAccess.get_file_as_string(Gates.PATH)).crossings
func _bridges() -> Array: return JSON.parse_string(FileAccess.get_file_as_string("res://assets/open_trackside/works/rail_bridges.json")).bridges.filter(func(b: Dictionary) -> bool: return b.has("bed"))

func test_no_level_crossing_stands_on_a_railway_bridge():
	var bad := []; var gates := _gates()
	for b: Dictionary in _bridges():
		var line: Array = b.bed.line; var a := Vector2(line[0][0], line[0][2]); var z := Vector2(line[-1][0], line[-1][2]); var u := (z - a).normalized(); var long := a.distance_to(z)
		for g: Dictionary in gates:
			var v := Vector2(g.point[0], g.point[2]) - a
			if v.length() > long + 60.0: continue
			var s := v.dot(u); var o := v.dot(Vector2(-u.y, u.x))
			if o < -float(b.bed.wide[0]) - 4.0 or o > float(b.bed.wide[1]) + 4.0: continue
			if s > -float(g.width) * .5 and s < long + float(g.width) * .5: bad.append(g.id)
	return true if bad.is_empty() else "level crossings on a deck: %s" % [bad]

func test_a_sunk_road_has_its_headroom_and_an_even_ramp():
	var works := _works()
	if works.get("under", []).size() < 10: return "the sunk roads are gone: %d" % works.get("under", []).size()
	for u: Dictionary in works.under:
		var at := Vector2(u.point[0], u.point[2]); var least := INF
		for row: Dictionary in works.dug.filter(func(r: Dictionary) -> bool: return r.id == u.id and r.kind == "road"):
			for i in range(1, row.cut.size()):
				var a := Vector2(row.cut[i - 1][0], row.cut[i - 1][1]); var b := Vector2(row.cut[i][0], row.cut[i][1])
				if row.way == u.way and a.distance_to(at) < 4.0: least = minf(least, float(u.point[1]) - float(row.cut[i - 1][2]))
				if a.distance_to(at) < 60.0 and a.distance_to(b) > 1.0 and absf(float(row.cut[i][2]) - float(row.cut[i - 1][2])) > a.distance_to(b) * .5: return "%s: a step of %.1f m in the ramp" % [u.id, absf(float(row.cut[i][2]) - float(row.cut[i - 1][2]))]
		if least < float(u.clear) + .95: return "%s lies %.1f m under the rails" % [u.id, least]
	return true

func test_the_stream_beside_a_sunk_road_lies_lower_than_the_road():
	var works := _works()
	for row: Dictionary in works.dug:
		if row.kind != "stream": continue
		for road: Dictionary in works.dug:
			if road.id != row.id or road.kind != "road": continue
			for p: Array in road.cut:
				for q: Array in row.cut:
					if Vector2(p[0], p[1]).distance_to(Vector2(q[0], q[1])) < 6.0 and float(q[2]) > float(p[2]) + .3: return "%s: the stream lies %.1f m over the road at %.0f,%.0f" % [row.id, float(q[2]) - float(p[2]), p[0], p[1]]
	return true

func _row() -> Dictionary:
	var cut := []
	for i in 21: cut.append([i * 3.0 - 30.0, 0.0, -4.6 + maxf(0.0, absf(i * 3.0 - 30.0) - 6.0) / 11.0])
	return {id = "t", way = "w", kind = "road", half = 3.4, side = 3.0, cut = cut}

func test_a_sunk_road_is_dug_with_steep_sides_and_only_there():
	var bins := {}; Banks._dig(bins, [_row()]); var banks: Array = bins[Vector2i(0, 0)]
	if absf(Banks.raise(banks, 1.0, 3.0, 0.0) + 4.6) > .01: return "the road is not level across its width"
	if Banks.raise(banks, 1.0, 5.5, 0.0) < -.01: return "the land is dug far beside the road"
	if Banks.raise(banks, 1.0, 1.0, -9.0) != -9.0: return "a sunk road filled a hollow"
	return true

func test_walls_hold_the_land_and_a_parapet_keeps_off_the_stream():
	var row := _row(); var ground := func(_x: float, z: float) -> float: return 0.0 if z < 0.0 else -8.0
	var stream := {id = "t", way = "s", kind = "stream", half = 1.8, side = 1.0, cut = [[-40.0, 8.0, -6.0], [40.0, 8.0, -6.0]]}
	var walls := Works.walls(row, {under = [], dug = [row, stream]}, ground)
	var high := walls.filter(func(w: Dictionary) -> bool: return not w.low); var low := walls.filter(func(w: Dictionary) -> bool: return w.low)
	if high.is_empty() or low.is_empty(): return "walls %d, parapets %d" % [high.size(), low.size()]
	for w: Dictionary in high:
		if w.a.z > 0.0 or absf(w.a.y - .2) > .01: return "a wall in the wrong place or not up to the land: %s" % w.a
		if w.out.y < .9: return "the wall's face does not look at the road"
	for w: Dictionary in low:
		if w.a.z < 0.0: return "a parapet away from the stream"
	return true

## The railway without its mapped loops has other gates and no sunk roads. Whichever was asked for first, each has its own.
func test_each_railway_has_its_own_gates_and_sunk_roads():
	const Kerala := preload("res://sim/layouts/kerala_coast.gd"); const Sites := preload("res://game/geographic_level_crossings.gd")
	var had := Kerala.mapped_loops; var seen := []
	for turn: bool in [true, false, true, false]:
		Kerala.mapped_loops = turn
		var dug := 0; var gates := 0
		for own: Array in Banks.bins().values():
			for bank: Dictionary in own:
				if bank.has("row") and bank.row.has("cut"): dug += 1
		for cell: Array in Sites.site_cells().values(): gates += cell.size()
		seen.append([Banks.works().get("under", []).size(), dug, Works.tiles().size(), gates])
	Kerala.mapped_loops = had
	if seen[0] != seen[2] or seen[1] != seen[3]: return "they depend on what was read before: %s" % [seen]
	if mini(seen[0][0], mini(seen[0][1], seen[0][2])) == 0 or seen[1][0] + seen[1][1] + seen[1][2] > 0: return "the sunk roads: %s" % [seen]
	return true if seen[0][3] != seen[1][3] else "the same gates for both: %s" % [seen]
