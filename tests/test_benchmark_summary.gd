extends RefCounted
## The Home screen's benchmark page shows `performance_benchmark.summary()` of a report.
const Benchmark := preload("res://game/performance_benchmark.gd")

func _case(view: String, median: float, slowest: float) -> Dictionary:
	return {view=view,frames=600,metrics={frame_ms={median=median,p99=slowest}}}

func _report() -> Dictionary:
	var forward:=_case("day_fast_forward_x16",120.0,300.0)
	forward.fast_forward={requested=16,achieved=12.4}
	return {utc_start="2026-12-01T03:21:05",unix_start=1796066465.0,quick_validation=false,complete=true,adapter="Test card",
		resolution=[3840,2160],graphics_preset="High",operating_day={simulation_core="native",services=256,clock="08:00"},
		cases=[_case("loading_startup",40.0,90.0),_case("day_live_cab",20.0,32.0),_case("day_ers_wide",16.0,17.0),_case("loading_day_srr",45.0,80.0),_case("day_ers_live",16.0,25.0),forward]}

func test_each_view_becomes_a_frame_rate_and_loading_stretches_are_left_out():
	var summary:=Benchmark.summary(_report())
	if summary.views.size()!=3: return "views: "+str(summary.views.map(func(row):return row.view))
	var cab: Dictionary=summary.views[0]
	if cab.name!="Cab view, running": return "name: "+cab.name
	if not is_equal_approx(cab.fps,50.0) or not is_equal_approx(cab.low,31.25): return "figures: %s fps, %s low" % [cab.fps,cab.low]
	return true

func test_fast_forward_reports_what_was_asked_and_what_was_reached():
	var summary:=Benchmark.summary(_report())
	if summary.fast_forward.size()!=1: return "rows: "+str(summary.fast_forward.size())
	var row: Dictionary=summary.fast_forward[0]
	return true if row.asked==16 and is_equal_approx(row.reached,12.4) else str(row)

func test_a_stopped_or_failed_run_says_so_and_keeps_what_it_measured():
	var stopped:=_report();stopped.complete=false;stopped.cancelled=true;stopped.cases=stopped.cases.slice(0,2)
	var summary:=Benchmark.summary(stopped)
	if summary.complete or not summary.cancelled: return "a stopped run must be marked"
	if summary.views.size()!=1: return "it should keep the one view it measured"
	var failed:=_report();failed.complete=false;failed.error="Scenery did not settle: day_ers"
	return true if Benchmark.summary(failed).error=="Scenery did not settle: day_ers" else "the reason is lost"

func test_a_report_with_nothing_in_it_does_not_break_the_page():
	var summary:=Benchmark.summary({})
	return true if summary.views.is_empty() and summary.fast_forward.is_empty() and not summary.complete else str(summary)

func test_the_view_a_run_was_stopped_in_is_not_counted():
	var stopped:=_report();stopped.complete=false;stopped.cancelled=true
	stopped.cases=[_case("day_live_cab",20.0,32.0),_case("day_ers_live",26.0,26.5)]
	stopped.cases[1].cut_short=true
	var summary:=Benchmark.summary(stopped)
	return true if summary.views.size()==1 and summary.views[0].view=="day_live_cab" else "views: "+str(summary.views.map(func(row):return row.view))

func test_the_run_from_home_is_the_arrival_in_three_views_then_fast_forward():
	var keys: Array=Benchmark.VIEWS.keys().map(func(key):return str(key))
	if keys!=["arrival_cab","arrival_head_out","arrival_looking_back","day_fast_forward_x8","day_fast_forward_x16"]:return "views of the run: "+str(keys)
	var report:=_report()
	report.cases=[_case("loading_startup",40.0,90.0),_case("arrival_cab",20.0,30.0),_case("arrival_head_out",25.0,40.0),_case("arrival_looking_back",22.0,35.0)]
	var summary:=Benchmark.summary(report)
	if summary.views.size()!=3:return "views: "+str(summary.views.map(func(row):return row.view))
	if summary.views[1].name!="Head out, entering the platforms":return "name: "+summary.views[1].name
	return true if is_equal_approx(summary.views[2].fps,1000.0/22.0) else "figures: "+str(summary.views[2])

func test_the_arrival_changes_view_nearer_the_stop_each_time():
	return true if Benchmark.HEAD_OUT_AT>Benchmark.LOOK_BACK_AT and Benchmark.LOOK_BACK_AT>0 and Benchmark.STAND_SECONDS>=10 else "the camera changes are out of order"
