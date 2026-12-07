extends RefCounted
## Yards that look used (game/yard_scenery.gd, docs/yard-scenery.md): rakes stabled as
## scenery on Ernakulam Jn's pit lines and Shoranur Jn's yard roads, with the shed,
## apron, masts and furniture. Render only, so it must never stand where the
## simulation runs: these cases fail if any service of the installed day, any depot
## start or any stabling move could use a road the scenery fills, or if anything of it
## stands too near a track the railway uses.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Yards := preload("res://game/yard_scenery.gd")
const Stock := preload("res://game/yard_stock.gd")
const DepotStarts := preload("res://sim/depot_starts.gd")
const DepotWorkings := preload("res://sim/depot_workings.gd")
const DAY := "res://data/timetables/round_the_clock/"
static var _world: RailWorld
static var _plan: Array

func _shipped() -> RailWorld:
	if _world == null:
		Kerala.todays_railway(false)   # the installed day's railway, every line on
		# The scenery's own case: the shunting move off. The move is on by default since
		# 7 Dec 2026 (next/yarduse), and then the yards are the simulation's and nothing is
		# drawn there (test_a_yard_the_shunting_move_works_stays_empty).
		var move: bool = Kerala.shunt_moves
		Kerala.shunt_moves = false
		_world = Kerala.build(true)
		Kerala.shunt_moves = move
		_plan = Yards.plan(_world)
	return _world

func _filled() -> Dictionary:
	_shipped()
	var filled := {}
	for yard: Dictionary in _plan:
		for id: String in yard.filled:filled[id] = yard.code
	return filled

func test_both_yards_stand_rakes_on_the_installed_days_railway():
	var w := _shipped()
	var codes := _plan.map(func(y): return y.code)
	if not "ERS" in codes or not "SRR" in codes:return "Yards drawn: %s (want ERS and SRR)" % str(codes)
	for yard: Dictionary in _plan:
		if yard.vehicles.size() < 20:return "%s stands only %d vehicles" % [yard.code, yard.vehicles.size()]
		if yard.filled.size() < 2:return "%s fills only %s" % [yard.code, str(yard.filled)]
		for v: Dictionary in yard.vehicles:
			if not Stock.available(v.model):return "%s: no baked picture for %s" % [yard.code, v.model]
	var kinds := {}
	for yard: Dictionary in _plan:
		for item: Dictionary in yard.items:kinds[item.kind] = true
	for want in ["shed", "pits", "apron", "standpost", "mast", "walk", "office"]:
		if not kinds.has(want):return "No %s in either yard" % want
	return true

## The filled roads are stabling roads behind a headshunt, which the simulation
## reaches only by the shunting move; and that move is off on the installed day.
func test_every_filled_road_is_one_the_simulation_passes_over():
	var w := _shipped()
	if not w.scenery.get("shunt_yards", {}).is_empty():
		return "The shunting move is on (%s): the yard roads are in use" % str(w.scenery.shunt_yards.keys())
	var turn: Dictionary = w.scenery.get("turn_yards", {})
	for id: String in _filled():
		if not w.depots.has(id):return id + " is not a stabling road"
		if not bool(w.depots[id].get("shunt", false)):return id + " is not behind a headshunt (depots stable there)"
		for code: String in turn:
			if id in turn[code]:return id + " is a yard road rakes turn back into (sim/yard_turn.gd)"
		# A dead end at its far end: no route runs through it to anywhere.
		var e: Dictionary = w.graph.edges[id]
		if w.graph.nodes[e.a].edges.size() != 1 and w.graph.nodes[e.b].edges.size() != 1:return id + " is not a dead-end road"
	# Depot starts: the roads a rake may come out of, at every station, either way.
	var codes := {}
	for road: String in w.depots:codes[str(w.depots[road].station)] = true
	for code: String in codes:
		for dir in [1, -1]:
			for road: String in DepotStarts.exits(w, code, dir):
				if _filled().has(road):return "A depot start at %s may use %s" % [code, road]
	return true

## A rake ending beside each yard looks for a stabling road (depot_workings.choose,
## the empty-stock working): it must never be sent into a filled road.
func test_a_rake_ending_beside_a_yard_is_stabled_elsewhere():
	var w := _shipped()
	var filled := _filled()
	for case: Array in [["ERS_P6", 1], ["ERS_P6", -1], ["ERS_P7", 1], ["ERS_P7", -1], ["SRR_P5", 1], ["SRR_P5", -1]]:
		var edge: String = case[0]
		if not w.graph.edges.has(edge):return "No " + edge
		for length in [180.0, 420.0]:
			var t := Train.new("YARD_PROBE", length)
			t.lifecycle = "active"
			w.place_train(t, edge, float(w.graph.edges[edge].length) * .5, int(case[1]))
			var choice: Dictionary = DepotWorkings.choose(w, t)
			if not choice.is_empty() and filled.has(str(choice.road)):
				return "A %d m rake ending on %s is stabled on %s" % [int(length), edge, choice.road]
	return true

## The installed day's own full run (audit.json, service-traffic.json, made with the day):
## no booked call, no first road, no depot start of any of its services is filled.
## The roads the scenery fills in the game as it ships. With the shunting move on (the
## default since 7 Dec 2026) a yard the move works is the simulation's and stays empty, so
## the installed day (made with the move on, R115) may use its roads.
static var _shipped_filled = null
func _filled_as_shipped() -> Dictionary:
	if _shipped_filled == null:
		Kerala.todays_railway(false)
		var filled := {}
		for yard: Dictionary in Yards.plan(Kerala.build(true)):
			for id: String in yard.filled:filled[id] = yard.code
		_shipped_filled = filled
	return _shipped_filled

func test_no_service_of_the_installed_day_uses_a_filled_road():
	var filled := _filled_as_shipped()
	var audit = JSON.parse_string(FileAccess.get_file_as_string(DAY + "audit.json"))
	if not audit is Dictionary or not audit.get("services") is Dictionary:return "No audit of the installed day"
	var services: Dictionary = audit.services
	if services.size() != int(audit.audit.total):return "Audit has %d services of %d" % [services.size(), int(audit.audit.total)]
	var depot_starts := 0
	for id: String in services:
		var row: Dictionary = services[id]
		for stop: Dictionary in row.booked_stops:
			if filled.has(str(stop.block)):return "%s calls at %s" % [id, stop.block]
		if filled.has(str(row.get("first_road", ""))):return "%s starts on %s" % [id, row.first_road]
		if row.has("depot_start"):
			depot_starts += 1
			for key in ["road", "platform", "booked"]:
				if filled.has(str(row.depot_start.get(key, ""))):return "%s comes out of the depot by %s" % [id, row.depot_start[key]]
	if depot_starts < 100:return "Only %d depot starts in the audit" % depot_starts
	var traffic = JSON.parse_string(FileAccess.get_file_as_string(DAY + "service-traffic.json"))
	if not traffic is Dictionary:return "No service traffic of the installed day"
	for id: String in traffic.services:
		var depot: Dictionary = traffic.services[id].get("depot", {})
		if filled.has(str(depot.get("road", ""))):return "%s starts from %s (service-traffic.json)" % [id, depot.road]
	# Nothing in the day's record names a filled road at all.
	var text := FileAccess.get_file_as_string(DAY + "audit.json") + FileAccess.get_file_as_string(DAY + "service-traffic.json")
	for id: String in filled:
		if id in text:return id + " appears in the installed day's record"
	return true

## With the shunting move on, the yard is the simulation's: nothing stands there.
func test_a_yard_the_shunting_move_works_stays_empty():
	Kerala.todays_railway(false)
	var move: bool = Kerala.shunt_moves
	Kerala.shunt_moves = true
	var w := Kerala.build(true)
	Kerala.shunt_moves = move
	var plan := Yards.plan(w)
	for yard: Dictionary in plan:
		if w.scenery.get("shunt_yards", {}).has(yard.code):return yard.code + " is drawn full while the move works it"
	if w.scenery.get("shunt_yards", {}).is_empty():return "The move listed no yard (test set-up)"
	return true

## Stock stands clear of every turnout; the furniture clear of every track the railway
## uses: standing things at least 2.6 m from a track centre (masts 3.4 m), walkways and
## slabs clear of other tracks' sleepers.
func test_everything_stands_clear_of_the_running_tracks():
	var w := _shipped()
	var g: TrackGraph = w.graph
	for yard: Dictionary in _plan:
		for v: Dictionary in yard.vehicles:
			var half := Stock.pitch(v.model) * .5
			for k in 5:
				var s: float = v.s - half + half * .5 * k
				var p: Vector3 = g.position(v.edge, s)
				var near := minf(Yards.clearance(yard.near_others, p), Yards._own(yard, p, v.edge))
				if near < Yards.FOUL:return "%s on %s at %.0f m is %.2f m from another track" % [v.model, v.edge, s, near]
		var room := {mast = 3.4, standpost = 2.6, walk = 2.0, office = 3.3, sleepers = 3.0, rails = 3.0, wheelsets = 3.0, drums = 3.0, blocks = 3.0}
		for item: Dictionary in yard.items:
			if item.has("at"):
				var need: float = room.get(item.kind, 2.6)
				var near := Yards.clearance(yard.near_others, item.at)
				if near < need:return "%s %s at %s is %.2f m from a running track" % [yard.code, item.kind, str(item.at), near]
			if item.kind == "shed":
				for c: Dictionary in item.columns:
					if Yards.clearance(yard.near_others, c.at) < 3.0 or Yards._own(yard, c.at) < 2.4:return "A shed column at %s fouls a track" % str(c.at)
				# The roof's eaves clear the running road beside the pit roads by 2 m.
				for c: Dictionary in item.columns:
					for side in [-1.0, 1.0]:
						var eave: Vector3 = c.at + c.across * side * (item.half + .25)
						if Yards.clearance(yard.near_others, eave) < 1.9:return "The shed's eave at %s overhangs a running road" % str(eave)
			if item.kind in ["apron", "pits"]:
				var s: float = item.s0
				while s <= item.s1:
					for o in [-2.62, 2.4]:
						var f := Yards._frame(g, item.road, s)
						var p: Vector3 = f.p + f.r * float(item.out) * o
						if Yards.clearance(yard.near_others, p) < 1.6:return "%s on %s at %.0f m reaches over another track's sleepers" % [item.kind, item.road, s]
					s += 10.0
	return true

## What a yard's node is made of, built as in play on a worker thread: every vehicle in
## one MultiMesh per model, the rest in a few merged batches (a draw each), all fading
## by distance.
class View extends RefCounted:
	var materials := {}
	var coordinate_origin := Vector3.ZERO
	var night_lights = null
	var day_night = null
	var loading := false
	var camera_absolute := Vector3.ZERO

func test_a_yard_builds_on_a_worker_thread_into_a_few_batches():
	var w := _shipped()
	var yards := Yards.new()
	yards.world = w; yards.wv = View.new()
	var failure = true
	for yard: Dictionary in Yards.plan(w):
		yard.node = null; yard.task = -1; yard.built = null
		var task := WorkerThreadPool.add_task(yards._build.bind(yard), false, "Yard test")
		WorkerThreadPool.wait_for_task_completion(task)
		var root: Node3D = yard.built
		if root == null:failure = yard.code + " was not built";break
		var drawn := root.find_children("*", "GeometryInstance3D", true, false)
		var standing := 0
		for node: GeometryInstance3D in drawn:
			if node is MultiMeshInstance3D and str(node.name).begins_with("Stock_"):standing += (node as MultiMeshInstance3D).multimesh.instance_count
			if node.visibility_range_end <= 0.0:failure = "%s: %s never fades out" % [yard.code, node.name]
			elif node.visibility_range_fade_mode != GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF:failure = "%s: %s pops instead of fading" % [yard.code, node.name]
		if standing != yard.vehicles.size():failure = "%s draws %d of its %d vehicles" % [yard.code, standing, yard.vehicles.size()]
		if drawn.size() > 32:failure = "%s takes %d batches (at most 32)" % [yard.code, drawn.size()]
		root.free()
		if failure is String:break
	yards.free()
	return failure

## The list of filled roads written in docs/yard-scenery.md is the plan's.
func test_the_doc_lists_the_filled_roads():
	var doc := FileAccess.get_file_as_string("res://docs/yard-scenery.md")
	for id: String in _filled():
		if not id in doc:return id + " is filled but not listed in docs/yard-scenery.md"
	return true
