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
	# As many services as the game says, once this pack's day is the installed one; what they are
	# is read from the pack, so another day needs nothing changed here.
	var installed: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(day.starts.path_join("catalogue.json")))
	if pack.services.size()!=day.count and installed.get("layout_signature","")==pack.get("layout_signature",""):return "Roster differs from the registered count"
	var vb: Array=pack.services.filter(func(s):return s.journey.category=="vb")
	if vb.is_empty():return "No Vande Bharat runs"
	# (A WAG-9 and the first suburban EMU are built for 100: docs/light-engines.md, docs/chennai/emu.md.)
	for s in pack.services:
		var booked:=130 if s.journey.category=="vb" else (100 if "wag9" in str(s.stock) or s.stock=="emu_chn" else 110)
		if s.get("speed_limit_kmh",0)!=booked:return "Booked speeds: Vande Bharat 130, behind or as a WAG-9 and the Chennai EMU 100, others 110: %s has %s" % [s.id,s.get("speed_limit_kmh",0)]
	# A Vande Bharat starts and ends at a terminal it is named for, or beyond the railway, and
	# there are as many each way between two places (tools/lib/day-card.mjs asks the same).
	var balance:={}
	for s in vb:
		var enters: bool=s.stops[0].get("boundary","")=="entry"
		var leaves: bool=s.stops[-1].get("boundary","")=="exit"
		var title: PackedStringArray=str(s.name).split("\u2013")
		if not str(s.stock).begins_with("vb"):return s.id+" is not a Vande Bharat rake"
		if not enters and title[0]!=str(s.stops[0].name):return s.id+" starts at a station it is not named for"
		if not leaves and not title[1].begins_with(str(s.stops[-1].name)):return s.id+" ends at a station it is not named for"
		var ends:=[s.journey.origin,s.journey.destination];ends.sort()
		balance[ends]=balance.get(ends,0)+(1 if ends[0]==s.journey.origin else -1)
	for ends in balance:
		if balance[ends]!=0:return "Vande Bharats between %s and %s do not run as many each way" % ends
	return true

func test_a_day_is_called_what_its_card_says_and_the_old_words_stand_without_one():
	var folder:="user://test_day_card"
	DirAccess.make_dir_recursive_absolute(folder)
	var place:={id="round_the_clock",name="Old",description="Old words",starts=folder,times="",count=3,dispatcher="predictive"}
	var path:=folder.path_join(Days.CARD)
	if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	if Days.described(place)!=place:return "A day without a card changed"
	var write:=func(value):FileAccess.open(path,FileAccess.WRITE).store_string(JSON.stringify(value))
	write.call({format=Days.CARD_FORMAT,name="New day 612",description="New words",count=612,benchmark={clock="09:05",service="M001",station="Madurai Junction"}})
	var day:=Days.described(place)
	var arrival: Dictionary=preload("res://game/performance_benchmark.gd").arrival_of(place)
	write.call({format="something else",name="No"})
	var other:=Days.described(place)
	DirAccess.remove_absolute(path)
	if day.name!="New day 612" or day.description!="New words" or day.count!=612 or day.starts!=folder:return "The card is not read: %s" % day
	if arrival.service!="M001" or arrival.station!="Madurai Junction":return "The benchmark does not ride the card's arrival"
	return true if other==place else "Another file was read as a card"
