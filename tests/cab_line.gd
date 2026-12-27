extends RefCounted
## Small railways for the tests of the brake and the protection of a train driven by hand:
## level, straight, no dispatcher. The driver is the test, through the handle alone.
const Protection := preload("res://game/cab_protection.gd")
const Brake := preload("res://game/cab_brake.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const STEP := 1.0 / 30.0

var w := RailWorld.new()
var t: Train
var kit := Protection.new()
## The hardest braking seen in one step, m/s²: nothing may stop a train at once.
var hardest := 0.0

## A --a-- P --b-- Q --c-- R --d-- S, signals sa sb sc 10 m before the ends of a, b and c.
## `loop`: at P points lead to b (straight) or to a branch e, whose far end joins c at Q; a
## signal se protects the way out of e, and the way through b is sb's.
func _init(choice: String = "lhb", level: String = "standard", first: float = 4000.0, loop: bool = false, block: float = 2000.0) -> void:
	var g := w.graph
	var x := 0.0
	for n in [["A", 0.0], ["P", first], ["Q", block], ["R", block], ["S", block]]:
		x += n[1]; g.add_node(n[0], Vector3(x, 0, 0))
	var fast := 200.0 / 3.6
	g.add_edge("a", "A", "P", [], fast); g.add_edge("b", "P", "Q", [], fast)
	g.add_edge("c", "Q", "R", [], fast); g.add_edge("d", "R", "S", [], fast)
	if loop:
		g.add_edge("e", "P", "Q", [Vector3(first + 200, 0, 20), Vector3(first + block - 200, 0, 20)], fast)
		g.add_switch("P", "a", "b", "e"); g.add_switch("Q", "c", "b", "e")
		w.add_signal("se", "e", 1)
	for id in ["a", "b", "c"]: w.add_signal("s" + id, id, 1)
	kit.level = level
	w.cab = kit
	t = put("T", choice, "a", 1500.0)

func put(id: String, choice: String, edge: String, s: float, dir: int = 1) -> Train:
	var made := Train.new(id, 100.0)
	Stock.configure(made, choice)
	made.id = id
	w.place_train(made, edge, s, dir)
	return made

func step(n: int = 1) -> void:
	for i in n:
		var before := t.speed
		w.step(STEP)
		hardest = maxf(hardest, (before - t.speed) / STEP)

func run(seconds: float) -> void: step(roundi(seconds / STEP))

## Until the train stands, at most `limit` seconds; how far it went.
func until_stand(limit: float = 300.0) -> float:
	var from := t.odometer
	for i in roundi(limit / STEP):
		step()
		if t.speed <= 0.0: break
	return t.odometer - from

## Metres the head stands before signal `id` (below 0: past it).
func short_of(id: String) -> float:
	var sig: Dictionary = w.signals[id]
	if t.path[0].edge == sig.edge: return float(sig.s) - t.head_s
	return -(t.head_s + w.graph.edges[sig.edge].length - float(sig.s)) if w.graph.next(sig.edge, 1).edge == t.path[0].edge else INF

func told(kind: String) -> int:
	return w.events.filter(func(e): return e.kind == kind).size()
