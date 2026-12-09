extends RefCounted
const Days:=preload("res://persistence/operating_days.gd")
const Pack:=preload("res://sim/service_pack.gd")

# Nov 2026: only the latest timetable ships, on the predictive dispatcher.
func test_only_the_latest_day_ships_on_the_predictive_dispatcher():
	if Days.DAYS.size()!=1:return "Expected exactly one operating day, got %d" % Days.DAYS.size()
	var day: Dictionary=Days.DAYS[0]
	if day.id!="round_the_clock" or day.dispatcher!="predictive":return "Shipped day is not Kerala Round the Clock on Predictive V2"
	# Retired ids from old saves and settings resolve to the shipped day.
	for old in ["standard","intensive","standard_v2","intensive_v2","network","network_v2","overtakes_v2","missing"]:
		if Days.definition(old).id!="round_the_clock":return "Retired id did not fall back: "+old
	return true

func test_saved_day_metadata_restores_and_old_saves_clear_it():
	var tree:=Engine.get_main_loop()
	var previous=tree.get_meta("timetable_id") if tree.has_meta("timetable_id") else null
	var load_script:=preload("res://game/save_load.gd")
	# Preserve all unrelated metadata while exercising this optional save field.
	var meta:={}
	for key in load_script.META:
		if tree.has_meta(key):meta[key]=tree.get_meta(key)
	load_script.prepare_metadata(tree,{meta={timetable_id="round_the_clock"}})
	var ok: bool=tree.get_meta("timetable_id","")=="round_the_clock"
	load_script.prepare_metadata(tree,{meta={}})
	ok=ok and not tree.has_meta("timetable_id")
	load_script.prepare_metadata(tree,{meta=meta})
	if previous!=null:tree.set_meta("timetable_id",previous)
	return ok

func test_timeline_and_departure_entries_keep_day_when_old_journey_is_cleared():
	var tree:=Engine.get_main_loop()
	var keys: Array=preload("res://game/save_load.gd").META.duplicate()
	keys.append("prepared_start")
	var previous:={}
	for key in keys:
		if tree.has_meta(key):previous[key]=tree.get_meta(key)
	tree.set_meta("timetable_id","round_the_clock")
	tree.set_meta("service_pack","previous import")
	Days.stage_start(tree,{service="K1",mode="ride",timeline="T028800"})
	var ok: bool=tree.get_meta("prepared_start").timetable_id=="round_the_clock" and not tree.has_meta("service_pack")
	# An old saved/remembered id stages the shipped day instead.
	Days.stage_start(tree,{service="B042",timetable_id="standard"})
	ok=ok and tree.get_meta("prepared_start").timetable_id=="round_the_clock"
	for key in keys:
		if tree.has_meta(key):tree.remove_meta(key)
	for key in previous:tree.set_meta(key,previous[key])
	return ok

func test_predictive_pack_opt_in_is_validated_and_keeps_classic_default():
	var original:=Pack.defaults("kerala_coast",false)
	var a:=Pack.build(original)
	if not a.ok or a.world.dispatcher().predictive.enabled:return "Classic default lost"
	var opted: Dictionary=original.duplicate(true);opted.dispatcher="predictive"
	var b:=Pack.build(opted)
	if not b.ok or not b.world.dispatcher().predictive.enabled:return "V2 import ignored"
	opted.dispatcher="unknown"
	return not Pack.build(opted).ok

func test_round_the_clock_day_is_available_and_every_vande_bharat_runs_the_whole_line():
	var day:=Days.definition("round_the_clock")
	if day.id!="round_the_clock" or day.dispatcher!="predictive":return "Round the Clock day missing"
	if not Days.available("round_the_clock"):return "Prepared Round the Clock data not loadable"
	var pack: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-round-the-clock.json"))
	# The new day (docs/new-day.md, 479 services since the density pass, 475 since the capacity pass) is authored here and made and
	# installed on the main PC: until then the installed day (and the registered
	# count) is the R101 one, made on another railway.
	var installed: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(day.starts.path_join("catalogue.json")))
	if pack.services.size()!=day.count and installed.get("layout_signature","")==pack.get("layout_signature",""):return "Roster differs from the registered count"
	# The coast's Vande Bharats; the new day's Ernakulam-Bengaluru pair (8 cars, over
	# the Palakkad line) is not one of them.
	var vb: Array=pack.services.filter(func(s):return s.journey.category=="vb" and not str(s.stops[-1].block).begins_with("CBE") and not str(s.stops[0].block).begins_with("CBE"))
	if vb.size()!=14:return "Expected seven Vande Bharat pairs"
	if pack.services.any(func(s):return s.get("speed_limit_kmh",0)!=(130 if s.journey.category=="vb" else 110)):return "Booked speeds: Vande Bharat 130, others 110"
	# Since R73 a Vande Bharat named for Kozhikode, Shoranur or Thrissur starts or ends
	# there; every other end of a Vande Bharat working is beyond the railway.
	var inside:=["Kozhikode","Shoranur Junction","Thrissur"]
	for s in vb:
		var enters: bool=s.stops[0].get("boundary","")=="entry"
		var leaves: bool=s.stops[-1].get("boundary","")=="exit"
		if s.stock!="vb16":return s.id+" is not a 16-car Vande Bharat"
		if not (enters or s.stops[0].name in inside) or not (leaves or s.stops[-1].name in inside):return s.id+" starts or ends short of a boundary or northern terminal"
		if not enters and not leaves:return s.id+" never crosses an edge of the railway"
	return true