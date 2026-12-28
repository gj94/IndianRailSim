extends "res://game/ported_train_view.gd"
## A WAG-9 or a WAG-12B for the tests and tools/look_cab.gd. The simulation's list of trains one can choose
## (sim/stock/ported_stock.gd CHOICES) has neither until the timetable with goods trains comes, so its
## formation() refuses them; this gives the same rows.
const RAKES := {wag9 = [["wag9", false]], wag12 = [["wag12b_a", false], ["wag12b_b", true]]}

static func rows(which: String) -> Array:
	var out := []
	var at: float = Stock.geometry(RAKES[which][0][0]).front
	for row: Array in RAKES[which]:
		var spec := Stock.geometry(row[0])
		out.append({model = row[0], reverse = row[1], center = at + Stock.lead(spec, row[1]), pitch = spec.pitch})
		at += spec.pitch
	return out

## Makes `train` one, as Stock.configure() does, with `behind` tonnes of wagons on its hook. (Its kind is given
## without "ported:", so that nobody asks formation() for it.)
static func make(train: Train, which: String, behind: float = 0.0) -> void:
	var own := rows(which)
	train.stock_kind = which; train.rake_profile = "fixed"
	train.length = own[-1].center + own[-1].pitch * .5
	train.max_speed = 120.0 / 3.6; train.can_change_ends = true; train.service_decel = .85; train.drag_factor = 1.0; train.max_accel = 1.0
	train.mass = (123.0 if which == "wag9" else 180.0) * 1000.0 + behind * 1000.0
	train.max_power = (4.5 if which == "wag9" else 9.0) * 1e6

func begin_build(t: Train, g: TrackGraph, parent: Node3D) -> void:
	_build_parent = parent
	train = t
	graph = g
	preload("res://game/cab/floors.gd").add()
	choice = t.stock_kind.trim_prefix("ported:")
	formation = rows(choice)
	_build_catalog = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
