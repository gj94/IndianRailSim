extends RefCounted
## Presentation only. Passenger journeys, physics and sound never depend on this.
const FarTrain:=preload("res://game/far_train.gd")
const CAB:=1
const PASSENGER:=2
const HEAD_OUT:=3
const WALKING:=4
const EXTERIOR_INTERIOR_RANGE:=32.0
# Only the isolated benchmark toggles this for an in-process A/B comparison.
static var benchmark_full_interiors:=false

static func interior_allowed(mode: int, own: bool, car: int, occupied: int, distance: float, blending: bool=false) -> bool:
	if benchmark_full_interiors:return true
	if own and car==occupied and mode in [CAB,PASSENGER,HEAD_OUT,WALKING]:return true
	if mode==CAB and not blending:return false
	if own and mode in [PASSENGER,WALKING] and absi(car-occupied)<=1:return true
	return distance<EXTERIOR_INTERIOR_RANGE

static func seated_allowed(mode: int, own: bool, car: int, occupied: int, distance: float, blending: bool=false) -> bool:
	if benchmark_full_interiors:return true
	if mode==CAB and not blending:return false
	return interior_allowed(mode,own,car,occupied,distance,blending)

static func detailed_shadows(mode: int,own: bool,car: int,occupied: int,distance: float) -> bool:
	if benchmark_full_interiors:return true
	if own and car==occupied and mode in [CAB,PASSENGER,HEAD_OUT,WALKING]:return true
	if own and mode==CAB:return false
	return distance<65.0

static func occupied_car(game) -> int:
	if game.walker!=null and game.walker.active and not game.walker.platform.outside:return game.walker.car
	if game.cam.mode==PASSENGER or (game.cam.mode==HEAD_OUT and game.tv.get("passenger_head_out")==true):return game.tv.passenger_coach
	return game.tv.cars.size()-1 if game.train.cab_end==2 else 0

## Godot 4.7 makes a mesh's draw records afresh, with every graphics program looked up again,
## whenever its cast_shadow is written, also with the value it has. A train has 3,000 to 4,000
## of them: all written in one frame (as every train that came into range did, in the first
## frame it was drawn) that frame took 20 to 40 ms longer (docs/train-hitches.md). So nothing
## is written that does not change, a train being built is settled coach by coach while it is
## hidden (settle()), and in play a few coaches change a frame (apply()).
static func set_shadow_detail(parts: Array,detailed: bool) -> void:
	for part in parts:
		if part.mode==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			# OFF stops casting, but makes a shadow-only mesh DRAW as ordinary
			# geometry. Hide these simplified proxies; never expose them over the
			# authored body/interior when a camera crosses the detail boundary.
			if part.node.cast_shadow!=part.mode:part.node.cast_shadow=part.mode
			part.node.visible=detailed
		else:
			var casts: int=part.mode if detailed else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if part.node.cast_shadow!=casts:part.node.cast_shadow=casts
		part.node.lod_bias=1.0 if detailed else .5

## Coaches whose shadows may change in one frame of play, over all trains; the one you are in
## and everything behind the loading screen change at once.
const CHANGES_PER_FRAME:=2
static var _changes_frame:=-1
static var _changes:=0
static func _may_change(game) -> bool:
	var wv=game.get("wv")
	if wv==null or wv.get("loading")==true:return true
	var frame:=Engine.get_process_frames()
	if frame!=_changes_frame:_changes_frame=frame;_changes=0
	_changes+=1
	return _changes<=CHANGES_PER_FRAME

## A coach just built for a train still hidden, `distance` from the camera: as apply() will want it.
static func settle(game,view,car: int,distance: float) -> void:
	var detail_factor: float=game.graphics_options.values.train_detail if game.get("graphics_options")!=null else 1.0
	FarTrain.settle(game,view,car,distance)
	if distance/detail_factor<65.0:return
	for mesh in view.interior_meshes[car]:mesh.visible=false
	view.interior_visible[car]=false
	set_shadow_detail(view.shadow_parts[car],false)
	view.shadow_proxies[car].visible=true
	view.shadow_detail[car]=false

static func apply(game,view,id: String) -> void:
	var detail_factor: float=game.graphics_options.values.train_detail if game.get("graphics_options")!=null else 1.0
	var own: bool=id==(game.own_train_id() if game.has_method("own_train_id") else game.train.id) # on foot: none (docs/on-foot.md)
	var occupied:=occupied_car(game) if own else -100
	var blending: bool=game.cam._blend<1.0
	for car in view.interior_meshes.size():
		var distance: float=view.cars[car].global_position.distance_to(game.cam.global_position)
		FarTrain.apply(game,view,car,own,distance)
		var allowed:=interior_allowed(game.cam.mode,own,car,occupied,distance/detail_factor,blending)
		if view.interior_visible[car]!=allowed:
			for mesh in view.interior_meshes[car]:mesh.visible=allowed
			view.interior_visible[car]=allowed
		var detailed:=detailed_shadows(game.cam.mode,own,car,occupied,distance/detail_factor)
		if view.shadow_detail[car]!=detailed and (car==occupied or _may_change(game)):
			set_shadow_detail(view.shadow_parts[car],detailed)
			view.shadow_proxies[car].visible=not detailed
			view.shadow_detail[car]=detailed
