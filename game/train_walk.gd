extends Node
## On-foot state lives in carriage coordinates; interpolated train poses carry it.
const Navigation := preload("res://game/interior_navigation.gd")
const Gangway := preload("res://game/gangway_connection.gd")
const Doors := preload("res://game/passage_doors.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
static var _profiles: Dictionary = {}
static var _navigation := {}
var game
var active := false
var platform
var car := 0
var position := Vector2.ZERO
var crouched := false
var eye_height := 1.58
var armed := false
var nav
var exits := []
var target := {}
var _train_id := ""
var _overlay: CanvasLayer
var _prompt: Label
var _reticle: Label
var _fade: ColorRect
var _fade_time := 0.0
var _lamp: SpotLight3D
var lamp_enabled := false
var bridge := {}
var walked_metres := 0.0
var passage := {}          # Vector2i(car, door) -> {target, amount}; VB saloon doors
var _passage_train := ""

func _ready() -> void:
	if _profiles.is_empty():
		_profiles=JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/walkways.json"))
	platform=preload("res://game/platform_walk.gd").new(self)
	_overlay=CanvasLayer.new()
	_overlay.layer=6
	add_child(_overlay)
	_reticle=Label.new()
	_reticle.text="·"
	_reticle.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_reticle.add_theme_font_size_override("font_size",26)
	_reticle.add_theme_constant_override("outline_size",4)
	_reticle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_reticle.offset_left=-12;_reticle.offset_right=12
	_reticle.offset_top=-18;_reticle.offset_bottom=18
	_reticle.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_reticle)
	_prompt=Label.new()
	_prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_prompt.offset_left=20;_prompt.offset_right=-20
	_prompt.offset_top=-110;_prompt.offset_bottom=-44
	_prompt.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_prompt.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_prompt.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_prompt.add_theme_font_size_override("font_size",18)
	_prompt.add_theme_constant_override("outline_size",6)
	_prompt.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_prompt)
	_fade=ColorRect.new()
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.color=Color(0,0,0,0)
	_fade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_fade)
	_overlay.hide()
	_lamp=SpotLight3D.new()
	_lamp.light_energy=1.6
	_lamp.spot_range=12.0
	_lamp.spot_angle=36.0
	_lamp.light_volumetric_fog_energy=0.0  # a torch at the eye must not fog the view
	_lamp.shadow_enabled=false
	_lamp.position=Vector3(.12,-.10,-.06)
	_lamp.visible=false
	game.cam.add_child(_lamp)

func toggle_lamp() -> void:
	if active:
		lamp_enabled=not lamp_enabled
		_lamp.visible=lamp_enabled

func navigation(index: int,view=null):
	var formation: Array=(game.tv if view==null else view).formation
	var model: String=formation[index].model
	var ends:=Gangway.connected_ends(formation,index)
	var key:=model+str(ends)
	if not _navigation.has(key):_navigation[key]=Gangway.navigation(model,ends,_profiles[model])
	return _navigation[key]

func neutralize() -> void:
	armed=false
	game._drive_keys_armed=false

func _keyboard_move() -> Vector2:
	return Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W))).limit_length()

func toggle_seat() -> void:
	if active:
		sit()
	else:
		stand()

func stand() -> bool:
	# Not on a train (docs/on-foot.md): standing up would put you in the anchor train.
	if game.get("player_tied")==false:
		game.on_foot.refuse("seat");return false
	if game.train.lifecycle!="active":return false
	if game.paused or not game.hud.modal.is_empty() or game.dispatcher._root.visible: return false
	if game._passenger_head_out():game._enter_passenger()
	if game.cam.mode not in [1,2,3]: game._pilot_camera()
	car=game.tv.passenger_coach if game.cam.mode==2 else (game.tv.cars.size()-1 if game.train.cab_end==2 else 0)
	nav=navigation(car)
	var eye: Vector3=game.tv.cars[car].to_local(game.cam._target().origin)
	var found: Dictionary=nav.nearest(Vector2(eye.x,eye.z),false,2.5,40)
	if found.is_empty():
		game.hud.toast("No standing clearance here. Choose another seat or aisle position.")
		return false
	var facing: Vector3=game.tv.cars[car].global_basis.inverse()*(-game.cam._target().basis.z)
	position=found.point
	crouched=false
	eye_height=clampf(eye.y-nav.floor_height(position),1.0,1.58)
	_train_id=game.train.id
	if _passage_train!=_train_id:passage.clear();_passage_train=_train_id
	for key in passage:_apply_door(key)
	active=true
	bridge.clear()
	game.train.automatic=true
	game.tv.passenger_seat=false
	game._passenger_seating_changed()
	_lamp.visible=lamp_enabled
	game.cam.set_mode(4)
	game.cam._blend=1
	game.cam._look=Vector2(atan2(-facing.x,-facing.z),asin(clampf(facing.normalized().y,-1,1)))
	game.tv.walk_car=car
	game.tv.walk_eye=Vector3(position.x,nav.floor_height(position)+eye_height,position.y)
	game.tv._apply_glass()
	game.audio.set_interior(true)
	game.wv.set_labels_visible(false)
	game.dispatcher.set_open(false)
	neutralize()
	if game.controller!=null: game.controller.neutralize()
	_refresh_exits()
	if game.tv.formation[car].model in Stock.LOCOMOTIVES:
		game.hud.toast("D-pad down selects a passenger coach, even while moving; LS moves inside, RS looks. At a stop, the cab side door leads to the platform.")
	return true

func stop() -> void:
	if not active: return
	active=false
	for key in passage:passage[key].amount=passage[key].target;_apply_door(key)
	bridge.clear()
	platform.outside=false
	game.cam.set_meta("on_platform",false)
	_lamp.visible=false
	target={}
	game.tv.walk_car=-1
	game.tv._apply_glass()
	_overlay.hide()
	neutralize()

func camera_transform() -> Transform3D:
	if not active: return game.tv.cab_transform()
	if platform.outside: return platform.camera_transform()
	if not bridge.is_empty():
		var frame:=_bridge_frame()
		frame.origin+=frame.basis.y*eye_height
		return frame
	var t: Transform3D=game.tv.cars[car].global_transform
	return Transform3D(t.basis,t*Vector3(position.x,nav.floor_height(position)+eye_height,position.y))

func passenger_interior() -> bool:
	if not active or platform.outside or game.tv.specs[car].passengers.is_empty(): return false
	# DTC contains both a driving compartment and passenger accommodation.
	return game.tv.formation[car].model!="vb_dtc" or position.y>=-6.0

func audio_position() -> Vector2:
	if not bridge.is_empty():
		var a: float=game.tv._center(bridge.a)+game.tv._direction(bridge.a)*bridge.from.z
		var b: float=game.tv._center(bridge.b)+game.tv._direction(bridge.b)*bridge.to.z
		return Vector2(lerpf(a,b,bridge.u),lerpf(bridge.from.y,bridge.to.y,bridge.u)+eye_height-.5)
	return Vector2(game.tv._center(car)+game.tv._direction(car)*position.y,
		maxf(.8,nav.floor_height(position)+eye_height-.5))

func toggle_crouch() -> void:
	if not active: return
	if crouched and not platform.outside and not nav.allowed(position,false):
		game.hud.toast("Not enough headroom to stand here.")
		return
	crouched=not crouched

func update(delta: float) -> void:
	if not active: return
	if game.train.id!=_train_id or game.cam.mode!=4:
		stop()
		return
	var blocked: bool=game.paused or not game.hud.modal.is_empty() or game.dispatcher._root.visible or (game.geographic_drive and game.wv.loading)
	_overlay.visible=not blocked and not game.hud.clean_view
	if blocked:
		neutralize()
		return
	if platform.outside:
		platform.update(delta)
		return
	var pad: Vector2=game.controller.walk_input() if game.controller!=null else Vector2.ZERO
	var keys:=_keyboard_move()
	if not armed:
		if keys==Vector2.ZERO and pad==Vector2.ZERO: armed=true
	else:
		var input: Vector2=(keys+pad).limit_length()
		var running: bool=Input.is_physical_key_pressed(KEY_SHIFT) or (game.controller!=null and game.controller.walk_running())
		var speed: float=.65 if crouched else (2.35 if running else 1.25)
		var direction:=Basis(Vector3.UP,game.cam._look.x)*Vector3(input.x,0,input.y)
		move_inside(Vector2(direction.x,direction.z)*speed*minf(delta,.1))
	_animate_doors(delta)
	eye_height=move_toward(eye_height,.94 if crouched else 1.58,delta*3.6)
	game.tv.walk_car=car
	game.tv.walk_eye=Vector3(position.x,nav.floor_height(position)+eye_height,position.y)
	if not bridge.is_empty():game.tv.walk_eye=game.tv.cars[car].to_local(camera_transform().origin)
	game.tv.update_interior_lighting()
	game.audio.interior_listener=audio_position()
	_fade_time=maxf(0,_fade_time-delta)
	_fade.color.a=clampf(_fade_time/.22,0,1)
	target=_interaction()
	var control: String="Y" if game.hud.controller_active else "E"
	var interact: String="A" if game.hud.controller_active else "Left click"
	var fallback: String="The locomotive has no coach gangway · use a cab side door at a platform" if game.tv.formation[car].model in Stock.LOCOMOTIVES else "Look toward a seat or an interior doorway"
	var action: String=target.get("label",fallback)
	if target.get("kind","")=="driver": action=control+" · "+action
	elif target.get("kind","")=="seat":action=("A" if game.hud.controller_active else "E")+" · "+action
	elif target.get("kind","") in ["alight","board","door","gangway","passage_door"]: action=interact+" · "+action
	_prompt.text=action

func _refresh_exits() -> void:
	exits=nav.room_exits(position)

func _bridge_frame() -> Transform3D:
	return Gangway.frame(game.tv.cars[bridge.a].global_transform,bridge.from,bridge.exit,
		game.tv.cars[bridge.b].global_transform,bridge.to,bridge.entry,bridge.u,bridge.lateral)

func move_inside(displacement: Vector2) -> void:
	var before:=camera_transform().origin
	_move_inside(displacement)
	walked_metres+=before.distance_to(camera_transform().origin)

func _move_inside(displacement: Vector2) -> void:
	# Small swept steps preserve furniture collision and avoid skipping a short
	# bridge on a slow frame. No fade, input reset, camera snap or sound reset.
	var steps:=maxi(1,ceili(displacement.length()/.02))
	var increment:=displacement/float(steps)
	for i in steps:
		if not bridge.is_empty():
			var length: float=(game.tv.cars[bridge.a].global_transform*bridge.from).distance_to(game.tv.cars[bridge.b].global_transform*bridge.to)
			bridge.lateral=clampf(bridge.lateral+increment.x,-.30,.30)
			bridge.u+=increment.y/maxf(.05,length)
			if bridge.u<0 or bridge.u>1:
				var onward: bool=bridge.u>1
				var old_frame:=_bridge_frame()
				var next: int=bridge.b if onward else bridge.a
				var end: Vector3=bridge.to if onward else bridge.from
				var side: int=-bridge.entry if onward else bridge.exit
				var over: float=(bridge.u-1 if onward else bridge.u)*length
				var local:=Vector2(bridge.lateral*side,end.z+over*side)
				var next_nav=navigation(next)
				if not next_nav.allowed(local,crouched):
					bridge.u=clampf(bridge.u,0,1);continue
				game.cam._look=Gangway.look_in_frame(old_frame.basis,game.tv.cars[next].global_basis,game.cam._look)
				increment=Vector2(increment.x*side,increment.y*side)
				car=next;nav=next_nav;position=local;bridge.clear()
				game.tv.passenger_coach=car;game.tv.walk_car=car;game.tv._apply_glass()
				_refresh_exits()
			continue
		var point:=position+increment
		var model: String=game.tv.formation[car].model
		var join: float=Gangway.load_profiles()[model].gangway_join
		var end:=signi(point.y)
		var next:=Gangway.neighbour(game.tv.formation,car,end)
		if next>=0 and absf(position.x)<=.30 and absf(point.x)<=.30 and absf(position.y)<=join and absf(point.y)>join:
			var other_end:=Gangway.end_for(game.tv.formation,next,car)
			var from:=Gangway.local_end(model,end)
			var to:=Gangway.local_end(game.tv.formation[next].model,other_end)
			var span: float=(game.tv.cars[car].global_transform*from).distance_to(game.tv.cars[next].global_transform*to)
			if span<.02 or span>3.0:continue
			bridge={a=car,b=next,exit=end,entry=other_end,from=Gangway.local_end(model,end),to=Gangway.local_end(game.tv.formation[next].model,other_end),u=0.0,lateral=position.x*end}
			var frame:=_bridge_frame()
			game.cam._look=Gangway.look_in_frame(game.tv.cars[car].global_basis,frame.basis,game.cam._look)
			var length: float=(game.tv.cars[car].global_transform*bridge.from).distance_to(game.tv.cars[next].global_transform*bridge.to)
			bridge.u=(absf(point.y)-join)/maxf(.05,length)
			bridge.lateral=point.x*end
			position=Vector2(position.x,end*join)
			increment*=end
		else:position=_door_move(position,increment)

func _seat_target(require_facing: bool=true) -> Dictionary:
	var best:=1.65
	var found:={}
	var forward:=Basis(Vector3.UP,game.cam._look.x)*Vector3.FORWARD
	var seats: Array=game.tv.specs[car].passengers
	for i in seats.size():
		if not game.train.passengers.is_empty() and game.train.passengers.cars[car].seats[i]>=0:continue
		var s: Array=seats[i].position
		var delta:=Vector2(s[0],s[2])-position
		if require_facing and delta.length()>.3 and Vector2(forward.x,forward.z).dot(delta.normalized())<.25: continue
		if delta.length()<best:
			best=delta.length();found={kind="seat",seat=i,label="Sit in passenger seat %d" % (i+1)}
	var leading: int=game.tv.cars.size()-1 if game.train.cab_end==2 else 0
	if car==leading:
		var cab: Vector3=game.tv.cars[car].to_local(game.tv.cab_transform().origin)
		var d:=Vector2(cab.x,cab.z)-position
		if d.length()<1.5 and (not require_facing or d.length()<.3 or Vector2(forward.x,forward.z).dot(d.normalized())>.25):
			found={kind="driver",label="Return to driver's seat"}
	return found

func _interaction() -> Dictionary:
	if platform.outside: return platform.boarding_target()
	if not bridge.is_empty():return {kind="notice",label="Walk through gangway"}
	var passage_door:=_passage_target()
	if not passage_door.is_empty():return passage_door
	var door: Dictionary=platform.inside_target()
	# A nearby closed/unsupported exterior exit must not mask an aligned interior
	# doorway or gangway. Keep usable platform exits available as before.
	if not door.is_empty() and door.get("kind","")!="platform_blocked":return door
	var forward:=Basis(Vector3.UP,game.cam._look.x)*Vector3.FORWARD
	for entry in exits:
		var facing: Vector2=(entry.bridge.point-entry.point).normalized() if not entry.bridge.is_empty() else Vector2(0,entry.direction)
		if position.distance_to(entry.point)>1.05 or Vector2(forward.x,forward.z).dot(facing)<.45: continue
		if not entry.bridge.is_empty():
			return {kind="door",point=entry.bridge.point,label="Pass through interior doorway"}
		var reverse: int=-1 if game.tv.formation[car].reverse else 1
		var next: int=car+entry.direction*reverse
		if next<0 or next>=game.tv.cars.size(): continue
		if game.tv.formation[car].model in Stock.LOCOMOTIVES or game.tv.formation[next].model in Stock.LOCOMOTIVES:
			return {kind="notice",label="No physical gangway · use Go to passenger coach, or the platform at a stop"}
		# Do not label a short furniture alcove as the end of the carriage.
		if absf(entry.point.y)<float(game.tv.specs[car].pitch)*.5-3.0: continue
		if Gangway.neighbour(game.tv.formation,car,entry.direction)>=0:
			return {kind="notice",label="Walk through gangway to "+preload("res://game/coach_directory.gd").name(game.tv.formation[next].model,next)}
	return door if not door.is_empty() else _seat_target()

func interact() -> void:
	if not active: return
	target=_interaction()
	match target.get("kind",""):
		"alight": platform.alight(target)
		"board": platform.board(target)
		"station_board": game.station_boards.open_panel(target.code,target.page,target.get("here",{}))
		"seat","driver": sit(target)
		"passage_door": toggle_door(target.car,target.door)
		"door":
			var found: Dictionary=nav.nearest(target.point,crouched,.3)
			if found.is_empty(): return
			position=found.point
			if "interior_sound" in game and game.interior_sound!=null:game.interior_sound.play("door",.45)
			_refresh_exits()
			_fade_time=.22

func sit(selected: Dictionary = {}) -> bool:
	if platform.outside:
		if game.get("player_tied")==false:game.on_foot.refuse("seat")
		else:game.hud.toast("Board a carriage before choosing a seat.")
		return false
	var seat: Dictionary=selected if not selected.is_empty() else _seat_target()
	if seat.is_empty(): seat=_seat_target(false)
	if seat.is_empty():
		game.hud.toast("Move closer to a seat to sit down.")
		return false
	stop()
	if seat.kind=="driver":
		game._pilot_camera()
	else:
		game.tv.passenger_coach=car
		game.tv.passenger_seat=true
		game.tv.passenger_seat_index=seat.seat
		game._enter_passenger()
	game.cam._blend=1
	if game.controller!=null: game.controller.neutralize()
	return true

## --- VB saloon sliding doors -------------------------------------------------

func door_amount(c: int, index: int) -> float:
	return passage.get(Vector2i(c,index),{}).get("amount",0.0)

func door_open(c: int, index: int) -> bool:
	return passage.get(Vector2i(c,index),{}).get("target",0.0)>.5

func toggle_door(c: int, index: int) -> bool:
	var list:=Doors.doors(game.tv.formation[c].model)
	if index<0 or index>=list.size():return false
	var key:=Vector2i(c,index)
	var state: Dictionary=passage.get(key,{target=0.0,amount=0.0})
	if state.target>.5 and c==car and Doors.occupied(list[index],position):
		game.hud.toast("Stand clear of the doorway to close it.")
		return false
	state.target=0.0 if state.target>.5 else 1.0
	passage[key]=state
	if "interior_sound" in game and game.interior_sound!=null:game.interior_sound.play("door",.4)
	return true

func _apply_door(key: Vector2i) -> void:
	if key.x<game.tv.passenger_portals.size():
		game.tv.passenger_portals[key.x].set_passage_door(key.y,passage[key].amount)

func _animate_doors(delta: float) -> void:
	for key in passage:
		var state: Dictionary=passage[key]
		if is_equal_approx(state.amount,state.target):continue
		state.amount=move_toward(state.amount,state.target,delta/(Doors.OPEN_TIME if state.target>state.amount else Doors.CLOSE_TIME))
		_apply_door(key)

func _door_move(from: Vector2, increment: Vector2) -> Vector2:
	var list:=Doors.doors(game.tv.formation[car].model)
	var to: Vector2=nav.move(from,increment,crouched)
	if list.is_empty():return to
	for i in list.size():
		if Doors.blocks(list[i],door_amount(car,i),from,to):
			# Slide along the closed leaf instead of stopping dead.
			var along: Vector2=nav.move(from,Vector2(increment.x,0),crouched)
			for j in list.size():
				if Doors.blocks(list[j],door_amount(car,j),from,along):return from
			return along
	return to

func _passage_target() -> Dictionary:
	var list:=Doors.doors(game.tv.formation[car].model)
	if list.is_empty():return {}
	var forward:=Basis(Vector3.UP,game.cam._look.x)*Vector3.FORWARD
	var index:=Doors.facing(list,position,Vector2(forward.x,forward.z))
	if index<0:return {}
	return {kind="passage_door",car=car,door=index,label=("Close sliding door" if door_open(car,index) else "Touch to open sliding door")}
