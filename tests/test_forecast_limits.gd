extends RefCounted
## The forecast's own map keeps the limits by the hour (sim/predictive_dispatch.gd): a railway that has
## run since the night forecasts at 06:00 as one loaded at that moment does.
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Fore := preload("res://sim/dispatch_forecast_input.gd")
const Worker := preload("res://sim/dispatch_forecast_worker.gd")
const Forecast := preload("res://sim/dispatch_forecast.gd")

func _railway(clock: float) -> RailWorld:
	Kerala.todays_railway(false)
	var w := Kerala.build(true)
	Kerala.todays_railway()
	w.clock_start = clock
	w.dispatcher().set_enabled(true)
	w.dispatcher().predictive.configure(true, false)
	return w

static func _limits(topology: Dictionary) -> Dictionary:
	var r := {}
	for id in topology.edges: r[id] = topology.edges[id].limit
	return r

func test_the_forecasts_map_follows_the_limits_by_the_hour():
	for hour: float in [6.0, 18.0]:
		var w := _railway(hour * 3600.0 - 4.0)
		w.step(2.0)
		var p = w.dispatcher().predictive
		var before := _limits(p._worker._topology)
		if before != _limits(Fore.topology(w)): return "not the limits before %d:00" % int(hour)
		var maps := p._worker._topology.get("native_forecast") as RefCounted
		for i in 20: w.step(2.0)
		var now := _limits(Fore.topology(w))
		if now == before: return "no limit changes at %d:00: the test shows nothing" % int(hour)
		if _limits(p._worker._topology) != now: return "after %d:00 it still has the limits of before" % int(hour)
		if maps == null: continue
		var fresh := Worker.new(Fore.topology(w))
		if p._worker._topology.native_forecast == maps: return "the native map is the old one"
		if p._worker._topology.native_lists != fresh._topology.native_lists: return "the native map is not the one made anew"
	return true

func test_the_costs_of_routes_follow_the_limits_by_the_hour():
	var w := _railway(18.0 * 3600.0 - 4.0)
	w.step(2.0)
	var before := {}
	for sid: String in w.signals: before[sid] = w.route_options(sid)
	for i in 5: w.step(2.0)
	var kept := {}
	for sid: String in w.signals: kept[sid] = w.route_options(sid)
	w._route_options_cache = {}
	var changed := 0
	for sid: String in w.signals:
		if var_to_bytes(kept[sid]) != var_to_bytes(w.route_options(sid)): return "%s still has the costs of before 18:00" % sid
		if var_to_bytes(kept[sid]) != var_to_bytes(before[sid]): changed += 1
	if changed == 0: return "no cost changes at 18:00: the test shows nothing"
	return true
