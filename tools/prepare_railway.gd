extends SceneTree
## Makes the prepared railway and scenery the game reads at the start (docs/load-time.md):
##   godot --headless --path . --script res://tools/prepare_railway.gd [-- --railway-only | --scenery-only | --trains-only | --roads-only]
## The build runs it before the export; tests/test_prepared_railway.gd and
## test_prepared_scenery.gd compare what is read back with what the game works out itself.
const Railway := preload("res://sim/prepared_railway.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

func _initialize() -> void: run.call_deferred()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--scenery-only" in args: scenery(); quit(); return
	if "--trains-only" in args: trains(); quit(); return
	if "--roads-only" in args: roads(Kerala.lay_out(true)); quit(); return
	Railway.off = true
	var began := Time.get_ticks_msec()
	var w: RailWorld = Kerala.lay_out(true)
	var parts := Railway.parts_of(w)
	for name: String in parts:
		if var_to_bytes(bytes_to_var(var_to_bytes(parts[name]))) != var_to_bytes(parts[name]) or holds_object(parts[name]):
			printerr("PREPARE the part '%s' does not survive being written" % name); quit(1); return
	# The key of the packaged game (its switches only) and of the project folder (its files too).
	var failed := Railway.write(Railway.FILE, [Railway.key(true, Railway.SOURCES, true), Railway.key(true, Railway.SOURCES, false)], parts)
	if failed != OK: printerr("PREPARE cannot write %s (%d)" % [Railway.FILE, failed]); quit(1); return
	print("PREPARE railway: %.1f MB in %.1f s" % [FileAccess.get_size(Railway.FILE) / 1e6, (Time.get_ticks_msec() - began) / 1000.0])
	if not "--railway-only" in args: roads(w); scenery(); trains()
	quit()

## The stations' roads and the ways between them, for the checks of a custom service (docs/custom-service.md).
func roads(w: RailWorld) -> void:
	const Roads := preload("res://game/custom/road_model.gd")
	var began := Time.get_ticks_msec()
	var failed := Railway.write(Roads.FILE, [Roads.key(true), Roads.key(false)], {Roads.PART: Roads.from_world(w)})
	if failed != OK: printerr("PREPARE cannot write %s (%d)" % [Roads.FILE, failed]); quit(1); return
	print("PREPARE roads: %.2f MB in %.1f s" % [FileAccess.get_size(Roads.FILE) / 1e6, (Time.get_ticks_msec() - began) / 1000.0])

## The scenery's part, from a railway with the shipped day's trains on it.
func scenery() -> void:
	const Scenery := preload("res://game/prepared_scenery.gd")
	const Starts := preload("res://persistence/service_starts.gd")
	Railway.off = false
	var began := Time.get_ticks_msec()
	var start: Dictionary = Starts.load_start(Starts.catalogue().data.services[0])
	if not start.ok: printerr("PREPARE no service to take the day from: " + start.reason); quit(1); return
	if not start.world.has_meta(Railway.META): printerr("PREPARE the railway just written is not taken"); quit(1); return
	var parts := Scenery.make(start.world)
	for name: String in parts:
		if var_to_bytes(bytes_to_var(var_to_bytes(parts[name]))) != var_to_bytes(parts[name]) or holds_object(parts[name]):
			printerr("PREPARE the part '%s' does not survive being written" % name); quit(1); return
	var failed := Railway.write(Scenery.FILE, [Scenery.key(true), Scenery.key(false)], parts)
	if failed != OK: printerr("PREPARE cannot write %s (%d)" % [Scenery.FILE, failed]); quit(1); return
	print("PREPARE scenery: %.1f MB in %.1f s" % [FileAccess.get_size(Scenery.FILE) / 1e6, (Time.get_ticks_msec() - began) / 1000.0])

## What the game would read back from the graphics card to know of the trains' models.
func trains() -> void:
	const Shapes := preload("res://game/train_shapes.gd")
	var began := Time.get_ticks_msec()
	var parts := Shapes.make()
	for name: String in parts:
		# (Every net before a windscreen, the WAP-4's, WAP-5's and WDP-4D's, has given way to bars that are
		# made from numbers: game/stone_guards.gd. So there may be none to thin.)
		if (parts[name].is_empty() and name != "guards") or holds_object(parts[name]): printerr("PREPARE the trains' '%s' are missing or cannot be written" % name); quit(1); return
	var failed := Railway.write(Shapes.FILE, [Shapes.key(true), Shapes.key(false)], parts)
	if failed != OK: printerr("PREPARE cannot write %s (%d)" % [Shapes.FILE, failed]); quit(1); return
	print("PREPARE trains: %.1f MB in %.1f s" % [FileAccess.get_size(Shapes.FILE) / 1e6, (Time.get_ticks_msec() - began) / 1000.0])
	const Shadows := preload("res://game/train_shadow_shapes.gd")
	began = Time.get_ticks_msec()
	var shadows := Shadows.make_all()
	if shadows.is_empty() or holds_object(shadows): printerr("PREPARE the trains' shadows are missing or cannot be written"); quit(1); return
	failed = Railway.write(Shadows.FILE, [Shadows.key(true), Shadows.key(false)], shadows)
	if failed != OK: printerr("PREPARE cannot write %s (%d)" % [Shadows.FILE, failed]); quit(1); return
	print("PREPARE train shadows: %.1f MB in %.1f s" % [FileAccess.get_size(Shadows.FILE) / 1e6, (Time.get_ticks_msec() - began) / 1000.0])

static func holds_object(v) -> bool:
	if v is Object: return true
	if v is Array:
		for item in v:
			if holds_object(item): return true
	elif v is Dictionary:
		for item in v:
			if holds_object(v[item]): return true
	return false
