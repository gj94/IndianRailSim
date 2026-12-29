extends RefCounted
## Train-attached view cycle and disjoint tap/hold gestures.
const FOLLOW := ["head_right","follow_close","follow_far","follow_tail","head_left"]
const Shift := preload("res://game/controller_camera_shift.gd")
## The free camera's flying speed, metres a second at full stick: walking pace to faster
## than any train. Full trigger doubles or halves it in about 0.4 s.
const FREE_SPEED := Vector2(1.0, 400.0)
static func presets(_g) -> Array:
	return FOLLOW.duplicate()
static func current(g) -> String:
	if g.cam.mode==0 and g.cam.free_flight and g.cam.tethered:return "attached"
	if g.cam.mode==0:return g.cam.follow_preset if g.cam.follow else "free"
	if g.cam.mode==3:return "head_left" if g.cam.head_out_side<0 else "head_right"
	return "pilot"
static func select(g, preset: String) -> void:
	if preset=="free":free_platform(g);return
	# On no train there is no cab, window or train to follow (docs/on-foot.md).
	if g.get("player_tied")==false:
		g.on_foot.refuse("pilot" if preset=="pilot" else ("head_out" if preset.begins_with("head_") else "follow"));return
	if preset=="attached":g._attached_camera();return
	if preset=="pilot":
		g._pilot_camera();return
	if preset in ["head_left","head_right"]:
		if g.cam.mode==2 or g.walker.active:g._pilot_camera()
		g._head_out_camera(-1 if preset=="head_left" else 1,false)
		return
	if g.walker.active:g.walker.stop()
	g.cam.set_mode(0);g.cam.follow=true;g.cam._follow_anchor_valid=false
	g.cam.follow_preset=preset
	g.cam.distance=55 if preset=="follow_far" else (23 if preset=="follow_tail" else 16)
	g.cam.pitch=-.23
	g.cam.yaw=heading(g)+.65 # (seen from behind and beside, whichever way the line runs)
	g.traffic_presentation.followed_service=""
	g.cam.follow_heading=heading.bind(g)
	anchor(g)
	g._set_cab_visuals(false);g.dispatcher.set_open(false)

## L3 at a head-out view lets the camera go from the window, still tied to the train
## (the user, 6 Dec 2026). L3 again holds it where it was left and gives the pad back to
## the train; L3 once more moves it again. A lets it go of the train as a free camera
## where it is (the user, 9 Dec 2026). The D-pad or R3 returns to a window.
static func detach(g) -> void:
	if g.cam.mode==3:
		g._attached_camera()
		g.hud.toast("Camera free of the window, tied to the train · sticks move and look · L3 holds it here, train controls · A free camera")
	elif current(g)=="attached":
		g.cam.tether_held=not g.cam.tether_held
		g.hud.toast("Camera held here on the train · train controls · L3 moves the camera again" if g.cam.tether_held else "Sticks move and look · L3 holds it here, train controls · A free camera")
	elif current(g)=="free" and g.get("player_tied")!=false and g._available_train():
		# The free camera takes hold of the player's train again from where it is.
		g.cam.tether_transform=g._train_frame
		g.cam.tie()
		g.hud.toast("Camera tied to the train again · sticks move and look · L3 holds it here, train controls · A free camera")

## The tied camera being moved (not held): A lets it go.
static func moving_tied(g) -> bool:
	return current(g)=="attached" and g.cam.get("tether_held")!=true

static func release(g) -> void:
	g.cam.release_tether()
	g.train.automatic=true
	g.hud.toast("Free camera where it was · AI driving · LS move · RS look · R3 back inside")

## The way the train under the chase camera points, as the camera's yaw. With an angle of the compass alone (before
## 29 Dec 2026) the camera stood inside the next coach wherever the line happened to run that way.
static func heading(g) -> float:
	var view=g.tv
	if g.traffic_presentation!=null and g.train_views.has(g.traffic_presentation.followed_service):view=g.train_views[g.traffic_presentation.followed_service]
	var middle: float=view.train.length*.5
	var way: Vector3=view._point(middle-10.0)-view._point(middle+10.0)
	return atan2(-way.x,-way.z) if Vector2(way.x,way.z).length()>1.0 else 0.0

static func anchor(g) -> void:
	if g.cam.follow_preset=="follow_tail":
		var view=g.tv
		g.cam.follow_point=func():return view.cars[0 if view.train.cab_end==2 else view.cars.size()-1].global_position+Vector3.UP*2
	else:g.cam.follow_point=g.tv.overview_position

static func free_platform(g) -> void:
	if g.cam.mode==0 and g.cam.free_flight:return
	var origin: Vector3=g.wv.coordinate_origin if g.geographic_drive else Vector3.ZERO
	var observer: Vector3=g.cam._target().origin+origin
	var spot:=preload("res://game/platform_camera.gd").nearest(g.world,observer)
	var eye: Vector3=spot.get("eye",observer)-origin
	var forward: Vector3=spot.get("forward",-g.cam.global_basis.z)
	g.train.automatic=true
	g.cam.enter_free(eye,forward)
	g.traffic_presentation.followed_service=""
	g._set_cab_visuals(false);g.dispatcher.set_open(false)
	g.audio.reset_positions()

static func standing_loco(g) -> void:
	g._pilot_camera()
	g.walker.stand()

## Every car between from and to (inclusive) is joined by a walkable gangway.
static func walk_connected(formation: Array, from: int, to: int) -> bool:
	if from<0 or to<0 or from==to:return false
	var Link:=preload("res://game/gangway_connection.gd")
	var step:=1 if to>from else -1
	var at:=from
	while at!=to:
		var end: int=Link.end_for(formation,at,at+step)
		if Link.neighbour(formation,at,end)!=at+step:return false
		at+=step
	return true

static func step_coach(g, direction: int) -> void:
	if g.get("player_tied")==false:g.on_foot.refuse("passenger");return
	if not g._has_passengers():standing_loco(g);return
	var coaches: Array=g.tv.passenger_coaches()
	# The view already supplies coaches ordered from the driving end.
	var index: int=coaches.find(g.tv.passenger_coach) if g.cam.mode==2 or g._passenger_head_out() else -1
	if g.walker.active:index=coaches.find(g.walker.car)
	var next:=clampi(index+direction,-1,coaches.size()-1)
	if g.walker.active and not g.walker.platform.outside and walk_connected(g.tv.formation,g.walker.car,coaches[maxi(next,0)] if next>=0 else -1):
		# Physically connected coaches are reached on foot, not by a jump cut.
		g.hud.toast("Walk through the gangway to reach that coach · A opens sliding doors")
		return
	if next<0:standing_loco(g);return
	g.train.automatic=true
	g.tv.passenger_coach=coaches[next];g.tv.passenger_bay=0
	g.tv.passenger_seat_index=-1;g.tv.passenger_seat=false
	g.cam._look=Vector2.ZERO;g._enter_passenger()
	g.walker.stand();g.audio.reset_positions()

static func hold(pad, delta: float) -> void:
	pad._dpad_time+=delta
	if pad._dpad_time<.65 or pad._dpad_used:return
	pad._dpad_used=true
	if pad.game.get("player_tied")==false:
		# On foot: to a standing train's nearest door; from the free camera, back on foot.
		pad.game.on_foot.refuse("pilot" if pad._dpad_button in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT] else "passenger")
	elif pad._dpad_button in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT]:select(pad.game,"pilot")
	else:standing_loco(pad.game)
	# Context changes and held triggers must not leak after teleporting.
	pad.neutralize()

static func button(pad, event: InputEventJoypadButton) -> bool:
	var id:=event.button_index
	if id not in [JOY_BUTTON_LEFT_STICK,JOY_BUTTON_RIGHT_STICK,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:return false
	if pad._operation_down:return true
	if pad._seat_hold_down and id!=JOY_BUTTON_RIGHT_STICK:
		# Camera shift chords (TSW): D-pad and L3 while R3 is held.
		if event.pressed:Shift.chord(pad,id)
		return true
	var g=pad.game
	if id==JOY_BUTTON_LEFT_STICK:
		# TSW on foot: L3 toggles crouch.
		if event.pressed and g.walker.active:g.walker.toggle_crouch()
		elif event.pressed:detach(g)
		return true
	if id==JOY_BUTTON_RIGHT_STICK:
		if event.pressed:
			pad._seat_hold_down=true;pad._seat_hold_used=false;pad._seat_hold_time=0
		elif pad._seat_hold_down:
			pad._seat_hold_down=false
			# Only a short click switches; releasing a long, unused hold does nothing.
			if not pad._seat_hold_used and pad._seat_hold_time<.5:Shift.switch(pad)
		return true
	if event.pressed:
		if pad._dpad_button==-1:
			pad._dpad_button=id;pad._dpad_time=0;pad._dpad_used=false
		return true
	if pad._dpad_button!=id:return true
	var used: bool=pad._dpad_used
	pad._dpad_button=-1
	if used:return true
	if id in [JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:
		step_coach(g,-1 if id==JOY_BUTTON_DPAD_UP else 1)
		return true
	var direction: int=-1 if id==JOY_BUTTON_DPAD_LEFT else 1
	if g._passenger_seated():
		var side: int=g.cam.head_out_side if g._passenger_head_out() else 0
		var next: int=posmod(side+direction+1,3)-1
		if next==0:g._enter_passenger()
		else:g._head_out_camera(next,false)
	elif g.walker.active:
		if id==JOY_BUTTON_DPAD_RIGHT:g.walker.toggle_lamp() # TSW on foot: D-pad Right headlamp
	else:
		var index: int=FOLLOW.find(current(g))
		select(g,("head_left" if direction<0 else "head_right") if index<0 else FOLLOW[posmod(index+direction,FOLLOW.size())])
	return true

static func apply(camera, look: Vector2, pan: Vector2, zoom: float, delta: float) -> void:
	if camera.mode == 0 and camera.free_flight:
		camera.yaw-=look.x*2.2*delta
		camera.pitch=clampf(camera.pitch-look.y*1.6*delta,-1.45,1.45)
		# RT flies faster, LT slower (the triggers were the zoom).
		camera.free_speed=clampf(camera.free_speed*exp(zoom*1.8*delta),FREE_SPEED.x,FREE_SPEED.y)
		var basis:=Basis.from_euler(Vector3(camera.pitch,camera.yaw,0))
		camera.pivot+=(basis.x*pan.x+basis.z*pan.y)*camera.free_speed*delta
	elif camera.mode == 0:
		camera.yaw -= look.x * 2.2 * delta
		camera.pitch = clampf(camera.pitch-look.y*1.6*delta,-1.5,-.05)
		camera.distance = clampf(camera.distance*exp(-zoom*1.2*delta),3,preload("res://game/railway_render_budget.gd").ORBIT_DISTANCE)
		if not camera.follow and pan.length_squared()>0:
			camera.pivot+=(camera.global_basis.x*pan.x+camera.global_basis.z*pan.y)*camera.distance*.65*delta
	else:
		camera._look.x = wrapf(camera._look.x-look.x*2.2*delta,-PI,PI) if camera.mode==4 else clampf(camera._look.x-look.x*2.2*delta,-camera.cab_yaw_limit,camera.cab_yaw_limit)
		camera._look.y = clampf(camera._look.y-look.y*1.6*delta,-.95,.85)
		camera.cab_fov = clampf(camera.cab_fov-zoom*32*delta,preload("res://game/controller_camera_shift.gd").FOV_RANGE.x,preload("res://game/controller_camera_shift.gd").FOV_RANGE.y)
