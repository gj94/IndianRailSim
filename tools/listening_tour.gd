extends Node
## A listening tour for the 1 December 2026 sound changes (non-AC coaches open to the
## wheels; clacks heard from a platform). Development only: `tools/` is not packaged.
##
##   Godot_v4.7.2-stable_win64.exe --path . -- --listening-tour
##
## It finds its scenes in the shipped day's five-minute states, then starts each in
## turn as Explore by time would: riding an ICF express (sleeper aisle, sleeper window,
## AC 3-tier aisle), and standing on a platform as an express passes without stopping.
## Keys (with Alt, so the game's own B, R, P, H keep working):
##   Alt+B  before / after: the mix before the changes, or after (switches at once)
##   Alt+R  replay this scene from its start (a platform pass happens once)
##   Alt+N  next scene    Alt+P  previous scene    Alt+H  hide or show this panel
## What was heard and in which setting is written to user://listening_tour.log.
## The same can be asked from outside by writing one word to .local/listening/command.txt
## (next, previous, replay, before, after, hide; read and emptied twice a second), and
## `--listening-tour-start=N` starts at scene N.
const COMMANDS := "res://.local/listening/command.txt"
const Times := preload("res://persistence/railway_times.gd")
const Space := preload("res://game/listening_space.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const SEARCH_CLOCKS := [9.0, 10.5, 12.0, 13.5, 15.0, 16.5, 8.0, 11.0, 14.0, 17.0, 7.0, 18.0]

var scenes: Array = []   # {title, listen, row, service, mode, coach, seat, spot, station, passes_in}
var current := -1
var panel: Label
var status := ""
var _busy := false
var _shown_at := 0
var _poll := 0.0
var _first := 0

static func start(tree: SceneTree) -> void:
	if tree.root.has_node("ListeningTour") or "--listening-tour" not in OS.get_cmdline_user_args():return
	var tour: Node = load("res://tools/listening_tour.gd").new()
	tree.root.add_child.call_deferred(tour)

func _ready() -> void:
	name = "ListeningTour"
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new();layer.layer = 120;add_child(layer)
	panel = Label.new()
	panel.position = Vector2(24, 300);panel.size = Vector2(620, 0)
	panel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_theme_font_size_override("font_size", 20)
	panel.add_theme_color_override("font_color", Color("fff6d8"))
	panel.add_theme_color_override("font_outline_color", Color(0, 0, 0, .9))
	panel.add_theme_constant_override("outline_size", 8)
	var back := StyleBoxFlat.new();back.bg_color = Color(0, 0, 0, .55);back.set_content_margin_all(14);back.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("normal", back)
	layer.add_child(panel)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--listening-tour-start="):_first = maxi(0, arg.trim_prefix("--listening-tour-start=").to_int() - 1)
	_say("Listening tour: finding scenes in the operating day…")
	_find.call_deferred()

func _say(text: String) -> void:
	status = text
	print("listening-tour: ", text)
	_draw_panel()

func _draw_panel() -> void:
	if panel == null:return
	var head := ""
	if current >= 0 and current < scenes.size():
		var s: Dictionary = scenes[current]
		head = "SCENE %d of %d · %s\n%s\n\nNow: %s" % [current + 1, scenes.size(), s.title, s.listen, "AFTER (new sound)" if Space.revised else "BEFORE (old sound)"]
	panel.text = head + ("\n" if not head.is_empty() else "") + status + "\n\nAlt+B before/after · Alt+R replay · Alt+N next · Alt+P previous · Alt+H hide"

func _log(text: String) -> void:
	var file := FileAccess.open("user://listening_tour.log", FileAccess.READ_WRITE if FileAccess.file_exists("user://listening_tour.log") else FileAccess.WRITE)
	if file == null:return
	file.seek_end();file.store_line("%s  %s" % [Time.get_datetime_string_from_system(), text]);file.close()

## Scenes from the day: an ICF express at speed, and a non-stop pass at a platform.
func _find() -> void:
	await get_tree().create_timer(.5).timeout
	var catalogue := Times.catalogue()
	if not catalogue.ok:_say("No time states: " + str(catalogue.reason));return
	var rows: Array = catalogue.data.states
	var ride := {}
	var passing := {}
	for hour in SEARCH_CLOCKS:
		if not ride.is_empty() and not passing.is_empty() and passing.hauled:break
		var row: Dictionary = {}
		for r in rows:
			if absf(float(r.clock) - hour * 3600.0) < 1.0:row = r
		if row.is_empty():continue
		_say("Looking at %02d:%02d…" % [int(hour), int(fmod(hour, 1.0) * 60)])
		await get_tree().process_frame
		var restored := Times.load_state(row)
		if not restored.ok:continue
		var w: RailWorld = restored.world
		if ride.is_empty():ride = _icf_express(w, row)
		if passing.is_empty() or not passing.hauled:
			var found := _platform_pass(w, row)
			if not found.is_empty() and (passing.is_empty() or found.hauled):passing = found
	if ride.is_empty() and passing.is_empty():_say("No suitable scenes found.");return
	if not ride.is_empty():
		var aisle := "Stand in the aisle. The wheels' clank should come in plainly through the open windows: louder and brighter than in scene 3 (AC). Press Alt+B to hear the old, closed version."
		scenes.append(ride.merged({title = "ICF sleeper (non-AC), aisle · %s at %d km/h" % [ride.service, ride.kmh], listen = aisle, coach = ride.sleeper, seat = false}))
		scenes.append(ride.merged({title = "ICF sleeper (non-AC), window seat", listen = "At the open window: the most open place in the coach. Clank and rush both strong.", coach = ride.sleeper, seat = true}))
		scenes.append(ride.merged({title = "ICF AC 3-tier, aisle (for comparison)", listen = "A sealed AC coach: should be much quieter and duller than scene 1. Alt+B changes nothing here.", coach = ride.ac, seat = false}))
		scenes.append(ride.merged({title = "Trackside, 2 m from a rail joint · %s at %d km/h" % [ride.service, ride.kmh], listen = "Standing beside the track, 2 m from a joint, looking towards the train. Hear it come in, the loco's two triplets, then each coach's da-dum . da-dum, and fade away. Alt+R replays it; press Alt+B first to hear the old sound.", kind = "trackside"}))
	if not passing.is_empty():
		scenes.append(passing.merged({title = "Platform at %s · %s passes without stopping" % [passing.station, passing.service], listen = "Stand and listen as it passes (about %d s after the start, at about %d km/h). The clacks should stand out from the roar and carry along the platform. Alt+R replays it; press Alt+B first to replay with the old sound." % [passing.passes_in, passing.kmh]}))
	_log("tour scenes: " + ", ".join(scenes.map(func(s): return s.title)))
	_go(mini(_first, scenes.size() - 1))

func _icf_express(w: RailWorld, row: Dictionary) -> Dictionary:
	for t: Train in Times.available(w):
		var choice := t.stock_kind.trim_prefix("ported:")
		if Stock.base(choice) != "icf" or t.rake_profile != "express" or t.speed < 22.0:continue
		var formation: Array = Stock.formation(choice, t.rake_profile)
		var sleepers := []
		var ac := -1
		for i in formation.size():
			if formation[i].model == "icf_sl":sleepers.append(i)
			if formation[i].model == "icf_3a" and ac < 0:ac = i
		if sleepers.is_empty() or ac < 0:continue
		return {row = row, service = t.id, mode = "ride", kmh = roundi(t.speed * 3.6), sleeper = sleepers[sleepers.size() / 2], ac = ac}
	return {}

func _chainage(w: RailWorld, t: Train) -> float:
	var edge: Dictionary = w.graph.edges[t.path[0].edge]
	var from: float = edge.get("chainage_start", w.graph.nodes[edge.a].pos.x)
	var to: float = edge.get("chainage_end", w.graph.nodes[edge.b].pos.x)
	return lerpf(from, to, t.head_s / edge.length)

func _platform_pass(w: RailWorld, row: Dictionary) -> Dictionary:
	var best := {}
	for t: Train in Times.available(w):
		if t.speed < 20.0 or t.timetable == null or t.timetable.stops.is_empty():continue
		var here := _chainage(w, t)
		var heading := signf(float(t.timetable.stops[-1].s) - here)
		if heading == 0.0:continue
		var calls := {}
		for stop in t.timetable.stops:calls[str(stop.name)] = true
		for index in w.stations.size():
			var station: Dictionary = w.stations[index]
			if calls.has(str(station.name)):continue
			var ahead := (float(station.get("s", station.origin.x)) - here) * heading
			var seconds := ahead / t.speed
			if seconds < 25.0 or seconds > 75.0:continue
			# A loco-hauled ICF or LHB express first: the clank asked about.
			var hauled: bool = Stock.base(t.stock_kind.trim_prefix("ported:")) in ["icf", "lhb"]
			if not best.is_empty() and (int(best.hauled) > int(hauled) or (best.hauled == hauled and seconds >= best.passes_in)):continue
			var spot := Times.station_spot(w, index)
			if spot.is_empty():continue
			best = {row = row, service = t.id, mode = "station", station = station.name, station_index = index, spot = spot, passes_in = roundi(seconds), kmh = roundi(t.speed * 3.6), hauled = hauled}
	return best

func _go(index: int) -> void:
	if scenes.is_empty() or _busy:return
	current = posmod(index, scenes.size())
	_busy = true
	var s: Dictionary = scenes[current]
	_say("Loading…")
	var restored := Times.load_state(s.row)
	if not restored.ok:_say("Could not load the state: " + str(restored.reason));_busy = false;return
	var choice := {world = restored.world, service = s.service, mode = s.mode, timeline = s.row.id, passenger_start = s.mode == "ride" and s.get("kind", "") != "trackside"}
	if s.mode == "station":
		choice.station = s.station_index;choice.spot = Times.station_spot(restored.world, s.station_index)
	preload("res://persistence/operating_days.gd").stage_start(get_tree(), choice)
	get_tree().change_scene_to_file.call_deferred("res://game/main.tscn")
	await _ready_scene()
	var game = get_tree().current_scene
	if s.get("kind", "") == "trackside":_trackside(game)
	elif s.mode == "ride":_seat(game, s)
	game._set_paused(false)
	game.hud.show_modal("", game.labels_enabled)
	_shown_at = Time.get_ticks_msec()
	_log("scene %d %s · %s" % [current + 1, s.title, "after" if Space.revised else "before"])
	_say("Playing." if s.get("kind", "") != "trackside" else status)
	_busy = false

func _ready_scene() -> void:
	var began := Time.get_ticks_msec()
	await get_tree().create_timer(1.0).timeout
	while Time.get_ticks_msec() - began < 240000:
		await get_tree().create_timer(.5).timeout
		var scene = get_tree().current_scene
		if scene == null or not ("wv" in scene) or scene.wv == null:continue
		if scene.wv.loading or scene.wv.has_pending_work():continue
		if "traffic_presentation" in scene and scene.traffic_presentation != null and not scene.traffic_presentation.builds.pending.is_empty():continue
		await get_tree().create_timer(1.0).timeout
		return

## The free camera 2 m from a rail joint on the train's way, about 30 s ahead of it,
## 1.2 m above the rails, looking across the track towards the coming train.
func _trackside(game) -> void:
	var train: Train = game.train
	var graph: TrackGraph = game.world.graph
	var sound = game.audio
	var want: float = clampf(train.speed * 30.0, 250.0, 1200.0)
	# Follow the track ahead of the head, edge by edge, as the switches lie now.
	# (train.path is the track the train occupies, head first: it leads backwards.)
	var edge: String = train.path[0].edge
	var dir: int = int(train.path[0].dir)
	var from: float = train.head_s
	var ahead := 0.0
	var best := {}
	for step in 40:
		var length: float = graph.edges[edge].length
		for c in sound.layout.contacts.get(edge, []):
			if c.kind != "joint":continue
			var along: float = (c.s - from) * dir
			if along < 0:continue
			var d: float = ahead + along
			if best.is_empty() or absf(d - want) < absf(best.d - want):best = {edge = edge, s = c.s, dir = dir, d = d}
		ahead += (length - from) if dir > 0 else from
		if ahead > want + 400:break
		var onward: Dictionary = graph.next(edge, dir)
		if onward.is_empty():break
		edge = onward.edge;dir = int(onward.dir)
		from = 0.0 if dir > 0 else graph.edges[edge].length
	if best.is_empty():
		_say("No rail joint found ahead of the train.");return
	var at: Vector3 = graph.position(best.edge, best.s)
	var toward: Vector3 = graph.tangent(best.edge, best.s, best.dir)   # the way the train goes
	var right := toward.cross(Vector3.UP).normalized()
	var origin: Vector3 = game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO
	var eye: Vector3 = at + right * 2.5 + Vector3.UP * 1.2 - origin
	var look: Vector3 = (-right * .8 - toward * .6).normalized()   # across the track, towards the train
	# The free camera keeps itself above the terrain; let it stand at rail height here.
	var terrain: Callable = game.cam.ground_height
	game.cam.ground_height = func(x: float, z: float) -> float: return minf(terrain.call(x, z) if terrain.is_valid() else eye.y, eye.y - 1.0)
	game.cam.enter_free(eye, look)
	game.audio.reset_positions()
	_log("trackside: joint %s at %.0f m ahead of %s (about %.0f s)" % [best.edge, best.d, train.id, best.d / maxf(1.0, train.speed)])
	status = "Joint %.0f m ahead: the train arrives in about %.0f s." % [best.d, best.d / maxf(1.0, train.speed)]
	_draw_panel()

## The chosen coach, standing in its aisle or in its window seat nearest the middle.
func _seat(game, s: Dictionary) -> void:
	var tv = game.tv
	tv.passenger_coach = s.coach
	tv.passenger_bay = 4
	tv.passenger_seat = s.seat
	tv.passenger_seat_index = -1
	if s.seat:
		var seats: Array = tv.specs[s.coach].passengers
		var best := -1
		for i in seats.size():
			var p: Array = seats[i].position
			var score := absf(float(p[0])) * 4.0 - absf(float(p[2]))
			if best < 0 or score > absf(float(seats[best].position[0])) * 4.0 - absf(float(seats[best].position[2])):best = i
		tv.passenger_seat_index = best
	game.cam._look = Vector2.ZERO
	game._enter_passenger()
	game.audio.reset_positions()

func _process(delta: float) -> void:
	_poll += delta
	if _poll < .5:return
	_poll = 0.0
	var path := ProjectSettings.globalize_path(COMMANDS)
	if not FileAccess.file_exists(path):return
	var word := FileAccess.get_file_as_string(path).strip_edges().to_lower()
	if word.is_empty():return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:file.close()
	_log("command " + word)
	match word:
		"next":_go(current + 1)
		"previous":_go(current - 1)
		"replay":_go(current)
		"before":Space.revised = false;_draw_panel()
		"after":Space.revised = true;_draw_panel()
		"hide":panel.visible = not panel.visible

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or not event.alt_pressed:return
	match event.keycode:
		KEY_B:
			Space.revised = not Space.revised
			_log("switched to %s in scene %d" % ["after" if Space.revised else "before", current + 1])
			_draw_panel()
		KEY_R:_go(current)
		KEY_N:_go(current + 1)
		KEY_P:_go(current - 1)
		KEY_H:panel.visible = not panel.visible
		_:return
	get_viewport().set_input_as_handled()
