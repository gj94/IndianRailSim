extends SceneTree
## Rows for game/rail_bridge_works.gd, one for each bridge that carries the railway (docs/rail-bridges.md): the piers'
## chainages clear of the roads below, how they are turned to the stream or road, the room for the girders, the
## abutments' thickness beside a road, and the hollow under the deck. Then run tools/build_bridge_end_banks.gd.
##   <godot> --headless --path . --script res://tools/build_rail_bridges.gd
const Works := preload("res://game/rail_bridge_works.gd")
const Styles := preload("res://game/geographic_bridge_styles.gd")
const Earthworks := preload("res://game/geographic_earthworks.gd")
const Clear := preload("res://game/geographic_bridge_clearance.gd")
const ROOM := 4.4        # m over a road that carries motor traffic
const FOOT_ROOM := 2.4   # m over a footpath
const MOST_TURN := .61   # 35 degrees
const FAR := 44.0
const DRY := .8          # m the bed lies deeper than a road that shares the opening with a stream
const DEEPEST := 6.5     # m under the rails: a road farther down lies in the valley, not in a dug opening
const DUG := 4.6         # m from the rails down to a road that only the map knows of
var geo; var graph; var layout
var _tiles := {}
func _initialize() -> void: call_deferred("run")
func _features(key: Vector2i) -> Array:
	if not _tiles.has(key): _tiles[key] = geo.tile(key).get("features", [])
	return _tiles[key]

func run() -> void:
	OS.set_environment("TRAIN_GAME_SIGNAL_SIDES", "1")
	# (the girders as they stand: whether a road beside water passes below them)
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(Works.FILE)).bridges: Earthworks.rooms[roundi(row.start)] = row.get("room", Earthworks.UNDERPASS_GIRDERS.y)
	Works.use([]); preload("res://game/bridge_end_banks.gd").use([])
	var world = preload("res://sim/layouts/kerala_coast.gd").build(true)
	geo = preload("res://game/geographic_data.gd").new(world.scenery.route)
	geo.install_railway(world)
	geo.road_profiles = preload("res://game/geographic_road_profiles.gd").new()
	layout = preload("res://game/geographic_ohe_layout.gd").new(world); graph = world.graph
	var rails := {}
	for id: String in graph.edges:
		var e: Dictionary = graph.edges[id]
		for s in range(0, ceili(e.length) + 1, 4):
			var p: Vector3 = graph.position(id, minf(s, e.length)); var key := Vector2i(floori(p.x / 64), floori(p.z / 64))
			if not rails.has(key): rails[key] = []
			rails[key].append([Vector2(p.x, p.z), lerpf(e.chainage_start, e.chainage_end, minf(s, e.length) / e.length), id, p.y])
	var rows := []; var count := {turned = 0, moved = 0, in_road = 0, shallow = 0, dropped = 0, bed = 0, box = 0, arch = 0, meet = 0}; var low := []
	for span: Dictionary in geo.bridges:
		var length := float(span.end) - float(span.start); var ids := []
		for id: String in graph.edges:
			var e: Dictionary = graph.edges[id]
			if e.chainage_start < span.end - .5 and e.chainage_end > span.start + .5 and not Works.on_bank(id): ids.append(id)
		if ids.is_empty():
			for id: String in graph.edges:
				if graph.edges[id].chainage_start < span.end - .5 and graph.edges[id].chainage_end > span.start + .5: ids.append(id)
		# The line of the bed: along the track that lies most in the middle and is there from end to end.
		var parts := maxi(1, ceili(length / 8.0)); var line := []; var wide := [0.0, 0.0]; var tops := []
		for i in parts + 1:
			var c := lerpf(span.start, span.end, float(i) / parts); var here := []
			for id: String in ids:
				var e: Dictionary = graph.edges[id]
				if c >= e.chainage_start - .01 and c <= e.chainage_end + .01: here.append(graph.position(id, clampf((c - e.chainage_start) / (e.chainage_end - e.chainage_start), 0.0, 1.0) * e.length))
			if here.is_empty(): continue
			line.append(c); tops.append(here)
		# (one track from end to end, not the middle of whichever are there: that jumps where one begins)
		var whole := ""; var nearest := INF
		for id: String in ids:
			var e: Dictionary = graph.edges[id]
			if e.chainage_start > span.start + .01 or e.chainage_end < span.end - .01 or line.is_empty(): continue
			var c: float = line[line.size() / 2]; var p: Vector3 = graph.position(id, (c - e.chainage_start) / (e.chainage_end - e.chainage_start) * e.length); var off := 0.0
			for q: Vector3 in tops[line.size() / 2]: off += absf(p.distance_to(q))
			if off < nearest: nearest = off; whole = id
		var first_middle := Vector3.ZERO; var last_middle := Vector3.ZERO
		if whole == "" and line.size() > 1:
			for q: Vector3 in tops[0]: first_middle += q / tops[0].size()
			for q: Vector3 in tops[-1]: last_middle += q / tops[-1].size()
		line = range(line.size()).map(func(i: int) -> Vector3:
			if whole == "": return first_middle.lerp(last_middle, float(i) / maxi(1, line.size() - 1))
			var e: Dictionary = graph.edges[whole]
			return graph.position(whole, (line[i] - e.chainage_start) / (e.chainage_end - e.chainage_start) * e.length))
		if line.size() < 2: rows.append({start = snappedf(span.start, .01), end = snappedf(span.end, .01), joints = [], longest = snappedf(length, .1)}); continue
		var u0 := Vector2(line[-1].x - line[0].x, line[-1].z - line[0].z).normalized(); var r0 := Vector2(-u0.y, u0.x)
		for i in line.size():
			for p: Vector3 in tops[i]:
				var b := Vector2(p.x - line[i].x, p.z - line[i].z).dot(r0); wide[0] = maxf(wide[0], -b); wide[1] = maxf(wide[1], b)
		var rail: float = line[line.size() / 2].y
		var row := {start = snappedf(span.start, .01), end = snappedf(span.end, .01)}
		var s: Dictionary = Styles.spec(span, ids[0], layout)
		# Tracks that come together on the bridge: which sides.
		if ids.size() > 1:
			var meet := {}
			for id: String in ids:
				var e: Dictionary = graph.edges[id]; var least := [99.0, 99.0]; var most := [0.0, 0.0]
				for i in 17:
					var c := lerpf(span.start, span.end, i / 16.0); var m: float = (c - e.chainage_start) / (e.chainage_end - e.chainage_start) * e.length
					if m < -.01 or m > e.length + .01: continue
					var f := Styles.frame(graph, id, clampf(m, 0.0, e.length), Vector3.ZERO, ids.filter(func(o: String) -> bool: return o != id))
					for k in 2: least[k] = minf(least[k], f.gap[k]); most[k] = maxf(most[k], f.gap[k])
				var both := [least[0] < Works.JOIN and most[0] >= Works.JOIN, least[1] < Works.JOIN and most[1] >= Works.JOIN]
				if both[0] or both[1]: meet[id] = both
			if not meet.is_empty(): row.meet = meet; count.meet += 1
		# A depot's road that crosses the river beside the line: it needs the bridge too (rail_bridge_works.gd on_bank).
		var over := {}
		for id: String in graph.edges:
			var e: Dictionary = graph.edges[id]
			if not Works.on_bank(id) or e.chainage_start >= span.end or e.chainage_end <= span.start: continue
			var wet := 0; var level := 0.0; var c := maxf(span.start, e.chainage_start); var stop := minf(span.end, e.chainage_end)
			while c <= stop:
				var found = _water([graph.position(id, clampf((c - e.chainage_start) / (e.chainage_end - e.chainage_start), 0.0, 1.0) * e.length)])
				if found != null: wet += 1; level = snappedf(found, .01)
				c += 4.0
			if wet >= 4: over[id] = level
		if not over.is_empty(): row.over = over; print("DEPOT over water %.0f %s" % [span.start, over])
		# What passes below.
		var ways := _below(line, wide, u0, r0)
		var roads: Array = ways.roads; var streams: Array = ways.streams
		var under_rails := _tracks_below(rails, line, wide, u0, r0)
		if not under_rails.is_empty(): print("OVER RAILS %.0f to %.0f: %s" % [span.start, span.end, [under_rails.map(func(w: Dictionary) -> float: return snappedf(w.a, .1)), snappedf(under_rails[0].rail - under_rails[0].y, .01), under_rails[0].id]])
		roads.append_array(under_rails)
		if not span.get("mapped_bridge", true) and roads.is_empty():
			var y: float = span.get("water_height") if span.get("water_height") != null and _water(line) == null else INF
			for w: Dictionary in streams: y = minf(y, geo.height_at(w.at.x, w.at.y))
			if y < INF and y > rail + 2.0: row.drop = 1; rows.append(row); count.dropped += 1; print("DROP %.0f water %.1f m over the rails" % [span.start, y - rail]); continue
		var turn := NAN
		var guide: Array = streams if not streams.is_empty() else roads
		for w: Dictionary in guide:
			var a := wrapf(-r0.angle_to(w.along), -PI / 2, PI / 2)   # (about the upright: against the plan's sense)
			if is_nan(turn) or absf(a) < absf(turn): turn = a
		if is_nan(turn) or absf(turn) < .06: turn = 0.0
		turn = clampf(turn, -MOST_TURN, MOST_TURN)
		# A small opening of an old line, with no road through it: arches.
		if length < Styles.SHORT and not span.has("style") and roads.is_empty() and _on_road(ways.strips, Vector2(0.0, length), wide) == 0 and _water(line) == null:
			row.arch = 1; turn = 0.0; count.arch += 1; s = Styles.ARCH
		if not streams.is_empty() or _water(line) != null: row.stream = 1
		if turn != 0.0: row.turn = snappedf(turn, .001); count.turned += 1
		# Piers, at equal distances, moved out of the roads.
		var n := maxi(1, roundi(length / float(s.span_m))); var step := length / n; var joints := []; var longest := 0.0
		for k in range(1, n):
			# (a turned pier stands farther along beside the middle: its own line is what must keep clear of the road,
			# by more than a metre where there is room, never by less than the footpath)
			var at := step * k; var best := NAN
			for room: float in [2.5, 1.8, 1.3]:
				for m in 60:
					var x := at + (ceili(m / 2.0) * .5) * (1.0 if m % 2 == 1 else -1.0)
					if absf(x - at) > step * .45: break
					if roads.all(func(w: Dictionary) -> bool: return absf(x - (w.a - w.b * tan(turn))) > w.half + room or w.kind != "rail" and room < 2.5) and _clear(ways.strips, x, tan(turn), wide) > room: best = x; break
				if not is_nan(best): break
			if is_nan(best): count.in_road += 1; continue   # (no pier: the girders reach over the road)
			if best != at: count.moved += 1
			joints.append(best)
		if not ways.strips.is_empty() and not joints.is_empty(): row.clear = snappedf(joints.map(func(x: float) -> float: return _clear(ways.strips, x, tan(turn), wide)).min(), .01)
		var last := 0.0
		for x: float in joints + [length]: longest = maxf(longest, x - last); last = x
		row.joints = joints.map(func(x: float) -> float: return snappedf(float(span.start) + x, .01)); row.longest = snappedf(longest, .1)
		# The room under the rails: over the water, over each road.
		# (structures.json's own water level is the survey's land where there is only a stream: that one is not water.)
		var room := 99.0; var water = _water(line)
		if water != null: row.water = snappedf(water, .01)
		if water != null: room = minf(room, rail - float(water) - .4)
		for w: Dictionary in roads:
			var need: float = w.get("need", ROOM if w.motor else FOOT_ROOM)
			room = minf(room, w.rail - w.y - need)
			if w.rail - w.y - need < 1.1: low.append([snappedf(span.start + w.a, .1), w.id, w.kind, snappedf(w.rail - w.y, .01)])
		if room < 99.0: row.room = snappedf(maxf(room, .8), .01)
		var full := Styles.depth(s.merged({span_m = longest}, true)) + .32
		if room < full: count.shallow += 1
		# The abutments: thinner, or no seat, where a road runs close.
		var seat := [1.3, 1.3]; var wall := [3.0, 3.0]
		for w: Dictionary in roads:
			for k in 2:
				var x: float = w.a if k == 0 else length - w.a
				if x >= 0.0: seat[k] = clampf(minf(seat[k], x - w.half - .5), 0.0, 1.3)
				if x < 0.0 or x - w.half < .2: wall[k] = clampf(minf(wall[k], -x - w.half - .2 if x < 0.0 else 1.2), .5, 3.0)
		if seat != [1.3, 1.3]: row.seat = seat.map(func(v: float) -> float: return snappedf(v, .01))
		if wall != [3.0, 3.0]: row.wall = wall.map(func(v: float) -> float: return snappedf(v, .01))
		# The hollow.
		if preload("res://game/flyover_works.gd").at(span.start).is_empty() and preload("res://game/flyover_works.gd").at(span.end).is_empty():
			var under := minf(full, maxf(room, 1.1)); var deep := under + clampf(length * .12, 1.5, 3.2)
			if water != null: deep = maxf(deep, rail - float(water) + 1.2)
			if roads.any(func(w: Dictionary) -> bool: return w.get("sunk", false)): deep = maxf(deep, DUG + .1)
			# With a stream beside it: deeper than the lowest road, or the water stood higher than the road.
			var held: Array = roads.filter(func(w: Dictionary) -> bool: return w.get("held", false) and w.a > 0.0 and w.a < length and w.rail - w.y <= DEEPEST) if row.has("stream") else []
			for w: Dictionary in held: deep = maxf(deep, w.rail - w.y + DRY)
			# A short opening for a road alone is a box: upright walls from the road up, no slopes before them.
			var box: bool = length < 22.0 and streams.is_empty() and water == null and roads.any(func(w: Dictionary) -> bool: return w.motor)
			if box:
				deep = 0.0
				for w: Dictionary in roads: deep = maxf(deep, w.rail - w.y + .12)
				deep = maxf(deep, under + 2.2); row.box = 1; count.box += 1
			if row.has("arch"): box = true; deep = under + Styles.ARCH_RISE + 1.0; row.box = 1
			var reach := []
			for k in 2: reach.append(_reach(rails, span, line, u0, r0, turn, -1.0 if k == 0 else 1.0, wide[k] + 4.4, length, rail - deep))
			row.bed = {line = line.map(func(p: Vector3) -> Array: return [snappedf(p.x, .01), snappedf(p.y, .01), snappedf(p.z, .01)]), wide = wide.map(func(v: float) -> float: return snappedf(v + 4.4, .01)), reach = reach, face = snappedf(deep if box else under + .7, .01), deep = snappedf(deep, .01)}
			# (a bundle of tracks does not end square to its middle: the hollow begins where the last of them is on its deck)
			var inner := [0.0, 0.0]
			for id: String in ids:
				var e: Dictionary = graph.edges[id]
				for k in 2:
					var c: float = span.start if k == 0 else span.end
					if c < e.chainage_start or c > e.chainage_end: continue
					var p: Vector3 = graph.position(id, (c - e.chainage_start) / (e.chainage_end - e.chainage_start) * e.length)
					var v := Vector2(p.x, p.z) - (Vector2(line[0].x, line[0].z) if k == 0 else Vector2(line[-1].x, line[-1].z)); var along := v.dot(u0) if k == 0 else -v.dot(u0)
					inner[k] = maxf(inner[k], along)
			# (a track that stands within it without a bridge keeps its bank)
			var here := Vector2(line[0].x, line[0].z); var far := Vector2(line[-1].x, line[-1].z)
			var found := {}
			for x in range(floori((minf(here.x, far.x) - 60) / 64), floori((maxf(here.x, far.x) + 60) / 64) + 1):
				for z in range(floori((minf(here.y, far.y) - 60) / 64), floori((maxf(here.y, far.y) + 60) / 64) + 1):
					for q: Array in rails.get(Vector2i(x, z), []):
						if not Works.on_bank(q[2]) and q[1] >= span.start and q[1] <= span.end: continue   # (a depot's roads have no bridge)
						var v: Vector2 = q[0] - here; var a := v.dot(u0); var b := v.dot(r0); var k := 0 if b < 0.0 else 1
						if a < 0.0 or a > length or absf(b) > row.bed.wide[k] + 3.0: continue
						if minf(a, length - a) < 5.0: var end := 0 if a < length * .5 else 1; inner[end] = maxf(inner[end], minf(a, length - a) + 1.5)
						else: row.bed.wide[k] = snappedf(maxf(1.0, minf(row.bed.wide[k], absf(b) - 4.0)), .01); row.bed.reach[k] = 1.5; found[q[2]] = roundi(q[1])
			if not found.is_empty(): print("KEEPS %.0f %s" % [span.start, found])
			row.bed.inner = inner.map(func(v: float) -> float: return snappedf(v + .4, .01))
			if not held.is_empty() and not box:
				# (a short opening's slopes meet before they are that deep: a higher wall then)
				row.bed.face = snappedf(maxf(row.bed.face, deep - maxf(0.0, (length - row.bed.inner[0] - row.bed.inner[1]) * .5 - Works.SEAT - 1.0) / Works.SLOPE), .01)
				row.bed.roads = _ledges(held, line, u0, r0, row.bed, length, tan(turn)); count.ledge = count.get("ledge", 0) + 1
				print("LEDGE %.0f deep %.2f face %.2f, %d pieces: %s" % [span.start, row.bed.deep, row.bed.face, row.bed.roads.size(), held.map(func(w: Dictionary) -> String: return "%s %.2f" % [w.id, w.rail - w.y])])
			count.bed += 1
			# (unbridged tracks lie all over it: a culvert under a station's yard)
			if inner[0] + inner[1] > length - 2.0: row.erase("bed"); count.bed -= 1
		rows.append(row)
	var file := FileAccess.open(Works.FILE, FileAccess.WRITE)
	file.store_string("{\"bridges\": [\n" + ",\n".join(rows.map(func(r: Dictionary) -> String: return JSON.stringify(r))) + "\n]}\n"); file.close()
	print("RAILWORKS %d bridges: %s" % [rows.size(), count])
	low.sort_custom(func(a: Array, b: Array) -> bool: return a[3] < b[3])
	for l: Array in low: print("LOW road at %s way %s %s: %.2f m under the rails" % l)
	quit()

## Roads and streams that cross the bridge's line between its ends (roads also a little outside): where along it, how
## wide they lie along the track, their level and their direction.
func _below(line: Array, wide: Array, u: Vector2, r: Vector2) -> Dictionary:
	var out := {roads = [], streams = [], strips = []}
	var first := Vector2(line[0].x, line[0].z); var last := Vector2(line[-1].x, line[-1].z); var length := first.distance_to(last)
	var box := Rect2(first, Vector2.ZERO).expand(last).grow(30.0); var seen := {}
	for x in range(floori(box.position.x / 512), floori(box.end.x / 512) + 1):
		for z in range(floori(box.position.y / 512), floori(box.end.y / 512) + 1):
			var corner := Vector2(x, z) * 512.0
			for f: Dictionary in _features(Vector2i(x, z)):
				if f.kind not in ["road", "stream"]: continue
				var tags: Dictionary = f.get("tags", {}); var kind := str(tags.get("highway", ""))
				if f.kind == "road" and (str(tags.get("tunnel", "no")) != "no" or str(tags.get("bridge", "no")) != "no" or kind in ["proposed", "construction", "corridor", "platform"]): continue
				var lines: Array = [f.geometry.coordinates] if f.geometry.type == "LineString" else f.geometry.coordinates if f.geometry.type == "MultiLineString" else []
				for way: Array in lines:
					for i in range(1, way.size()):
						var a := Vector2(way[i - 1][0], way[i - 1][1]) + corner; var b := Vector2(way[i][0], way[i][1]) + corner
						if not box.intersects(Rect2(a, Vector2.ZERO).expand(b), true): continue
						if f.kind == "road":   # (every bit of the way that lies under the deck, for the piers)
							var here := Vector2((a - first).dot(u), (a - first).dot(r)); var there := Vector2((b - first).dot(u), (b - first).dot(r))
							var middle := Geometry2D.get_closest_point_to_segment(first + u * (length * .5), a, b); var level = geo.road_profiles.sample(f.id, middle).get("height", geo.ground_at(middle.x, middle.y) + .07)
							if not geo.road_profiles.sample(f.id, middle).has("height"): level = minf(level, _top(line, .5) - DUG)
							if level < _top(line, (middle - first).dot(u) / maxf(1.0, length)) - 1.5 and not (here.x < 0.0 and there.x < 0.0 or here.x > length and there.x > length): out.strips.append([here, there, Clear.WIDTHS.get(kind, 4.0) * .5])
						for lateral: float in [-wide[0], 0.0, wide[1]]:
							var hit = Geometry2D.segment_intersects_segment(a, b, first + r * lateral - u * 12.0, last + r * lateral + u * 12.0)
							if hit == null: continue
							var along := (b - a).normalized(); var sine := absf(along.dot(r)); var name := [f.id, roundi(lateral), roundi(hit.x)]
							if seen.has(name): continue
							seen[name] = true
							var m: float = ((hit as Vector2) - first).dot(u); var top := _top(line, m / maxf(1.0, length))
							if f.kind == "stream":
								if m > 0.0 and m < length and lateral == 0.0: out.streams.append({a = m, at = hit, along = along})
								continue
							var sample: Dictionary = geo.road_profiles.sample(f.id, hit)
							var y: float = sample.get("height", geo.ground_at(hit.x, hit.y) + .07)
							# (a road without a level of its own lies on the land, and before the bridge the land here was the
							# railway's bank: it goes through below, on the hollow's floor)
							var sunk: bool = not sample.has("height") and y > top - DUG and y < top + .2 and m > 0.0 and m < length
							if sunk: y = _dug(f.id, hit, top)
							if y > top - 1.0: continue   # (it does not pass below: a crossing, or a road over the line)
							out.roads.append({sunk = sunk, held = sunk or sample.has("height"), b = lateral, a = m, half = Clear.WIDTHS.get(kind, 4.0) * .5 / maxf(.35, sine), y = y, rail = top, at = hit, along = along, id = f.id, kind = kind, motor = kind not in Earthworks.UNDERPASS_SKIP})
	return out

## The level of a road that only the map knows of: DUG under the rails, or just over the water beside it (Earthworks.underpass_roads `low`).
func _dug(way: String, p: Vector2, top: float) -> float:
	for row: Dictionary in Earthworks.underpass_roads(geo, Vector2i((p / 512.0).floor())):
		if row.way == way and row.grade == Earthworks.UNDERPASS_STEEP: return Earthworks.floor_at(row, p.distance_to(row.crossing)) + .07
	return top - DUG

## The pieces of these roads that lie in the hollow, at most 6 m long: [x, height, z, x, height, z, half the width].
func _ledges(held: Array, line: Array, u: Vector2, r: Vector2, bed: Dictionary, length: float, lean: float) -> Array:
	var out := []; var first := Vector2(line[0].x, line[0].z); var ways := {}
	for w: Dictionary in held: ways[w.id] = w
	var reach: float = maxf(bed.wide[0] + bed.reach[0], bed.wide[1] + bed.reach[1]); var box := Rect2(first, Vector2.ZERO).expand(first + u * length).grow(reach); var seen := {}
	for x in range(floori(box.position.x / 512), floori(box.end.x / 512) + 1):
		for z in range(floori(box.position.y / 512), floori(box.end.y / 512) + 1):
			var corner := Vector2(x, z) * 512.0
			for f: Dictionary in _features(Vector2i(x, z)):
				if f.kind != "road" or not ways.has(f.id): continue
				for way: Array in ([f.geometry.coordinates] if f.geometry.type == "LineString" else f.geometry.coordinates):
					for i in range(1, way.size()):
						var a := Vector2(way[i - 1][0], way[i - 1][1]) + corner; var b := Vector2(way[i][0], way[i][1]) + corner
						if not box.intersects(Rect2(a, Vector2.ZERO).expand(b), true): continue
						var n := maxi(1, ceili(a.distance_to(b) / 6.0))
						for k in n:
							var ends := [a.lerp(b, k / float(n)), a.lerp(b, (k + 1) / float(n))]; var mid: Vector2 = (ends[0] + ends[1]) * .5 - first; var side := 0 if mid.dot(r) < 0.0 else 1
							var past: float = absf(mid.dot(r)) - bed.wide[side]; var at := mid.dot(u) - (signf(mid.dot(r)) * past * lean if past > 0.0 else 0.0)
							if past > maxf(0.0, bed.reach[side] - 1.5) or at < bed.inner[0] + 1.0 or at > length - bed.inner[1] - 1.0: continue   # (at an abutment, or where the hollow ends)
							var piece := []
							for p: Vector2 in ends:
								var level = _dug(f.id, p, _top(line, clampf((p - first).dot(u) / maxf(1.0, length), 0.0, 1.0))) if ways[f.id].sunk else geo.road_profiles.sample(f.id, p).get("height")
								if level != null: piece.append_array([snappedf(p.x, .01), snappedf(level, .01), snappedf(p.y, .01)])
							if piece.size() == 6 and not seen.has(piece): seen[piece] = true; out.append(piece + [Clear.WIDTHS.get(ways[f.id].kind, 4.0) * .5])
	return out

## How far a pier's middle line, from the outer track to the outer track, keeps from the edge of every road under the deck.
func _clear(strips: Array, x: float, lean: float, wide: Array) -> float:
	var out := 99.0; var a := Vector2(x - wide[0] * lean, -wide[0] - 1.0); var b := Vector2(x + wide[1] * lean, wide[1] + 1.0)
	for w: Array in strips:
		var near := Geometry2D.get_closest_points_between_segments(a, b, w[0], w[1])
		out = minf(out, near[0].distance_to(near[1]) - float(w[2]))
	return out

## How many bits of road lie under the deck between its ends.
func _on_road(strips: Array, ends: Vector2, wide: Array) -> int:
	var deck := Rect2(ends.x + 1.0, -wide[0] - 2.0, ends.y - ends.x - 2.0, wide[0] + wide[1] + 4.0); var out := 0
	for w: Array in strips:
		for t: float in [0.0, .25, .5, .75, 1.0]:
			if deck.has_point((w[0] as Vector2).lerp(w[1], t)): out += 1; break
	return out

## The level of the mapped water (river, backwater, pond) under the bridge, or null.
func _water(line: Array):
	for p: Vector3 in line:
		var key := Vector2i(floori(p.x / 512), floori(p.z / 512)); var at := Vector2(p.x, p.z) - Vector2(key) * 512.0
		for f: Dictionary in _features(key):
			if f.kind != "water" or not f.has("water_height"): continue
			for polygon: Array in (f.geometry.coordinates if f.geometry.type == "MultiPolygon" else [f.geometry.coordinates]):
				if polygon.is_empty(): continue
				if Geometry2D.is_point_in_polygon(at, PackedVector2Array(polygon[0].map(func(c: Array) -> Vector2: return Vector2(c[0], c[1])))): return float(f.water_height)
	return null

## Tracks of another line that run below: no pier within three metres and a half of one, 5.9 m of room for its wires.
func _tracks_below(rails: Dictionary, line: Array, wide: Array, u: Vector2, r: Vector2) -> Array:
	var out := []; var first := Vector2(line[0].x, line[0].z); var last := Vector2(line[-1].x, line[-1].z); var length := first.distance_to(last)
	for x in range(floori((minf(first.x, last.x) - 20) / 64), floori((maxf(first.x, last.x) + 20) / 64) + 1):
		for z in range(floori((minf(first.y, last.y) - 20) / 64), floori((maxf(first.y, last.y) + 20) / 64) + 1):
			for q: Array in rails.get(Vector2i(x, z), []):
				var v: Vector2 = q[0] - first; var a := v.dot(u); var b := v.dot(r)
				if a < -4.0 or a > length + 4.0 or b < -wide[0] - 4.0 or b > wide[1] + 4.0: continue
				var top := _top(line, a / maxf(1.0, length))
				if top - q[3] < 4.0: continue
				out.append({b = b, a = a, half = 2.6, y = q[3], rail = top, at = q[0], along = r, id = q[2], kind = "rail", motor = false, need = 5.9})
	return out

func _top(line: Array, t: float) -> float:
	var i := clampf(t, 0.0, 1.0) * (line.size() - 1); var k := mini(int(i), line.size() - 2)
	return lerpf(line[k].y, line[k + 1].y, i - k)

## How far out from the deck's edge the hollow may run before it is back at the land: to where the land is as low, but
## never under a house, a road that lies on the ground, or a track that has no bridge there.
func _reach(rails: Dictionary, span: Dictionary, line: Array, u: Vector2, r: Vector2, turn: float, side: float, edge: float, length: float, bed: float) -> float:
	var first := Vector2(line[0].x, line[0].z); var lean := tan(turn)
	var need := 8.0; var most := FAR; var m := 2.0
	while m < FAR:
		for t: float in [.15, .4, .6, .85]:
			var p := first + u * (length * t + side * m * lean) + r * side * (edge + m)
			need = maxf(need, minf(FAR, (geo.ground_at(p.x, p.y) - bed) * 4.0)) if m < 12.0 else need
			for q: Array in rails.get(Vector2i(floori(p.x / 64), floori(p.y / 64)), []):
				if p.distance_to(q[0]) < 7.0 and (Works.on_bank(q[2]) or q[1] < span.start or q[1] > span.end): most = minf(most, m - 2.0)
		m += 2.0
	var box := Rect2(first, Vector2.ZERO).expand(first + u * length)
	for t: float in [0.0, 1.0]: box = box.expand(first + u * (length * t + side * FAR * lean) + r * side * (edge + FAR))
	for x in range(floori(box.position.x / 512), floori(box.end.x / 512) + 1):
		for z in range(floori(box.position.y / 512), floori(box.end.y / 512) + 1):
			var corner := Vector2(x, z) * 512.0
			for f: Dictionary in _features(Vector2i(x, z)):
				if f.kind != "building" and f.kind != "road": continue
				if f.kind == "road" and str(f.get("tags", {}).get("bridge", "no")) != "no": continue
				var lines: Array = [f.geometry.coordinates] if f.geometry.type == "LineString" else f.geometry.coordinates if f.geometry.type in ["MultiLineString", "Polygon"] else []
				for way: Array in lines:
					for i in range(1, way.size()):
						var a := Vector2(way[i - 1][0], way[i - 1][1]) + corner; var b := Vector2(way[i][0], way[i][1]) + corner
						for k in ceili(a.distance_to(b) / 2.0) + 1:
							var v := a.move_toward(b, k * 2.0) - first; var out := v.dot(r) * side - edge
							if out < -edge or out > most: continue
							var along := v.dot(u) - maxf(0.0, out) * side * lean
							if along < 0.0 or along > length: continue
							# (a road through the opening goes down with its own cutting)
							if f.kind == "road" and _through(way, corner, first, u, r, length): continue
							most = minf(most, maxf(0.0, out - 3.0))
	return snappedf(maxf(1.5, minf(need, most)), .1)

func _through(way: Array, corner: Vector2, first: Vector2, u: Vector2, r: Vector2, length: float) -> bool:
	for i in range(1, way.size()):
		if Geometry2D.segment_intersects_segment(Vector2(way[i - 1][0], way[i - 1][1]) + corner, Vector2(way[i][0], way[i][1]) + corner, first, first + u * length) != null: return true
	return false
