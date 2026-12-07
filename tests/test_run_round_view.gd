extends RefCounted
## A hauled train reversing at a call, drawn (game/run_round_view.gd, ported_train_view.gd):
## the simulation turns the path and keeps the leading cab in one step. The view keeps the
## coaches where they stood and in their order on the ground, and the locomotive runs round
## them over another road and couples on at the other end; then the train eases back the
## locomotive's length to where the simulation has it. Before (5 Dec), the whole rake was
## drawn mirrored at once and the locomotive jumped to the other end.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const RunRound := preload("res://game/run_round_view.gd")
const View := preload("res://game/ported_train_view.gd")
static var _world: RailWorld

func _built() -> RailWorld:
	Kerala.todays_railway(false)
	if _world == null: _world = Kerala.build()
	return _world

## A hauled train stood on `road` with its head `margin` metres from the road's far end,
## then turned as Train.turn_back turns it (locomotive kept at the new front).
func _arrived_and_turned(w: RailWorld, road: String, choice: String, dir: int, margin: float = 30.0) -> Train:
	var t := Train.new("RR", 100.0)
	Stock.configure(t, choice)
	var length: float = w.graph.edges[road].length
	w.place_train(t, road, length - margin if dir > 0 else margin, dir)
	t.turn_back(w.graph, false)
	return t

func test_a_run_round_is_found_at_ernakulam_and_shoranur_and_never_crosses_the_rake():
	var w := _built()
	var found := 0
	var tried := []
	for road in ["ERS_P2", "ERS_P3", "ERS_P4", "ERS_P5", "SRR_P4", "SRR_P5", "SRR_P6", "SRR_P7"]:
		if not w.graph.edges.has(road): continue
		for dir in [1, -1]:
			var t := _arrived_and_turned(w, road, "icf", dir)
			var plan = RunRound.plan(w.graph, t, 20.4, 20.48, 900.0)
			tried.append("%s/%d" % [road, dir])
			if plan == null: continue
			found += 1
			print("  run-round %s/%d: %d legs, %.0f m, %.0f s" % [road, dir, plan.legs.size(), plan.legs.reduce(func(a, l): return a + l.length, 0.0), plan.duration])
			if plan.legs.size() < 2: return "%s/%d: no reversal in the way round" % [road, dir]
			# The rake's own edges are touched only where the locomotive leaves and comes back.
			var rake := {}
			for seg in RunRound.path_segments(w.graph, t, 25.0, t.length - 25.0): rake[seg.edge] = true
			for leg in plan.legs.slice(1, plan.legs.size() - 1):
				for seg in leg.segs:
					if rake.has(seg.edge) and seg.edge != t.path[0].edge and seg.edge != t.path[-1].edge:
						return "%s/%d: the way round runs through the rake on %s" % [road, dir, seg.edge]
			# It ends coupled at the new head and eased back by the locomotive's length.
			var end: Vector3 = plan.point(plan.legs.size() - 1, plan.legs[-1].length, Vector3.ZERO)
			var want: Vector3 = w.graph.position(t.path[0].edge, t.head_s)
			var behind: Dictionary = t.locate_behind(w.graph, 20.48)
			var want_end: Vector3 = w.graph.position(behind.edge, behind.s)
			if end.distance_to(want_end) > 1.0: return "%s/%d: ends %.1f m from its place (head %.1f)" % [road, dir, end.distance_to(want_end), end.distance_to(want)]
			if plan.duration > 900.0: return "%s/%d: takes %.0f s of a 15-minute turn" % [road, dir, plan.duration]
	if found < tried.size() / 2: return "Only %d of %d run-rounds found (%s)" % [found, tried.size(), tried]
	return true

func test_the_timeline_runs_on_and_ends_where_the_train_stands():
	var w := _built()
	var t := _arrived_and_turned(w, "ERS_P3", "icf", 1)
	var plan = RunRound.plan(w.graph, t, 20.4, 20.48, 900.0)
	if plan == null: return "No run-round at ERS_P3"
	var last := {leg = 0, u = 0.0}
	for i in 200:
		var state: Dictionary = plan.at(plan.duration * i / 199.0)
		if state.get("done", false): break
		if state.leg < last.leg or (state.leg == last.leg and state.u < last.u - .001): return "Went back at %.0f s" % (plan.duration * i / 199.0)
		last = state
	var start: Dictionary = plan.at(0.0)
	if start.u != 20.4 or start.leg != 0: return "Does not start coupled where it came in: %s" % [start]
	return plan.at(plan.duration + 1.0).done

func test_the_view_keeps_the_coaches_where_they_stood_and_the_marks_move_to_the_new_tail():
	var w := _built()
	var holder := Node3D.new()
	Engine.get_main_loop().root.add_child(holder)
	var t := Train.new("RR", 100.0)
	Stock.configure(t, "icf")
	var road := "ERS_P3"
	w.place_train(t, road, w.graph.edges[road].length - 30.0, 1)
	var view = View.new()
	view.build(t, w.graph, holder, null)
	var before: Array = view.cars.map(func(c): return c.global_position)
	var before_basis: Basis = view.cars[5].global_basis
	var last: int = view.cars.size() - 1
	var tail_before: Array = view.tail_shown.duplicate()
	# The run-round made (no timetable here: the count is set as the view would find it).
	t.turn_back(w.graph, false)
	view.rounds_override = 1
	view.update()
	var ok := ""
	# Coaches: in the same order on the ground, each moved by the locomotive's length at most.
	for i in range(1, view.cars.size()):
		var moved: float = view.cars[i].global_position.distance_to(before[i])
		if moved > 21.5: ok = "Coach %d moved %.1f m" % [i, moved]; break
	if ok.is_empty() and view.cars[5].global_basis.z.dot(before_basis.z) < .99: ok = "Coaches turned round"
	# The locomotive now stands beyond the old tail.
	if ok.is_empty() and view.cars[0].global_position.distance_to(before[last]) > 30.0: ok = "Locomotive %.0f m from the old tail" % view.cars[0].global_position.distance_to(before[last])
	# The driver looks the way the train now goes, from the locomotive's other cab.
	if ok.is_empty():
		var ahead: Vector3 = w.graph.tangent(t.path[0].edge, t.head_s, t.path[0].dir)
		var looking: Vector3 = -view.cab_transform().basis.z
		if looking.dot(ahead) < .9: ok = "The cab looks %s, the train goes %s" % [looking, ahead]
		elif view.cab_transform().origin.distance_to(view.cars[0].global_position) > 12.0: ok = "The driver is not in the locomotive"
	# The marks: the first coach's front end now trails.
	if ok.is_empty() and (tail_before[0] != last or view.tail_shown[0] != 1): ok = "Tail before %s, after %s" % [tail_before, view.tail_shown]
	if ok.is_empty():
		var marks: Array = view.models[1].get_children().filter(func(n): return n.has_meta("tail_kind") and str(n.get_meta("tail_kind")) == "marks" and n.visible)
		if marks.size() != 1: ok = "The first coach shows %d sets of marks" % marks.size()
		var old: Array = view.models[last].get_children().filter(func(n): return n.has_meta("tail_kind") and str(n.get_meta("tail_kind")) == "marks" and n.visible)
		if ok.is_empty() and not old.is_empty(): ok = "The old tail still shows its marks"
	holder.free()
	return true if ok.is_empty() else ok

func test_a_multiple_unit_shows_red_at_the_rear_and_white_only_at_the_front():
	var w := _built()
	var holder := Node3D.new()
	Engine.get_main_loop().root.add_child(holder)
	var t := Train.new("MU", 100.0)
	Stock.configure(t, "memu3")
	w.place_train(t, "ERS_P3", w.graph.edges["ERS_P3"].length - 30.0, 1)
	var view = View.new()
	view.build(t, w.graph, holder, null)
	var ok := ""
	var last: int = view.cars.size() - 1
	if view.head_lamps[0].is_empty(): ok = "No white lamps found on the MEMU's cab"
	for i in view.cars.size():
		for lamp in view.head_lamps[i]:
			var lit: bool = lamp.node.get_surface_override_material(lamp.surface) == lamp.lit
			if lit != (i == 0): ok = "Car %d white lamps lit: %s" % [i, lit]
	var red: Array = view.models[last].get_children().filter(func(n): return n.has_meta("tail_kind") and str(n.get_meta("tail_kind")) == "lamps" and n.visible)
	if ok.is_empty() and red.size() != 1: ok = "The last car shows %d sets of red lamps" % red.size()
	var front_red: Array = view.models[0].get_children().filter(func(n): return n.has_meta("tail_kind") and n.visible)
	if ok.is_empty() and not front_red.is_empty(): ok = "The leading car shows red"
	# Changing ends: the other way round.
	if ok.is_empty():
		t.reverse(w.graph)
		view.update()
		for i in view.cars.size():
			for lamp in view.head_lamps[i]:
				var lit: bool = lamp.node.get_surface_override_material(lamp.surface) == lamp.lit
				if lit != (i == last): ok = "After changing ends car %d white lamps lit: %s" % [i, lit]
		var now_red: Array = view.models[0].get_children().filter(func(n): return n.has_meta("tail_kind") and str(n.get_meta("tail_kind")) == "lamps" and n.visible)
		if ok.is_empty() and now_red.size() != 1: ok = "After changing ends the first car shows no red"
	holder.free()
	return true if ok.is_empty() else ok
