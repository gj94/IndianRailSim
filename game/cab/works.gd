extends Node3D
## The working driver's desk of the cab the player is in (docs/cabs/system.md). Every cab shows its desk
## at rest, part of the vehicle; in the one the player sits, walks or looks out of, the resting desk is
## hidden and the working one of its class stands in its place. There is one at most in the whole game.
## A child of main.gd: it looks each frame where the player is, so nobody has to tell it of a change of
## ends, of trains or of views. Trains the player is not in have nothing of this.
##
## TRAIN_GAME_CAB_STATS=1 prints what it takes; TRAIN_GAME_NO_CAB_WORKS=1 leaves every desk at rest.
const Classes := preload("res://game/cab/classes.gd")
const Desk := preload("res://game/cab/desk.gd")
const Values := preload("res://game/cab/values.gd")
const WARM_FRAMES := 4         # drawn this often behind the loading screen before they go
const HEAD_OUT := 3            # game/camera_rig.gd Mode
const INTO := 5.5              # metres from the middle of the vehicle: walking into a cab,
const OUT_OF := 4.5            # and out of it again. A cab nearer the middle (a diesel's): from its room's back wall
static var off := OS.get_environment("TRAIN_GAME_NO_CAB_WORKS") == "1"

var game
var desk: Desk = null          # the one that is in, or null
var values := Values.new()
var _car: Node3D = null        # where it is in
var _back := false
var _rest: MeshInstance3D = null
var _blinds: MeshInstance3D = null  # what of the body stands before its side windows, seen from inside (tools/cab_desk_split.py)
var _room := []                # the interior meshes of that vehicle (the view's own list)
var _made := {}                # key -> its desk, kept
var _asked := {}               # key -> false: its model waits to be read; true: a loader thread is reading it
var _asked_for := 0            # the train whose desks were asked for last
var _warm: Node3D = null
var _warm_frames := 0
var _stats := OS.get_environment("TRAIN_GAME_CAB_STATS") == "1"
var _cost := [0, 0, 0]

func _ready() -> void:
	name = "CabWorks"
	_ask_ahead()

## The desks of the train the player drives: at the start behind the loading screen, later as soon as another
## train is taken. (Those of all trains of the day together cost the start up to half a second, more when nothing
## is kept from before, and 250 MB of graphics memory; most sessions never enter another class's cab.)
func _ask_ahead() -> void:
	if game == null or not is_instance_valid(game.train): return
	_asked_for = game.train.get_instance_id()
	if off or DisplayServer.get_name() == "headless": return
	for key: String in Classes.used([game.train]):
		if not _made.has(key): _ready_desk(key)

## One model is read at a time, then its desk is made. (Each loader thread keeps the buffer it sent its largest
## picture through: seven read at once took 450 MB of graphics memory more than one after another.)
func _take_read() -> void:
	var key: String = _asked.keys()[0]
	var model: String = Classes.desk(key).model
	if not _asked[key]:
		_asked[key] = true
		ResourceLoader.load_threaded_request(model)
		return
	if ResourceLoader.load_threaded_get_status(model) == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return
	_asked.erase(key)
	_make(key)

func _exit_tree() -> void:
	for key: String in _made:
		if is_instance_valid(_made[key]) and not _made[key].is_inside_tree(): _made[key].free()
	_made.clear()

## A desk made ready: held very small before the camera for a few frames, so that everything of it has
## been drawn once before it is seen (as game/chaos_view.gd does).
func _make(key: String) -> Desk:
	var began := Time.get_ticks_usec()
	var made := Desk.new()
	made.setup(key, Classes.desk(key))
	if _stats: print("CABSTATS made %s in %.1f ms, the loading screen %s" % [key, (Time.get_ticks_usec() - began) * .001, "up" if game != null and game.get("wv") != null and game.wv.get("loading") == true else "gone"])
	_made[key] = made
	if DisplayServer.get_name() == "headless": return made
	if _warm == null:
		_warm = Node3D.new(); _warm.name = "Warm"; add_child(_warm)
	_warm_frames = 0
	_warm.add_child(made)
	for copy: Node3D in made.lit_copies(): _warm.add_child(copy)
	made.follow(values, 0.0, true)
	return made

func _keep_warm() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	_warm.global_transform = camera.global_transform * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * .0006), Vector3(0, 0, -maxf(.6, camera.near * 3.0)))
	var wv = game.get("wv") if game != null else null
	if wv != null and wv.get("loading") == true and not wv._curtain.revealing: return
	_warm_frames += 1
	if _warm_frames <= WARM_FRAMES: return
	for made: Desk in _made.values():
		if is_instance_valid(made) and made.get_parent() == _warm: made.bind_again(); _warm.remove_child(made)
	_warm.queue_free(); _warm = null

func _process(delta: float) -> void:
	if off or game == null: return
	var began := Time.get_ticks_usec()
	if game.train != null and game.train.get_instance_id() != _asked_for: _ask_ahead()
	if not _asked.is_empty(): _take_read()
	if _warm != null: _keep_warm()
	var place := where()
	if place.is_empty(): take_out()
	else: _stand(place, delta)
	if _stats: _count(Time.get_ticks_usec() - began)

var _place := {}               # reused each frame
## The cab the player is in: {index, back, in_use, key}, or {}. `back`: the vehicle's rear cab.
func where() -> Dictionary:
	_place.clear()
	var tv = game.tv
	var train: Train = game.train
	if tv == null or train == null or not "formation" in tv or tv.cars.is_empty(): return _place
	var lead: int = tv.cars.size() - 1 if train.cab_end == 2 else 0
	var index := lead
	var lead_back: bool = tv._direction(lead) < 0 and tv.specs[lead].eyes.size() > 1
	var back := lead_back
	var walker = game.get("walker")
	if walker != null and walker.active:
		if walker.platform.outside or not walker.bridge.is_empty(): return _place
		index = walker.car
		if index < 0 or index >= tv.cars.size(): return _place
		var z: float = walker.position.y
		back = z > 0.0
		if back and tv.specs[index].eyes.size() < 2: return _place
		var edge := OUT_OF if desk != null and _car == tv.cars[index] else INTO
		var room: Dictionary = Classes.desk(tv.formation[index].model).get("room", {})
		if not room.is_empty(): edge = minf(edge, -room.to.z - .1)
		if absf(z) < edge: return _place
	elif not (tv.cab_on or (game.cam.mode == HEAD_OUT and not tv.passenger_head_out)): return _place
	var key: String = tv.formation[index].model
	var described: Dictionary = Classes.desk(key)
	if described.is_empty() or (back and described.get("front_only", false)): return _place
	_place.index = index; _place.back = back; _place.key = key
	_place.in_use = index == lead and back == lead_back
	return _place

func _stand(place: Dictionary, delta: float) -> void:
	var tv = game.tv
	var car: Node3D = tv.cars[place.index]
	var fresh := false
	if desk == null or not is_instance_valid(desk) or _car != car or _back != place.back:
		take_out()
		var ready := _ready_desk(place.key)
		if ready == null: return
		_put_in(ready, car, tv.models[place.index], place.back, place.index)
		fresh = true
	values.cab = 2.0 if place.back else 1.0
	values.read(game.train, place.in_use, tv, game.world, game.audio)
	values.follow_notch(desk.description.get("notches", {}), delta, fresh)
	desk.follow(values, delta, fresh)

## The class's desk; null until a loader thread has read it, when it was not made behind the loading screen.
func _ready_desk(key: String) -> Desk:
	if _made.has(key) and is_instance_valid(_made[key]):
		# (Not while it is being warmed in play: the resting desk is there meanwhile.)
		return _made[key]
	var model: String = Classes.desk(key).model
	if DisplayServer.get_name() == "headless" or not model.ends_with(".glb"): return _make(key)
	if not _asked.has(key): _asked[key] = false
	return null

func _put_in(made: Desk, car: Node3D, model: Node3D, back: bool, index: int) -> void:
	if made.get_parent() != null: made.get_parent().remove_child(made)
	desk = made; _car = car; _back = back
	desk.bind_again()
	desk.transform = Transform3D(Basis(Vector3.UP, PI) if back else Basis.IDENTITY, Vector3.ZERO)
	car.add_child(desk)
	# Hidden, and out of the list by which train_visibility.gd shows and hides the interiors. (Not by its
	# layers: the engine then loses count of what each lamp lights, "indexing did not unpair geometries".)
	_rest = rest_of(model, back)
	_room = game.tv.interior_meshes[index]
	if _rest != null: _room.erase(_rest); _rest.visible = false
	_blinds = null if back else model.find_child("Visual_CAB_A_DESK_REST_BLINDS", true, false) as MeshInstance3D
	if _blinds != null: _room.erase(_blinds); _blinds.visible = false

func take_out() -> void:
	if _rest != null and is_instance_valid(_rest):
		_rest.visible = _room.is_empty() or _room[0].visible
		_room.append(_rest)
		if _blinds != null and is_instance_valid(_blinds): _blinds.visible = _rest.visible; _room.append(_blinds)
	_rest = null; _blinds = null; _room = []
	if desk != null and is_instance_valid(desk) and desk.get_parent() != null: desk.get_parent().remove_child(desk)
	desk = null; _car = null

## The resting desk beside a cab's interior (tools/cab_desk_split.py), or null.
static func rest_of(model: Node3D, back: bool) -> MeshInstance3D:
	for name_: String in (["Visual_CAB_B_DESK_REST"] if back else ["Visual_CAB_A_DESK_REST", "Visual_CAB_DESK_REST"]):
		var found := model.find_child(name_, true, false) as MeshInstance3D
		if found != null: return found
	return null

func _count(took: int) -> void:
	_cost[0] += took; _cost[1] = maxi(_cost[1], took); _cost[2] += 1
	if _cost[2] < 300: return
	var painted := 0
	if desk != null:
		for screen in desk.screens: painted += screen.painted
	print("CABSTATS script: average %.3f ms a frame, worst %.3f ms, desk %s, written %d, screens drawn %d" % [_cost[0] / 1000.0 / _cost[2], _cost[1] / 1000.0,
		"none" if desk == null else desk.key + (" back" if _back else ""), 0 if desk == null else desk.written, painted])
	_cost = [0, 0, 0]
