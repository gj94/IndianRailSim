extends RefCounted
## Assists (game/assists.gd): defaults, presets, carrying over the old Journey tools
## switches, the route note built from them, and the whole-train-on-platform aid.
const Assists := preload("res://game/assists.gd")
const RouteAhead := preload("res://game/route_ahead.gd")
const Fit := preload("res://game/platform_fit.gd")
const Card := preload("res://game/line_ahead_card.gd")
const DIR := "user://test_assists"

func _paths() -> Array:
	DirAccess.make_dir_recursive_absolute(DIR)
	for f in ["assists.cfg","journey.cfg"]:DirAccess.remove_absolute(DIR+"/"+f)
	return [DIR+"/assists.cfg",DIR+"/journey.cfg"]

func _restore() -> void:
	Assists.load_file()

func test_defaults_are_the_agreed_realistic_set():
	var p:=_paths()
	Assists.load_file(p[0],p[1])
	var want:={speed=true,limit=true,limit_next_distance=true,limit_next_value=false,overspeed=false,
		signal_aspect=false,signal_distance=true,feather=false,hold_reason=false,proceed_notice=false,
		line_card=true,key_hints=false,platform_fit=false,gradient=false,platform_side=false,buffer=false}
	var result: Variant=true
	for id in want:
		if Assists.on(id)!=want[id]:result="%s should be %s" % [id,want[id]];break
	if result==true and Assists.preset_name()!="Realistic":result="Preset %s" % Assists.preset_name()
	_restore()
	return result

func test_choices_are_saved_and_presets_apply():
	var p:=_paths()
	Assists.load_file(p[0],p[1])
	Assists.set_value("signal_aspect",true,p[0])
	Assists.load_file(p[0],p[1])
	var result: Variant=true
	if not Assists.on("signal_aspect"):result="Choice not saved"
	elif Assists.preset_name()!="Custom":result="Should be custom, is %s" % Assists.preset_name()
	else:
		Assists.apply_preset("Everything off",p[0])
		if Assists.ids().any(func(id):return Assists.on(id)):result="Everything off left one on"
		Assists.apply_preset("Everything on",p[0])
		if Assists.preset_name()!="Everything on":result="Everything on reads %s" % Assists.preset_name()
	_restore()
	return result

func test_old_journey_switches_turned_off_carry_over():
	var p:=_paths()
	var old:=ConfigFile.new()
	old.set_value("options","show_signal_aspect",false);old.set_value("options","route_strip",false)
	old.save(p[1])
	Assists.load_file(p[0],p[1])
	var result: Variant=true
	if Assists.on("signal_aspect") or Assists.on("limit_next_distance"):result="Old off switches not carried"
	elif not Assists.on("speed"):result="Speed should keep its default"
	_restore()
	return result

func test_route_note_shows_only_the_parts_allowed():
	var facts:={grade=4.0,next_limit=50/3.6,limit_in=420.0,platform="left"}
	var all:=RouteAhead.text_for(facts,func(_id):return true)
	if not ("Grade" in all and "50 km/h in 420 m" in all and "Booked platform left" in all):return "All on: %s" % all
	var realistic:=RouteAhead.text_for(facts,func(id):return id=="limit_next_distance")
	if realistic!="Limit change in 420 m":return "Distance only: %s" % realistic
	var value:=RouteAhead.text_for(facts,func(id):return id=="limit_next_value")
	if value!="Next limit 50 km/h":return "Value only: %s" % value
	return true if RouteAhead.text_for(facts,func(_id):return false).is_empty() else "Nothing on should say nothing"

func test_card_keeps_only_the_clock_when_switched_off():
	var journey:={scheduled=true,distance_m=4000.0,estimated_seconds=300.0,waiting="S12"}
	if not Card.plan(journey,{rows=[]},func(id):return id!="line_card").is_empty():return "Card rows with the card off"
	var items: Array=Card.plan(journey,{rows=[]},func(id):return id!="hold_reason")
	for item: Dictionary in items:
		if item.kind=="stop" and item.waiting:return "Held mark shown with the reason aid off"
	return true

func test_platform_fit_turns_green_exactly_when_the_stop_would_count():
	var w:=preload("res://tests/kerala_fixture.gd").historical_crossing()
	var t: Train=w.trains.K1
	t.automatic=false
	t.timetable.index=1;t.timetable.at_stop=false
	var stop: Dictionary=t.timetable.stops[1]
	var bounds:=preload("res://sim/berth_clearance.gd").limits(w,stop.block)
	var dir:=int(stop.direction)
	var first: float=bounds.x+t.length if dir==1 else bounds.x
	var last: float=bounds.y if dir==1 else bounds.y-t.length
	var short_at: float=first-2.0 if dir==1 else last+2.0
	var seen:=[]
	for at in [first+.5,last-.5,short_at]:
		w.place_train(t,stop.block,at,dir)
		var fit:=Fit.facts(w,t)
		if fit.is_empty():return "No fit at %.1f" % at
		seen.append(fit)
	if not seen[0].all_on or not seen[1].all_on:return "Whole train on not green %s" % [seen]
	if seen[2].all_on:return "Short of the platform shown green %s" % [seen[2]]
	# Head and tail as fractions of the usable platform: all of it on means 0..1.
	for f: Dictionary in seen.slice(0,2):
		if f.tail<-.01 or f.head>1.01 or f.head<=f.tail:return "Fractions %s" % [f]
	t.automatic=true
	return true if Fit.facts(w,t).is_empty() else "Shown for an AI-driven train"
