extends SceneTree
## After the platforms of a station have moved to other roads (the map mended), a pack may book
## calls on roads that have none any more. Moves each such call to a road of the same station with a
## platform: one the train fits on and can reach from the call before and leave for the call after,
## with no other train of the pack there about then. Times are left as they are. A stopgap for a
## finished pack; a day still being planned is better planned again.
##   <godot> --headless --path . --script res://tools/move_calls_to_platforms.gd -- --pack=res://art/timetables/x.json [--out=res://y.json]
const Pack := preload("res://sim/service_pack.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const CLEAR := 4.0     # minutes

func _initialize() -> void:
	var path := ""; var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack="): path = a.get_slice("=", 1)
		if a.begins_with("--out="): out = a.get_slice("=", 1)
	if path.is_empty(): printerr("--pack= is needed"); quit(1); return
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false)
	var pack: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var w := Pack.blank("kerala_coast", bool(pack.get("boundary_network", false)))
	var stations := {}
	for st: Dictionary in w.stations:
		for road: String in st.get("platform_tracks", []): stations[road] = st
	var bare := func(road: String) -> bool: return stations.has(road) and float(stations[road].platform_details[road].platform_width) <= 0.0
	# Who stands where, by road: [from, to] in minutes of the day.
	var stands := {}
	for s: Dictionary in pack.services:
		for c: Dictionary in s.stops: _stand(stands, s, c)
	var moved := 0; var marks := 0; var left := []
	for s: Dictionary in pack.services:
		for i in s.stops.size():
			var c: Dictionary = s.stops[i]
			if c.get("boundary", "") != "": continue
			if not bare.call(str(c.block)):
				# The road keeps its platform but was laid anew: the train stops at its mark there.
				if not w.graph.edges.has(c.block) or not stations.has(c.block): continue
				var same := Train.new("X", 1); Stock.configure(same, s.stock, s.rake)
				var mark := Berth.marker(w, same, c.block, int(c.direction))
				if absf(mark - float(c.position_m)) > .5: c.position_m = mark; marks += 1
				continue
			var t := Train.new("X", 1); Stock.configure(t, s.stock, s.rake)
			var best := ""; var at := 0.0
			# The least used first, so that the trains spread over what there is.
			var roads: Array = stations[c.block].platform_tracks.duplicate()
			roads.sort_custom(func(a, b): return [stands.get(a, []).size(), a] < [stands.get(b, []).size(), b])
			for road: String in roads:
				if bare.call(road) or not w.graph.allows(road, int(c.direction)): continue
				at = Berth.marker(w, t, road, int(c.direction))
				if not Berth.fits(w, t, road, at, int(c.direction)): continue
				var here := {block = road, direction = int(c.direction), s = at}
				if i > 0:
					var before: Dictionary = s.stops[i - 1]; var way := int(before.direction); var from := float(before.position_m)
					if before.get("reverse", false): from -= way * t.length; way = -way
					if is_inf(w._stop_distance(before.block, way, from, here, [])): continue
				if i < s.stops.size() - 1:
					var after: Dictionary = s.stops[i + 1]
					if is_inf(w._stop_distance(road, int(c.direction), at, {block = after.block, direction = int(after.direction), s = float(after.position_m)}, [])): continue
				var span := _span(s, c)
				if stands.get(road, []).any(func(o): return o[0] < span.y + CLEAR and o[1] > span.x - CLEAR): continue
				best = road; break
			if best.is_empty(): left.append("%s at %s" % [s.id, c.name]); continue
			print("  %s %s: %s -> %s" % [s.id, c.name, c.block, best])
			c.block = best; c.position_m = at; moved += 1
			_stand(stands, s, c)
	pack.layout_signature = Pack.signature(w)
	print("MARKS %d stop marks set anew" % marks)
	print("MOVED %d calls; no road free for %d: %s" % [moved, left.size(), left])
	var built := Pack.build(pack)
	print("PACK ", "builds" if built.ok else built.reason)
	if not out.is_empty() and built.ok: FileAccess.open(out, FileAccess.WRITE).store_string(JSON.stringify(pack, "\t"))
	quit(0 if built.ok and left.is_empty() else 1)

func _span(s: Dictionary, c: Dictionary) -> Vector2:
	var parts: PackedStringArray = str(s.departure).split(":")
	var from := (float(s.get("day", 1)) - 1.0) * 1440.0 + float(parts[0]) * 60.0 + float(parts[1]) + float(c.minutes_from_origin)
	return Vector2(from, from + float(c.get("dwell_minutes", 0.0)))

func _stand(stands: Dictionary, s: Dictionary, c: Dictionary) -> void:
	var span := _span(s, c)
	if not stands.has(c.block): stands[c.block] = []
	stands[c.block].append([span.x, span.y])
