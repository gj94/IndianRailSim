extends RefCounted
## What a station's public address says (9 December 2026, the user: "we need a train
## announcement service in stations"). Read-only and kept out of sim/, like the boards it
## reads (game/station_board.gd): which trains are about to arrive, have arrived, are about
## to leave or are running late at one station, each said once, and the clips that say it.
## game/station_announcer.gd plays them; docs/station-announcements.md.
##
## The voice is a bank of clips (assets/sounds/announcements/, made by
## tools/announcements/build_bank.py), whole phrases so a neural voice keeps its melody:
## the attention call, one clip for each train's number, one for each service name, and a
## tail for each platform (or lateness), in Malayalam, Tamil, Hindi and English.
const Board := preload("res://game/station_board.gd")
const ARRIVING_WITHIN := 150.0   # s before the expected arrival of a train on its way in
const DEPARTING_WITHIN := 75.0   # s before the expected departure of a train at the platform
const LATE_FROM := 600.0         # a train this late or later is announced as late
const LATE_BEFORE := 900.0       # ...once, within this long of its booked time
const LATE_STEPS := [10,15,20,25,30,40,45,50,60,75,90,120]
const FORGET := 3600.0

## The new announcements at a station since the last call with the same `said`
## (a Dictionary this function keeps the said keys in). Each: {kind, id, name, platform,
## late (minutes, for "late"), key}. Order: late notices, arrivals, departures.
static func due(world, code: String, now: float, said: Dictionary) -> Array:
	var out:=[]
	for key in said.keys():
		if now-float(said[key])>FORGET or float(said[key])>now+1.0:said.erase(key)
	var arrivals: Array=Board.rows(world,code,"arrivals",now)
	var departures: Array=Board.rows(world,code,"departures",now)
	for r: Dictionary in arrivals:
		if r.status=="Not stopping" or r.status=="Arrived":continue
		var late: float=r.expected-r.booked
		if late>=LATE_FROM and r.booked-now<LATE_BEFORE and r.expected-now>ARRIVING_WITHIN*2.0:
			_say(out,said,now,"late",r,late_step(late))
	for r: Dictionary in arrivals:
		if r.status=="Approaching" or (r.status!="Arrived" and r.status!="Not stopping" and _running(world,r) and r.expected-now<=ARRIVING_WITHIN):
			_say(out,said,now,"arriving",r)
		elif r.status=="Arrived" and now-r.expected<45.0 and not said.has(_key("arriving",r)):
			# Nobody heard it coming (you walked in, or the game was just loaded).
			_say(out,said,now,"arrived",r)
	for r: Dictionary in departures:
		if r.status=="Boarding" and r.expected-now<=DEPARTING_WITHIN and r.expected-now>10.0:
			_say(out,said,now,"departing",r)
	return out

static func _running(world, r: Dictionary) -> bool:
	var t=world.trains.get(r.id)
	return t!=null and t.lifecycle=="active" and t.timetable!=null and t.timetable.index==r.stop and not t.timetable.at_stop

static func _key(kind: String, r: Dictionary) -> String:
	return "%s:%s:%d" % [kind,r.id,int(r.stop)]

static func _say(out: Array, said: Dictionary, now: float, kind: String, r: Dictionary, late: int=0) -> void:
	var key:=_key(kind,r)
	if said.has(key):return
	said[key]=now
	out.append({kind=kind,id=str(r.id),name=str(r.name),platform=int(r.platform),late=late,key=key})

## Lateness in minutes, rounded down to a step the bank can say.
static func late_step(seconds: float) -> int:
	var minutes:=int(seconds/60.0)
	var best: int=LATE_STEPS[0]
	for step in LATE_STEPS:
		if step<=minutes:best=step
	return best

## The clip ids of one announcement in one language, or [] when the bank cannot say it.
## A sentence is the bank's template: attention, "#id" (the train's number: `id_<ID>`),
## "@name" (the service's name clip) and "#tail" (`<kind>_<platform>`, or `late_<minutes>`).
## A train whose number the bank does not hold (a custom service, a user timetable's) is "a special
## train"; a name it does not hold is left out; without the
## attention or the tail the language says nothing.
static func clips(bank: Dictionary, language: String, item: Dictionary) -> Array:
	var have: Dictionary=bank.get("have",{})
	var out:=[]
	for token: String in bank.get("template",["attn","#id","@name","#tail"]):
		match token:
			"#id":
				var c:="%s/id_%s" % [language,str(item.id).to_upper()]
				if have.has(c):out.append(c)
				elif have.has(language+"/id_SPECIAL"):out.append(language+"/id_SPECIAL") # "A special train"
			"@name":
				var slug:=str(bank.get("names",{}).get(item.name,""))
				var c:="%s/%s" % [language,slug]
				if not slug.is_empty() and have.has(c):out.append(c)
			"#tail":
				var c:=("%s/late_%d" % [language,int(item.late)]) if item.kind=="late" else ("%s/%s_%d" % [language,item.kind,int(item.platform)])
				if not have.has(c):return []
				out.append(c)
			_:
				var c:="%s/%s" % [language,token]
				if not have.has(c):return []
				out.append(c)
	return out

## The languages a station speaks: Tamil, Hindi, English where its name board is in Tamil
## script, Malayalam, Hindi, English elsewhere (the bank's `regions`), each only if the bank holds it.
static func languages(bank: Dictionary, station: Dictionary={}) -> Array:
	var regions: Dictionary=bank.get("regions",{})
	if regions.is_empty():return bank.get("languages",[])
	return regions.get("tamil_nadu" if tamil(station) else "kerala",bank.get("languages",[]))

## A station of Tamil Nadu (its name board is in Tamil).
static func tamil(station: Dictionary) -> bool:
	return preload("res://game/station_board_names.gd").tamil(station)

## The whole announcement: the chime, then each of the station's languages.
static func sequence(bank: Dictionary, item: Dictionary, station: Dictionary={}) -> Array:
	var out:=[]
	for language: String in languages(bank,station):
		var part:=clips(bank,language,item)
		if part.is_empty():continue
		if not out.is_empty():out.append("gap")
		out.append_array(part)
	if out.is_empty():return out
	if bank.get("have",{}).has("chime"):out.push_front("chime")
	return out

## The bank's index (res://assets/sounds/announcements/bank.json) with `have`, the set of
## clip ids; {} when there is no bank.
static func load_bank(root: String="res://assets/sounds/announcements/") -> Dictionary:
	if not FileAccess.file_exists(root+"bank.json"):return {}
	var bank=JSON.parse_string(FileAccess.get_file_as_string(root+"bank.json"))
	if not bank is Dictionary:return {}
	bank.have={}
	for id in bank.get("clips",[]):bank.have[id]=true
	bank.root=root
	return bank
