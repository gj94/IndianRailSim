extends RefCounted
## A capture writes the layout signature of its railway without hashing the layout
## again each time (sim/world_snapshot.gd, 1 December 2026: 1.8 s of every save on
## the Kerala map). The signature calculation itself stays plain.
const Snapshot := preload("res://sim/world_snapshot.gd")
const Layout := preload("res://sim/layouts/traffic_service.gd")

func test_a_capture_carries_the_same_signature_as_the_plain_calculation():
	var w: RailWorld = Layout.build()
	var first: Dictionary = Snapshot.capture(w)
	var again: Dictionary = Snapshot.capture(w)
	if first.layout_signature != Snapshot.signature(w): return "first capture: " + str(first.layout_signature)
	return true if var_to_bytes(first) == var_to_bytes(again) else "two captures of an unchanged railway differ"

func test_a_restored_railway_keeps_its_signature_for_its_own_saves():
	var w: RailWorld = Layout.build()
	var restored: Dictionary = Snapshot.restore(Snapshot.capture(w))
	if not restored.ok: return str(restored.get("reason", "restore failed"))
	var world: RailWorld = restored.world
	if not world.has_meta(Snapshot.KEPT_SIGNATURE): return "the restored railway was not given its signature"
	return true if Snapshot.capture(world).layout_signature == Snapshot.signature(world) else "a save of the restored railway carries another signature"

func test_the_plain_calculation_still_sees_a_changed_layout():
	var w: RailWorld = Layout.build()
	Snapshot.capture(w)
	var before := Snapshot.signature(w)
	var id: String = w.graph.edges.keys()[0]
	w.graph.edges[id].speed_limit = float(w.graph.edges[id].speed_limit) + 1.0
	return true if Snapshot.signature(w) != before else "signature() must never answer from memory"
