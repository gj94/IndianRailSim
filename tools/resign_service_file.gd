extends SceneTree
## Signs a service file for the layout as built now and checks that it still
## loads (Job C Stage 2: the depot exit signals and the Shoranur road 7 move
## changed the layout signature). Only the signature itself is replaced, keeping
## the rest of the file byte for byte; ServicePack.build then validates every
## stop against the layout. Nothing is written unless it loads and --write is given.
##
##   --file=res://art/timetables/kerala-coast-overtakes-v2.json [--write]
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
	text = text.replace(old, signature)
	var built := Pack.build(JSON.parse_string(text))
	print("FILE %s\n  old %s\n  new %s\n  build ok=%s %s" % [path, old, signature, built.ok, built.get("reason", "")])
	if built.ok and option("write") == "true":
		var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(text); f.close()
		print("  written")
	quit(0 if built.ok else 1)
