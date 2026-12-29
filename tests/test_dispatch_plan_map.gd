extends RefCounted
## The dispatcher's map in plan (game/dispatch_plan_map.gd): it must put the railway
## where it was laid, keep its tracks in order however far they are spread, and give
## the diagram back where there is no survey to draw from.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const FirstLine := preload("res://sim/layouts/first_line.gd")
const PlanMap := preload("res://game/dispatch_plan_map.gd")
static var _world: RailWorld

func _map(w: RailWorld):
	var map = PlanMap.new()
	map.world = w
	map.size = Vector2(1000, 600)
	map._index()
	return map

func _kerala() -> RailWorld:
	if _world == null: _world = Kerala.build()
	return _world

func test_at_true_scale_track_is_drawn_where_it_was_laid():
	var w := _kerala()
	var map = _map(w)
	map.span = 100.0        # ten pixels to a metre: nothing is spread
	map._sync()
	var worst := 0.0
	var worst_id := ""
	for id in map._medges:
		for f in [0.0, .3, .5, .8, 1.0]:
			var laid: Vector3 = w.graph.position(id, w.graph.edges[id].length * f)
			var error: float = map._edge_world(id, f).distance_to(Vector2(laid.x, laid.z))
			if error > worst:
				worst = error
				worst_id = id
	var drawn: int = map._medges.size()
	var spread: float = map._k
	map.free()
	if drawn != w.graph.edges.size(): return "%d of %d edges are on the map" % [drawn, w.graph.edges.size()]
	if not is_equal_approx(spread, 1.0): return "true scale should draw offsets at life size, got x%.2f" % spread
	if worst > .05: return "%s is drawn %.2f m from where it was laid" % [worst_id, worst]
	return true

func test_spread_tracks_meet_at_the_points_between_them():
	# However wide the offsets are drawn, two tracks that share a node must still meet there.
	var w := _kerala()
	var map = _map(w)
	map.span = 3000.0
	map._sync()
	var worst := 0.0
	var worst_id := ""
	for id in map._medges:
		var e: Dictionary = w.graph.edges[id]
		for end in [[e.a, 0.0], [e.b, 1.0]]:
			var node: Dictionary = w.graph.nodes[end[0]]
			if node.has("alias") or not node.has("chainage"): continue
			var gap: float = map._edge_world(id, end[1]).distance_to(map._world(node.chainage, map._spread_at(node.chainage, node.lateral)))
			if gap > worst:
				worst = gap
				worst_id = id
	map.free()
	if worst > 1.5: return "%s ends %.1f m from its node on the spread map" % [worst_id, worst]
	return true

func test_tracks_merge_at_map_scale_and_are_spread_when_a_station_fills_the_view():
	var map = _map(_kerala())
	map.span = 60000.0
	map._sync()
	var far: float = map._k
	var merged: float = map._spread(5.0)
	map.span = 3000.0
	map._sync()
	var near: float = map._k
	var apart: float = map._spread(5.0) / map._mpp
	map.free()
	if far != 0.0 or merged != 0.0: return "at 60 km across the tracks should be one line"
	if near <= 1.0: return "at 3 km across the tracks should be drawn wider than life, got x%.2f" % near
	if apart < 10.0: return "neighbouring tracks are %.1f px apart at 3 km across" % apart
	return true

func test_spreading_never_changes_the_order_of_tracks():
	var map = _map(_kerala())
	var failure := ""
	for span_of in [400.0, 1500.0, 3000.0, 9000.0, 17000.0]:
		map.span = span_of
		map._sync()
		var previous := -INF
		for step in range(-260, 261):
			var shown: float = map._spread(step * .5)
			if shown <= previous and failure.is_empty(): failure = "offset %.1f m is not beyond %.1f m at %d m across" % [step * .5, (step - 1) * .5, span_of]
			previous = shown
	map.free()
	return true if failure.is_empty() else failure

func test_zooming_keeps_the_place_under_the_pointer():
	var map = _map(_kerala())
	map.focus_station(0)
	var anchor := Vector2(730, 210)
	var before: Vector2 = map.centre + (anchor - map.size * .5) * map.span / map.size.x
	map.zoom_at(2.0, anchor)
	var after: Vector2 = map.centre + (anchor - map.size * .5) * map.span / map.size.x
	var halved: bool = is_equal_approx(map.span, 1500.0)
	map.free()
	if not halved: return "zooming in by two should halve the distance across"
	if before.distance_to(after) > .05: return "the place under the pointer moved %.2f m" % before.distance_to(after)
	return true

func test_fitting_shows_the_whole_railway_and_a_station_is_centred_on_its_line():
	var w := _kerala()
	var map = _map(w)
	map.focus_station(-1)
	map._sync()
	var seen: Rect2 = Rect2(map.centre - map.size * .5 * map._mpp, map.size * map._mpp)
	var missing := ""
	for st: Dictionary in w.stations:
		if not seen.has_point(map._world(st.get("s", st.origin.x))): missing = st.name
	var index: int = w.stations.size() / 2
	map.focus_station(index)
	var st: Dictionary = w.stations[index]
	var off: float = map.centre.distance_to(Vector2(st.origin.x, st.origin.z))
	map.free()
	if not missing.is_empty(): return missing + " is outside the fitted view"
	if off > 60.0: return "%s is centred %.0f m from its place" % [st.name, off]
	return true

func test_a_railway_with_no_survey_keeps_the_diagram():
	var map = _map(FirstLine.build())
	var plan: bool = map.geographic
	var able: bool = map.mappable()
	map.set_geographic(true)
	var still: bool = map.geographic
	map.free()
	if able or plan or still: return "a layout with no surveyed alignment must stay on the diagram"
	return true

func test_turned_the_coast_line_runs_across_the_view_and_fills_it():
	var w := _kerala()
	var map = _map(w)
	map.set_turned(true)
	map.focus_station(-1)
	map._sync()
	var codes: Array = w.stations.map(func(st): return st.code)
	var north: Dictionary = w.stations[codes.find("CLT")] if codes.has("CLT") else w.stations[codes.find("ERS")]
	var south: Dictionary = w.stations[codes.find("NCJ")]
	var left: Vector2 = map._view * map._world(north.get("s", north.origin.x))
	var right: Vector2 = map._view * map._world(south.get("s", south.origin.x))
	var up: Vector2 = map._shown(Vector2(0, -1))
	map.set_turned(false)
	var upright: Vector2 = map._shown(Vector2(0, -1))
	map.free()
	if right.x - left.x < 800.0: return "the line should run nearly the width of a 1000 px view, got %.0f px" % (right.x - left.x)
	if absf(right.y - left.y) > 25.0: return "the two ends should be level, they differ by %.0f px" % absf(right.y - left.y)
	if up.is_equal_approx(Vector2(0, -1)): return "north should no longer be straight up"
	if not upright.is_equal_approx(Vector2(0, -1)): return "turning back should put north up again"
	return true

func test_turned_zooming_and_moving_still_follow_the_pointer():
	var map = _map(_kerala())
	map.set_turned(true)
	map.focus_station(0)
	map._sync()
	var anchor := Vector2(730, 210)
	var before: Vector2 = map._view.affine_inverse() * anchor
	map.zoom_at(2.0, anchor)
	map._sync()
	var after: Vector2 = map._view.affine_inverse() * anchor
	var held: Vector2 = map._view.affine_inverse() * Vector2(400, 300)
	map.pan_pixels(Vector2(120, -45))
	map._sync()
	var moved: Vector2 = map._view * held
	map.free()
	# The turn follows the line under the view, so it shifts a little as the view moves:
	# the pointer's place is held to within a metre, a drag to within a few pixels.
	if before.distance_to(after) > 1.0: return "the place under the pointer moved %.2f m when zooming" % before.distance_to(after)
	if moved.distance_to(Vector2(520, 255)) > 10.0: return "dragging by (120, -45) moved the map to %s" % moved
	return true

func test_turned_a_station_lies_across_the_view_whatever_its_own_bearing():
	# Thiruvananthapuram Central lies about 45 degrees off the bearing of the whole coast.
	var w := _kerala()
	var map = _map(w)
	var codes: Array = w.stations.map(func(st): return st.code)
	var failure := ""
	map.set_turned(true)
	for code in ["TVC", "QLN", "ERS", "KTYM", "SRR"]:
		if not codes.has(code): continue
		var st: Dictionary = w.stations[codes.find(code)]
		map.focus_station(codes.find(code))
		map.span = 2400.0
		map._sync()
		var s: float = st.get("s", st.origin.x)
		var left: Vector2 = map._view * map._world(s - 500.0)
		var right: Vector2 = map._view * map._world(s + 500.0)
		if right.x - left.x < 250.0 and failure.is_empty(): failure = "%s: a kilometre of line covers only %.0f px across" % [code, right.x - left.x]
		if absf(right.y - left.y) > (right.x - left.x) * .45 and failure.is_empty(): failure = "%s: the line climbs %.0f px over %.0f px" % [code, absf(right.y - left.y), right.x - left.x]
	map.free()
	return true if failure.is_empty() else failure

func test_on_the_inside_of_a_tight_curve_spread_tracks_stay_inside_it_and_in_order():
	# Kollam: twelve roads on a curve of about 350 m. Spread at sixteen pixels apart
	# they would cross the centre of the curve; they must stop short of it, in order.
	var w := _kerala()
	var map = _map(w)
	var codes: Array = w.stations.map(func(st): return st.code)
	var kollam: Dictionary = w.stations[codes.find("QLN")]
	map.span = 2200.0
	map._sync()
	var tightest := 0.0
	var place := 0.0
	for step in range(-40, 41):
		var s: float = float(kollam.s) + step * 25.0
		var bend: float = absf(map._bends[map._at(s).x])
		if bend > tightest:
			tightest = bend
			place = s
	var radius := 1.0 / maxf(tightest, .000001)
	var inside: float = signf(map._bends[map._at(place).x])
	var previous := 0.0
	var failure := ""
	for metres in range(1, 121):
		var shown: float = absf(map._spread_at(place, inside * metres))
		if shown <= previous and failure.is_empty(): failure = "%d m is not drawn beyond %d m" % [metres, metres - 1]
		if shown >= radius and failure.is_empty(): failure = "%d m is drawn %.0f m in, past the centre of a %.0f m curve" % [metres, shown, radius]
		previous = shown
	var outside: float = absf(map._spread_at(place, -inside * 60.0))
	var free: float = absf(map._spread(60.0))
	map.span = 100.0
	map._sync()
	var life: float = absf(map._spread_at(place, inside * 90.0))
	map.free()
	if radius > 700.0: return "expected a tight curve at Kollam, found %.0f m" % radius
	if not failure.is_empty(): return failure
	if not is_equal_approx(outside, free): return "the outside of the curve should be spread as on a straight"
	if not is_equal_approx(life, 90.0): return "at true scale an offset of 90 m must be drawn as 90 m, got %.2f" % life
	return true

func test_the_ground_picture_covers_the_whole_railway_with_room_to_spare():
	# assets/ui/kerala_relief.png, placed by the generated game/relief_extent.gd.
	const Relief := preload("res://game/relief_extent.gd")
	if not ResourceLoader.exists(Relief.PICTURE): return "the ground picture is missing: run tools/maps/build_relief.py"
	var ground := Rect2(Relief.ORIGIN, Vector2(Relief.SIZE) * Relief.METRES_PER_PIXEL)
	var w := _kerala()
	var nearest := INF
	var where := ""
	for st: Dictionary in w.stations:
		var at := Vector2(st.origin.x, st.origin.z)
		var room: float = minf(minf(at.x - ground.position.x, ground.end.x - at.x), minf(at.y - ground.position.y, ground.end.y - at.y))
		if room < nearest:
			nearest = room
			where = st.name
	if nearest < 30000.0: return "%s is only %.0f km inside the ground picture" % [where, nearest / 1000.0]
	var picture: Texture2D = load(Relief.PICTURE)
	if picture == null: return "the ground picture does not load"
	if picture.get_width() != Relief.SIZE.x or picture.get_height() != Relief.SIZE.y: return "the picture is %d x %d but its extent says %s" % [picture.get_width(), picture.get_height(), Relief.SIZE]
	return true

## The desk opens on the player's train and follows it (game/dispatch_desk.gd).
func test_the_desk_opens_following_the_players_train():
	var source := FileAccess.get_file_as_string("res://game/dispatch_desk.gd")
	var opening := source.find("func set_open(value: bool)")
	var body := source.substr(opening, source.find("func ", opening + 10) - opening)
	if not body.contains("open_on_player()"): return "opening the desk does not go to the player's train"
	var follow := source.find("func open_on_player()")
	var rule := source.substr(follow, source.find("func ", follow + 10) - follow)
	return true if rule.contains("_map.focus_train(selected_train)") and rule.contains("_map.follow_train=true") else "the desk does not centre on and follow the player's train"

## Tracks of two lines that share a node (the Kottayam line at Ernakulam, the chords at
## Shoranur) are drawn meeting there too: every edge ends where its node is drawn
## (`_node_shift`; tools/survey_plan_map_joins.gd found 17 nodes up to 142 m apart).
func test_tracks_of_two_lines_meet_at_the_junction_between_them():
	var w := _kerala()
	var map = _map(w)
	var worst := 0.0
	var worst_node := ""
	for span in [1200.0, 2300.0, 6000.0]:
		map.span = span
		map._sync()
		for node: String in w.graph.nodes:
			var first = null
			for id: String in w.graph.nodes[node].edges:
				if not map._medges.has(id): continue
				var at: Vector2 = map._edge_world(id, 0.0 if w.graph.edges[id].a == node else 1.0)
				if first == null: first = at
				elif at.distance_to(first) > worst:
					worst = at.distance_to(first); worst_node = node
	map.free()
	return true if worst <= 1.0 else "tracks at %s are drawn %.1f m apart" % [worst_node, worst]

## The open line to Parli, Peelamedu or any station whose code starts with P is not a platform.
func test_only_platform_roads_are_named_as_platforms():
	var w := _kerala()
	var real := {}
	for st: Dictionary in w.stations:
		for id: String in st.get("platform_tracks", []): real[id] = true
	var others := 0
	for id: String in w.graph.edges:
		if PlanMap.platform_road(id) != real.has(id): return "%s: named %s, is %s" % [id, PlanMap.platform_road(id), real.has(id)]
		if "_P" in id and not real.has(id): others += 1
	return true if others > 0 else "no open line with _P in its name: the test proves nothing"
