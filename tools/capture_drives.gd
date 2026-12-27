extends SceneTree
## Pictures of the short drives' pages alone (docs/disruptions/drives.md): Home with its choice,
## the list, a drive's briefing, its report and the card over an empty HUD. No railway and no
## scenery, so any graphics card can draw it.
##   <godot> --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/capture_drives.gd
##     -- --out=<folder> [--logbook=<folder with a drive's report>]
const Drives := preload("res://persistence/short_drives.gd")
const Days := preload("res://persistence/operating_days.gd")
const Logbook := preload("res://persistence/logbook.gd")

func _initialize() -> void: call_deferred("run")

func _arg(name: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--" + name + "="): return argument.trim_prefix("--" + name + "=")
	return fallback

func _shot(out: String, label: String) -> void:
	for i in 6: await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	var path := out.path_join("%s-%dx%d.png" % [label, picture.get_width(), picture.get_height()])
	picture.save_png(path)
	print("saved ", path)

func run() -> void:
	var out := _arg("out", ProjectSettings.globalize_path("res://.local/drives/pictures"))
	DirAccess.make_dir_recursive_absolute(out)
	var book := Logbook.new(_arg("logbook", "res://.local/drives/logbook"))
	var home: Control = preload("res://game/launch_home.gd").new(); root.add_child(home); home.open()
	home.buttons.drives.grab_focus()
	await _shot(out, "home")
	home.show_drives()
	home.drives.logbook = book
	while home.drives.busy(): await process_frame
	home.drives.show_list(home.drives.list, Drives.results(book.entries().rows))
	await _shot(out, "list")
	home.drives.navigate(Vector2i.RIGHT)
	await _shot(out, "list-one-kind")
	var drive: Dictionary = home.drives.list[0]
	home.hide()
	var page := preload("res://game/journey_pages.gd").new(book); root.add_child(page)
	page.show_drive(drive, [["Start driving", "report:resume"], ["Pause menu", "report:pause"]])
	await _shot(out, "briefing")
	for row: Dictionary in book.entries().rows:
		if not row.report.has("drive"): continue
		page.show_report(row.report, [["Next drive: " + str(home.drives.list[1].title), "drive:next"], ["This drive again", "drive:again"], ["All short drives", "drive:list"], ["Carry on with this train", "report:resume"], ["Logbook", "report:logbook"], ["Pause menu", "report:pause"]])
		await _shot(out, "report-" + str(row.report.drive.kind))
	page.hide()
	await _card(out, drive)
	quit()

## The card where it stands on the HUD, over nothing.
func _card(out: String, drive: Dictionary) -> void:
	var hud = preload("res://game/hud.gd").new(); root.add_child(hud)
	var session = preload("res://game/drive_session.gd").begin(drive)
	var card = preload("res://game/drive_card.gd").new()
	var clock := {seconds = float(drive.clock) + 200.0}
	var world := Clocked.new(); world.at = clock.seconds
	card.book = {drive = session, records = {}, game = Stand.new(hud, world, drive.service)}
	hud.add_child(card)
	hud.refresh_visibility() if hud.has_method("refresh_visibility") else null
	card.refresh()
	await _shot(out, "card")

class Clocked:
	var at := 0.0
	func clock_seconds() -> float: return at

class Stand:
	var hud
	var world
	var time_skip = null
	var id := ""
	func _init(h, w, service: String) -> void: hud = h; world = w; id = service
	func own_train_id() -> String: return id
