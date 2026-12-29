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
	for id in ["chime","en/attn","en/id_K1","en/name_000","en/arriving_2","en/late_20","ml/attn","ml/id_K1","ml/name_000","ml/arriving_2",
		"ta/attn","ta/arriving_2","hi/attn","hi/id_K1"]:have[id]=true
	return {languages=["ml","ta","hi","en"],regions={kerala=["ml","hi","en"],tamil_nadu=["ta","hi","en"]},have=have,
		names={"A–B Express":"name_000"},template=["attn","#id","@name","#tail"]}

func test_a_sentence_is_attention_number_name_and_tail():
	var item:={kind="arriving",id="K1",name="A–B Express",platform=2,late=0}
	var got: Array=Notes.clips(_bank(),"en",item)
	if got!=["en/attn","en/id_K1","en/name_000","en/arriving_2"]:return "Got %s" % str(got)
	item.kind="late";item.late=20
	if Notes.clips(_bank(),"en",item)[-1]!="en/late_20":return "The late notice ends with the minutes"
	return true

func test_a_language_without_the_tail_says_nothing_and_an_unknown_train_loses_only_its_name_and_number():
	var item:={kind="arriving",id="K1",name="A–B Express",platform=2,late=0}
	# Hindi has no tail for platform 2 in this bank: Kerala says Malayalam and English.
	var seq: Array=Notes.sequence(_bank(),item,{})
	if seq!=["chime","ml/attn","ml/id_K1","ml/name_000","ml/arriving_2","gap","en/attn","en/id_K1","en/name_000","en/arriving_2"]:return "Got %s" % str(seq)
	item.id="X9";item.name="Somewhere–Else Passenger"
	if Notes.clips(_bank(),"en",item)!=["en/attn","en/arriving_2"]:return "An unknown train is announced by its platform alone"
	item.platform=9
	if not Notes.sequence(_bank(),item,{}).is_empty():return "A platform the bank cannot say must not be announced"
	return true

func test_a_tamil_nadu_station_speaks_tamil_first():
	var item:={kind="arriving",id="K1",name="A–B Express",platform=2,late=0}
	var tn:={code="ETMD",name="Ettimadai",board_local_name="எட்டிமடை"}
	var kl:={code="ERS",name="Ernakulam Junction",board_local_name="എറണാകുളം ജംഗ്ഷൻ"}
	if not Notes.tamil(tn) or Notes.tamil(kl):return "Tamil Nadu is told by the script of the station's own name"
	if Notes.languages(_bank(),tn)!=["ta","hi","en"] or Notes.languages(_bank(),kl)!=["ml","hi","en"]:return "The station's languages"
	var seq: Array=Notes.sequence(_bank(),item,tn)
	if seq.slice(0,3)!=["chime","ta/attn","ta/arriving_2"]:return "Got %s" % str(seq)
	if "ml/attn" in seq:return "Malayalam is not said in Tamil Nadu"
	return true

func test_lateness_is_rounded_down_to_what_the_bank_says():
	for pair in [[600,10],[899,10],[900,15],[1260,20],[3599,50],[3600,60],[20000,120]]:
		if Notes.late_step(pair[0])!=pair[1]:return "%d s is said as %d minutes" % [pair[0],Notes.late_step(pair[0])]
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

func test_the_shipped_bank_says_every_service_of_the_day_in_each_language():
	var bank:=Notes.load_bank()
	if bank.is_empty():return "No announcement bank"
	if bank.languages.is_empty():return "The bank has no language"
	var catalogue=JSON.parse_string(FileAccess.get_file_as_string("res://data/timetables/round_the_clock/starts/catalogue.json"))
	var rows=catalogue.services.values() if catalogue.services is Dictionary else catalogue.services
	for language: String in bank.languages:
		for r in rows:
			if preload("res://sim/stock/ported_stock.gd").light_engine(str(r.stock)):continue # an engine alone calls for nobody (game/station_calls.gd)
			for kind in ["arriving","arrived","departing","late"]:
				var item:={kind=kind,id=str(r.id),name=str(r.name),platform=3,late=30}
				var seq: Array=Notes.clips(bank,language,item)
				if seq.size()!=4:return "%s %s in %s is %s" % [item.id,kind,language,str(seq)]
				for c in seq:
					if not FileAccess.file_exists(str(bank.root)+c+".ogg") and not FileAccess.file_exists(str(bank.root)+c+".ogg.import"):return "Missing clip "+c
	return true

## A custom service has no number in the bank: "A special train", in each of the bank's languages.
func test_a_train_without_a_number_is_a_special_train():
	var bank: Dictionary = Notes.load_bank()
	for language in ["ml", "ta", "hi", "en"]:
		var said: Array = Notes.clips(bank, language, {id = "MY001", name = "Evening run", kind = "arriving", platform = 1, late = 0})
		if said != [language + "/attn", language + "/id_SPECIAL", language + "/arriving_1"]: return "%s says %s" % [language, said]
	return true
