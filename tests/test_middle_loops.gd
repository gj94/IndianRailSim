extends RefCounted
## The loops between the mains whose points lead to both of them (Aluva, Kadalundi, Pattambi, Tirur, Tanur,
## Chengannur): a train standing on the loop from `standing` on is clear of both mains and holds the points no longer;
## one on a lead holds them to their full distance (Berth.short_of, RailWorld._train_near_switch, railcore near_point).
## With the full distance for both, a 475 m train at Aluva kept the home signal behind it as long as it stood.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Berth := preload("res://sim/berth_clearance.gd")
const Spacing := preload("res://tools/track_spacing.gd")

static func _railway() -> RailWorld:
	Kerala.todays_railway(false); Kerala.chennai_line = false # (measured at these six; the line into Chennai adds four)
	var w := Kerala.build(true)
	Kerala.todays_railway(true)
	return w

static func _loops(w: RailWorld) -> Array:
	return w.graph.switches.values().filter(func(p): return p.has("standing"))

## A 200 m train whose nearer end stands on `road`, `off` metres from the points.
static func _put(w: RailWorld, id: String, points: Dictionary, road: String, off: float) -> Train:
	var e: Dictionary = w.graph.edges[road]
	var t := Train.new(id, minf(200.0, e.length - off - 1.0))
	var away := 1 if e.a == points.id else -1
	w.place_train(t, road, off + t.length if away == 1 else e.length - off - t.length, away)
	t.automatic = false
	return t

func test_a_train_on_the_loop_lets_the_points_go_and_one_on_a_lead_does_not():
	var w := _railway()
	var asked := []
	for p: Dictionary in _loops(w):
		for row: Array in [[p.trunk, p.standing + 1.0, false], [p.trunk, p.standing - 1.0, true], [p.normal, p.clearance - 1.0, true], [p.reverse, p.clearance - 1.0, true]]:
			var t := _put(w, "T%d" % asked.size(), p, row[0], row[1])
			asked.append([t.id, p.id, row])
	var stations := {}
	for a: Array in asked: stations[a[1].get_slice("_", 0)] = true
	if stations.size() != 6: return "the loops of %s: rework this test" % [stations.keys()]
	w.dispatcher().enabled = false
	w.step(.05)
	var native: bool = w._core != null
	w._native_live = false
	for a: Array in asked:
		if w._train_near_switch(w.trains[a[0]], a[1]) != a[2][2]: return "%s: a train %.0f m out on %s %s" % [a[1], a[2][1], a[2][0], "does not hold the points" if a[2][2] else "holds the points"]
		if native and w._core.train_near_point(a[0], a[1]) != int(a[2][2]): return "%s: the native core says otherwise of a train %.0f m out on %s" % [a[1], a[2][1], a[2][0]]
	return true

## Every coach that can stand on the loop near the points against a coach anywhere beside it on another track.
func test_nobody_passing_on_a_main_touches_it():
	var w := _railway()
	var half := Spacing.half_width()
	var least := {}
	for p: Dictionary in _loops(w):
		var loop: Dictionary = w.graph.edges[p.trunk]
		var station: String = p.id.get_slice("_", 0)
		var beside := []
		for off in range(int(p.standing), int(p.clearance) + 30, 6):
			var s: float = off + Spacing.LONG * .5
			if loop.b == p.id: s = loop.length - s
			var body: PackedVector2Array = Spacing._coach(w.graph, p.trunk, s, half)
			var at: Vector3 = w.graph.position(p.trunk, s)
			if beside.is_empty():
				for id: String in w.graph.edges:
					if id in [p.trunk, p.normal, p.reverse]: continue
					var o: Dictionary = w.graph.edges[id]
					for k in range(0, int(o.length) + 1, 20):
						if w.graph.position(id, k).distance_to(at) < 150.0: beside.append(id); break
			for id: String in beside:
				var o: Dictionary = w.graph.edges[id]
				for k in range(int(Spacing.LONG * .5) + 1, int(o.length - Spacing.LONG * .5), 2):
					if w.graph.position(id, k).distance_to(at) > 26.0: continue
					var room: float = Spacing._room(body, Spacing._coach(w.graph, id, k, half))
					if room < least.get(station, [INF])[0]: least[station] = [room, id, off]
	print("  least room beside a train on the loop: ", least)
	if least.size() != 6: return "measured at %s only: rework this test" % [least.keys()]
	for station: String in least:
		if least[station][0] <= .3: return "%s: only %.2f m between a train on the loop and one on %s" % [station, least[station][0], least[station][1]]
	return true
