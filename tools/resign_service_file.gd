extends SceneTree
## Signs a service file for the layout as built now and checks that it still
## loads (Job C Stage 2: the depot exit signals and the Shoranur road 7 move
## changed the layout signature). Only the signature itself is replaced, keeping
## the rest of the file byte for byte; ServicePack.build then validates every
## stop against the layout. Nothing is written unless it loads and --write is given.
##
##   --file=res://art/timetables/kerala-coast-overtakes-v2.json [--write]
##
## --marks-without=<switch>,...: also moves the stopping marks. A stop is written as
## metres along its platform road, and a line joined to a station can make its roads
## longer or shorter (Palakkad Jn, Podanur Jn and Nagercoil Jn, 22 Dec 2026). The file
## must be signed for the railway without those switches of kerala_coast.gd: every stop
## that stood at its train's mark there (BerthClearance.marker) moves with the mark to the
## railway as it is now; a stop elsewhere on a road that has changed stops the tool.
## Names, times, roads, waits and passers are left as they are, byte for byte.
const Pack := preload("res://sim/service_pack.gd")

func _initialize() -> void:call_deferred("run")

func option(name: String) -> String:
	for arg in OS.get_cmdline_user_args():
		if arg == "--" + name:return "true"
		if arg.begins_with("--" + name + "="):return arg.trim_prefix("--" + name + "=")
	return ""

func run() -> void:
	var path := option("file")
	var text := FileAccess.get_file_as_string(path)
	var data: Dictionary = JSON.parse_string(text)
	var world := Pack.blank(str(data.layout), bool(data.get("boundary_network", false)))
	var signature := Pack.signature(world)
	var old: String = data.layout_signature
	if text.count(old) != 1:printerr("Signature not found exactly once");quit(1);return
	var without := option("marks-without")
	if not without.is_empty():
		text = remark(text, world, without.split(","))
		if text.is_empty():quit(1);return
	text = text.replace(old, signature)
	var built := Pack.build(JSON.parse_string(text))
	print("FILE %s\n  old %s\n  new %s\n  build ok=%s %s" % [path, old, signature, built.ok, built.get("reason", "")])
	if built.ok and option("write") == "true":
		var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(text); f.close()
		print("  written")
	quit(0 if built.ok else 1)

func remark(text: String, now: RailWorld, switches: PackedStringArray) -> String:
	var kerala: GDScript = load("res://sim/layouts/kerala_coast.gd")
	const Berth := preload("res://sim/berth_clearance.gd")
	for name in switches:kerala.set(name, false)
	var before := Pack.build(JSON.parse_string(text))
	for name in switches:kerala.set(name, true)
	if not before.ok:printerr("On the railway without %s: %s" % [",".join(switches), before.reason]);return ""
	var was: RailWorld = before.world
	var pattern := RegEx.create_from_string("\"position_m\": *(-?[0-9.]+)")
	var found := pattern.search_all(text)
	var out := ""
	var from := 0
	var n := 0
	var moved := {}
	for service: Dictionary in before.data.services:
		var t: Train = was.trains[service.id]
		for stop: Dictionary in service.stops:
			if n >= found.size():printerr("A stop without position_m");return ""
			var number: RegExMatch = found[n];n += 1
			var road: String = stop.block
			var d := int(stop.direction)
			var value := number.get_string(1)
			if absf(float(value) - float(stop.position_m)) > .001:printerr("Stops out of order at ", service.id);return ""
			# The planner's marks are of the family a service is booked on, a few metres
			# longer or shorter than its own rake: a stop moves as far as the mark does.
			var old_mark: float = Berth.marker(was, t, road, d)
			var shift: float = Berth.marker(now, t, road, d) - old_mark
			if absf(shift) < .001:continue
			if absf(old_mark - float(stop.position_m)) > 30.0:
				printerr("%s stands at %s on %s, far from its mark, and the road has changed" % [service.id, value, road]);return ""
			var mark: float = float(stop.position_m) + shift
			var row: Array = moved.get(road, [0, INF, -INF])
			row[0] += 1;row[1] = minf(row[1], mark - float(stop.position_m));row[2] = maxf(row[2], mark - float(stop.position_m))
			moved[road] = row
			out += text.substr(from, number.get_start(1) - from) + JSON.stringify(mark)
			from = number.get_end(1)
	if n != found.size():printerr("%d marks in the file for %d stops" % [found.size(), n]);return ""
	for road: String in moved:print("  %s: %d stops moved %.3f to %.3f m along the road" % ([road] + moved[road]))
	return out + text.substr(from)
