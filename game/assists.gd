extends RefCounted
## Driving aids the player can switch on or off: every hint the HUD gives beyond what
## a driver sees from the cab. Read anywhere with `Assists.on("speed")`; changed from
## Home → Settings → Assists or the pause menu (HUD & assists), saved in assists.cfg.
## Presentation only, but for Automatic doors: off, the player opens and closes the
## doors of the train they drive (game/door_control.gd, docs/doors.md).
const FILE := "user://assists.cfg"
const GROUPS := ["Speed & limits","Signals","Route","Doors","Notices"]
## id, group, name, what it shows, default. Order is the page's order.
const LIST := [
	["speed","Speed & limits","Speed readout","Your speed in km/h on the driver's strip.",true],
	["limit","Speed & limits","Speed limit","The current limit, as the yellow board beside your speed.",true],
	["limit_next_distance","Speed & limits","Next limit change","How far it is to the next change of speed limit.",true],
	["limit_next_value","Speed & limits","Next limit value","What the next speed limit will be, in km/h.",false],
	["overspeed","Speed & limits","Overspeed alarm","Your speed and the limit flash red when you are over it.",false],
	["signal_aspect","Signals","Next signal's aspect","The colour the next signal shows, on the driver's strip.",false],
	["signal_distance","Signals","Next signal's distance","How far it is to the next signal.",true],
	["feather","Signals","Route indicator on the card","The lit junction feather of the next signal, on the line-ahead card.",false],
	["gradient","Route","Gradient","The gradient under the train, in parts per thousand.",false],
	["platform_side","Route","Booked platform side","Which side the platform is on at your next stop.",false],
	["platform_fit","Route","Whole train on the platform","A bar showing where your train stands on the booked platform; green when all of it is on.",false],
	["buffer","Route","Buffer stop warning","How far it is to the buffer stop when one is near.",false],
	["line_card","Route","Line-ahead card","Stations coming, the road taken through each, the next stop, its time and your lateness. The clock stays either way.",true],
	["auto_doors","Doors","Automatic doors","The doors open and close by themselves at your stops. Off: you open and close them (O, controller A), and a stop counts once they have been open 20 s.",false],
	["hold_reason","Notices","Reason for a red signal","Why you are being held (\"Expect a wait at …\") and the held marker on the card.",false],
	["proceed_notice","Notices","Proceed-signal notification","A notice and chime when a signal you were waiting at clears.",false],
	["key_hints","Notices","Key hints","Reminders of the keys when a journey starts or the view changes.",false],
]
const PRESETS := {
	"Realistic":"The standard set: speed, limits, the next signal's distance and the line-ahead card.",
	"Everything off":"No aids at all. Read the speedometer, the lineside boards and the signals.",
	"Everything on":"Every aid and notice.",
}
static var values := {}
static var _loaded_from := ""

static func ids() -> Array:
	return LIST.map(func(row):return row[0])

static func defaults() -> Dictionary:
	var out:={}
	for row in LIST:out[row[0]]=row[4]
	return out

static func row(id: String) -> Array:
	for r in LIST:if r[0]==id:return r
	return []

static func on(id: String) -> bool:
	if _loaded_from.is_empty():load_file()
	return bool(values.get(id,row(id)[4] if not row(id).is_empty() else true))

static func set_value(id: String, value: bool, path: String=FILE) -> int:
	if _loaded_from.is_empty():load_file(path)
	values[id]=value
	return save(path)

static func toggle(id: String, path: String=FILE) -> int:
	return set_value(id,not on(id),path)

static func apply_preset(name: String, path: String=FILE) -> int:
	values=defaults()
	if name=="Everything off":for id in values:values[id]=false
	elif name=="Everything on":for id in values:values[id]=true
	return save(path)

## The preset the current choices match, or "Custom".
static func preset_name() -> String:
	if _loaded_from.is_empty():load_file()
	var all_on:=true;var all_off:=true
	for id in ids():
		if on(id):all_off=false
		else:all_on=false
	if values==defaults():return "Realistic"
	if all_off:return "Everything off"
	if all_on:return "Everything on"
	return "Custom"

static func load_file(path: String=FILE, journey_path: String="user://journey.cfg") -> void:
	_loaded_from=path
	values=defaults()
	var config:=ConfigFile.new()
	if config.load(path)==OK:
		for id in ids():values[id]=config.get_value("assists",id,values[id])==true
		return
	# First run with assists: carry over the old Journey tools switches the player had
	# turned off (on was their default, so an "on" says nothing about a choice).
	var old:=ConfigFile.new()
	if old.load(journey_path)!=OK:return
	if old.get_value("options","show_signal_aspect",true)==false:values.signal_aspect=false
	if old.get_value("options","clearance_alert",true)==false:values.proceed_notice=false
	if old.get_value("options","route_strip",true)==false:
		for id in ["gradient","limit_next_distance","limit_next_value","platform_side"]:values[id]=false

## One string that changes whenever any choice does: for views that redraw only on change.
static func signature() -> String:
	var out:=""
	for id in ids():out+="1" if on(id) else "0"
	return out

static func save(path: String=FILE) -> int:
	var config:=ConfigFile.new()
	for id in ids():config.set_value("assists",id,on(id))
	return config.save(path)
