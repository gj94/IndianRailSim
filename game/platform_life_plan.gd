extends RefCounted
## Who works a station's platforms and where (docs/platform-life.md): the station master by his
## office, tea and snack sellers on their beats, licensed porters, a refreshment trolley with its keeper,
## a dog asleep, crows. Plain data, worked out from the railway alone (the station builder calls
## it on a worker thread, tests call it headless): the same station always gets the same people
## in the same places. game/platform_life.gd draws and moves them.
##
## Everybody keeps to the walker's own map of the platform (game/platform_navigation.gd): nobody
## is planned inside a column, a bench, a stall, a waiting passenger or a bag, and a seller's
## beat weaves round whoever stands in the way.
const Bands := preload("res://game/station_platform_bands.gd")
const Civil := preload("res://game/station_platform_civil.gd")
const Nav := preload("res://game/platform_navigation.gd")
const Crowd := preload("res://game/platform_crowd_plan.gd")
const Figures := preload("res://game/passenger_figures.gd")
const EDGE := 2.02
## Lanes a seller may walk in, metres behind the coping; the first that is free is taken.
const LANES := [1.3, .95, 1.65, 2.0, 2.4, 2.8, 3.3]
const BEAT := 64.0
const MIN_BEAT := 14.0
## The clock and the shed fans exist only with the station dressing (TRAIN_GAME_NO_STATION_DRESSING).
## The dog that walks (the last thing added on 13 December): false leaves it out.
const STRAYS := true
static var _dressed := OS.get_environment("TRAIN_GAME_NO_STATION_DRESSING") != "1"

## {actors: [..], extras: [..], centre: Vector3, radius: float}, positions relative to `origin`.
## An actor: {role, figure, variant, id, path: PackedVector3Array, cum: PackedFloat32Array,
## out: Vector3 (away from the track), gap: metres from the face's track centre, road, face: Vector3}.
static func plan(world, station: Dictionary, origin: Vector3) -> Dictionary:
	var out := {actors = [], extras = [], centre = Vector3.ZERO, radius = 0.0}
	if station.get("through_halt", false) or station.get("platform_tracks", []).is_empty(): return out
	var graph = world.graph
	var crowd: Dictionary = Crowd.plan(graph, station)
	if crowd.is_empty(): return out
	var tier: String = Civil.shed_tier(station)
	# No train of the day calls here: the staff, the dog and the birds, nobody who lives off
	# passengers and no passengers (station_calls.gd).
	var quiet: bool = preload("res://game/station_calls.gd").quiet(graph, station)
	var roads: Array = crowd.keys()
	var navs := {}
	for road: String in roads:
		var nav = Nav.new(world, road)
		if not nav.edge.is_empty() and nav.width >= 2.6: navs[road] = nav
	if navs.is_empty(): return out
	# The platform the station building stands on: the master's, the porters', the busiest.
	var building := _building(world, station)
	var main := ""
	var nearest := INF
	for road: String in navs:
		var nav = navs[road]
		var mid: float = (nav.start + nav.end) * .5
		var rear: Vector3 = nav.point(Vector2(mid, EDGE + nav.width))
		var d := Vector2(rear.x - building.x, rear.z - building.z).length()
		if d < nearest: nearest = d; main = road
	var base := hash(str(station.code) + "life")
	var blocked := {}   # road -> Floor: the walker's obstacles and whatever is planned so far
	for road: String in navs: blocked[road] = Floor.new(navs[road])
	_keep_station_spot(station, navs, blocked)
	var nav_main = navs[main]
	var by_office: float = clampf(Bands.closest_s(graph, main, building), nav_main.start + 12.0, nav_main.end - 12.0)

	# ---- the station master (a pointsman at a small station), outside his office
	var master := _master(nav_main, by_office, blocked[main]) if tier != "halt" else {}
	if not master.is_empty():
		out.actors.append(_actor("master", "man_trousers", "staff", _seeded(base + 11, .36, .47), main, nav_main, master.path, origin))

	# ---- at a wayside station a pointsman at the far end of the same platform shows his flag too
	if tier == "small" or tier == "town":
		var middle_s: float = (nav_main.start + nav_main.end) * .5
		var far_end: float = nav_main.end - 14.0 if by_office < middle_s else nav_main.start + 14.0
		if absf(far_end - by_office) > 60.0:
			var pointsman := _master(nav_main, far_end, blocked[main])
			if not pointsman.is_empty():
				out.actors.append(_actor("pointsman", "man_trousers", "points", _seeded(base + 23, 0.0, .34), main, nav_main, pointsman.path, origin))

	# ---- a refreshment trolley on the main platform (and one more at a major station), its
	# keeper beside it and somebody buying. (The platforms are 3.4 to 5 m wide: it stands
	# against the back, as they do. The station's own kiosk and tea stall need wider ones.)
	var trolleys: int = {"major": 2, "town": 1, "small": 1 if posmod(base, 3) == 0 else 0}.get(tier, 0)
	if quiet: trolleys = 0
	var stalls := []
	for road: String in [main] + navs.keys().filter(func(r): return r != main):
		if trolleys <= 0: break
		var nav = navs[road]
		if nav.width < 2.9: continue
		var floor: Floor = blocked[road]
		var middle: float = (nav.start + nav.end) * .5
		var lateral: float = EDGE + nav.width - .56
		if nav.width > 7.0: lateral = EDGE + nav.width * .5 - .9   # this side of the columns
		for step in 44:
			var way := 1.0 if step % 2 == 0 else -1.0
			var s := middle + way * (14.0 + (step / 2) * 5.0) + (5.0 if road != main else 0.0)
			# (The trolley's urn end, +X of the model, lies towards +s on a right-hand face.)
			var keeper_at := Vector2(s + 1.2 * nav.side, lateral - .12)
			var buyer_at := Vector2(s - .25 * nav.side, lateral - .92)
			var ok: bool = floor.to_stand(keeper_at) and floor.to_stand(buyer_at)
			for ds: float in [-.95, -.5, 0.0, .5, .95]:
				for dl: float in [-.33, 0.0, .33]:
					if ok and not floor.to_stand(Vector2(s + ds, lateral + dl)): ok = false
			if not ok: continue
			var along: Vector3 = graph.tangent(road, s, 1)
			along = Vector3(along.x, 0, along.z).normalized()
			var away: Vector3 = along.cross(Vector3.UP) * nav.side
			stalls.append({kind = "stall", at = nav.point(Vector2(s, lateral), origin), facing = -away, seed = float(posmod(base + trolleys * 31, 97)) / 97.0, road = road})
			var keeper := _actor("keeper", "man_trousers" if (base + trolleys) % 2 == 0 else "man_mundu", "", _seeded(base + 1200 + trolleys * 19, .49, .64), road, nav, [keeper_at], origin)
			keeper.face = (-away - along * nav.side * .5).normalized()
			out.actors.append(keeper)
			var buyer := _actor("customer", ["woman_sari", "man_office", "woman_bag"][posmod(base + trolleys, 3)], "", _seeded(base + 1300 + trolleys * 23, 0.0, .34), road, nav, [buyer_at], origin)
			buyer.face = away.rotated(Vector3.UP, .2)
			buyer.sips = posmod(base + trolleys, 2) == 0
			out.actors.append(buyer)
			floor.append(Rect2(s - 1.9, lateral - 1.4, 3.8, 2.0))
			trolleys -= 1
			break

	# ---- the drinking-water tap against the back of the main platform, and somebody drinking
	# (the station's own water stand needs a wider platform than any on the map)
	if tier != "halt" and tier != "":
		var floor: Floor = blocked[main]
		var lateral: float = EDGE + nav_main.width - .42
		if nav_main.width > 7.0: lateral = EDGE + nav_main.width * .5 - .75
		for step in 40:
			var way := 1.0 if step % 2 == 0 else -1.0
			var s := by_office + way * (17.0 + (step / 2) * 4.0)
			var drinker_at := Vector2(s + .1, lateral - .78)
			var ok: bool = floor.to_stand(drinker_at)
			for ds: float in [-.45, 0.0, .45]:
				for dl: float in [-.2, .15]:
					if ok and not floor.to_stand(Vector2(s + ds, lateral + dl)): ok = false
			if not ok: continue
			var along: Vector3 = graph.tangent(main, s, 1)
			along = Vector3(along.x, 0, along.z).normalized()
			var away: Vector3 = along.cross(Vector3.UP) * nav_main.side
			stalls.append({kind = "tap", at = nav_main.point(Vector2(s, lateral), origin), facing = -away, seed = float(posmod(base, 89)) / 89.0, road = main})
			var drinker := _actor("customer", ["man_mundu", "elder_mundu", "man_trousers", "woman_churidar"][posmod(base / 3, 4)], "", _seeded(base + 1700, 0.0, .34), main, nav_main, [drinker_at], origin)
			drinker.face = away.rotated(Vector3.UP, -.15)
			drinker.sips = true
			if not quiet: out.actors.append(drinker)
			floor.append(Rect2(s - .9, lateral - 1.3, 1.8, 1.7))
			break

	var sleepers := [] if quiet else _sleepers(station, navs, main, blocked, base, origin, tier)

	# ---- porters: they wait by the way out and fetch luggage from a train that stands
	var porters: int = {"major": 2, "town": 1}.get(tier, 0)
	if porters > 0 and not quiet:
		var runs := _beats(nav_main, blocked[main], 2.4, 46.0)
		# The beats nearest the office first.
		runs.sort_custom(func(a, b): return absf((a[0] as Vector2).x - by_office) < absf((b[0] as Vector2).x - by_office))
		var used := []
		for run: Array in runs:
			if used.size() >= porters: break
			var k := used.size()
			if absf((run[-1] as Vector2).x - by_office) < absf((run[0] as Vector2).x - by_office): run.reverse()
			# Not on top of the master, nor of each other.
			if absf((run[0] as Vector2).x - by_office) < 7.0: continue
			if used.any(func(x): return absf(x - (run[0] as Vector2).x) < 2.5): continue
			if not (blocked[main] as Floor).to_stand(run[0]): continue   # (not where a player on foot is put down)
			used.append((run[0] as Vector2).x)
			var porter := _actor("porter", "man_mundu", "porter", _seeded(base + 700 + k * 53, 0.0, .34), main, nav_main, run, origin)
			out.actors.append(porter)
			# Where he waits with the load at his feet: sellers walk round.
			var home: Vector2 = run[0]
			# And where he steps back to from a fast train: past the load behind him.
			var on := 1.0 if (run[mini(1, run.size() - 1)] as Vector2).x >= home.x else -1.0
			for way: Vector2 in [Vector2(.75, .8), Vector2(.7, .55), Vector2(.75, .3)]:
				var to := home + Vector2(way.x * on, way.y)
				if [.34, .67, 1.0].all(func(k): return _walkable(home.lerp(to, k), blocked[main])):
					porter.aside = nav_main.point(to, origin) - nav_main.point(home, origin)
					break
			blocked[main].append(Rect2(home.x - 1.0, home.y - .7, 2.0, 2.0))

	# ---- sellers on their beats: both kinds on the main platform, one on each of the others
	var sellers := 0
	var limit: int = {"major": 6, "town": 3, "small": 1}.get(tier, 1 if station.get("major", false) else 0)
	if quiet: limit = 0
	var order: Array = navs.keys()
	order.erase(main); order.push_front(main)
	for road: String in order:
		if sellers >= limit: break
		var nav = navs[road]
		var beats := _beats(nav, blocked[road], 1.3)
		var want := 2 if road == main and tier != "small" else 1
		for k in mini(want, beats.size()):
			if sellers >= limit: break
			var role := "tea" if (sellers + posmod(base, 2)) % 2 == 0 else "snack"
			if sellers >= 2 and sellers % 3 == 2: role = "drinks"   # (the third and the sixth sell bottles from a bucket)
			var who := base + 500 + sellers * 37
			out.actors.append(_actor(role, "man_mundu" if posmod(who / 3, 3) != 0 else "man_trousers", "vendor", _seeded(who, 0.0, .34), road, nav, beats[k], origin))
			sellers += 1

	# ---- passengers who cannot stand still: they stroll a stretch of the platform, further
	# back than the sellers, and wait a good while at each end
	var strollers: int = {"major": 4, "town": 2, "small": 1}.get(tier, 0)
	if quiet: strollers = 0
	for road: String in order:
		if strollers <= 0: break
		var nav = navs[road]
		var walks := _beats(nav, blocked[road], 2.4, 44.0)
		for k in mini(2 if road == main else 1, walks.size()):
			if strollers <= 0: break
			var who := base + 1500 + strollers * 41
			var figure: String = ["woman_sari", "man_office", "woman_churidar", "elder_mundu", "man_phone", "woman_bag", "man_trousers"][posmod(who / 5, 7)]
			out.actors.append(_actor("stroller", figure, "", who, road, nav, walks[mini(k + 1, walks.size() - 1)], origin))
			strollers -= 1

	# ---- the cleaners, each with a long broom, slowly along a platform: at a big station two, not on the same one
	var sweepers: int = {"major": 2, "town": 1}.get(tier, 0)
	for i in order.size():
		if sweepers <= 0: break
		var road: String = order[(i + posmod(base, order.size())) % order.size()]
		var walks := _beats(navs[road], blocked[road], 1.9, 40.0)
		if walks.is_empty(): continue
		var who := base + 2300 + sweepers * 43
		out.actors.append(_actor("sweeper", "man_trousers" if posmod(who, 3) != 0 else "woman_churidar", "sweeper", who, road, navs[road], walks[mini(2, walks.size() - 1)], origin))
		sweepers -= 1

	# ---- a stray dog that trots a stretch of the main platform and stands about
	if STRAYS and ((tier == "major" or tier == "town") or (tier == "small" and posmod(base, 2) == 0)):
		var runs := _beats(nav_main, blocked[main], 2.8, 52.0)
		if not runs.is_empty():
			out.actors.append(_actor("stray", "", "", base + 1900, main, nav_main, runs[runs.size() - 1], origin))

	# ---- people seeing somebody off: they stand near the edge and wave as the train pulls out
	var wavers: int = {"major": 5, "town": 3, "small": 1}.get(tier, 0)
	if quiet: wavers = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = base + 4242
	for road: String in order:
		var nav = navs[road]
		var here := 2 if road == main else 1
		for attempt in 14:
			if wavers <= 0 or here <= 0: break
			var spot := Vector2((nav.start + nav.end) * .5 + rng.randf_range(-.8, .8) * minf(150.0, (nav.end - nav.start) * .5 - 6.0), EDGE + rng.randf_range(1.5, minf(2.3, nav.width - .6)))
			if not _clear(nav, spot, blocked[road], .55): continue
			var who := base + 900 + wavers * 71
			var figure: String = ["woman_churidar", "man_trousers", "man_mundu", "woman_churidar", "man_mundu"][posmod(who / 7, 5)]
			var waver := _actor("waver", figure, "waver" if figure == "woman_churidar" else "vendor", _seeded(who, 0.0, .34), road, nav, [spot], origin)
			waver.face = (-(waver.out as Vector3)).rotated(Vector3.UP, rng.randf_range(-.35, .35))
			out.actors.append(waver)
			blocked[road].append(Rect2(spot.x - .5, spot.y - .5, 1.0, 1.0))
			wavers -= 1; here -= 1

	# ---- a dog asleep out of the way, crows where the platform is open
	out.extras = _extras(world, station, navs, main, blocked, base, origin, tier)
	if quiet: out.extras = out.extras.filter(func(extra): return extra.kind != "trolley")
	out.extras.append_array(stalls)
	out.extras.append_array(sleepers)

	# Whoever has no shed over them gets wet in the rain, as the waiting crowd does.
	var runs_cache := {}
	for actor: Dictionary in out.actors:
		actor.open = not preload("res://game/weather_umbrellas.gd").covered(graph, station, actor.road, actor.s, actor.lateral, runs_cache)
	var box := AABB()
	var first := true
	for actor: Dictionary in out.actors:
		for p: Vector3 in actor.path:
			if first: box = AABB(p, Vector3.ZERO); first = false
			else: box = box.expand(p)
	for extra: Dictionary in out.extras:
		if first: box = AABB(extra.at, Vector3.ZERO); first = false
		else: box = box.expand(extra.at)
	out.centre = box.get_center()
	out.radius = box.size.length() * .5 + 2.0
	return out

## Where the station building stands (absolute): the first planned building, else beside the first road.
static func _building(world, station: Dictionary) -> Vector3:
	for site: Dictionary in preload("res://game/station_building_places.gd").plans(world, station):
		if site.has("building"): return site.building
	var road: String = station.platform_tracks[0]
	var mid: float = world.graph.edges[road].length * .5
	var f: Vector3 = world.graph.tangent(road, mid, 1)
	var left := 0.0
	for detail in station.get("operating_roads", []): left = minf(left, detail.offset)
	return world.graph.position(road, mid) + f.cross(Vector3.UP) * (left - 26.0)

## An id near `from` whose way of standing (the shader's rnd.w) lies in [low, high): the
## master stands with his hands behind his back, the pointsman, porters and sellers with their
## arms loose (a hand on the hip or folded arms would fight with what they hold), a stall
## keeper with his hands together in front.
static func _seeded(from: int, low: float, high: float) -> int:
	var id := absi(from) % 1000000
	for i in 400:
		var way := fposmod(Figures.seed_of(id + i) * 313.3 + .5, 1.0)
		if way >= low and way < high: return id + i
	return id

## One face's floor: the walker's map (platform_navigation.gd `allowed`, the same answer) with
## its obstacles sorted into four-metre cells, and the places taken by whoever is planned so
## far. (Asking the map itself walks every obstacle of the platform for each spot: a big
## station's plan took 0.2 s of its build.)
class Floor:
	const CELL := 4.0
	var nav
	var cells := {}
	## Where nobody is planned to stand (somebody may walk through): where a player on foot
	## is put down on this platform (game/trackside_start.gd platform_spot).
	var kept: Array[Rect2] = []
	func _init(of) -> void:
		nav = of
		for r: Rect2 in of.obstacles: append(r)
		var middle: float = (of.start + of.end) * .5
		for offset: float in [0.0, 6.0, -6.0, 12.0, -12.0, 24.0, -24.0, 48.0, -48.0, 90.0, -90.0]:
			var landing: Dictionary = preload("res://game/platform_camera.gd").spectator_point(of, middle + offset)
			if landing.is_empty(): continue
			var point: Vector2 = landing.point
			if of.obstacles.any(func(r): return r.grow(.8).has_point(point)): continue
			kept.append(Rect2(point.x - 2.6, EDGE, 5.2, of.width))
			break
	func append(r: Rect2) -> void:
		for c in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
			if not cells.has(c): cells[c] = []
			cells[c].append(r)
	func is_free(spot: Vector2) -> bool:
		if spot.x < nav.start + Nav.RADIUS or spot.x > nav.end - Nav.RADIUS: return false
		if spot.y < EDGE + Nav.RADIUS or spot.y > EDGE + nav.width - Nav.RADIUS: return false
		# (Where another track takes the back of the floor. Asked with the line into Chennai only: elsewhere everybody stays where he was.)
		if Bands.chennai() and not nav._floor.is_empty() and spot.y > nav.floor_end(spot.x, spot.x) - Nav.RADIUS: return false
		for r: Rect2 in cells.get(floori(spot.x / CELL), []):
			if r.has_point(spot): return false
		return true
	## Free, and not where a player on foot is put down.
	func to_stand(spot: Vector2) -> bool:
		for r: Rect2 in kept:
			if r.has_point(spot): return false
		return is_free(spot)

## Where a player who chooses the station itself is put down on foot
## (persistence/railway_times.gd station_spot: the spectator's point nearest the station's
## origin, a place every eight metres of every platform, then the first clear spot beside it):
## kept clear of everybody who stands, as the middle of each platform is.
static func _keep_station_spot(station: Dictionary, navs: Dictionary, blocked: Dictionary) -> void:
	if not station.has("origin"): return
	var origin: Vector3 = station.origin
	var best_road := ""
	var best := Vector2.ZERO
	var score := INF
	for road: String in navs:
		var nav = navs[road]
		var floor: Floor = blocked[road]
		for s in range(ceili(nav.start + 2), floori(nav.end - 2), 8):
			var found := false
			for lateral: float in [EDGE + nav.width * .68, 2.9, 2.6]:
				for offset: float in [0.0, .3, -.3, .6, -.6]:
					var p := Vector2(s + offset, lateral)
					if found or not floor.is_free(p): continue
					found = true
					var d: float = (nav.point(p) + Vector3.UP * 1.65).distance_squared_to(origin)
					if d < score: score = d; best = p; best_road = road
	if best_road == "": return
	var nav = navs[best_road]
	var point := best
	for offset: float in [0.0, 1.0, -1.0, 2.0, -2.0, 4.0, -4.0, 6.0, -6.0]:
		var p := best + Vector2(offset, 0)
		if nav.allowed(p) and not nav.obstacles.any(func(r): return r.grow(.8).has_point(p)):
			point = p
			break
	(blocked[best_road] as Floor).kept.append(Rect2(point.x - 2.6, EDGE, 5.2, nav.width))

## A place to stand, or to stand something.
static func _free(_nav, spot: Vector2, taken: Floor) -> bool:
	return taken.to_stand(spot)

## A place to walk through: free, with a hand's breadth more either side than the walker's own
## map asks (a seller passes people at arm's length, not shoulder through shoulder).
static func _walkable(spot: Vector2, taken: Floor) -> bool:
	return taken.is_free(spot) and taken.is_free(spot + Vector2(0, .16)) and taken.is_free(spot - Vector2(0, .16)) and taken.is_free(spot + Vector2(.16, 0)) and taken.is_free(spot - Vector2(.16, 0))

## The master's two spots: where he waits (well back) and where he shows the flag (two steps
## from the edge), a few metres along from his door, clear of everybody.
static func _master(nav, by_office: float, taken: Floor) -> Dictionary:
	var show := EDGE + minf(1.9, nav.width * .42)
	var rest := minf(EDGE + nav.width - 1.0, show + 2.6)
	if nav.width > 6.0: rest = minf(rest, EDGE + nav.width * .5 - .7)   # this side of the columns
	for offset: float in [3.0, -3.0, 4.5, -4.5, 6.0, -6.0, 8.0, -8.0, 1.5, -1.5, 10.0, -10.0, 13.0, -13.0]:
		var s := by_office + offset
		var ok := true
		var steps := maxi(2, ceili((rest - show) / .3))
		for i in steps + 1:
			if not _free(nav, Vector2(s, lerpf(rest, show, float(i) / steps)), taken): ok = false; break
		if not ok: continue
		taken.append(Rect2(s - .9, EDGE, 1.8, rest - EDGE + .5))   # (to the coping: no seller crosses in front of the flag)
		taken.append(Rect2(s - 2.6, EDGE, 5.2, 2.5))   # (and the sellers' lanes stop short of him)
		return {path = [Vector2(s, rest), Vector2(s, show)]}
	return {}

## Beats along one face: runs of free floor in the lanes behind the coping, weaving from lane
## to lane round people and things, cut into lengths of at most `longest`, nearest the middle
## of the platform first. Each is [Vector2(s, lateral)] a metre apart.
static func _beats(nav, taken: Floor, prefer: float, longest: float = BEAT) -> Array:
	var lanes := []
	for lane: float in LANES:
		if lane <= nav.width - .45: lanes.append(EDGE + lane)
	lanes.sort_custom(func(a, b): return absf(a - EDGE - prefer) < absf(b - EDGE - prefer))
	var runs := []
	var run := []
	var s: float = nav.start + 2.0
	while s <= nav.end - 2.0:
		var chosen := -1.0
		if not run.is_empty():
			var last: Vector2 = run[-1]
			if _walkable(Vector2(s, last.y), taken): chosen = last.y
			else:
				# Step across to the nearest lane that is free here and half-way here.
				var options: Array = lanes.duplicate()
				options.sort_custom(func(a, b): return absf(a - last.y) < absf(b - last.y))
				for lane: float in options:
					if absf(lane - last.y) > .8: break
					if _walkable(Vector2(s, lane), taken) and _walkable(Vector2(s - .5, (lane + last.y) * .5), taken): chosen = lane; break
		else:
			for lane: float in lanes:
				if _walkable(Vector2(s, lane), taken): chosen = lane; break
		if chosen < 0.0:
			if run.size() >= int(MIN_BEAT): runs.append(run)
			run = []
		else:
			run.append(Vector2(s, chosen))
			if run.size() > int(longest):
				runs.append(run)
				run = []
				s += 3.0   # a gap, so two sellers never meet end to end
		s += 1.0
	if run.size() >= int(MIN_BEAT): runs.append(run)
	var mid: float = (nav.start + nav.end) * .5
	runs.sort_custom(func(a, b): return absf(((a[0] as Vector2).x + (a[-1] as Vector2).x) * .5 - mid) < absf(((b[0] as Vector2).x + (b[-1] as Vector2).x) * .5 - mid))
	for r: Array in runs:
		# Ease the steps between lanes (kept only where the eased spot is free too).
		var eased := []
		for i in r.size():
			var sum := 0.0; var n := 0
			for j in range(maxi(0, i - 2), mini(r.size(), i + 3)): sum += (r[j] as Vector2).y; n += 1
			var p := Vector2((r[i] as Vector2).x, sum / n)
			eased.append(p if _walkable(p, taken) else r[i])
		# (One spot eased and the next not may lie farther apart than either way was before: back to that.)
		for turn in 4:
			for i in range(1, r.size()):
				if absf((eased[i] as Vector2).y - (eased[i - 1] as Vector2).y) > .8: eased[i] = r[i]; eased[i - 1] = r[i - 1]
		for i in r.size(): r[i] = eased[i]
	return runs

static func _actor(role: String, figure: String, variant: String, id: int, road: String, nav, spots: Array, origin: Vector3) -> Dictionary:
	var path := PackedVector3Array()
	var cum := PackedFloat32Array()
	var length := 0.0
	var gap := 0.0
	for spot: Vector2 in spots:
		var p: Vector3 = nav.point(spot, origin)
		if not path.is_empty(): length += path[-1].distance_to(p)
		path.append(p); cum.append(length)
		gap += spot.y
	var middle: Vector2 = spots[spots.size() / 2]
	var forward: Vector3 = nav.graph.tangent(road, middle.x, 1)
	var away: Vector3 = forward.cross(Vector3.UP) * nav.side
	away = Vector3(away.x, 0, away.z).normalized()
	return {role = role, figure = figure, variant = variant, id = id, road = road, path = path, cum = cum,
		out = away, gap = gap / spots.size(), face = -away, s = middle.x, lateral = middle.y, spots = spots}

## Things that are not people: {kind, at: Vector3 (relative to origin), facing: Vector3, seed}.
static func _extras(world, station: Dictionary, navs: Dictionary, main: String, blocked: Dictionary, base: int, origin: Vector3, tier: String) -> Array:
	var extras := []
	var rng := RandomNumberGenerator.new()
	rng.seed = base + 9001
	# A dog asleep against the back of the platform (two at a big station).
	var dogs: int = {"major": 2, "town": 1, "small": 1, "halt": posmod(base, 2)}.get(tier, 0)
	for road: String in navs:
		if dogs <= 0: break
		var nav = navs[road]
		for attempt in 12:
			var spot := Vector2(rng.randf_range(nav.start + 20.0, nav.end - 20.0), EDGE + nav.width - rng.randf_range(.55, .9))
			if nav.width > 7.0: spot.y = EDGE + nav.width * .5 + (-.75 if attempt % 2 == 0 else .75)   # by a column row
			if not _clear(nav, spot, blocked[road], .75): continue
			var along: Vector3 = nav.graph.tangent(road, spot.x, 1)
			extras.append({kind = "dog", at = nav.point(spot, origin), facing = Vector3(along.x, 0, along.z).normalized().rotated(Vector3.UP, rng.randf_range(-.6, .6) + (PI if rng.randf() < .5 else 0.0)), seed = rng.randf(), road = road})
			blocked[road].append(Rect2(spot.x - .7, spot.y - .5, 1.4, 1.0))
			dogs -= 1
			break
	# Under the sheds: the hands of the station clock, and the fans' blades (the clock's drum and
	# the fans' rods and motors are the station's own: station_dressing.gd leaves these parts to us).
	if tier != "halt" and tier != "" and _dressed:
		var graph = world.graph
		for face: Dictionary in Bands.faces(station):
			if not Bands.usable(face) or (face.island and not face.primary): continue
			var runs: Array = Civil.shed_runs(graph, station, face)
			if runs.is_empty(): continue
			var road: String = face.edge
			var side: float = face.platform_side
			var width: float = face.platform_width
			var lateral: float = EDGE + (width if face.island else width * .5)
			var mid_s: float = preload("res://game/station_furniture.gd").middle_of(graph.edges[road])
			for run: Array in runs:
				for s: float in run:
					if absf(s - mid_s) >= 6.0: continue
					var f: Vector3 = graph.tangent(road, s, 1)
					var centre: Vector3 = graph.position_relative(road, s, origin) + f.cross(Vector3.UP) * side * lateral + f * Civil.Dressing.CLOCK_ARM + Vector3.UP * (1.26 + 3.35)
					for z: float in [-1.0, 1.0]:
						for hour in 2:
							extras.append({kind = "hand", at = centre + f * z * .0695, facing = f * z, seed = float(hour), road = road})
			# Crows along the ridge of the shed, in ones and twos.
			var half: float = (width * 2.0 + 1.0 if face.island else minf(5.0, width + 1.0)) * .5
			var rise: float = minf(half * (.24 if tier == "major" else .2), .9)
			for run: Array in runs:
				for s: float in run:
					if rng.randf() > .12: continue
					for n in 1 + int(rng.randf() < .45):
						var at_s: float = s + rng.randf_range(-5.0, 5.0)
						var f: Vector3 = graph.tangent(road, at_s, 1)
						var ridge: Vector3 = graph.position_relative(road, at_s, origin) + f.cross(Vector3.UP) * side * lateral + Vector3.UP * (Civil.TIE + rise + .012)
						extras.append({kind = "crow", at = ridge, facing = Vector3(f.x, 0, f.z).normalized().rotated(Vector3.UP, (PI * .5 if rng.randf() < .5 else -PI * .5) + rng.randf_range(-.5, .5)), seed = rng.randf(), road = road, perched = true, gap = lateral})
			# Pigeons on the tie beams under the shed, in ones, twos and threes, looking down the platform.
			for run: Array in runs:
				for s: float in run:
					if rng.randf() > .16: continue
					var f: Vector3 = graph.tangent(road, s, 1)
					var across: Vector3 = f.cross(Vector3.UP) * side
					var x := rng.randf_range(.5, maxf(.6, half - .7)) * (1.0 if rng.randf() < .5 else -1.0)
					for n in 1 + rng.randi_range(0, 2):
						var beam: Vector3 = graph.position_relative(road, s, origin) + across * (lateral + x + n * .17 * signf(x)) + Vector3.UP * (Civil.TIE - .008)
						extras.append({kind = "crow", at = beam, facing = Vector3(f.x, 0, f.z).normalized() * (1.0 if rng.randf() < .5 else -1.0), seed = 2.0 + rng.randf(), road = road, pigeon = true})
			var hung: Dictionary = Civil.shed_hangings(graph, station, face)
			var taken: Array = hung.boards + hung.screens
			var k := 0
			for s: float in Civil.shed_bays(graph, station, face):
				k += 1
				if k % 2 == 1 or taken.any(func(x): return absf(float(x) - s) < 1.0) or Civil.near_bridge(graph, station, road, s, -20, 32): continue
				var r: Vector3 = graph.tangent(road, s, 1).cross(Vector3.UP) * side
				var top: Vector3 = graph.position_relative(road, s, origin) + r * (lateral + maxf(0.0, minf(.9, (width * 2.0 if face.island else width) * .5 - .8))) + Vector3.UP * (Civil.TIE - .06)
				extras.append({kind = "fan", at = top - Vector3.UP * .75, facing = Vector3.FORWARD, seed = fposmod(s * .37 + float(base % 97) * .13, 1.0), road = road})
	# Moths round the lamps of the open platforms at night: a small cloud under each lamp head of
	# every other post (station_lighting.gd stands the posts; the same places, worked out again).
	if not station.get("through_halt", false) and station.get("passenger_open", true) and str(station.code) != "VRLR":
		var graph = world.graph
		var Lighting := preload("res://game/station_lighting.gd")
		var seen := []
		var nth := 0
		for face: Dictionary in Bands.faces(station):
			if not Bands.usable(face): continue
			var road: String = face.edge
			var mid: float = preload("res://game/station_furniture.gd").middle_of(graph.edges[road])
			var span: Vector2 = preload("res://sim/berth_clearance.gd").platform_span(world, road)
			var half_platform: float = (span.y - span.x) * .5
			var board_mid: float = (span.x + span.y) * .5
			var boards := [board_mid - maxf(0, half_platform - 28), board_mid + maxf(0, half_platform - 28)]
			for s: float in Lighting.post_positions(span, mid, 180.0):
				if Civil.near_bridge(graph, station, road, s, -16, 28) or boards.any(func(b): return absf(s - b) < 5.0): continue
				var forward: Vector3 = graph.tangent(road, s, 1)
				var right: Vector3 = forward.cross(Vector3.UP)
				var top: Vector3 = graph.position_relative(road, s, origin) + right * float(face.platform_side) * (EDGE + float(face.platform_width) * .5) + Vector3.UP * (1.26 + Lighting.POST_HEIGHT)
				if seen.any(func(p): return (p as Vector3).distance_squared_to(top) < 16.0): continue
				seen.append(top)
				nth += 1
				if nth % 2 == 0: continue
				for x: float in [-Lighting.ARM, Lighting.ARM]:
					extras.append({kind = "moths", at = top + right * x - Vector3.UP * .22, facing = Vector3(forward.x, 0, forward.z).normalized(), seed = rng.randf(), road = road})
	# A parcel trolley, loaded, against the back of the main platform near the office.
	if tier == "major" or tier == "town":
		var nav = navs[main]
		var office: float = clampf(Bands.closest_s(nav.graph, main, _building(world, station)), nav.start + 12.0, nav.end - 12.0)
		var placed := false
		for step in 18:
			for way: float in [-1.0, 1.0]:
				for back: float in [.8, 1.25, 1.8]:
					if placed: break
					var spot := Vector2(office + way * (10.0 + step * 3.0), EDGE + nav.width - back)
					if nav.width > 7.0: spot.y = EDGE + nav.width * .5 - back - .3   # this side of the columns
					if not _clear(nav, spot, blocked[main], 1.1): continue
					var along: Vector3 = nav.graph.tangent(main, spot.x, 1)
					extras.append({kind = "trolley", at = nav.point(spot, origin), facing = Vector3(along.x, 0, along.z).normalized() * way, seed = rng.randf(), road = main})
					blocked[main].append(Rect2(spot.x - 1.6, spot.y - .7, 3.2, 1.4))
					placed = true
	# Crows on the open ends of the platforms, in twos and threes.
	var flocks: int = {"major": 4, "town": 3, "small": 2}.get(tier, 1)
	for road: String in navs:
		var nav = navs[road]
		for attempt in 8:
			if flocks <= 0: break
			var end := -1.0 if attempt % 2 == 0 else 1.0
			var s0: float = (nav.start + nav.end) * .5 + end * rng.randf_range(.55, .92) * (nav.end - nav.start) * .5
			var spot := Vector2(s0, EDGE + rng.randf_range(1.2, maxf(1.3, nav.width - 1.0)))
			if not _clear(nav, spot, blocked[road], 1.6): continue
			var flock := 2 + rng.randi_range(0, 2)
			for k in flock:
				var each := spot + Vector2(rng.randf_range(-1.1, 1.1), rng.randf_range(-.7, .7))
				if not _clear(nav, each, blocked[road], .3): continue
				var along: Vector3 = nav.graph.tangent(road, each.x, 1)
				var away: Vector3 = along.cross(Vector3.UP) * nav.side
				extras.append({kind = "crow", at = nav.point(each, origin), facing = Vector3(along.x, 0, along.z).normalized().rotated(Vector3.UP, rng.randf_range(-PI, PI)), seed = rng.randf(), road = road,
					away = Vector3(away.x, 0, away.z).normalized(), gap = each.y})
			blocked[road].append(Rect2(spot.x - 2.0, spot.y - 1.4, 4.0, 2.8))
			flocks -= 1
	return extras

## Free, and nothing planned or standing within `margin` either.
static func _clear(nav, spot: Vector2, taken: Floor, margin: float) -> bool:
	for offset: Vector2 in [Vector2.ZERO, Vector2(margin, 0), Vector2(-margin, 0), Vector2(0, margin * .6), Vector2(0, -margin * .6)]:
		if not _free(nav, spot + offset, taken): return false
	return true

## People asleep at night: [{kind "sleeper", at, facing, seed, road}]. Planned before anybody
## walks, so that no beat is laid over them.
static func _sleepers(station: Dictionary, navs: Dictionary, main: String, blocked: Dictionary, base: int, origin: Vector3, tier: String) -> Array:
	var sleepers := []
	var rng := RandomNumberGenerator.new()
	rng.seed = base + 7007
	# People asleep at night along the back of the platforms, under the sheds, in twos and threes
	# (game/platform_life.gd shows them in the small hours only).
	var asleep: int = {"major": 16, "town": 8, "small": 3}.get(tier, 0)
	var shed_cache := {}
	for road: String in navs:
		var nav = navs[road]
		var floor: Floor = blocked[road]
		var groups := 0
		for attempt in 30:
			if asleep <= 0 or groups >= (5 if road == main else 3): break
			var s0: float = (nav.start + nav.end) * .5 + rng.randf_range(-1.0, 1.0) * minf(150.0, (nav.end - nav.start) * .5 - 8.0)
			var lateral: float = EDGE + nav.width - .5
			if nav.width > 7.0: lateral = EDGE + nav.width * .5 - .55
			if not preload("res://game/weather_umbrellas.gd").covered(nav.graph, station, road, s0, lateral, shed_cache): continue
			var made := 0
			for n in 1 + rng.randi_range(0, 2):
				var s := s0 + n * 2.15
				var ok := true
				for ds: float in [-.95, -.45, 0.0, .45, .95]:
					for dl: float in [-.22, .1]:
						if not floor.to_stand(Vector2(s + ds, lateral + dl)): ok = false
				if not ok or asleep <= 0: continue
				var along: Vector3 = nav.graph.tangent(road, s, 1)
				sleepers.append({kind = "sleeper", at = nav.point(Vector2(s, lateral), origin), facing = Vector3(along.x, 0, along.z).normalized() * (1.0 if rng.randf() < .7 else -1.0), seed = rng.randf(), road = road})
				floor.append(Rect2(s - 1.0, lateral - .45, 2.0, .9))
				asleep -= 1; made += 1
			if made > 0: groups += 1
	return sleepers
