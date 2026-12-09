extends RefCounted
const Notes := preload("res://game/station_announcements.gd")
const Board := preload("res://game/station_board.gd")
const Pack := preload("res://sim/service_pack.gd")
var _world

func world():
	if _world==null:
		var pack=JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-coast-overtakes-v2.json"))
		var built: Dictionary=Pack.build(pack)
		assert(built.ok,built.reason)
		_world=built.world
	return _world

func _bank() -> Dictionary:
	var have:={}
	for id in ["chime","en/attn","en/train_no","en/arriving","en/late","en/regret","en/c_K","en/c_1","en/pf_2","en/min_20","en/name_000","hi/attn"]:have[id]=true
	return {languages=["hi","en"],have=have,names={"A–B Express":"name_000"},templates={
		arriving={en=["en/attn","en/train_no","#id","@name","en/arriving","#pf"],hi=["hi/attn","hi/missing","#pf"]},
		late={en=["en/attn","en/train_no","#id","@name","en/late","#late","en/regret"]}}}

func test_a_sentence_is_the_template_with_its_slots_filled():
	var item:={kind="arriving",id="K1",name="A–B Express",platform=2,late=0}
	var got: Array=Notes.clips(_bank(),"en",item)
	var want:=["en/attn","en/train_no","en/c_K","en/c_1","en/name_000","en/arriving","en/pf_2"]
	if got!=want:return "Got %s" % str(got)
	return true

func test_a_language_that_lacks_a_clip_is_left_out_and_an_unknown_name_is_skipped():
	var item:={kind="arriving",id="K1",name="Somewhere–Else Passenger",platform=2,late=0}
	var seq: Array=Notes.sequence(_bank(),item)
	if seq!=["chime","en/attn","en/train_no","en/c_K","en/c_1","en/arriving","en/pf_2"]:return "Got %s" % str(seq)
	item.platform=9
	if not Notes.sequence(_bank(),item).is_empty():return "A platform the bank cannot say must not be announced without its number"
	return true

func test_lateness_is_rounded_down_to_what_the_bank_says():
	for pair in [[600,10],[899,10],[900,15],[1260,20],[3599,50],[3600,60],[20000,120]]:
		if Notes.late_step(pair[0])!=pair[1]:return "%d s is said as %d minutes" % [pair[0],Notes.late_step(pair[0])]
	var item:={kind="late",id="K1",name="A–B Express",platform=2,late=20}
	if Notes.clips(_bank(),"en",item)[-2]!="en/min_20":return "The late notice says the minutes"
	return true

func test_each_event_is_announced_once_and_only_about_trains_on_the_boards():
	var w=world()
	var kinds:={}
	var total:=0
	for code in ["ERS","QLN","TVC"]:
		var said:={}
		for step in 40:
			var now: float=w.clock_seconds()+step*30.0
			var ids:={}
			for r in Board.rows(w,code,"arrivals",now)+Board.rows(w,code,"departures",now):ids[r.id]=true
			for item in Notes.due(w,code,now,said):
				if not ids.has(item.id):return "%s is announced at %s but is not on its boards" % [item.id,code]
				if item.kind not in ["arriving","arrived","departing","late"]:return "Unknown kind "+item.kind
				if item.platform<=0:return "An announcement has no platform"
				kinds[item.kind]=true;total+=1
			if not Notes.due(w,code,now,said).is_empty():return "The same moment was announced twice at "+code
	return true

func test_a_train_about_to_leave_is_announced_with_its_platform():
	var w=world()
	var t=w.trains["K1"]
	var tt=t.timetable
	var rows: Array=Board.rows(w,"ERS","departures",tt.planned_departure(0)-60.0).filter(func(r):return r.id=="K1")
	if rows.is_empty():return "K1 is not on Ernakulam's departures"
	if rows[0].status!="Boarding":return true # not standing at the platform in this pack: nothing to say
	var said:={}
	var due: Array=Notes.due(w,"ERS",tt.planned_departure(0)-60.0,said).filter(func(i):return i.id=="K1")
	if due.size()!=1 or due[0].kind!="departing":return "K1 about to leave gives %s" % str(due)
	if due[0].platform!=rows[0].platform:return "The announcement names platform %d, the board %d" % [due[0].platform,rows[0].platform]
	if not Notes.due(w,"ERS",tt.planned_departure(0)-50.0,said).filter(func(i):return i.id=="K1").is_empty():return "K1 is announced twice"
	return true

func test_the_shipped_bank_says_every_service_of_the_day_in_english():
	var bank:=Notes.load_bank()
	if bank.is_empty():return "No announcement bank"
	if not "en" in bank.languages:return "The bank has no English"
	var catalogue=JSON.parse_string(FileAccess.get_file_as_string("res://data/timetables/round_the_clock/starts/catalogue.json"))
	var rows=catalogue.services.values() if catalogue.services is Dictionary else catalogue.services
	for r in rows:
		for kind in ["arriving","arrived","departing","late"]:
			var item:={kind=kind,id=str(r.id) if r.has("id") else "K1",name=str(r.name),platform=3,late=30}
			var seq: Array=Notes.clips(bank,"en",item)
			if seq.is_empty():return "%s cannot be announced (%s)" % [item.id,kind]
			if not seq.any(func(c):return c.begins_with("en/name_")):return "%s has no name clip" % r.name
			for c in seq:
				if not FileAccess.file_exists(str(bank.root)+c+".ogg") and not FileAccess.file_exists(str(bank.root)+c+".ogg.import"):return "Missing clip "+c
	return true
