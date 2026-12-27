extends RefCounted
## An order the desk can give a kind unasked: order(run) -> {ok, reason}, as points that are to be
## wound over by hand have it (next/gw-points). Offered while the kind's stage says men are there.
const STAGES := ["worked by hand", "by_hand"]

func usable() -> bool: return true

func driver(_w: RailWorld, _id: String) -> Array: return []

func desk(_w: RailWorld, run) -> Dictionary:
	return {offers = [{id = "wind", text = "Have them wound over now"}]} if run.stage in STAGES and _orders(run.kind()) else {}

func desk_do(_w: RailWorld, run, _id: String) -> Dictionary: return run.kind().order(run)

static func _orders(kind) -> bool:
	for m in kind.get_method_list():
		if m.name == "order": return m.args.size() == 1
	return false
