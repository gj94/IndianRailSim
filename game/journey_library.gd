extends RefCounted
## Local browsing preferences only. Never writes authored services or railway state.
const STOCK_KEYS:=["","icf","lhb","vb8","vb16","ab2","named","unit","diesel","goods"]
const STOCK_LABELS:=["All trains","ICF rakes","LHB rakes","Vande Bharat · 8","Vande Bharat · 16","Amrit Bharat 2.0","Tejas, Humsafar and other named rakes","MEMU, DEMU and EMU","Diesel-hauled","Goods locomotives and light engines"]
const Stock:=preload("res://sim/stock/ported_stock.gd")
const Days:=preload("res://persistence/operating_days.gd")
var favourites: Array[String]=[]
var selections: Dictionary={}
var timetable:="round_the_clock"
var stock:=""
var favourites_only:=false
var through_only:=false

func restore(path: String) -> void:
	var config:=ConfigFile.new()
	if config.load(path)!=OK:return
	timetable=str(config.get_value("library","timetable","round_the_clock"))
	if not Days.DAYS.any(func(day):return day.id==timetable):timetable="round_the_clock"
	stock=str(config.get_value("library","stock",""))
	if stock not in STOCK_KEYS:stock=""
	favourites_only=config.get_value("library","favourites_only",false)==true
	through_only=config.get_value("library","through_only",false)==true
	favourites.clear();selections.clear()
	var entries=config.get_value("library","favourites",[])
	if entries is Array:
		for entry in entries.slice(0,512):
			if entry is String and entry.length()<100 and entry.count(":")==1 and entry not in favourites:favourites.append(entry)
	var remembered=config.get_value("library","selections",{})
	if remembered is Dictionary:
		for day in Days.DAYS:
			var id=remembered.get(day.id,"K1")
			if id is String and id.is_valid_identifier():selections[day.id]=id

func write(config: ConfigFile) -> void:
	for key in ["timetable","stock","favourites_only","through_only","favourites","selections"]:config.set_value("library",key,get(key))

func favourite(day: String,id: String) -> bool:
	return day+":"+id in favourites

func toggle(day: String,id: String) -> void:
	var key:=day+":"+id
	if key in favourites:favourites.erase(key)
	else:favourites.append(key)

func accepts(row: Dictionary, day: String, query: String) -> bool:
	if not stock.is_empty() and not in_group(stock,row.get("stock","")):return false
	if favourites_only and not favourite(day,row.id):return false
	if through_only and not covers_full_route(row):return false
	var haystack: String=(row.get("name","")+" "+row.id+" "+row.get("origin","")+" "+row.get("destination","")+" "+row.get("stock","")).to_lower()
	# Match visible stock names and station calls as independent search words.
	if row.get("stock","") in ["vb8","vb16","vb8o","vb16o"]:haystack+=" vande bharat"
	elif row.get("stock","")=="ab2":haystack+=" amrit bharat wap-5 wap5 push-pull"
	# Every family is searchable by its label: "tejas", "wdp-4d", "memu", "diesel"...
	var label: String=str(preload("res://sim/stock/ported_stock.gd").LABELS.get(row.get("stock",""),"")).to_lower()
	haystack+=" "+label+" "+label.replace("-","")
	if "wdm" in label or "wdp" in label or "demu" in label:haystack+=" diesel"
	elif row.get("stock","") in ["icf","lhb"]:haystack+=" wap-7 wap7"
	for call in row.get("calls",[]):haystack+=" "+str(call.get("name","")).to_lower()
	for word in query.to_lower().replace("\t"," ").replace("\n"," ").replace("+"," ").split(" ",false):
		if not haystack.contains(word):return false
	return true

## Browser groups: a rake family whichever locomotive hauls it, the named
## fixed rakes, the multiple units, anything behind a diesel, and the goods locomotives.
static func in_group(group: String, family: String) -> bool:
	match group:
		"icf","lhb":return Stock.base(family)==group
		"vb8","vb16":return Stock.ORANGE.get(family,family)==group # in either colour
		"named":return Stock.IR_RAKES.has(family)
		"unit":return Stock.IR_UNITS.has(family) or family=="emu_chn"
		"diesel","goods":
			var loco: String=Stock.LOCO_VARIANTS[family][1] if Stock.LOCO_VARIANTS.has(family) else (Stock.IR_RAKES[family][0] if Stock.IR_RAKES.has(family) else "")
			if group=="goods":return loco.begins_with("wag") or Stock.light_engine(family)
			return loco in Stock.DIESELS or family=="demu"
	return family==group

static func covers_full_route(row: Dictionary) -> bool:
	# A distant origin/destination may lie beyond the map. Match the actual
	# on-map calls as well as the endpoints retained by older catalogues.
	var names: Array=[row.get("origin",""),row.get("destination","")]
	for call in row.get("calls",[]):
		if not call.has("boundary"):names.append(call.get("name",""))
	# The whole main line: from Kozhikode since the map was continued north.
	var layout=preload("res://sim/layouts/kerala_coast.gd")
	var north_end: String="Kozhikode" if layout.branch_lines and layout.north_line else "Ernakulam Junction"
	return north_end in names and "Nagercoil Junction" in names
