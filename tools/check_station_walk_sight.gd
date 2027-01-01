extends SceneTree
## Do the halts' footbridges and foot crossings hide a signal, or stand in a road bridge or a
## mapped building (docs/walking.md, docs/signal-siting.md)? Headless, under a minute:
##   <godot> --headless --path . --script res://tools/check_station_walk_sight.gd [-- --stations=TVP,VLY]
## (--all: the older stations' bridges too)
## How it looks: game/station_walk_sight.gd. Reports the longest stretch hidden (a post gives a
## metre or two, which any footbridge does), and the nearest hidden place: from there on the
## signal is seen all the way.
const Walk := preload("res://game/station_walk.gd")
const Links := preload("res://game/station_walk_links.gd")
const Sight := preload("res://game/station_walk_sight.gd")

func _initialize() -> void:
	var only := PackedStringArray(); var all := false
	for a in OS.get_cmdline_user_args():
		if a == "--all": all = true
		if a.begins_with("--stations="): only = a.trim_prefix("--stations=").split(",")
	var Kerala := preload("res://sim/layouts/kerala_coast.gd")
	Kerala.todays_railway(false)
	var w = Kerala.build(true)
	var geo = preload("res://game/geographic_data.gd").new(w.scenery.route)
	geo.install_railway(w)
	preload("res://game/station_calls.gd").know(w)
	geo.station_sites = preload("res://game/station_building_places.gd").build(w, geo)
	var ohe = preload("res://game/geographic_ohe_layout.gd").new(w)
	var sight := Sight.new(w)
	var bad := 0; var count := 0
	for st: Dictionary in w.stations:
		var code := String(st.get("code", ""))
		if not (Links.halts().has(code) or all) or not (only.is_empty() or code in only): continue
		if st.get("platform_tracks", []).size() < 2: continue
		count += 1
		var net = Walk.build(w, st, geo)
		sight.walls = []
		var middle := Vector3.ZERO; var kind := Links.kind(st)
		if kind == "bridge":
			if net.stair_line.is_empty(): print("SIGHT ", code, ": no bridge was made"); bad += 1; continue
			sight.bridge(st, net.origin)
			middle = net.stair_line.stairs[0].at
		else:
			if net.links.is_empty(): print("SIGHT ", code, ": no crossing was made"); bad += 1; continue
			for link: Dictionary in net.links:
				var post: Vector3 = link.p + link.out * (float(link.reach) + .35) + link.f * .9
				var y: float = link.p.y
				sight.wall(post - link.out * .8, post + link.out * .8, y + 2.0, y + 3.0)
				sight.wall(post - link.out * .04, post + link.out * .04, y, y + 3.0)
			for lamp: Array in preload("res://game/station_walk_crossing.gd").lamps(w, st, net.origin):
				var across: Vector3 = lamp[1].cross(Vector3.UP)
				sight.wall(lamp[0] - across * .08, lamp[0] + across * .08, lamp[0].y, lamp[0].y + 6.3)
				sight.wall(lamp[0] - across * 1.1, lamp[0] + across * 1.1, lamp[0].y + 6.1, lamp[0].y + 6.35)
			middle = net.links[0].p
		var worst := {}; var signals := []; var hidden_ones := []; var looks: int = sight.looks
		var found: Dictionary = sight.hidden(net.origin, middle, signals)
		for sid: String in found:
			var x: Dictionary = found[sid]
			if x.run > float(worst.get("run", 0.0)): worst = x.merged({sid = sid})
			if x.run > 8.0: hidden_ones.append("%s %.0f m, clear from %.0f m%s" % [sid, x.run, x.clear, ", %.0f m of it in the last 300" % x.near if x.near > 0 else ""])
		var text := "none of %d signals hidden in %d looks" % [signals[0], sight.looks - looks] if worst.is_empty() else "%s hidden for %.0f m at most, %.0f m before it; clear from %.0f m" % [worst.sid, worst.run, worst.at, worst.clear]
		if float(worst.get("run", 0.0)) > 8.0: bad += 1; text += "  <-- LOOK: " + ", ".join(hidden_ones)
		var walls: Array = sight.walls
		# Road decks and mapped buildings over or in its area.
		var hits := {}
		var area := Rect2(Vector2(middle.x + net.origin.x, middle.z + net.origin.z), Vector2.ZERO)
		for w1: Array in walls: area = area.expand(Vector2(w1[0].x + net.origin.x, w1[0].y + net.origin.z)).expand(Vector2(w1[1].x + net.origin.x, w1[1].y + net.origin.z))
		for tile in ohe.decks.values():
			for deck: Array in tile:
				if _crosses(area.grow(5.0), deck[0], deck[1]): hits["a road bridge"] = true
		for x in range(floori(area.position.x / 512.0) - 1, floori(area.end.x / 512.0) + 2):
			for z in range(floori(area.position.y / 512.0) - 1, floori(area.end.y / 512.0) + 2):
				for feature: Dictionary in geo.tile(Vector2i(x, z)).get("features", []):
					if feature.get("kind", "") != "building" or feature.get("tags", {}).get("building", "") in ["train_station", "station"]: continue
					var corner := Vector2(x, z) * 512.0
					for poly: Array in (feature.geometry.coordinates if feature.geometry.type == "MultiPolygon" else [feature.geometry.coordinates]):
						if poly.is_empty(): continue
						var ring := PackedVector2Array()
						for p in poly[0]: ring.append(Vector2(p[0], p[1]))
						if feature.id in Links.BUILDINGS_IN_THE_WAY: continue
						# (Those on a station's own ground are not drawn.)
						if preload("res://game/coastal_station_sites.gd").intersect(geo.station_sites, ring, Vector3(corner.x, 0, corner.y)): continue
						# (Godot's own test now and then says yes far outside: its outline first.)
						var around := Rect2(ring[0], Vector2.ZERO)
						for p in ring: around = around.expand(p)
						for w1: Array in walls:
							var a: Vector2 = w1[0] + Vector2(net.origin.x, net.origin.z)
							if around.has_point(a - corner) and Geometry2D.is_point_in_polygon(a - corner, ring): hits["a mapped building, %s, at %.0f, %.0f" % [feature.id, a.x, a.y]] = true; break
		if not hits.is_empty(): bad += 1; text += "; stands in " + ", ".join(hits.keys())
		print("SIGHT %s (%s, %s): %s" % [code, st.get("name", ""), kind, text])
	print("SIGHT %d halts, %d to look at" % [count, bad])
	quit(1 if bad > 0 else 0)

func _crosses(area: Rect2, a: Vector2, b: Vector2) -> bool:
	if area.has_point(a) or area.has_point(b): return true
	var c := [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, c[i], c[(i + 1) % 4]) != null: return true
	return false
