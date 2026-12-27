extends RefCounted
## The journey book (game/journey_book.gd) with the game's own HUD and a stand-in for the
## rest of the game: a finished journey is filed at once, its page opens, and nothing that
## goes wrong with the disk loses it. The whole game scene: tools/check_journey_report.gd.
const Drive := preload("res://tests/journey_drive.gd")
const Book := preload("res://game/journey_book.gd")
const Logbook := preload("res://persistence/logbook.gd")
const Hud := preload("res://game/hud.gd")
const FOLDER := "res://.local/journey-tests/book"

class Desk extends RefCounted:
	var _root := Control.new()
	func _init() -> void: _root.visible = false
	func set_open(value: bool) -> void: _root.visible = value

class Game extends Node:
	var world: RailWorld
	var train: Train
	var hud
	var dispatcher := Desk.new()
	var time_skip = null
	var journey_tools := {}
	var paused := false
	var labels_enabled := false
	var player_tied := true
	func own_train_id() -> String: return train.id if player_tied else ""
	func _set_paused(value: bool) -> void: paused = value
	func _restore_ui() -> void: pass

func _open(d: Drive, folder: String = FOLDER) -> Game:
	var path := ProjectSettings.globalize_path(folder)
	if DirAccess.dir_exists_absolute(path):
		for name in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(name))
	var game := Game.new()
	game.world = d.w; game.train = d.t
	game.hud = Hud.new(); game.add_child(game.hud)
	var book := Book.new(); book.game = game; book.logbook = Logbook.new(folder)
	game.journey_tools.book = book
	Engine.get_main_loop().root.add_child(game)
	game.add_child(book)
	return game

func _close(game: Game) -> void:
	game.dispatcher._root.free()
	game.free()

func _drive(d: Drive, book: Book, seconds: float, until: Callable = func(): return false) -> void:
	d.recording = false
	for i in roundi(seconds / Drive.STEP):
		if until.call(): return
		d.step(); book.look()

func test_a_finished_journey_is_filed_and_its_page_opens():
	var d := Drive.new(2)
	var game := _open(d); var book: Book = game.journey_tools.book
	var said = _finished(d, game, book)
	_close(game)
	return said

func _finished(d: Drive, game: Game, book: Book):
	_drive(d, book, 3000, func(): return not book.records.has("K1") and not book.latest.is_empty())
	if book.latest.is_empty() or book.logbook.entries().rows.size() != 1: return "not filed"
	if not d.t.service_complete or d.t.passengers.visit != 1: return "closed before the passengers were off"
	if game.hud.modal != "": return "opened too soon"
	book._process(.02)
	if game.hud.modal != Book.MODAL or not book.page.visible or not game.paused or game.hud._dialog.visible: return "the page did not open"
	if game.hud._buttons != book.page.actions: return "the controller has no choices to move among"
	# The logbook and back: the choices the HUD holds are always the ones on the page.
	game.hud.action_requested.emit("report:logbook")
	if not is_instance_valid(game.hud._buttons) or game.hud._buttons != book.page.actions: return "the logbook's choices are not the HUD's"
	book.page.choose("page:entry:" + book.latest.id)
	book.page.back()
	if game.hud.modal != Book.MODAL or not book.page.visible: return "back left the logbook"
	book.page.back()
	if game.hud.modal != "pause" or book.page.visible: return "back again is not the pause menu"
	# Nothing starts over for a train that has finished, and a save from now brings the report back.
	book.look()
	if not book.records.is_empty(): return "a new record of a finished train"
	var saved: Dictionary = bytes_to_var(var_to_bytes(book.to_save()))
	var uid: String = book.latest.report.uid
	book.restore(saved); book.look()
	if not book.records.is_empty() or book.latest.get("report", {}).get("uid", "") != uid: return "the report did not come back"
	return true if book.logbook.entries().rows.size() == 1 else "filed twice"

func test_a_disk_that_refuses_loses_nothing():
	var d := Drive.new(2)
	# A file stands where the logbook folder should be.
	var blocked := FOLDER + "-blocked"
	var path := ProjectSettings.globalize_path(blocked)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if DirAccess.dir_exists_absolute(path):
		for name in DirAccess.get_files_at(path): DirAccess.remove_absolute(path.path_join(name))
		DirAccess.remove_absolute(path)
	FileAccess.open(path, FileAccess.WRITE).store_string("in the way")
	var game := _open(d, blocked); var book: Book = game.journey_tools.book
	_drive(d, book, 3000, func(): return not book.unfiled.is_empty())
	var said = true
	if book.unfiled.size() != 1: said = "the report was dropped"
	var saved: Dictionary = bytes_to_var(var_to_bytes(book.to_save()))
	DirAccess.remove_absolute(path)
	# Saved with the journey, and filed once the disk takes it.
	book.restore(saved)
	book._file_again()
	if said is bool and (not book.unfiled.is_empty() or book.logbook.entries().rows.size() != 1): said = "not filed afterwards"
	_close(game)
	return said

func test_leaving_the_game_at_the_last_call_still_files_it():
	var d := Drive.new(2)
	var game := _open(d); var book: Book = game.journey_tools.book
	_drive(d, book, 3000, func(): return d.t.service_complete)
	var before: int = book.logbook.entries().rows.size()
	_close(game)
	return true if before == 0 and Logbook.new(FOLDER).entries().rows.size() == 1 else "%d before, %d after" % [before, Logbook.new(FOLDER).entries().rows.size()]

func test_a_train_left_and_taken_again_is_one_journey():
	var d := Drive.new(2)
	var game := _open(d); var book: Book = game.journey_tools.book
	_drive(d, book, 90)
	var uid: String = book.records.K1.data.uid
	# Off the train; the AI has it.
	game.player_tied = false; d.ai()
	_drive(d, book, 60)
	var kept: bool = book.records.has("K1") and book.records.K1.data.time.auto > 55.0
	game.player_tied = true; d.hand()
	_drive(d, book, 30)
	var same: bool = book.records.has("K1") and book.records.K1.data.uid == uid and book.records.K1.data.time.driven > 100.0
	_close(game)
	return true if kept and same else "kept %s, same %s" % [kept, same]

## The end off the map (game/boundary_arrival.gd asks `show_end` once the train is out).
func test_a_train_off_the_map_gets_its_report_and_keeps_it_after_a_load():
	var layout := Drive.Kerala.build(true)
	var built: Dictionary = preload("res://sim/service_pack.gd").build(preload("res://tests/test_boundary_services.gd").new().definition(layout, true, false))
	if not built.ok: return built.reason
	var d := Drive.new(2)
	d.w = built.world; d.t = d.w.trains.THROUGH
	d.w.dispatcher().enabled = true; d.hand()
	var game := _open(d); var book: Book = game.journey_tools.book
	_drive(d, book, 1800, func(): return d.t.lifecycle == "exited")
	var said = true
	if d.t.lifecycle != "exited": said = "never left the map: " + d.t.status
	elif book._offer: said = "opened before the camera has moved"
	elif not book.show_end() or game.hud.modal != Book.MODAL or not book.page.visible: said = "no report off the map"
	elif book.latest.report.end.kind != "boundary" or book.logbook.entries().rows.size() != 1: said = "not filed as off the map"
	else:
		var saved: Dictionary = bytes_to_var(var_to_bytes(book.to_save()))
		book.back(); book.restore(saved)
		if not book.show_end() or book.logbook.entries().rows.size() != 1: said = "the report did not come back after a load"
	_close(game)
	return said
