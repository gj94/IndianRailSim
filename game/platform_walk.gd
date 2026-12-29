extends RefCounted
## Platform traversal and stopped-train boarding; the railway continues normally.
## Any stopped train standing at the walker's platform can be boarded, not only the
## session's (docs/on-foot.md): boarding another train makes it the session's train, with
## the player its passenger (main.gd `_board_train`); stepping off unties (`_untie`).
##
## At a station whose surface is worked out (station_walk.gd, on a thread of its own, from the
## moment the player is on foot there) the walker is on that: islands from edge to edge, ramps,
## the footbridge, the way to the station's front. `spot` is then where they stand; `surface`
## and `position` stay the nearest place on a platform's face, which is what the rest of the
## game reads and a saved game can say (docs/walking.md). Whoever sets those two (a train left,
## a game loaded, a door offered) moves the walker there.
const Surface := preload("res://game/platform_navigation.gd")
const Walk := preload("res://game/station_walk.gd")
const Steps := preload("res://game/station_walk_steps.gd")
const Threads := preload("res://game/own_thread.gd")
const STAIR_UP := .68        # of the pace on the level
const STAIR_DOWN := .8
const SETTLE := 12.0         # how fast the eyes follow the floor's height, a second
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
var net                      # the station's surface once it is there, else null
var spot := Vector3.INF      # the feet, in the net's frame; INF while the net is not in use
var ground := {}             # what is underfoot (station_walk.gd under())
var steps := Steps.new()
var _eye_floor := 0.0
var _job := 0
var _job_code := ""
var _made := {}              # code -> net, the last few
var _seen_surface
var _seen_position := Vector2.INF
var _tell := 0.0
var _look := 0.0

func _init(owner) -> void:
	walk=owner;game=walk.game
	_back_prompt.call_deferred()
	if _doors.is_empty():_doors=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/exterior_doors.json"))

func _back_prompt() -> void:
	if is_instance_valid(walk):preload("res://game/prompt_backing.gd").put(walk._prompt)

func origin() -> Vector3:
	return game.wv.coordinate_origin if game.geographic_drive else Vector3.ZERO

func camera_transform() -> Transform3D:
	if on_net():return Transform3D(Basis.IDENTITY,net.origin-origin()+Vector3(spot.x,_eye_floor+walk.eye_height,spot.z))
	return Transform3D(Basis.IDENTITY,surface.point(position,origin())+Vector3.UP*walk.eye_height)

## Whether the walker is on the station's worked-out surface, and nobody has put them elsewhere.
func on_net() -> bool:
	return net!=null and spot.is_finite() and surface==_seen_surface and position==_seen_position

## The feet, in the picture's coordinates.
func here() -> Vector3:
	return net.origin-origin()+spot if on_net() else surface.point(position,origin())

## Which part of the station: "platform", "ramp", "stair", "bridge", "crossing", "front" or "path".
func part() -> String:
	return String(ground.get("kind","platform")) if on_net() else "platform"

## The surface of the station the walker is at: asked for, waited for without waiting, taken.
func _keep_net() -> void:
	if not game.geographic_drive or surface==null or str(surface.edge).is_empty() or game.wv==null or not game.wv.has_method("_worker_data") or game.wv.geo==null:return
	if _job!=0:
		if not Threads.is_task_completed(_job):return
		Threads.wait_for_task_completion(_job);_job=0
	if net==null or net.code!=surface.code:
		spot=Vector3.INF
		net=_made.get(surface.code)
		if net==null:
			for station in game.world.stations:
				if String(station.get("code",""))!=surface.code:continue
				preload("res://game/station_calls.gd").know(game.world)
				_job_code=surface.code
				_job=Threads.add_task(_make.bind(game.world,station,game.wv._worker_data(),_made),false,"Station surface")
			return
	if surface!=_seen_surface or position!=_seen_position:_seat()

static func _make(world,station: Dictionary,geo,into: Dictionary) -> void:
	Steps.read()
	var made=Walk.build(world,station,geo)
	(func():
		if into.size()>3:into.clear()
		into[String(station.code)]=made).call_deferred()

## Onto the net where `surface` and `position` say.
func _seat() -> void:
	_seen_surface=surface;_seen_position=position
	spot=net.from_face(surface,position)
	if spot.is_finite():_eye_floor=spot.y;ground=net.under(spot);_tell=0.0

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE and _job!=0:Threads.wait_for_task_completion(_job)

## One frame on the net: `by` metres in the plan. `surface` and `position` follow.
func _go(by: Vector2,delta: float,running: bool) -> void:
	var before:=spot
	if by!=Vector2.ZERO:
		if ground.get("kind","")=="stair":
			# Up is slower than down; across it, as on the level.
			var f: Vector3=net.stair_line.f
			var down:=by.normalized().dot(Vector2(f.x,f.z))
			by*=lerpf(1.0,STAIR_DOWN if down>0 else STAIR_UP,absf(down))
		spot=net.move(spot,by)
	if not net.links.is_empty():
		_look-=delta
		if _look<=0:
			_look=.25
			if net.by_crossing(spot,40.0):net.look_out(preload("res://game/level_crossing_view.gd").trains_of(game.world))
			else:net.dues.clear()
		# Nobody is run over: they step off the track as the train comes.
		var off: Vector3=net.off_track(spot)
		if off!=Vector3.ZERO:
			for i in ceili(2.6*minf(delta,.1)/.08):spot=_stepped(spot,off*minf(.08,2.6*minf(delta,.1)))
	if spot!=before or ground.is_empty():ground=net.under(spot)
	_eye_floor=lerpf(_eye_floor,spot.y,1.0-exp(-SETTLE*delta))
	_eye_floor=clampf(_eye_floor,spot.y-.3,spot.y+.3)
	steps.walked(walk,Vector2(spot.x-before.x,spot.z-before.z).length(),ground.get("sound","platform"),ground.get("kind","")=="stair",running)
	_tell-=delta
	if ground.get("nav")!=null and ground.nav.allowed(ground.place):
		if ground.nav.edge!=surface.edge or not is_equal_approx(ground.nav.side,surface.side):surface=ground.nav
		position=ground.place
	elif spot!=before and _tell<=0:
		_tell=.4
		var near: Dictionary=net.nearest_face(spot)
		if not near.is_empty():surface=near.nav;position=near.place
	_seen_surface=surface;_seen_position=position

func _stepped(from: Vector3,by: Vector3) -> Vector3:
	var to: Vector3=net.stand(from.x+by.x,from.z+by.z,from.y,false)
	return to if to.is_finite() else from

## What the foot crossing says to somebody at it, or "".
func _crossing_text() -> String:
	if net.dues.is_empty() or not net.by_crossing(spot,9.0):return ""
	var due: float=net.dues.min()
	if due<=0:return "A train is on the foot crossing · wait until it has gone"
	if due<net.Crossing.HOLD:return "Train coming · keep off the track"
	if due<net.Crossing.WARN:return "A train is near · look both ways"
	return "Foot crossing · look both ways"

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

## A face the walker can step to a door from: their own, and across an island its other one.
func _reaches(other) -> bool:
	if other.edge==surface.edge:return is_equal_approx(float(other.side),float(surface.side)) or not on_net()
	return on_net() and net.navs.any(func(nav):return nav.edge==other.edge and is_equal_approx(nav.side,other.side)) and _same_island(other)

func _same_island(other) -> bool:
	var station: Dictionary=net.station
	return preload("res://game/station_platform_bands.gd").face(station,surface.edge,surface.side).get("partner","")==other.edge

func boarding_target() -> Dictionary:
	var here:=here()
	if on_net() and part() not in ["platform","ramp"]:return {}
	var forward:=Basis(Vector3.UP,game.cam._look.x)*Vector3.FORWARD
	if game.station_boards!=null:
		var screen: Dictionary=game.station_boards.target(game.get_viewport().get_camera_3d().global_transform)
		if not screen.is_empty():return screen
	for view in _standing_views():
		for car in view.cars.size():
			if view.cars[car].global_position.distance_squared_to(here)>400: continue
			for door in doors(car,view):
				var berth:=dock(car,door,view)
				if berth.is_empty() or not _reaches(berth.surface): continue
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
	var here:=here()
	var best:={}
	for view in _standing_views():
		for car in view.cars.size():
			if view.cars[car].global_position.distance_to(here)>reach: continue
			for door in doors(car,view):
				var berth:=dock(car,door,view)
				if berth.is_empty() or not _reaches(berth.surface): continue
				if not berth.surface.allowed(berth.point) or entry_point(car,door,view).is_empty(): continue
				var there: Vector3=berth.surface.point(berth.point,origin())
				var d:=Vector2(there.x-here.x,there.z-here.z).length()
				if best.is_empty() or d<best.distance:best={view=view,car=car,door=door,point=berth.point,distance=d,surface=berth.surface}
	return best

## The walker steps to a door found by `nearest_door`, facing it.
func step_to(found: Dictionary) -> void:
	surface=found.get("surface",surface);position=found.point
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
	if fresh.is_empty() or not _reaches(fresh.surface): return false
	var apart: Vector3=fresh.surface.point(fresh.point,origin())-here()
	if Vector2(apart.x,apart.z).length()>2.4 or absf(apart.y)>.6: return false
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
	_keep_net()
	if walk._prompt.get_child_count()==0:_back_prompt()
	var pad: Vector2=game.controller.walk_input() if game.controller!=null else Vector2.ZERO
	var keys: Vector2=walk._keyboard_move()
	if game.station_boards!=null and game.station_boards.panel_open():
		pad=Vector2.ZERO;keys=Vector2.ZERO;walk.armed=false
	if not walk.armed:
		if pad==Vector2.ZERO and keys==Vector2.ZERO:walk.armed=true
	else:
		var input: Vector2=(keys+pad).limit_length()
		var direction:=Basis(Vector3.UP,game.cam._look.x)*Vector3(input.x,0,input.y)
		var running: bool=not walk.crouched and (Input.is_physical_key_pressed(KEY_SHIFT) or (game.controller!=null and game.controller.walk_running()))
		var speed:=.65 if walk.crouched else (2.8 if running else 1.4)
		if on_net():_go(Vector2(direction.x,direction.z)*speed*minf(delta,.1),delta,running)
		else:
			var tangent: Vector3=game.world.graph.tangent(surface.edge,position.x,1)
			var right: Vector3=tangent.cross(Vector3.UP)*surface.side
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
	elif on_net() and not _crossing_text().is_empty():walk._prompt.text=_crossing_text()
	elif game.get("player_tied")==false:
		walk._prompt.text="On foot · walk to a door of a train standing here to board it · "+("hold View" if pad_on else "F12")+" departure boards"
	else:
		walk._prompt.text="Walk along the platform to another doorway · "+("hold D-pad left/right" if pad_on else "4")+" returns to the pilot"
