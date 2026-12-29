extends RefCounted
## On foot, on no train (game/on_foot.gd, docs/on-foot.md). The user, 6 Dec 2026: "Just let
## the pax do whatever they want. Dont tie them down. If they board a train, you can mark
## them tied to the train." A platform start is untied, its anchor the next train due
## there; boarding any train ties to it, stepping off unties; the HUD shows the station;
## the controller asks the same things as the keys; saves keep it.
const OnFoot := preload("res://game/on_foot.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const Times := preload("res://persistence/railway_times.gd")
const Trackside := preload("res://game/trackside_start.gd")
const Main := preload("res://game/main.gd")
const SaveLoad := preload("res://game/save_load.gd")
const Snapshot := preload("res://sim/world_snapshot.gd")
const Validation := preload("res://game/save_validation.gd")
const Hud := preload("res://game/hud.gd")
const Pad := preload("res://game/controller_input.gd")
const TSW := preload("res://game/controller_tsw.gd")
const Camera := preload("res://game/controller_camera.gd")
const Shift := preload("res://game/controller_camera_shift.gd")
const Walk := preload("res://game/train_walk.gd")

var _world: RailWorld

## The coast day as built (R101 map, as the runner starts each test), built once for this
## file's tests.
func _kerala() -> RailWorld:
	if _world == null: _world = Kerala.build_traffic()
	return _world

# --- Stand-ins for the scene parts main.gd talks to ------------------------------------

class FakeLight extends RefCounted:
	var visible := false

class FakeCar extends RefCounted:
	var global_basis := Basis.IDENTITY
	var global_position := Vector3.ZERO

class FakeView extends RefCounted:
	var train: Train
	var walk_car := -1
	var cab_on := false
	var passenger_on := false
	var passenger_coach := 0
	var passenger_bay := 0
	var passenger_seat := false
	var passenger_seat_index := -1
	var passenger_head_out := false
	var cab_position := 0
	var headlight_mode := 2
	var _interior_light := FakeLight.new()
	var cab_view := false
	var passenger_view := false
	var cars: Array = [FakeCar.new(), FakeCar.new()]
	func _init(t: Train) -> void: train = t
	func set_cab_view(value: bool) -> void: cab_view = value
	func set_passenger_view(value: bool) -> void: passenger_view = value
	func _apply_glass() -> void: pass
	func cab_transform() -> Transform3D: return Transform3D()
	func head_out_transform(_side: int = 1) -> Transform3D: return Transform3D()
	func overview_position() -> Vector3: return Vector3.ZERO
	func passenger_transform() -> Transform3D: return Transform3D()

class FakeAudio extends RefCounted:
	var interior := false
	var interior_listener = null
	var _owner: WeakRef
	# Held weakly: the game's sounds are nodes; a stand-in owning itself would never be freed.
	var listener_owner:
		set(value): _owner = weakref(value) if value != null else null
		get: return _owner.get_ref() if _owner != null else null
	var track_level := 0.0
	var clang_balance_db := 0.0
	var squeal_amount := 1.0
	func set_interior(value: bool) -> void: interior = value
	func reset_positions() -> void: pass
	func set_paused(_value: bool) -> void: pass

class FakeCam extends RefCounted:
	var mode := 0
	var follow := true
	var free_flight := false
	var tethered := false
	var _look := Vector2.ZERO
	var _blend := 1.0
	var _follow_anchor_valid := false
	var global_transform := Transform3D()
	var global_position := Vector3.ZERO
	var global_basis := Basis.IDENTITY
	var cab_transform
	var head_out_transform
	var follow_point
	var passenger_transform
	var distance := 16.0
	var cab_fov := 70.0
	var cab_yaw_limit := 1.0
	var yaw := 0.0
	var pitch := -.2
	var head_out_side := 1
	var free_fov := 65.0
	var follow_preset := "follow_close"
	var pivot := Vector3.ZERO
	func set_mode(m: int) -> void: mode = m
	func _target() -> Transform3D: return Transform3D()
	func enter_free(_eye: Vector3, _forward: Vector3) -> void: mode = 0; free_flight = true; follow = false

class FakeHud extends RefCounted:
	var said: Array = []
	var controller_active := false
	var clean_view := false
	var modal := ""
	func toast(text: String, _critical: bool = false) -> void: said.append(text)
	func _toggle_clean() -> void: pass

class FakeMap extends RefCounted:
	var focus_index := 0
	var center_s := 0.0
	var span := 1000.0
	var vertical_pan := 0.0
	var follow_train := true
	var show_blocks := false

class FakeDesk extends RefCounted:
	var untied := false
	var untied_station := -1
	var selected_train := ""
	var inspected_train := ""
	var source := ""
	var _map := FakeMap.new()
	func set_open(_value: bool) -> void: pass

class FakeController extends RefCounted:
	func neutralize() -> void: pass
	func drive_wanted() -> bool: return false

class FakeWv extends RefCounted:
	var coordinate_origin := Vector3.ZERO
	var selected_train := ""
	func set_labels_visible(_value: bool) -> void: pass

class FakePresentation extends RefCounted:
	var game
	var followed_service := ""
	func _init(owner) -> void: game = owner
	func ensure_view(id: String) -> void:
		if not game.train_views.has(id): game.train_views[id] = FakeView.new(game.world.trains[id])
	func ensure_audio(id: String) -> void:
		if not game.train_audio.has(id): game.train_audio[id] = FakeAudio.new()

class FakePlatform extends RefCounted:
	func part() -> String: return "platform"
	var outside := false
	var surface = null
	var position := Vector2.ZERO

class FakeWalker extends RefCounted:
	var game
	var active := false
	var car := 0
	var nav = null
	var _train_id := ""
	var position := Vector2.ZERO
	var eye_height := 1.58
	var crouched := false
	var lamp_enabled := false
	var _fade_time := 0.0
	var passage := {}
	var _passage_train := ""
	var bridge := {}
	var platform := FakePlatform.new()
	func navigation(_index: int, _view = null): return null
	func neutralize() -> void: pass
	func _refresh_exits() -> void: pass
	func stop() -> void:
		active = false; platform.outside = false

## The platform walk with the train's geometry stood in for: every door docks on this face.
class Docking extends "res://game/platform_walk.gd":
	var berth := {}
	func dock(_car: int, _door: Dictionary, _view = null) -> Dictionary: return berth
	func entry_point(_car: int, _door: Dictionary, _view = null) -> Dictionary: return {point = Vector2(0, 1)}

## main.gd, out of the scene tree, wired to stand-ins: its own tie/untie/board code runs.
func _game(w: RailWorld, anchor: String):
	var g = Main.new()
	g.world = w
	g.geographic_drive = true
	g.traffic_drive = true
	g.train = w.trains[anchor]
	g.traffic_presentation = FakePresentation.new(g)
	g.traffic_presentation.ensure_view(anchor)
	g.traffic_presentation.ensure_audio(anchor)
	g.tv = g.train_views[anchor]
	g.audio = g.train_audio[anchor]
	g.cam = FakeCam.new()
	g.hud = FakeHud.new()
	g.dispatcher = FakeDesk.new()
	g.dispatcher.selected_train = anchor
	g.controller = FakeController.new()
	g.wv = FakeWv.new()
	g.walker = FakeWalker.new()
	g.walker.game = g
	return g

## A station both a running train and another call at, its platform road and a place on it.
func _platform(w: RailWorld) -> Dictionary:
	var candidates := Times.available(w)
	for t: Train in candidates:
		var tt = t.timetable
		if tt == null: continue
		for i in range(tt.index + 1, tt.stops.size() - 1):
			var road: String = tt.stops[i].block
			var index := OnFoot.station_of(w, road)
			if index < 0: continue
			var spot := Trackside.platform_spot(w, index, road)
			if not spot.is_empty(): return {station = index, road = road, spot = spot}
	return {}

# --- Tests ---------------------------------------------------------------------------

func test_the_anchor_is_the_next_train_due_at_the_platform_then_the_station_then_the_nearest():
	var w := _kerala()
	var candidates := Times.available(w)
	if candidates.size() < 3: return "only %d trains on the railway" % candidates.size()
	var now := w.clock_seconds()
	# Every booked road ahead of a running train: its first train due, worked out here.
	var due := {}
	for t: Train in candidates:
		var tt = t.timetable
		if tt == null: continue
		var seen := {}
		for i in range(tt.index, tt.stops.size()):
			var road: String = tt.stops[i].block
			if seen.has(road): continue
			seen[road] = true
			var at: float = 0.0 if tt.at_stop and i == tt.index else maxf(0.0, tt.planned_arrival(i) + preload("res://game/station_board.gd").delay(t, now) - now)
			if not due.has(road) or at < due[road].at or (at == due[road].at and t.id.naturalnocasecmp_to(due[road].id) < 0): due[road] = {id = t.id, at = at}
	var checked := 0
	var not_nearest := 0
	for road: String in due:
		var index := OnFoot.station_of(w, road)
		if index < 0: continue
		var origin: Vector3 = w.stations[index].origin
		var chosen := OnFoot.anchor(w, index, road, candidates, origin)
		if chosen != due[road].id and OnFoot.due_at(w.trains[chosen], [road], now) > due[road].at: return "%s: %s chosen, %s is due first" % [road, chosen, due[road].id]
		checked += 1
		var nearest: Train = candidates[0]
		for t: Train in candidates:
			if w.graph.position(t.path[0].edge, t.head_s).distance_to(origin) < w.graph.position(nearest.path[0].edge, nearest.head_s).distance_to(origin): nearest = t
		if nearest.id != chosen: not_nearest += 1
	if checked < 5: return "only %d platforms checked" % checked
	if not_nearest == 0: return "every anchor was simply the nearest train"
	# A road nobody calls at: the station's next train; a place with no calls: the nearest.
	var quiet := ""
	for st: Dictionary in w.stations:
		for road: String in st.get("platform_tracks", []):
			if not due.has(road) and st.platform_tracks.any(func(r): return due.has(r)): quiet = road
		if not quiet.is_empty(): break
	if quiet.is_empty(): return "no unused platform road beside a used one"
	var at_station := OnFoot.anchor(w, OnFoot.station_of(w, quiet), quiet, candidates, Vector3.ZERO)
	var roads: Array = w.stations[OnFoot.station_of(w, quiet)].platform_tracks
	if OnFoot.due_at(w.trains[at_station], roads, now) == INF: return "%s's anchor %s does not call at its station" % [quiet, at_station]
	var far := OnFoot.anchor(w, -1, "", candidates, w.graph.position(candidates[1].path[0].edge, candidates[1].head_s))
	return true if far == candidates[1].id else "with no platform the anchor is %s, not the train standing there (%s)" % [far, candidates[1].id]

func test_the_platform_list_has_a_row_a_train_in_the_order_shown():
	var w := _kerala()
	var Board := preload("res://game/station_board.gd")
	var now := w.clock_seconds()
	var checked := 0
	var standing_seen := 0
	for st: Dictionary in w.stations:
		for road: String in st.get("platform_tracks", []):
			var standing := OnFoot.standing_on(w, road)
			var listed := OnFoot.rows(w, str(st.code), Board.platform_number(st, road), now, standing, 20)
			if listed.size() < 2: continue
			checked += 1
			var ids := {}
			for i in listed.size():
				var row: Dictionary = listed[i]
				if ids.has(row.id): return "%s %s lists %s twice" % [st.code, road, row.id]
				ids[row.id] = true
				if str(row.from).is_empty() and str(row.to).is_empty(): return "%s: %s has neither origin nor destination" % [st.code, row.id]
				if row.time != (row.depart if row.depart >= 0.0 else row.arrive): return "%s: %s shows %s" % [st.code, row.id, row.time]
				if i > 0 and row.time < listed[i - 1].time: return "%s %s: %s listed after a later train" % [st.code, road, row.id]
				if row.id in standing and row.status != "Departed":
					if not row.standing: return "%s stands on %s but is not marked" % [row.id, road]
					standing_seen += 1
	if checked < 5: return "only %d platforms list two trains" % checked
	if standing_seen == 0: return "no standing train was marked anywhere"
	# What is next here skips a train gone, and one already in that goes no further.
	var next := OnFoot.next_row([{id = "A", status = "Arrived", depart = -1.0, time = 1.0}, {id = "B", status = "Departed", depart = 2.0, time = 2.0}, {id = "C", status = "On time", depart = 3.0, time = 3.0}])
	return true if next.get("id", "") == "C" else "next here is %s" % [next.get("id", "")]

func test_a_platform_start_is_untied_and_holds_its_anchor_out_of_sight():
	var w := _kerala()
	var where := _platform(w)
	if where.is_empty(): return "no platform with a train due"
	var anchor := OnFoot.anchor(w, where.station, where.road, Times.available(w), where.spot.eye)
	var g = _game(w, anchor)
	g.world.dispatcher().manual_service = anchor
	g._prepared_platform(where.spot)
	var problem := ""
	if g.player_tied: problem = "the platform start is tied"
	elif g.train.id != anchor: problem = "the anchor changed to %s" % g.train.id
	elif not g.train.automatic or not g.world.dispatcher().manual_service.is_empty(): problem = "the anchor is not the AI's"
	elif not g.dispatcher.untied: problem = "the dispatcher still marks a train YOU"
	elif not g.own_train_id().is_empty(): problem = "own train %s" % g.own_train_id()
	elif not g.walker.platform.outside or g.walker.platform.surface.edge != where.road: problem = "not standing on %s" % where.road
	elif g.audio.interior or g.tv.cab_view: problem = "the anchor's cab or interior is on"
	g.free()
	return true if problem.is_empty() else problem

## Read a part a frame, the panel's facts are those read in one go; no frame reads two lists of the day's trains.
func test_the_panels_facts_read_over_frames_are_the_same():
	var w := _kerala()
	var where := _platform(w)
	if where.is_empty(): return "no platform with a train due"
	var g = _game(w, OnFoot.anchor(w, where.station, where.road, Times.available(w), where.spot.eye))
	g._prepared_platform(where.spot)
	var foot = g.on_foot
	var whole: Dictionary = foot.panel_info(); var frames := 1
	foot.info = {marker = true}; foot._reading = {}
	while not foot._read_on() and frames < 20: frames += 1
	var read: Dictionary = foot.info
	g.free()
	if whole.rows.is_empty(): return "nothing listed at %s" % where.road
	if frames < 4 or frames > 6: return "read in %d frames" % frames
	return true if read.hash() == whole.hash() else "read over frames %s, in one go %s" % [read, whole]

func test_boarding_another_train_ties_the_player_to_it_as_its_passenger():
	var w := _kerala()
	var where := _platform(w)
	var candidates := Times.available(w)
	var anchor: String = candidates[0].id
	var other: String = candidates[1].id
	var g = _game(w, anchor)
	g._prepared_platform(where.spot)
	# Through the platform walk's own boarding, at a door of the other train.
	var walk := Docking.new(g.walker)
	walk.surface = g.walker.platform.surface
	walk.position = where.spot.point
	var view = FakeView.new(w.trains[other])
	walk.berth = {surface = walk.surface, point = where.spot.point}
	var speed: float = w.trains[other].speed
	w.trains[other].speed = 0.0
	var boarded: bool = walk.board({car = 1, door = {point = [1.4, 3.0]}, view = view})
	w.trains[other].speed = speed
	var problem := ""
	if not boarded: problem = "the door did not take the walker"
	elif g.train.id != other: problem = "the session's train is %s, not %s" % [g.train.id, other]
	elif not g.player_tied: problem = "boarding did not tie"
	elif g.own_train_id() != other: problem = "own train %s" % g.own_train_id()
	elif not g.train.automatic or not w.dispatcher().manual_service.is_empty(): problem = "the boarded train is not the AI's"
	elif g.dispatcher.untied or g.dispatcher.selected_train != other: problem = "the dispatcher did not follow"
	elif g.walker._train_id != other or g.walker.car != 1 or walk.outside: problem = "the walker is not inside car 2 of %s" % other
	elif g.tv.train.id != other: problem = "the view is still %s's" % g.tv.train.id
	g.free()
	return true if problem.is_empty() else problem

func test_stepping_off_unties_and_the_train_leaves_without_the_player():
	var w := _kerala()
	var where := _platform(w)
	var candidates := Times.available(w)
	var g = _game(w, candidates[0].id)
	g._board_train(candidates[1].id)
	if not g.player_tied: return "boarding did not tie"
	var walk := Docking.new(g.walker)
	walk.berth = {surface = preload("res://game/platform_navigation.gd").new(w, where.road), point = where.spot.point}
	if not walk.alight({door = {point = [1.4, 3.0]}}): return "the door did not let the walker out"
	var problem := ""
	if g.player_tied: problem = "still tied after stepping off"
	elif g.train.id != candidates[1].id: problem = "the train left behind changed"
	elif not g.train.automatic or not w.dispatcher().manual_service.is_empty(): problem = "the train is not left to the AI"
	elif not g.dispatcher.untied: problem = "the dispatcher still marks it YOU"
	elif not walk.outside: problem = "not on the platform"
	g.free()
	return true if problem.is_empty() else problem

func test_the_dispatchers_take_control_ties_as_driver_even_the_anchor():
	var w := _kerala()
	var where := _platform(w)
	var candidates := Times.available(w)
	var g = _game(w, candidates[0].id)
	g._prepared_platform(where.spot)
	g._select_train(candidates[0].id)
	var anchor_taken: bool = g.player_tied and g.train.id == candidates[0].id
	g._untie()
	g._select_train(candidates[2].id)
	var other_taken: bool = g.player_tied and g.train.id == candidates[2].id and g.dispatcher.selected_train == candidates[2].id
	g.free()
	if not anchor_taken: return "taking the anchor did not tie"
	return true if other_taken else "taking another train did not tie to it"

func test_the_untied_hud_shows_the_platform_panel_not_the_trains():
	var hud = Hud.new()
	Engine.get_main_loop().root.add_child(hud)
	var place := {untied = true, on_platform = true, station = "Ernakulam Jn", station_index = 3, code = "ERS", platform = 2, distance = 0.0, clock = "07:20:00", day = 1,
		rows = [{id = "M136", name = "Kollam MEMU", from = "Kollam", to = "Ernakulam Jn", arrive = 26400.0, depart = 26520.0, late = 0, status = "Boarding", platform = 2, standing = true, at = 26400.0},
			{id = "V011", name = "Vande Bharat", from = "Thiruvananthapuram", to = "Kasaragod", arrive = 27000.0, depart = 27120.0, late = 6, status = "Late 6 min", platform = 2, standing = false, at = 27360.0}]}
	var state := {untied = true, place = place, journey = {}, route_ahead = "", dispatch_expectation = "Held for a crossing", train_id = "M136", service_name = "", stock_kind = "ported:memu", cab_end = 1, cars = 8,
		speed = 0.0, limit = 20.0, controller = 0.0, emergency = false, next_signal = {}, next_aspect = 0, platform_fit = {}, doors = {}, buffer = 600.0, boundary_exit = false,
		protection = true, cab = false, on_foot = true, time_scale = 1, reached_scale = 0, automatic = true, paused = false, world_clock = "07:20:05", world_day = 1}
	hud.refresh(state)
	var problem := ""
	var panel = hud._platform_panel
	if not panel.visible: problem = "the platform panel is hidden"
	elif hud._strip.visible or hud._journey.visible or hud._info.visible: problem = "a train panel shows on foot"
	elif hud._notice_panel.visible: problem = "the dispatcher's notice about the anchor shows"
	elif panel._name.text != "ERNAKULAM JN" or panel._platform.text != "PLATFORM 2": problem = "the panel names %s / %s" % [panel._name.text, panel._platform.text]
	elif not panel._clock.text.ends_with("07:20:05"): problem = "the clock reads %s" % panel._clock.text
	elif panel._rows.get_child_count() != 2: problem = "%d rows listed" % panel._rows.get_child_count()
	if problem.is_empty():
		var first: String = " ".join(panel._rows.get_child(0).find_children("*", "Label", true, false).map(func(l): return l.text))
		var second: String = " ".join(panel._rows.get_child(1).find_children("*", "Label", true, false).map(func(l): return l.text))
		if not ("M136" in first and "STANDING HERE" in first and "07:22" in first and "Kollam → Ernakulam Jn" in first): problem = "first row: " + first
		elif not ("V011" in second and "LATE 6 MIN" in second): problem = "second row: " + second
	if problem.is_empty():
		state.untied = false
		hud.refresh(state)
		if panel.visible or not hud._strip.visible or not hud._journey.visible: problem = "tied again, the train panels did not return"
	hud.free()
	return true if problem.is_empty() else problem

## A pad and a game that record what an untied player's buttons ask for.
class Asked extends RefCounted:
	var asked: Array = []
	func refuse(action: String) -> bool:
		asked.append(action)
		return true

class PadGame extends RefCounted:
	var player_tied := false
	var on_foot := Asked.new()
	var hud := FakeHud.new()
	var cam := FakeCam.new()
	var walker
	var train: Train
	var passenger_bookmark = null
	func _passenger_seated() -> bool: return false
	func _passenger_head_out() -> bool: return false
	func _has_passengers() -> bool: return true
	func _toggle_progress() -> void: on_foot.refuse("progress")
	## As main.gd: an untied player's key asks game/on_foot.gd by its action.
	func _unhandled_input(event: InputEvent) -> void:
		var action := OnFoot.key_action(event.physical_keycode, event.shift_pressed, event.alt_pressed, walker.active and not event.has_meta("controller_command"))
		if not action.is_empty(): on_foot.refuse(action)

func _button(pad, id: int, pressed: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = id
	event.pressed = pressed
	if pressed: pad._buttons[id] = true
	else: pad._buttons.erase(id)
	if not Camera.button(pad, event): TSW.button(pad, event)

func _asked(pad, gesture: Callable) -> String:
	pad.game.on_foot.asked.clear()
	gesture.call()
	var asked: Array = pad.game.on_foot.asked
	return asked[-1] if not asked.is_empty() else ""

func test_controller_gestures_ask_what_the_matching_keys_ask():
	var g := PadGame.new()
	g.train = Train.new("T1", 100.0)
	g.walker = Walk.new()
	g.walker.game = g
	g.walker.platform = FakePlatform.new()
	# The untied free camera (a trackside start, or R3 + D-pad up from on foot).
	g.cam.free_flight = true
	g.cam.follow = false
	var pad = Pad.new()
	pad.game = g
	pad._armed = true
	var pairs := [
		["hold D-pad ←", KEY_4, func():
			pad._dpad_button = JOY_BUTTON_DPAD_LEFT; pad._dpad_time = 0.0; pad._dpad_used = false
			Camera.hold(pad, 1.0)],
		["tap D-pad ↓", KEY_PAGEDOWN, func(): _button(pad, JOY_BUTTON_DPAD_DOWN, true); _button(pad, JOY_BUTTON_DPAD_DOWN, false)],
		["hold D-pad ↑", KEY_PAGEUP, func():
			pad._dpad_button = JOY_BUTTON_DPAD_UP; pad._dpad_time = 0.0; pad._dpad_used = false
			Camera.hold(pad, 1.0)],
		["tap D-pad →", KEY_Q, func(): _button(pad, JOY_BUTTON_DPAD_RIGHT, true); _button(pad, JOY_BUTTON_DPAD_RIGHT, false)],
		["tap X", KEY_X, func(): _button(pad, JOY_BUTTON_X, true); _button(pad, JOY_BUTTON_X, false)],
		["Y", KEY_HOME, func(): _button(pad, JOY_BUTTON_Y, true); _button(pad, JOY_BUTTON_Y, false)],
		["R3 + Y", KEY_END, func(): pad._seat_hold_down = true; Shift.chord(pad, JOY_BUTTON_Y); pad._seat_hold_down = false],
		["tap R3", KEY_4, func(): Shift.switch(pad)],
		["hold View", KEY_F12, func():
			pad._view_down = true; pad._view_used = false; pad._view_time = 0.0
			TSW.process(pad, Vector2.ZERO, Vector2.ZERO, 1.0)
			pad._view_down = false],
		["menu Pilot seat", KEY_4, func(): pad.shortcut("pilot")],
		["menu Passenger / cab", KEY_V, func(): pad.shortcut("passenger")],
		["menu Horn", KEY_H, func(): pad.shortcut("horn")],
		["menu Take over driving", KEY_A, func(): pad.shortcut("ai")],
	]
	var problem := ""
	for pair: Array in pairs:
		var key_action := OnFoot.key_action(pair[1])
		if key_action.is_empty(): problem = "key %s is not a train key" % OS.get_keycode_string(pair[1]); break
		var asked := _asked(pad, pair[2])
		if asked != key_action: problem = "%s asked \"%s\", %s asks \"%s\"" % [pair[0], asked, OS.get_keycode_string(pair[1]), key_action]; break
	# On foot (on a platform) Y, like E, offers a seat: the nearest door.
	if problem.is_empty():
		g.walker.active = true
		g.walker.platform.outside = true
		var asked := _asked(pad, func(): _button(pad, JOY_BUTTON_Y, true); _button(pad, JOY_BUTTON_Y, false))
		if asked != "seat": problem = "on foot Y asked \"%s\"" % asked
		elif OnFoot.key_action(KEY_A, false, false, true) != "" or OnFoot.key_action(KEY_SPACE, false, false, true) != "": problem = "a walking key was taken for a train key"
	pad.free()
	g.walker.free()
	return true if problem.is_empty() else problem

func test_an_untied_save_round_trips_and_old_saves_load_tied():
	var w := _kerala()
	var where := _platform(w)
	var candidates := Times.available(w)
	var g = _game(w, candidates[0].id)
	g._prepared_platform(where.spot)
	g.walker.active = true
	g.walker.car = 0
	g.walker.platform.position = where.spot.point
	g.cam.mode = 4
	g.dispatcher.inspected_train = candidates[0].id
	g.dispatcher.source = str(w.signals.keys()[0])
	g.passenger_bookmark = preload("res://game/passenger_bookmark.gd").new(g)
	var session: Dictionary = SaveLoad.new(_SaveGame.new(g)).capture_session()
	g.free()
	if session.get("tied", true) != false: return "the session says tied: %s" % [session.get("tied")]
	var restored := Snapshot.restore(bytes_to_var(var_to_bytes(Snapshot.capture(w, session))))
	if not restored.ok: return restored.reason
	var issue := Validation.check(restored.world, restored.session)
	if not issue.is_empty(): return "the untied save is refused: " + issue
	if SaveLoad.session_tied(restored.session): return "the restored session is tied"
	if not restored.session.walk.outside or restored.session.walk.road != where.road: return "the platform place was not kept"
	# A save from before 7 Dec 2026 has no field: tied, as it always was.
	var old: Dictionary = restored.session.duplicate(true)
	old.erase("tied")
	if not Validation.check(restored.world, old).is_empty(): return "an old save is refused"
	if not SaveLoad.session_tied(old): return "an old save loads untied"
	old.tied = "no"
	return true if not Validation.check(restored.world, old).is_empty() else "a malformed tie was accepted"

## save_load.gd reads the scene tree's metadata; main.gd out of the tree has none.
class _SaveGame extends RefCounted:
	var g
	func _init(game) -> void: g = game
	func get_tree() -> SceneTree: return Engine.get_main_loop()
	func _get(property: StringName) -> Variant: return g.get(property)

func test_the_panels_title_follows_the_feet_at_once():
	var panel = preload("res://game/platform_panel.gd").new()
	(Engine.get_main_loop() as SceneTree).root.add_child(panel)
	var info := {on_platform = true, station = "Thrissur", platform = 3, rows = [], distance = 0.0}
	var said := []
	for part in ["stair", "platform", "path", "front"]:   # (nothing else on the panel changes)
		info = info.duplicate(); info.part = part
		panel.show_info(info, false)
		said.append(panel._platform.text)
	panel.free()
	return true if said == ["FOOTBRIDGE", "PLATFORM 3", "WAY OUT", "FORECOURT"] else str(said)

func test_the_prompts_backing_is_as_wide_as_its_words():
	var label := Label.new(); label.size = Vector2(1560, 66); label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", 18)
	(Engine.get_main_loop() as SceneTree).root.add_child(label)
	var Backing := preload("res://game/prompt_backing.gd")
	Backing.put(label); Backing.put(label)
	var none: Rect2 = Backing.area(label)
	label.text = "Train coming"; var short: Rect2 = Backing.area(label)
	label.text = "On foot · walk to a door of a train standing here to board it"; var long: Rect2 = Backing.area(label)
	var count := label.get_child_count()
	label.free()
	if none.has_area() or count != 1: return "a backing without words, or two of them"
	return true if short.size.x > 40 and long.size.x > short.size.x * 2 and long.size.x < 1200 and absf(long.get_center().x - 780) < 1 else "%s %s" % [short, long]
