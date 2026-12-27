extends RefCounted
## What disruptions/overhead.gd (next/gw-power) advises the driver of a train without current.
const FILE := "res://disruptions/overhead.gd"
var _overhead

func usable() -> bool:
	if ResourceLoader.exists(FILE): _overhead = load(FILE)
	return _overhead != null

func driver(w: RailWorld, id: String) -> Array:
	var t: Train = w.trains[id]
	var said: Dictionary = _overhead.advised(w, t)
	if said.is_empty(): return []
	var Facts := load("res://game/disruption_facts.gd")
	var row: Dictionary = Facts._power(w, w.disruptions, t)
	if row.is_empty(): row = {key = "power", run = said.run, rank = 10, tone = "slow", state = "", title = "Overhead line", text = "", next = ""}
	row.now = said.text
	return [row]
