extends RefCounted
## Rule short_main (sim/berth_clearance.gd passes): a train that does not call may take a main
## without a platform that is shorter than it, its tail over the loop's points behind it; not
## off a single line, where those points are the way out for a train the other way beside it.
const Line := preload("res://tests/test_crossing_plan_way_out.gd")
const Berth := preload("res://sim/berth_clearance.gd")

func _passes(length: float, tracks_behind: int, width: float = 0.0, rule: bool = true) -> bool:
	var w: RailWorld = Line._map()
	for st: Dictionary in w.stations:
		if st.code != "PA": continue
		for k in [1, 2]: st.platform_details["PA_P%d" % k].merge({lane = "D", road = k})
		st.platform_details.PA_P1.platform_width = width
		st.adjacent_tracks.L = tracks_behind
		w.dispatcher().rules.short_main = rule
		return Berth.passes(w, st, "PA_P1", 1, length)
	return false

func test_a_train_longer_than_the_main_runs_through():
	if not _passes(1500.0, 2): return "not where the approach is a double line"
	if _passes(1500.0, 2, 0.0, false): return "with the rule off"
	if _passes(1500.0, 2, 6.0): return "on a main with a platform"
	return true if not _passes(8000.0, 2) else "with its tail past the next points behind"

func test_not_off_a_single_line():
	return true if not _passes(1500.0, 1) else "its tail shuts in a train beside it that goes the other way"
