extends RefCounted
## Platform traversal and stopped-train boarding; the railway continues normally.
## Any stopped train standing at the walker's platform can be boarded, not only the
## session's (docs/on-foot.md): boarding another train makes it the session's train, with
## the player its passenger (main.gd `_board_train`); stepping off unties (`_untie`).
const Surface := preload("res://game/platform_navigation.gd")
static var _doors := {}
var walk
var game
var outside := false
var surface
var position := Vector2.ZERO
var _surfaces := {}
var _entry_points := {}
var _target := {}
var _refresh := 0.0

func _init(owner) -> void:
	walk=owner;game=walk.game
	if _doors.is_empty():_doors=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/exterior_doors.json"))

func origin() -> Vector3:
	return game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO

func camera_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY,surface.point(position,origin())+Vector3.UP*walk.eye_height)

## The train view a door belongs to: the session's unless another is given.
func _view(view):
	return game.tv if view==null else view

func doors(car: int,view=null) -> Array:
	return _doors.get(_view(view).formation[car].model,{}).get("doors",[])

func dock(car: int,door: Dictionary,view=null) -> Dictionary:
	var v=_view(view)
	if not game.geographic_drive or v.train.speed>.05: return {}
	var local:=Vector2(door.point[0],door.point[1])
	var back: float=v._center(car)+v._direction(car)*local.y
	var loc: Dictionary=v.motion.locate(back)
	var outward: Vector3=v.cars[car].global_basis.x*signf(local.x)
	var side:=signi(roundi(outward.dot(game.world.graph.tangent(loc.edge,loc.s,1).cross(Vector3.UP))))
	var key: String=loc.edge+"/"+str(side)
	if not _surfaces.has(key): _surfaces[key]=Surface.new(game.world,loc.edge,side)
	var nav=_surfaces[key]
	if nav.edge.is_empty(): return {}
	var right: Vector3=game.world.graph.tangent(loc.edge,loc.s,1).cross(Vector3.UP)*nav.side
	if outward.dot(right)<.65: return {}
	var landing: Dictionary=nav.landing(loc.s)
	if landing.is_empty(): return {}
	return {surface=nav,point=landing.point,car=car,door=door,view=v}

func entry_point(car: int,door: Dictionary,view=null) -> Dictionary:
	var v=_view(view)
	var key: String=v.formation[car].model+str(door.point)
	if not _entry_points.has(key):
		var nav=walk.navigation(car,v)
		var p:=Vector2(door.point[0]*.6,door.point[1])
		_entry_points[key]=nav.nearest(p,false,1.7,40)
	return _entry_points[key]

func inside_target() -> Dictionary:
	var forward:=Basis(Vector3.UP,game.cam._look.x)*Vector3.FORWARD
	for door in doors(walk.car):
		var local:=Vector2(door.point[0],door.point[1])
		var delta: Vector2=local-walk.position
		if delta.length()>1.9 or Vector2(forward.x,forward.z).dot(delta.normalized())<.35: continue
		if game.train.speed>.05: return {kind="platform_blocked",label="Wait for the train to stop before leaving"}
		var berth:=dock(walk.car,door)
		if berth.is_empty(): return {kind="platform_blocked",label="No platform beside this doorway"}
		berth.kind="alight";berth.label="Step onto platform"
		return berth
	return {}

## Trains that could be boarded from where the walker stands: drawn, on the railway and
## stopped, the session's first.
func _standing_views() -> Array:
	var result:=[]
	if game.tv!=null and game.tv.get("formation")!=null and game.train!=null and game.train.lifecycle=="active" and game.train.speed<=.05:result.append(game.tv)
	for id in game.train_views:
		var view=game.train_views[id]
		if view==game.tv or not game.world.trains.has(id):continue
		var t: Train=game.world.trains[id]
		if t.lifecycle=="active" and t.speed<=.05 and view.get("formation")!=null and not view.cars.is_empty():result.append(view)
	return result

## What a door says it is: the coach, and which train when it is not the player's own.
func _door_label(view,car: int) -> String:
	var name: String=preload("res://game/coach_directory.gd").name(view.formation[car].model,car)
	if view==game.tv and game.get("player_tied")!=false:return "Board "+name
	var t: Train=view.train
	if t.service_complete:return "Board %s · %s, terminated here" % [name,t.id]
	return "Board %s · %s to %s" % [name,t.id,str(t.journey.get("destination",t.destination))]

func boarding_target() -> Dictionary:
	var here: Vector3=surface.point(position,origin())
	var forward:=Basis(Vector3.UP,game.cam._look.x)*Vector3.FORWARD
	if game.station_boards!=null:
		var screen: Dictionary=game.station_boards.target(game.get_viewport().get_camera_3d().global_transform)
		if not screen.is_empty():return screen
	for view in _standing_views():
		for car in view.cars.size():
			if view.cars[car].global_position.distance_squared_to(here)>400: continue
			for door in doors(car,view):
				var berth:=dock(car,door,view)
				if berth.is_empty() or berth.surface.edge!=surface.edge: continue
				var local:=Vector3(door.point[0],1.3,door.point[1])
				var delta: Vector3=view.cars[car].to_global(local)-here
				delta.y=0
				if delta.length()>2.1 or forward.dot(delta.normalized())<.3: continue
				var entry:=entry_point(car,door,view)
				if entry.is_empty(): continue
				return {kind="board",car=car,door=door,entry=entry.point,view=view,label=_door_label(view,car)}
	return {}

## The nearest door, on this platform face, of any train standing here, or {}:
## {view, car, door, point (on this surface), distance}.
func nearest_door(reach: float=450.0) -> Dictionary:
	if surface==null or str(surface.edge).is_empty():return {}
	var here: Vector3=surface.point(position,origin())
	var best:={}
	for view in _standing_views():
		for car in view.cars.size():
			if view.cars[car].global_position.distance_to(here)>reach: continue
			for door in doors(car,view):
				var berth:=dock(car,door,view)
				if berth.is_empty() or berth.surface.edge!=surface.edge or not is_equal_approx(float(berth.surface.side),float(surface.side)): continue
				if not surface.allowed(berth.point) or entry_point(car,door,view).is_empty(): continue
				var d: float=position.distance_to(berth.point)
				if best.is_empty() or d<best.distance:best={view=view,car=car,door=door,point=berth.point,distance=d}
	return best

## The walker steps to a door found by `nearest_door`, facing it.
func step_to(found: Dictionary) -> void:
	position=found.point
	var here: Vector3=surface.point(position,origin())
	var target: Vector3=found.view.cars[found.car].to_global(Vector3(found.door.point[0],1.3,found.door.point[1]))
	var to:=target-here
	to.y=0
	if to.length()>.01:game.cam._look=Vector2(atan2(-to.x,-to.z),0)
	game.cam._blend=1
	walk._fade_time=.22
	walk.neutralize()
	_refresh=0

func alight(berth: Dictionary) -> bool:
	# Revalidate at the moment of use, including speed and platform extent.
	var fresh:=dock(walk.car,berth.door)
	if fresh.is_empty(): return false
	var forward: Vector3=-game.cam._target().basis.z
	surface=fresh.surface;position=fresh.point
	outside=true
	game.cam.set_meta("on_platform",true)
	game.cam._look=Vector2(atan2(-forward.x,-forward.z),0)
	game.tv.walk_car=-1
	game.tv.cab_on=false
	game.tv.passenger_on=false
	game.tv._apply_glass()
	game.tv._interior_light.visible=false
	game.audio.set_interior(false)
	game.audio.reset_positions()
	game.cam._blend=1
	walk._fade_time=.22
	walk.neutralize()
	_refresh=0
	# On foot again: the train leaves without you (docs/on-foot.md).
	if game.has_method("_untie"):game._untie()
	return true

func board(berth: Dictionary) -> bool:
	var view=berth.get("view",game.tv)
	if view.train.speed>.05: return false
	var fresh:=dock(berth.car,berth.door,view)
	if fresh.is_empty() or fresh.surface.edge!=surface.edge or position.distance_to(fresh.point)>2.4: return false
	var found:=entry_point(berth.car,berth.door,view)
	if found.is_empty(): return false
	var forward: Vector3=-game.cam._target().basis.z
	# Aboard: this train becomes the session's, the player its passenger.
	if game.has_method("_board_train"):game._board_train(view.train.id)
	walk._train_id=game.train.id
	if walk._passage_train!=game.train.id:walk.passage.clear();walk._passage_train=game.train.id
	outside=false;game.cam.set_meta("on_platform",false)
	walk.car=berth.car;walk.nav=walk.navigation(walk.car);walk.position=found.point
	walk.crouched=false
	game.tv.passenger_coach=walk.car
	game.tv.walk_car=walk.car
	game.tv._apply_glass()
	forward=game.tv.cars[walk.car].global_basis.inverse()*forward
	game.cam._look=Vector2(atan2(-forward.x,-forward.z),0)
	game.tv._interior_light.visible=true
	game.audio.set_interior(true)
	game.audio.reset_positions()
	walk._refresh_exits()
	walk._fade_time=.22
	walk.neutralize()
	return true

func update(delta: float) -> void:
	var pad: Vector2=game.controller.walk_input() if game.controller!=null else Vector2.ZERO
	var keys: Vector2=walk._keyboard_move()
	if game.station_boards!=null and game.station_boards.panel_open():
		pad=Vector2.ZERO;keys=Vector2.ZERO;walk.armed=false
	if not walk.armed:
		if pad==Vector2.ZERO and keys==Vector2.ZERO:walk.armed=true
	else:
		var input: Vector2=(keys+pad).limit_length()
		var direction:=Basis(Vector3.UP,game.cam._look.x)*Vector3(input.x,0,input.y)
		var tangent: Vector3=game.world.graph.tangent(surface.edge,position.x,1)
		var right: Vector3=tangent.cross(Vector3.UP)*surface.side
		var speed:=.65 if walk.crouched else (2.8 if Input.is_physical_key_pressed(KEY_SHIFT) or (game.controller!=null and game.controller.walk_running()) else 1.4)
		position=surface.move(position,Vector2(direction.dot(tangent),direction.dot(right))*speed*minf(delta,.1))
	walk.eye_height=move_toward(walk.eye_height,.94 if walk.crouched else 1.58,delta*3.6)
	walk._fade_time=maxf(0,walk._fade_time-delta)
	walk._fade.color.a=clampf(walk._fade_time/.22,0,1)
	_refresh-=delta
	if _refresh<=0:_target=boarding_target();_refresh=.1
	walk.target=_target
	var pad_on: bool=game.hud.controller_active
	var control: String="A" if pad_on else "Left click"
	if not _target.is_empty():walk._prompt.text=control+" · "+_target.label
	elif game.get("player_tied")==false:
		walk._prompt.text="On foot · walk to a door of a train standing here to board it · "+("hold View" if pad_on else "F12")+" departure boards"
	else:
		walk._prompt.text="Walk along the platform to another doorway · "+("hold D-pad left/right" if pad_on else "4")+" returns to the pilot"
