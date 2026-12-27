extends RefCounted
## How the waiting crowd moves about (game/platform_crowd_moves.gd): back from the edge while a
## fast train passes, under the roof in rain, and home again, never through each other or anything.
const Plan := preload("res://game/platform_crowd_plan.gd")
const Moves := preload("res://game/platform_crowd_moves.gd")
const Bands := preload("res://game/station_platform_bands.gd")
const CrowdView := preload("res://game/platform_crowd_view.gd")
const Umbrellas := preload("res://game/weather_umbrellas.gd")
const Nav := preload("res://game/platform_navigation.gd")
const Pack := preload("res://sim/service_pack.gd")
static var _world = null
static var _made := {}

func world():
	if _world == null:
		_world = Pack.build(JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-coast-overtakes-v2.json"))).world
	return _world

## A station's crowd as the builder lists it (game/geographic_railway_chunk.gd), planned.
func moves(code: String) -> Moves:
	if _made.has(code): return _made[code]
	var w = world()
	var st: Dictionary = w.stations.filter(func(s): return s.code == code)[0]
	var m := Moves.new()
	m.setup(w, st, st.origin)
	var plan: Dictionary = Plan.plan(w.graph, st)
	var count := 0
	for road: String in plan:
		var face: Dictionary = Bands.face(st, road)
		var cache := {}
		for item: Dictionary in plan[road]:
			var forward: Vector3 = w.graph.tangent(road, item.s, 1)
			var out: Vector3 = forward.cross(Vector3.UP) * float(face.platform_side)
			var lateral: float = 2.02 + float(face.platform_width) * .5 + float(item.across)
			var at: Vector3 = w.graph.position_relative(road, item.s, st.origin) + out * lateral + Vector3.UP * 1.27
			var id: int = hash(code + road) + count * 7919
			m.add(id, CrowdView.figure_of(id, item.get("seated", false)), road, item.get("seated", false), not Umbrellas.covered(w.graph, st, road, item.s, lateral, cache), Vector2(item.s, lateral), Transform3D(Basis.looking_at(-out), at), out, forward, not item.bags.is_empty())
			count += 1
	m.plan_steps()
	m.plan_shelter()
	_made[code] = m
	print("CROWDMOVES %s: %d people, %d in the open, %d go in, span %.0f s, planned in %.0f ms" % [code, m.people.size(), m.people.filter(func(p): return p.open and not p.seated).size(), m.movers.size(), m.span, m.plan_msec])
	return m

const CODES := ["ERS", "TVC", "AMPA", "ALLP"]

func test_people_near_the_edge_have_room_to_step_back():
	for code in CODES:
		var m := moves(code)
		var near := 0; var free := 0
		for p in m.people:
			if p.seated or p.home.y > 2.02 + 1.6: continue
			near += 1
			if p.room > .3: free += 1
		if near > 0 and free < near * .6: return "%s: %d of %d people near the edge can step back" % [code, free, near]
	return true

func test_stepping_back_nobody_comes_too_near_another_or_into_a_thing():
	for code in CODES:
		var m := moves(code)
		for road in m.by_road:
			var nav := Nav.new(world(), road)
			var things := Moves._things(nav)
			var here: Array = m.by_road[road]
			for p: Moves.Person in here:
				if p.room <= 0.0: continue
				var to: Vector2 = p.home + p.way * p.room
				if to.y > 2.02 + nav.width: return "%s %s: off the platform" % [code, road]
				for r in things:
					if r.has_point(to) and not r.has_point(p.home): return "%s %s: steps back into something at %.1f" % [code, road, p.home.x]
				# (Anybody may have gone any part of their own way at that moment.)
				for q: Moves.Person in here:
					if q == p or absf(q.home.x - p.home.x) > 4.0: continue
					for i in 6:
						for j in 6:
							var a: Vector2 = p.home + p.way * p.room * i / 5.0
							var b: Vector2 = q.home + q.way * q.room * j / 5.0
							if a.distance_to(b) < Moves.APART - .02 and a.distance_to(b) < p.home.distance_to(q.home) - .03: return "%s %s: %.2f m apart at %.1f" % [code, road, a.distance_to(b), p.home.x]
	return true

func test_places_from_the_rain_are_under_a_roof_and_apart():
	var going := 0
	for code in CODES:
		var m := moves(code)
		going += m.movers.size()
		var cache := {}
		for p in m.movers:
			var end: Vector2 = p.flat[-1]
			if not Umbrellas.covered(m.graph, m.station, p.road, end.x, end.y, cache): return "%s: a place in the rain at %.1f" % [code, end.x]
			if end.y < 2.02 + 1.3: return "%s: sheltering at the platform's edge" % code
			for q: Moves.Person in m.by_road[p.road]:
				if q == p: continue
				var there: Vector2 = q.flat[-1] if not q.route.is_empty() else q.home
				if there.distance_to(end) < Moves.APART - .12: return "%s: %.2f m between two under the roof at %.1f" % [code, there.distance_to(end), end.x]
	return true if going >= 20 else "only %d people go in from the rain at four stations" % going

func test_nobody_walks_through_anybody_or_anything_on_the_way_in():
	for code in CODES:
		var m := moves(code)
		for road in m.by_road:
			var walkers: Array = (m.by_road[road] as Array).filter(func(p): return not p.route.is_empty())
			if walkers.is_empty(): continue
			var things := Moves._things(Nav.new(world(), road))
			for p: Moves.Person in walkers:
				for q in p.flat:
					for r in things:
						if r.grow(-.12).has_point(q) and not r.has_point(p.home): return "%s %s: through a thing (%s) at %.1f, %.1f, from %s" % [code, road, r, q.x, q.y, p.home]
			var tau := 0.0
			var before := {}
			while tau < m.span:
				for i in walkers.size():
					var p: Moves.Person = walkers[i]
					var a := Moves._along(p, Moves.covered_at(tau - p.t0, p.length, p.pace))
					for q: Moves.Person in m.by_road[road]:
						if q.index <= p.index and not q.route.is_empty(): continue
						if q == p or absf(q.home.x - a.x) > 90.0: continue
						var b: Vector2 = q.home if q.route.is_empty() else Moves._along(q, Moves.covered_at(tau - q.t0, q.length, q.pace))
						var d := a.distance_to(b)
						var key := Vector2i(p.index, q.index)
						if d < .4 and d < before.get(key, p.home.distance_to(q.home)) - .02: return "%s %s: %.2f m apart %.1f s after the rain came" % [code, road, d, tau]
						before[key] = minf(d, before.get(key, INF))
				tau += .25
	return true

## Runs a crowd frame by frame: `trains` and `rain` are functions of the time.
func _run(m: Moves, from: float, seconds: float, trains: Callable, rain: Callable, watch: Callable) -> void:
	var t := from
	while t < from + seconds:
		m.step(t, trains.call(t), rain.call(t), 0.0, true)
		watch.call(t)
		t += 1.0 / 30.0

func test_a_fast_train_sends_them_back_and_they_come_home():
	var m := moves("TVC")
	m.settle(false); m.clock = -1.0
	var p: Moves.Person = null
	for q in m.people:
		if not q.seated and q.home.y < 2.02 + 1.0 and q.room > .7: p = q; break
	if p == null: return "nobody near the edge"
	var side: Vector3 = p.home_at - p.out * p.home.y
	var seen := {most = 0.0, brace = 0.0, jump = 0.0, last = p.at}
	var run := func(speed: float, start: float) -> void:
		seen.most = 0.0; seen.brace = 0.0
		var trains := func(t: float) -> Array:
			var nose: Vector3 = side + p.along * ((t - start) * speed - 250.0)
			return [[nose, nose - p.along * 400.0, speed, "", "X", nose, nose, nose, [p.road]]]
		_run(m, start, 250.0 / speed + 400.0 / speed + 16.0, trains, func(_t): return 0.0, func(_t):
			seen.most = maxf(seen.most, p.back); seen.brace = maxf(seen.brace, p.brace)
			seen.jump = maxf(seen.jump, seen.last.distance_to(p.at)); seen.last = p.at)
	run.call(33.0, 100.0)
	if seen.most < .4: return "stepped back only %.2f m from a train at 119 km/h" % seen.most
	if seen.brace < .6: return "did not brace (%.2f)" % seen.brace
	if p.at.distance_to(p.home_at) > .02: return "not home again after the train"
	if p.fwd.dot(p.home_face) < .98: return "home, but facing another way"
	if seen.jump > .06: return "moved %.2f m in a thirtieth of a second" % seen.jump
	run.call(5.0, 400.0)
	if seen.most > .01: return "stepped back from a train at walking pace"
	return true

## The ways in are worked out on a worker while a train may be running through: whoever has got a
## way but no clock yet steps back like anybody else (it was a script error, a frame lost).
func test_a_train_while_the_ways_in_are_still_being_worked_out():
	var m := moves("TVC")
	var p: Moves.Person = null
	for q in m.movers:
		if q.home.y < 2.02 + 1.5 and q.room > .5: p = q; break
	if p == null: return "nobody who goes in stands near the edge"
	var walks := m.walks; var movers := m.movers
	m.walks = []; m.movers = []; m.ready_shelter = false
	for q in movers: q.set_meta("clock", q.walk_in); q.walk_in = null
	m.settle(false); m.clock = -1.0
	var side: Vector3 = p.home_at - p.out * p.home.y
	var most := [0.0]
	_run(m, 100.0, 12.0, func(t: float) -> Array:
		var nose: Vector3 = side + p.along * ((t - 100.0) * 33.0 - 250.0)
		return [[nose, nose - p.along * 400.0, 33.0, "", "X", nose, nose, nose, [p.road]]], func(_t): return 0.0, func(_t): most[0] = maxf(most[0], p.back))
	for q in movers: q.walk_in = q.get_meta("clock"); q.remove_meta("clock")
	m.walks = walks; m.movers = movers; m.ready_shelter = true
	return true if most[0] > .3 else "stepped back only %.2f m" % most[0]

func test_rain_brings_them_in_and_dry_weather_out_again_without_a_jump():
	var m := moves("TVC")
	m.settle(false); m.clock = -1.0
	var seen := {jump = 0.0, last = {}, inside = 0}
	var watch := func(_t: float) -> void:
		for p in m.movers:
			seen.jump = maxf(seen.jump, p.at.distance_to(seen.last.get(p.index, p.at)))
			seen.last[p.index] = p.at
	_run(m, 1000.0, 5.0, func(_t): return [], func(_t): return 0.0, watch)
	_run(m, 1005.0, m.span + 12.0, func(_t): return [], func(_t): return .6, watch)
	for p in m.movers:
		if not p.covered or p.gone < p.length - .01: return "somebody is still on the way when all should be in"
		if p.moving: return "somebody under the roof does not come to rest"
	# (Half-way in the rain stops: back the way they came.)
	var from: float = 1005.0 + m.span + 12.0
	_run(m, from, Moves.DRY_WAIT + m.span + 12.0, func(_t): return [], func(_t): return 0.0, watch)
	for p in m.movers:
		if p.at.distance_to(p.home_at) > .02: return "somebody has not come out again"
	if seen.jump > .08: return "moved %.2f m in a thirtieth of a second" % seen.jump
	return true

func test_the_saved_walkers_map_does_not_depend_on_the_weather():
	# (persistence/ checks a saved place with nav.allowed(): it must not know who has moved.)
	var m := moves("TVC")
	m.settle(true); m.enrol()
	var p: Moves.Person = m.movers[0]
	var nav := Nav.new(world(), p.road)
	var there: Vector2 = p.flat[-1]
	var ok: bool = nav.allowed(there) and not nav.clear(there)
	m.settle(false); m.strike()
	return true if ok else "allowed %s, clear %s under somebody who has gone there" % [nav.allowed(there), nav.clear(there)]

## Somebody who gets off a train stands in the way in: the walker stops short of them, and goes on after.
func test_walkers_give_way_to_passengers():
	var m := moves("TVC")
	m.settle(false); m.clock = -1.0
	var p: Moves.Person = m.movers[0]
	for q in m.movers:
		if q.length > p.length: p = q
	var middle := Moves._point(p, p.length * .5)
	var least := [INF, false]
	m.strangers = PackedVector3Array([middle])
	_run(m, 2000.0, p.t0 + p.duration + 8.0, func(_t): return [], func(t): return .6 if t > 2001.0 else 0.0, func(_t):
		least[0] = minf(least[0], p.at.distance_to(middle))
		if p.walk_in.held: least[1] = true)
	var stopped: float = p.gone
	m.strangers = PackedVector3Array()
	_run(m, m.clock + .03, p.walk_in.span + 5.0, func(_t): return [], func(_t): return .6, func(_t): pass)
	if not least[1]: return "nobody stopped"
	if least[0] < .45: return "came within %.2f m of a passenger" % least[0]
	if stopped > p.length * .5: return "walked past the passenger"
	return true if p.gone >= p.length - .01 else "never went on"
