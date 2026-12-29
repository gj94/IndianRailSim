extends RefCounted
## The player on foot, tied to no train (docs/on-foot.md). The user, 6 Dec 2026: "Just let
## the pax do whatever they want. Dont tie them down. If they board a train, you can mark
## them tied to the train."
##
## States: ON FOOT (a platform start, alighting, the trackside start), WATCHING (free
## camera, map, desk: they keep whatever tie there was), PASSENGER (boarding any train) and
## DRIVER (a cab, or the dispatcher's Take control). Only PASSENGER and DRIVER are tied.
##
## main.gd keeps a `train` while untied: about 250 references need one. That train is only
## an anchor, the next train due at the player's platform (`anchor`): nothing on screen or
## heard belongs to it, and the keys and buttons that would put the player in it explain
## themselves instead (`refuse`). Pure parts (anchor, rows, key_action) are static and
## tested without a scene (tests/test_on_foot.gd).
const Board := preload("res://game/station_board.gd")
const Times := preload("res://persistence/railway_times.gd")
const HINT_EVERY := 6.0         # seconds between repeated drive-input hints
const ANCHOR_EVERY := 5.0       # seconds between anchor checks
const ANCHOR_RANGE := 5000.0    # an anchor further than this from the player is replaced
const ROWS := 5                 # trains listed on the platform panel
const NEAR_STATION := 2500.0    # off a platform, the panel names a station this close

## Keys that would put the player in, or act on, "their" train, by action
## (`key_action`). The controller's gestures call `refuse` with the same names.
const ACTIONS := ["pilot", "head_out", "passenger", "seat", "follow", "drive", "view", "progress"]

var game
var info := {}            # the platform panel's facts (`panel_info`), refreshed twice a second
var last_place := {}      # where the walker last stood on a platform while untied
var _refresh := 0.0
var _anchor_check := ANCHOR_EVERY
var _drive_hint_at := -INF

func _init(owner) -> void:
	game = owner

# --- Pure parts -----------------------------------------------------------------

## The action a key stands for when it acts on the player's train, or "" when the key is
## not about a train (walking, the clock, menus, station views). `walking`: on foot,
## where W/A/S/D, C, Space and L are the walker's own keys.
static func key_action(keycode: int, shift: bool = false, alt: bool = false, walking: bool = false) -> String:
	if walking and keycode in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_C, KEY_SPACE, KEY_L]: return ""
	match keycode:
		KEY_4: return "pilot"
		KEY_Q: return "head_out"
		KEY_E: return "head_out" if shift else ("" if walking else "seat")
		KEY_V, KEY_PAGEUP, KEY_PAGEDOWN: return "passenger"
		KEY_1, KEY_2, KEY_3: return "passenger" if alt else ""
		KEY_HOME, KEY_END: return "seat"
		KEY_F, KEY_G: return "follow"
		KEY_TAB: return "view"
		KEY_F12: return "progress"
		KEY_X, KEY_A, KEY_H, KEY_O, KEY_R, KEY_C, KEY_B, KEY_SPACE, KEY_L: return "drive"
	return ""

## Seconds from `now` until `t` is next due at one of `roads` (its booked calls from the
## present one on), or INF. A train standing on one of them now is due at once.
static func due_at(t: Train, roads: Array, now: float) -> float:
	if t == null or roads.is_empty(): return INF
	if t.lifecycle == "active" and not t.path.is_empty() and t.path[0].edge in roads and t.speed < .05: return 0.0
	var tt = t.timetable
	if tt == null or t.service_complete: return INF
	for i in range(tt.index, tt.stops.size()):
		var stop: Dictionary = tt.stops[i]
		if stop.get("skipped", false) or stop.block not in roads: continue
		if tt.at_stop and i == tt.index: return 0.0
		return maxf(0.0, tt.planned_arrival(i) + Board.delay(t, now) - now)
	return INF

## The train the session holds while the player stands on `road` at station `station_index`:
## the next of `candidates` due at that platform, else at the station, else the nearest
## to `at` (world coordinates). "" without candidates.
static func anchor(world, station_index: int, road: String, candidates: Array, at: Vector3) -> String:
	if candidates.is_empty(): return ""
	var roads: Array = []
	if station_index >= 0 and station_index < world.stations.size():
		roads = world.stations[station_index].get("platform_tracks", [])
	var now: float = world.clock_seconds()
	for wanted: Array in [[road] if not road.is_empty() else [], roads]:
		var best := ""
		var soonest := INF
		for t: Train in candidates:
			var due := due_at(t, wanted, now)
			if due < soonest or (due == soonest and due < INF and t.id.naturalnocasecmp_to(best) < 0): best = t.id; soonest = due
		if not best.is_empty(): return best
	var nearest: Train = candidates[0]
	var distance := INF
	for t: Train in candidates:
		if t.path.is_empty(): continue
		var d: float = world.graph.position(t.path[0].edge, t.head_s).distance_squared_to(at)
		if d < distance: distance = d; nearest = t
	return nearest.id

## Trains standing still on `road` now.
static func standing_on(world, road: String) -> Array:
	var result := []
	for t: Train in world.trains.values():
		if t.lifecycle != "active" or t.speed >= .05: continue
		if t.path.any(func(p): return p.edge == road): result.append(t.id)
	return result

## The next trains at a station's platform (`platform` its number, 0 every platform) as the
## platform panel lists them: one row a train, its arrival and departure together, in the
## order of the time shown (its booked departure, or arrival where it terminates), as a
## station's own display lists them. Each row: {id, name, from, to, arrive, depart
## (booked, -1 if none), time (the one shown), late (minutes), status, platform, standing,
## at (expected)}. `standing`: ids standing at this platform now. `ready`: the board's lists by kind, where already read.
static func rows(world, code: String, platform: int, now: float, standing: Array = [], limit: int = ROWS, ready: Dictionary = {}) -> Array:
	var merged := {}
	for kind in ["arrivals", "departures"]:
		for row: Dictionary in (ready[kind] if ready.has(kind) else Board.rows(world, code, kind, now, platform)):
			var entry: Dictionary = merged.get(row.id, {id = row.id, name = row.name, from = "", to = "", arrive = -1.0, depart = -1.0, late = 0, status = "", platform = row.platform, at = INF, standing = false})
			var late: int = maxi(0, roundi((float(row.expected) - float(row.booked)) / 60.0))
			if kind == "arrivals":
				entry.from = row.other; entry.arrive = row.booked
				if entry.status.is_empty(): entry.status = row.status
				if row.status != "Arrived": entry.at = minf(entry.at, row.expected)
				entry.late = maxi(entry.late, late)
			else:
				entry.to = row.other; entry.depart = row.booked
				entry.status = row.status
				entry.at = minf(entry.at, row.expected)
				entry.late = late if row.status != "Departed" else entry.late
			merged[row.id] = entry
	var result: Array = merged.values()
	for entry: Dictionary in result:
		entry.standing = entry.id in standing and entry.status != "Departed"
		if entry.standing: entry.at = minf(entry.at, now)
		if not is_finite(entry.at): entry.at = maxf(entry.arrive, entry.depart)
		entry.time = entry.depart if entry.depart >= 0.0 else entry.arrive
	result.sort_custom(func(a, b): return a.time < b.time if a.time != b.time else str(a.id).naturalnocasecmp_to(b.id) < 0)
	return result.slice(0, limit)

## The first row of `rows` still to happen here: not gone, not already in and terminated.
static func next_row(listed: Array) -> Dictionary:
	for row: Dictionary in listed:
		if row.status == "Departed" or (row.depart < 0.0 and row.status == "Arrived"): continue
		return row
	return {}

## The station index whose platform roads include `road`, or -1.
static func station_of(world, road: String) -> int:
	for i in world.stations.size():
		if road in world.stations[i].get("platform_tracks", []): return i
	return -1

# --- The player's place -----------------------------------------------------------

func _origin() -> Vector3:
	return game.wv.coordinate_origin if game.geographic_drive and game.wv != null else Vector3.ZERO

func on_platform() -> bool:
	return game.walker != null and game.walker.active and game.walker.platform.outside and game.walker.platform.surface != null and not str(game.walker.platform.surface.edge).is_empty()

## Where the player is: the platform they stand on, or the station nearest the camera.
## {station (index or -1), code, name, road, platform (number, 0 off a platform), distance}
func place() -> Dictionary:
	var w = game.world
	if on_platform():
		var road: String = game.walker.platform.surface.edge
		var index := station_of(w, road)
		if index >= 0:
			var st: Dictionary = w.stations[index]
			return {station = index, code = str(st.get("code", "")), name = str(st.name), road = road, platform = Board.platform_number(st, road), distance = 0.0}
	var at: Vector3 = game.cam.global_position + _origin() if game.cam != null else Vector3.ZERO
	var best := -1
	var nearest := INF
	for i in w.stations.size():
		var st: Dictionary = w.stations[i]
		if not st.get("passenger_open", true) or st.get("platform_tracks", []).is_empty(): continue
		var d: float = Vector2(st.origin.x - at.x, st.origin.z - at.z).length()
		if d < nearest: nearest = d; best = i
	if best < 0: return {station = -1, code = "", name = "", road = "", platform = 0, distance = INF}
	var near: Dictionary = w.stations[best]
	return {station = best, code = str(near.get("code", "")), name = str(near.name), road = "", platform = 0, distance = nearest}

## The platform panel's facts (game/platform_panel.gd).
func panel_info(ready: Dictionary = {}) -> Dictionary:
	var w = game.world
	var here: Dictionary = ready.here if ready.has("here") else place()
	var result := {untied = true, on_platform = not str(here.road).is_empty(), station = here.name, station_index = here.station, code = here.code,
		platform = here.platform, part = game.walker.platform.part() if not str(here.road).is_empty() else "", distance = here.distance, clock = w.clock_text(), day = w.clock_day(), rows = []}
	if here.station < 0 or (here.road.is_empty() and here.distance > NEAR_STATION): return result
	var now: float = ready.now if ready.has("now") else w.clock_seconds()
	var standing: Array = ready.standing if ready.has("standing") else _standing(here)
	result.rows = rows(w, here.code, here.platform, now, standing, ROWS, ready)
	if result.rows.is_empty(): result.empty = preload("res://game/station_board.gd").empty_text(w, here.code, w.clock_seconds())
	return result

func _standing(here: Dictionary) -> Array:
	var standing: Array = []
	for road: String in ([here.road] if not here.road.is_empty() else game.world.stations[here.station].get("platform_tracks", [])):
		standing.append_array(standing_on(game.world, road))
	return standing

## The panel's facts read over four frames, one list of the day's trains in each: in one frame they were 6 ms, twice a
## second. True once `info` is new. Whoever has walked to another platform meanwhile gets them at once, as before.
var _reading := {}
func _read_on() -> bool:
	var w = game.world
	if _reading.is_empty():
		_reading = {here = place(), now = w.clock_seconds()}
		if _reading.here.station >= 0 and not (_reading.here.road.is_empty() and _reading.here.distance > NEAR_STATION): return false
	elif not _reading.has("standing"): _reading.standing = _standing(_reading.here); return false
	else:
		for kind: String in ["arrivals", "departures"]:
			if _reading.has(kind): continue
			_reading[kind] = Board.rows(w, _reading.here.code, kind, _reading.now, _reading.here.platform)
			return false
	var here := place()
	info = panel_info(_reading if here.station == _reading.here.station and here.road == _reading.here.road else {})
	_reading = {}
	return true

# --- While untied ------------------------------------------------------------------

func update(delta: float) -> void:
	if game.player_tied: return
	if on_platform():
		var walk = game.walker
		last_place = {road = walk.platform.surface.edge, side = int(walk.platform.surface.side), position = walk.platform.position, look = game.cam._look}
	_refresh -= delta
	if info.is_empty(): info = panel_info(); _reading = {}; _refresh = .5; _station_known()
	elif _refresh <= 0.0:
		if _read_on(): _refresh = .5; _station_known()
	elif on_platform() and info.get("on_platform", false) and info.get("part", "") != game.walker.platform.part():
		# Off the stair, through the gate: the panel's title says so at once.
		info = info.duplicate(); info.part = game.walker.platform.part()
	_anchor_check -= delta
	if _anchor_check <= 0.0:
		_anchor_check = ANCHOR_EVERY
		keep_anchor()

func _station_known() -> void:
	if game.dispatcher != null: game.dispatcher.untied_station = int(info.station_index)

## Replaces the anchor once it has left the railway, or is neither due at the player's
## station nor near (a train that is not the player's must not be kept loaded across the
## map). The new one is chosen as at the start, among trains already drawn when there are
## any: building a train's model at once would stall a frame.
func keep_anchor(force: bool = false) -> bool:
	var t: Train = game.train
	var w = game.world
	var at: Vector3 = game.cam.global_position + _origin() if game.cam != null else Vector3.ZERO
	var here := place()
	if not force and t != null and t.lifecycle == "active" and not t.path.is_empty():
		var roads: Array = w.stations[here.station].get("platform_tracks", []) if here.station >= 0 else []
		if due_at(t, roads, w.clock_seconds()) < INF: return false
		if w.graph.position(t.path[0].edge, t.head_s).distance_to(at) < ANCHOR_RANGE: return false
	var available := Times.available(w)
	var drawn := available.filter(func(c): return game.train_views.has(c.id))
	var id := anchor(w, here.station, here.road, drawn if not drawn.is_empty() else available, at)
	if id.is_empty() or id == t.id: return false
	game._adopt_train(id)
	if game.walker != null and game.walker.active:
		game.walker._train_id = id
		game.walker.car = 0
		game.walker.nav = game.walker.navigation(0)
		game.tv.walk_car = -1
	return true

## A train-only action while untied: what is done instead (true), or false when the
## player is tied and the action goes ahead as before.
func refuse(action: String) -> bool:
	if game.player_tied: return false
	var walking: bool = game.walker != null and game.walker.active
	match action:
		"view":
			if walking: free_camera()
			else: return_on_foot()
		"progress": boards()
		"pilot":
			if walking: offer()
			else: return_on_foot()
		"head_out", "passenger", "seat":
			if walking: offer()
			else: game.hud.toast("You are not on a train · " + _back_on_foot_keys() + " puts you back on foot at a platform, where you can board one")
		"follow":
			game.hud.toast("You have no train to follow · Dispatch → View train follows any train")
		_:
			game.hud.toast("You are not on a train · board one at a platform (" + _interact_key() + " at a door), or Dispatch → Take control drives any train")
	if game.controller != null: game.controller.neutralize()
	return true

## Throttle or brake asked for while untied: ignored, with a reminder now and then.
func drive_attempt() -> void:
	var now := Time.get_ticks_msec() * .001
	if now - _drive_hint_at < HINT_EVERY: return
	_drive_hint_at = now
	game.hud.toast("Not on a train: nothing to drive · Dispatch → Take control drives any train")

func _interact_key() -> String:
	return "A" if game.hud != null and game.hud.controller_active else "left click"

func _back_on_foot_keys() -> String:
	return "R3 or hold D-pad ←/→" if game.hud != null and game.hud.controller_active else "4 or Tab"

## A train standing at the walker's platform: the walker steps to its nearest door.
## Otherwise the next train due here.
func offer() -> void:
	var walk = game.walker
	var door: Dictionary = walk.platform.nearest_door() if on_platform() else {}
	if not door.is_empty():
		walk.platform.step_to(door)
		var t: Train = door.view.train
		game.hud.toast("At the nearest door of %s%s · %s boards" % [t.id, ", terminated here" if t.service_complete else " to " + str(t.journey.get("destination", t.destination)), "A" if game.hud.controller_active else "left click"])
		return
	info = panel_info()
	var next := ""
	var row := next_row(info.get("rows", []))
	if not row.is_empty(): next = " · next here: %s %s%s" % [row.id, Board.hhmm(row.time), (" (late %d min)" % row.late) if row.late > 1 else ""]
	game.hud.toast("Board a train first: walk to a door of a train standing at this platform" + next)

## On foot again (the "pilot" of an untied player): where the walker last stood, unless
## the free camera has flown off, then on the platform nearest the camera.
func return_on_foot() -> bool:
	var spot := {}
	var at: Vector3 = game.cam.global_position + _origin()
	var flown: bool = game.cam.mode == 0 and game.cam.free_flight
	if not last_place.is_empty() and game.world.graph.edges.has(last_place.road):
		var spot_at: Vector3 = preload("res://game/platform_navigation.gd").new(game.world, last_place.road, last_place.side).point(last_place.position)
		if not flown or spot_at.distance_to(at) < 400.0:
			var look: Vector2 = last_place.get("look", Vector2.ZERO)
			spot = {road = last_place.road, side = last_place.side, point = last_place.position, forward = Basis(Vector3.UP, look.x) * Vector3.FORWARD}
	if spot.is_empty(): spot = preload("res://game/platform_camera.gd").nearest(game.world, at)
	if not spot.has("road"):
		game.hud.toast("No platform to stand on near here", true)
		return false
	game._prepared_platform(spot)
	var here := place()
	game.hud.toast("On foot at %s%s · board a standing train at a door (%s)" % [here.name, (" platform %d" % here.platform) if here.platform > 0 else "", _interact_key()])
	return true

## From on foot to the free camera, where the walker stands.
func free_camera() -> void:
	var forward: Vector3 = -game.cam.global_basis.z
	forward.y = 0.0
	game.cam.enter_free(game.cam.global_position, forward.normalized() if forward.length() > .01 else Vector3.FORWARD)
	game.traffic_presentation.followed_service = ""
	game._set_cab_visuals(false)
	game.dispatcher.set_open(false)
	game.hud.toast("Free camera · " + ("R3 or hold D-pad ←/→" if game.hud.controller_active else "Tab or 4") + " returns you on foot")

## The departure and arrival boards of the station the player is at (again: closed).
func boards() -> void:
	if game.station_boards.panel_open():
		game.station_boards.close_panel();return
	var here := place()
	if here.station < 0 or here.code.is_empty() or (here.road.is_empty() and here.distance > NEAR_STATION):
		game.hud.toast("No station near here · the boards are at the stations")
		return
	game.station_boards.open_panel(here.code, "departures")
	if here.platform > 0: game.station_boards.show_platform(here.platform)

## F1's scenario page while untied.
func brief() -> String:
	var here := place()
	var where: String = ("%s, platform %d" % [here.name, here.platform]) if here.platform > 0 else ("near " + here.name if not here.name.is_empty() else "beside the railway")
	var text := "[b]ON FOOT · %s[/b]\nYou are not on any train. Every train is driven by the AI and keeps to the railway's own timetable.\n\n" % where
	text += "[b]BOARD ANY TRAIN[/b] Walk to a door of a train standing at your platform and use it (left click, or A on a controller). You then ride that train as a passenger: AI drives, the train's panels return, and you can walk its coaches and sit. At a stop, step out of a door onto the platform to be on foot again; the train leaves without you.\n\n"
	text += "[b]WHAT IS DUE[/b] The panel at the top left lists the next trains at this platform: booked times, how late they run, where they come from and go. The one standing here now is marked. F12 (hold View) opens the station's departure and arrival boards.\n\n"
	text += "[b]TRAIN KEYS[/b] Pilot, head-out, passenger and seat keys (4, Q, V, Home…; hold D-pad ←/→, D-pad ↑/↓, Y) take you to the nearest door of a train standing here, or say what is due. Tab (R3 + D-pad ▲) is the free camera; Tab or 4 (R3, hold D-pad ←/→) returns you on foot. Dispatch (D / View) works as always: Take control puts you in any train's cab.\n"
	return text
