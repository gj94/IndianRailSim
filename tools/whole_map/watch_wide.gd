extends "res://tools/whole_map/day_run.gd"
## tools/whole_map/day_run.gd with wide_count.gd looking on; the same options, the same audit.json. At the end, and every simulated
## hour, it prints lines that begin with WIDE.
const Count := preload("res://tools/whole_map/wide_count.gd")
var count := Count.new()
var _told := -1

func observe_waits(w: RailWorld, held: Dictionary) -> void:
	super(w, held)
	count.look(w)
	var hour := int(w.clock_seconds() / 3600.0)
	if hour != _told: _told = hour; print(count.told()[0])

func _finalize() -> void:
	for line in count.told(): print(line)
