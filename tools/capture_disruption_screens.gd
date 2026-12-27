extends SceneTree
## Pictures of what a player sees when something is wrong (docs/disruptions/screens.md): the cards
## over the real HUD, the desk with its page and the marks on the map, the report, and the choice on
## Home. The railway is the small made-up one, stepped a little; no world, no scenery, so any graphics
## card can draw it.
##   <godot> --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/capture_disruption_screens.gd
##     -- --out=<folder> [--only=<part of a name>]
const Disruptions := preload("res://disruptions/control.gd")
const Registry := preload("res://disruptions/registry.gd")
const Facts := preload("res://game/disruption_facts.gd")
const Screens := preload("res://game/disruption_screens.gd")
const Choice := preload("res://game/disruption_choice.gd")
const Look := preload("res://game/menu_theme.gd")

## Made-up kinds, for how the cards look with what a kind may offer.
class Fault extends "res://disruptions/kind.gd":
	func id() -> String: return "shown_fault"
	func title() -> String: return "Engine without power"
	func weight(_w: RailWorld) -> float: return 0.0
	func begin(run) -> void:
		run.reduce_power(run.place.train, 0.0); run.unreliable(run.place.train, "its engine gives no power")
		run.stage = "looking for the fault"
		run.tell(["desk"], "%s: the engine gives no power. The driver looks for the fault." % run.place.train, run.place.train)
		run.tell(["passengers"], "There is a fault on our train. The driver is looking for it. We are sorry for the delay.", run.place.train)
	func shows(_run) -> String: return "No power. The line voltmeter reads 25 kV, and the lamp shows the main breaker open."
	func offers(run) -> Array:
		return [] if run.data.has("until") else [{id = "a", text = "Close the main breaker again", seconds = 40.0}, {id = "b", text = "Lower this pantograph and raise the other", seconds = 60.0},
			{id = "c", text = "Cut out the motors that show the fault", seconds = 150.0, stand = true}, {id = "d", text = "Walk along the train and look at the brakes", seconds = 480.0, stand = true}]
	func attempt(run, _action: String) -> Dictionary: run.data.until = run.now() + 40.0; return {ok = true, reason = ""}
	func doing(run) -> Dictionary: return {text = "Closing the main breaker", left = maxf(0.0, run.data.until - run.now())} if run.data.has("until") else {}
class Slow extends "res://disruptions/kind.gd":
	func id() -> String: return "shown_slow"
	func title() -> String: return "Speed restriction"
	func weight(_w: RailWorld) -> float: return 0.0
	func begin(run) -> void:
		run.limit_speed([run.place.edge], 30.0)
		run.tell(["driver", "desk"], "New ballast: the track has not settled yet.")
class Points extends "res://disruptions/kind.gd":
	func id() -> String: return "shown_points"
	func title() -> String: return "Points failure"
	func weight(_w: RailWorld) -> float: return 0.0
	func begin(run) -> void:
		run.stick_points(run.place.points, "they do not move"); run.stage = "worked by hand"
		run.tell(["desk"], "No way to platform 2 from the west. Platforms 1 and 3 can still be reached. The pointsman is there with the crank handle.")
	func desk_offers(_run) -> Array: return [{id = "wind", text = "Have them wound over now"}]
	func tick(run) -> void:
		if run.lasted() > 3.0 and not run.data.has("asked"): run.data.asked = run.ask("wind", "T2", "T2 cannot go on with points %s as they lie. May the pointsman wind them over by hand?" % run.place.points, 90.0)
	func choices(_run, _r: Dictionary) -> Dictionary: return {yes = "Yes, wind them over", no = "No, leave them"}

class Cam extends RefCounted:
	var mode := 1
class Pad extends RefCounted:
	var controller_mode := false
	func remember_overlay_entry(_page: String) -> void: pass
class Foot extends RefCounted:
	var info := {}
class Game extends Node:
	var world: RailWorld
	var train: Train
	var hud
	var dispatcher
	var save_load
	var time_skip = null
	var walker = null
	var on_foot := Foot.new()
	var cam := Cam.new()
	var controller := Pad.new()
	var journey_tools := {}
	var paused := false
	var labels_enabled := false
	var player_tied := true
	var riding := false
	func own_train_id() -> String: return train.id
	func _passenger_seated() -> bool: return riding
	func _set_paused(value: bool) -> void: paused = value

var out := ""
var only := ""
var game: Game
var view: ColorRect

func _initialize() -> void: call_deferred("run")

func _arg(name: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--" + name + "="): return argument.trim_prefix("--" + name + "=")
	return fallback

func shot(label: String) -> void:
	if not only.is_empty() and not only in label: return
	for i in 5: await process_frame
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	var path := out.path_join("%s-%dx%d.png" % [label, picture.get_width(), picture.get_height()])
	picture.save_png(path)
	print("saved ", path)

func begin(kind: String, place: Dictionary, id: String = "T1", minutes: float = 30.0) -> void:
	end()
	game = Game.new()
	game.world = preload("res://sim/layouts/traffic_service.gd").build()
	game.world.dispatcher().enabled = true
	game.train = game.world.trains[id]
	if not kind.is_empty(): Disruptions.choose(game.world, {mode = "one", kind = kind, place = place, minutes = minutes})
	game.hud = preload("res://game/hud.gd").new(); game.add_child(game.hud)
	game.dispatcher = preload("res://game/dispatch_desk.gd").new(); game.add_child(game.dispatcher)
	root.add_child(game)
	game.dispatcher.auto_dispatch = true
	game.dispatcher.selected_train = id
	game.dispatcher.setup(game.world, true)
	game.dispatcher.set_open(false)
	game.save_load = preload("res://game/save_load.gd").new(game)
	var screens := Screens.new(); screens.game = game; screens._saved = true
	game.journey_tools.trouble = screens; game.add_child(screens)

func end() -> void:
	if game == null: return
	root.remove_child(game); game.free(); game = null

func step(seconds: float) -> void:
	for i in roundi(seconds * 10): game.world.step(.1)

## The marks on the map in plan, on the real alignment: the coast's built-in traffic, no scenery.
func the_map() -> void:
	end()
	var Marks := preload("res://game/disruption_marks.gd")
	preload("res://sim/layouts/kerala_coast.gd").todays_railway() # the built-in traffic is made for this one
	var w: RailWorld = preload("res://sim/layouts/kerala_coast.gd").build_traffic()
	w.dispatcher().enabled = true
	Disruptions.choose(w, {mode = "one", kind = "signal_held", minutes = 60.0, seed = 3})
	w.disruptions.start("signal_held", {minutes = 60.0}); w.disruptions.start("shown_fault", {place = {train = w.active_trains()[0].id}, minutes = 60.0})
	for i in 30: w.step(.1)
	var map = preload("res://game/dispatch_plan_map.gd").new(); map.world = w; root.add_child(map); map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var marks = Marks.new(map); map.add_child(marks)
	var rows := Facts.desk(w); marks.show_rows(rows)
	Marks.centre(map, rows[0]); await shot("map-signal")
	Marks.centre(map, rows[2]); await shot("map-train")
	map.span = 90000.0; await shot("map-wide")
	root.remove_child(map); map.free()

## The HUD as while driving, and the card.
func show_hud(note: String = "") -> void:
	var w := game.world; var t := game.train
	var journey: Dictionary = preload("res://sim/service_progress.gd").snapshot(w, t)
	journey["line"] = preload("res://game/line_ahead.gd").new().ahead(w, t, journey)
	var ns: Dictionary = w.next_signal(t)
	game.hud.refresh({untied = not game.player_tied, place = game.on_foot.info, journey = journey, route_ahead = "", dispatch_expectation = note, train_id = t.id, service_name = t.service_name, stock_kind = t.stock_kind,
		cab_end = 1, cars = 22, speed = t.speed, limit = w.speed_limit_for(t), controller = t.controller, emergency = t.emergency, next_signal = ns, next_aspect = w.aspect(ns.id) if not ns.is_empty() else 0,
		platform_fit = {}, doors = {}, buffer = 600.0, boundary_exit = false, protection = true, cab = true, on_foot = false, time_scale = 1, reached_scale = 0, automatic = false, paused = false,
		world_clock = w.clock_text(), world_day = 1})
	await process_frame
	game.journey_tools.trouble.refresh()

func run() -> void:
	out = _arg("out", ProjectSettings.globalize_path("res://.local/disruption-screens")); only = _arg("only", "")
	DirAccess.make_dir_recursive_absolute(out)
	for kind in [Fault.new(), Slow.new(), Points.new()]: Registry.add(kind)
	# Something like the light of day behind the cards, so that they are judged against it.
	view = ColorRect.new(); view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); view.color = Color("7d8f86"); root.add_child(view)

	# A failed signal, from far off to the caution after it.
	begin("signal_held", {signal_id = "MRT-HE", where = "at Maruthur"})
	var told := {}
	for second in 1500:
		step(1)
		var rows := Facts.driver(game.world, game.train.id)
		if rows.is_empty():
			if told.has("caution"): break
			continue
		var state: String = rows[0].state
		if told.has(state) or (state == "ahead" and rows[0].metres > 1800.0): continue
		told[state] = true
		await show_hud("Expect a wait at Maruthur until the signal clears" if state == "asked" else "")
		await shot("driver-signal-" + state)
		if state == "asked":
			game.controller.controller_mode = true; game.hud.controller_active = true; game.journey_tools.trouble.refresh()
			await shot("driver-signal-asked-controller")
			game.controller.controller_mode = false; game.hud.controller_active = false
			game.journey_tools.trouble._seen = "" ; game.journey_tools.trouble.press()
		if state == "caution":
			game.journey_tools.trouble.press(); await shot("driver-folded"); game.journey_tools.trouble.press()

	# The train's own fault, with things to try, and a slow stretch ahead at the same time.
	begin("shown_fault", {train = "T1"})
	step(120)
	var way: Array = preload("res://disruptions/places.gd").way_ahead(game.world, game.train, 9000.0).filter(func(r): return r.signal_id.is_empty() and r.distance > 1000.0)
	if not way.is_empty(): game.world.disruptions.start("shown_slow", {place = {edge = way[0].edge, where = "near Maruthur"}, minutes = 60.0})
	step(3); await show_hud(); await shot("driver-fault")
	game.journey_tools.trouble.open(); await shot("driver-fault-choices")
	game.hud.show_modal(""); game.paused = false
	Facts.answer(game.world, "try:1:a"); step(5); await show_hud(); await shot("driver-fault-trying")

	# The desk, with three things at once; the marks on its map.
	begin("signal_held", {signal_id = "MRT-HE", where = "at Maruthur"})
	for second in 900:
		step(1)
		if game.world.disruptions.authority.open().size() > 0: break
	game.world.disruptions.start("shown_points", {place = {points = game.world.graph.switches.keys()[0], where = "at Kadalur"}, minutes = 40.0})
	step(6)
	game.world.disruptions.start("shown_slow", {place = {edge = "W_E2", where = "between Chennapuram and Maruthur"}, minutes = 90.0}); step(2)
	game.dispatcher.set_open(true); game.hud.set_desk_open(true); game.dispatcher._map.follow_train = false
	game.journey_tools.trouble.refresh()
	preload("res://game/disruption_marks.gd").centre(game.dispatcher._map, Facts.desk(game.world)[0]); game.dispatcher._map.span = 9000
	for i in 20: await process_frame
	game.journey_tools.trouble.refresh()
	await shot("desk")

	if only.is_empty() or only in "map": await the_map()

	# A passenger, and somebody on a platform.
	begin("shown_fault", {train = "T1"})
	game.riding = true; step(2); game.journey_tools.trouble._seq = 0; await show_hud(); await shot("passenger")
	game.player_tied = false; game.riding = false
	game.on_foot.info = {station = "Maruthur", platform = 2, on_platform = true, distance = 0.0, rows = [{id = "T1", name = game.train.service_name, from = "Chennapuram", to = "Kadalur", arrive = 29000.0, depart = 29060.0, late = 6, status = "", platform = 2, standing = false}]}
	await show_hud(); await shot("platform")
	end()

	# Home's page.
	var home: Control = load("res://game/launch_home.gd").new(); root.add_child(home); home.open()
	Choice.remember("few"); home.show_settings("trouble"); home.focus_setting(Choice.words("few")); await shot("home-choice")
	home.show_settings(); home.focus_setting(Choice.TITLE); await shot("home-settings")
	Choice.remember("none")
	quit()
