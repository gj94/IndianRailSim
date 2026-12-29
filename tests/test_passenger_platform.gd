extends RefCounted
## People who have got off walk away along the platform (game/passenger_platform.gd): worked out ten times a
## second, drawn in every frame; and only those who can be drawn are asked for (game/passenger_crowd.gd).
const Platform := preload("res://game/passenger_platform.gd")
const Layout := preload("res://sim/layouts/kerala_coast.gd")
static var _world: RailWorld

func _people(count: int) -> Platform:
	if _world == null: _world = Layout.build_traffic()
	var platform := Platform.new()
	var road := "ERS_P3"; var length: float = _world.graph.edges[road].length
	var side := 1
	for s in [1, -1]: if not platform.landing(_world, road, length * .5, s, 1).is_empty(): side = s; break
	for i in count:
		var berth := platform.landing(_world, road, length * .5 + float(i % 40) * 2.0 - 40.0, side, i)
		if not berth.is_empty(): platform.remember(str(i), i, berth, 100.0, 100.0)
	return platform

func test_they_walk_smoothly_to_their_place_and_stand() -> Variant:
	var platform := _people(60)
	if platform.departures.size() < 50: return "only %d got off" % platform.departures.size()
	var before := {}; var way := {}; var at := Vector3.ZERO
	for q: Dictionary in platform.departures.values(): at = q.nav.point(q.point); break
	for frame in 60 * 30:
		var now := 100.0 + frame / 60.0
		for a: Dictionary in platform.actors(now, Vector3.ZERO, at):
			if before.has(a.id):
				var step: float = before[a.id].pose.origin.distance_to(a.pose.origin)
				if step > 1.6 / 60.0 + .002: return "%d jumps %.3f m in a frame, %.2f s after getting off" % [a.id, step, now - 100.0]
				if before[a.id].pose.basis.z.angle_to(a.pose.basis.z) > .5: return "%d turns at once" % a.id
				if a.cycles < before[a.id].cycles - .0001: return "%d walks backwards" % a.id
				way[a.id] = float(way.get(a.id, 0.0)) + step
			before[a.id] = a
	if way.values().filter(func(v): return v > 3.0).size() < 40: return "they do not walk away: %s" % [way.values().slice(0, 9)]
	for q: Dictionary in platform.departures.values():
		if not q.nav.allowed(q.point): return "somebody walked off the platform"
	return true

func test_a_shift_of_the_origin_moves_nobody() -> Variant:
	var platform := _people(20); var at := Vector3.ZERO
	for q: Dictionary in platform.departures.values(): at = q.nav.point(q.point); break
	for i in 90: platform.actors(100.0 + i / 60.0, Vector3.ZERO, at)
	var here := platform.actors(101.51, Vector3.ZERO, at); var shift := Vector3(512, 0, -1024)
	var there := platform.actors(101.51, shift, at - shift)
	if here.size() != there.size() or here.is_empty(): return "%d people, then %d" % [here.size(), there.size()]
	for i in here.size():
		if here[i].pose.origin.distance_to(there[i].pose.origin + shift) > .005: return "somebody moved by %.3f m" % here[i].pose.origin.distance_to(there[i].pose.origin + shift)
	return true

## Those left out are beyond `worth`, and still get to where they were going.
func test_those_too_far_to_be_drawn_are_left_out_and_walk_on() -> Variant:
	var near := _people(60); var all := _people(60); var at := Vector3.ZERO
	for q: Dictionary in near.departures.values(): at = q.nav.point(q.point); break
	for i in 60 * 12:
		var now := 100.0 + i / 60.0
		var some := near.actors(now, Vector3.ZERO, at, 12.0); var everybody := all.actors(now, Vector3.ZERO, at)
		if i % 60 != 59: continue
		var ids := some.map(func(a): return a.id)
		for a: Dictionary in everybody:
			if a.distance < 11.0 * 11.0 and a.id not in ids: return "somebody %.1f m away is missing" % sqrt(a.distance)
		# (One may be held up behind another for a second where they would be for a tenth; on the whole they keep up.)
		var apart := near.departures.keys().map(func(k): return near.departures[k].point.distance_to(all.departures[k].point)); apart.sort()
		if apart[apart.size() / 2] > 2.5 or apart[-1] > 8.0: return "the far ones do not keep up: %s" % [apart.slice(-9)]
	return true

## A row of pillars across most of the way: people go round it and round each other, and nobody dissolves in front of you.
func test_nobody_stays_behind_a_pillar_or_dissolves_before_you() -> Variant:
	var platform := _people(40); var nav = null; var middle := 0.0; var eye := Vector3.ZERO
	for q: Dictionary in platform.departures.values(): nav = q.nav; middle = (nav.start + nav.end) * .5; break
	for key in platform.departures.keys():
		var q: Dictionary = platform.departures[key]; q.point = Vector2(middle + 20.0 + fposmod(q.id * .37, 7.0), 2.5 + fposmod(q.id * .21, 1.6)); eye = nav.point(q.point)
		if not nav.clear(q.point): platform.departures.erase(key)   # (inside a stall that stands there)
	if platform.departures.size() < 15: return "only %d have room to start" % platform.departures.size()
	nav.obstacles.append(Rect2(middle + 17.0, 2.02, .5, minf(2.2, nav.width - 1.0)))
	for i in 60 * 45:
		for a: Dictionary in platform.actors(100.0 + i / 60.0, Vector3.ZERO, eye):
			if a.fade < 1.0 and a.distance < 400.0 and not platform.departures[str(a.id)].stands: return "%d dissolves %.0f m from you" % [a.id, sqrt(a.distance)]
	var behind: Array = platform.departures.values().filter(func(q): return q.point.x > middle + 17.0)
	return true if behind.size() <= 2 else "%d of %d still behind the pillar after 45 s" % [behind.size(), platform.departures.size()]
