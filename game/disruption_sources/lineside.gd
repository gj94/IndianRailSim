extends RefCounted
## The orders for one train that disruptions/lineside.gd (next/gw-lineside) keeps: "in `metres`
## run at `kmh`" (0: stand there; at or below 0 metres: from here).
const FILE := "res://disruptions/lineside.gd"
const FROM := 6000.0

func usable() -> bool: return ResourceLoader.exists(FILE)

func driver(w: RailWorld, id: String) -> Array:
	var rows := []
	var Facts := load("res://game/disruption_facts.gd")
	for run in w.disruptions.active_runs():
		if not run.kind().has_method("order") or not _for_a_train(run.kind()): continue
		var order: Dictionary = run.kind().order(run, id)
		if order.is_empty() or order.metres > FROM: continue
		var kmh := roundi(order.kmh)
		var here: bool = order.metres <= 0.0
		rows.append({key = "run:%d" % run.number(), run = run.number(), rank = 2 if kmh == 0 else 7, tone = "stop" if kmh == 0 else "slow", title = run.kind().title(), text = _without_distance(Facts.last_word(w, run, "driver", id)),
			now = str(order.text) + ("" if str(order.text).ends_with(".") else "."), next = "", state = "%s %d %s" % ["here" if here else "ahead", kmh, order.text], kmh = kmh, metres = -1.0 if here else float(order.metres)})
	return rows

## "Cattle on the line, 1.0 km ahead. Whistle ...": so far off when it was said. The row has the distance of now.
static func _without_distance(text: String) -> String: return RegEx.create_from_string(", [0-9.]+ k?m ahead").sub(text, "")

## order(run, train_id); another kind may have an order() of its own with another meaning.
static func _for_a_train(kind) -> bool:
	for m in kind.get_method_list():
		if m.name == "order": return m.args.size() == 2
	return false
