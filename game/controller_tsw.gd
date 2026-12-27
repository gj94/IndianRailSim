extends RefCounted
## Context controls. Tap actions run on release; holds never fire a tap first.
const Shape := preload("res://game/controller_math.gd")
const Camera := preload("res://game/controller_camera.gd")
const Motion := preload("res://game/controller_camera_motion.gd")
const Shift := preload("res://game/controller_camera_shift.gd")
const HOLD := .65
const COAST_PAUSE := .24
const HELP := """[b]XBOX · DRIVING[/b]
RT increase handle · LT decrease handle. Release to hold; a short detent pauses at coast.
B horn · A interact · Y stand (AI takes over).
Tap X gives driving to AI; hold X takes manual control at coast. Sit at the controls first.
Right/left D-pad starts with the matching head-out, then cycles following exterior views.
Hold left/right D-pad to return to pilot; exterior views keep your current driver.
Up/down D-pad moves one carriage toward loco/tail, standing with AI driving.
Hold up/down to return to the loco standing. Y takes the nearby driver's seat.
A opens / closes the doors at a stop when Automatic doors is off (a stop counts after 20 s open).
A acknowledges a warning of the train protection (keyboard K).
RB reduces power to coast · LB releases brake to coast; neither crosses into the opposite range.
RS look · LS zoom (following views: distance/angle) · R3 inside/outside camera.
Hold R3 (camera shift): LS zoom · LT/RT lower/raise · L3 reset · D-pad ◀ inside cams · ▶ outside cams · ▲ free · ▼ hide HUD · Y saved seat.
Hold R3 + RB / LB: windscreen wipers a step on / back (auto, off, intermittent, slow, fast; keyboard Z / Shift+Z).
When something is wrong, A answers the card at the left (keyboard Y); at a stop, where A works the doors, hold R3 + A.
Hold R3 + B: cab lamps on / off; the instrument lamps stay lit at night (keyboard I).

[b]WALKING & PASSENGERS[/b]
LS walk · hold RT run · L3 crouch · RS look · A interact or sit · D-pad right / RB headlamp.
Y stands from a seat, or sits at nearby driving controls. AI stays in control until hold X.
In a passenger seat, left/right D-pad cycles the same row's head-outs and interior.
Sitting remembers the seat. Hold R3 + Y while seated to update it; elsewhere it returns you there with AI driving.
At a stopped platform, A at a doorway boards/alights. Moving between WAP and coaches uses D-pad.
On foot (stepped off, or started on a platform) you are on no train: A at a door of any stopped train boards it as a passenger.
On foot: hold View departure boards · hold D-pad ←/→, D-pad ↑/↓ or Y go to a standing train's nearest door · R3 + ▲ free camera · R3 back on foot.

[b]MENUS[/b]
View tap: dispatch · View hold: progress · Menu: pause, save/load, settings and actions.
A confirm · B back · D-pad/LS navigate · RS scroll · LB/RB focus areas.
Dispatch: LS pan, LT/RT zoom, A inspect, X locate, Y fit, View timetable.
Emergency brake remains in Train & view actions and on keyboard Space.
Release controls after a menu, handover or reconnect before operating again."""

static func down(pad, button: int) -> bool:
	return pad._buttons.has(button)

static func direction(pad, current: float) -> float:
	# Bumpers only relax the matching range. They never cross coast, add
	# traction/braking or let a held trigger undo a reduction simultaneously.
	if down(pad,JOY_BUTTON_RIGHT_SHOULDER) or down(pad,JOY_BUTTON_LEFT_SHOULDER):
		if current>0 and down(pad,JOY_BUTTON_RIGHT_SHOULDER):return -1.0
		if current<0 and down(pad,JOY_BUTTON_LEFT_SHOULDER):return 1.0
		return 0.0
	return Shape.handle(pad._axes[5],pad._axes[4])

static func handle(pad, current: float, travel: float) -> float:
	var direction := direction(pad,current)
	if down(pad,JOY_BUTTON_RIGHT_SHOULDER) or down(pad,JOY_BUTTON_LEFT_SHOULDER):
		return move_toward(current,0.0,travel) if direction!=0 else current
	if direction==0:return current
	if current==0 and pad._coast_direction==signf(direction) and pad._coast_time<COAST_PAUSE:return 0
	var target:=clampf(current+direction*travel,-1,1)
	if current!=0 and signf(current)!=signf(target):
		pad._coast_direction=signf(direction);pad._coast_time=0
		pad.coast_tick()
		return 0
	return target

static func reset(pad) -> void:
	pad._seat_hold_down=false;pad._seat_hold_used=false;pad._seat_hold_time=0
	pad._camera_down=false;pad._camera_hold_time=0
	pad._operation_down=false;pad._operation_time=0
	pad._view_down=false;pad._dpad_button=-1;pad._dpad_time=0
	pad._coast_direction=0;pad._coast_time=0;pad._running=false

## On no train (docs/on-foot.md): the train's buttons say so (game/on_foot.gd `refuse`).
static func untied(g) -> bool:
	return g.get("player_tied")==false

static func driver(pad, manual: bool) -> void:
	var g=pad.game
	if untied(g):
		g.on_foot.refuse("drive");pad.neutralize();return
	if manual:
		if g.walker.active or g._passenger_seated() or g.cam.mode==2 or Motion.is_free(g.cam):
			g.hud.toast("Return to the pilot seat before taking control");return
		if g.train.lifecycle!="active":return
		g.train.controller=0.0
		g.train.automatic=false
		g.hud.toast("You are driving · handle at coast")
	else:
		g.train.automatic=true
		g.hud.toast("AI driving · hold X from the pilot or following camera to take over")
	pad.neutralize()

static func button(pad, event: InputEventJoypadButton) -> void:
	var g=pad.game
	var id:=event.button_index
	if id==JOY_BUTTON_X:
		if event.pressed:
			pad._operation_down=true;pad._operation_used=false;pad._operation_time=0
		elif pad._operation_down:
			var used: bool=pad._operation_used
			pad._operation_down=false
			if not used:driver(pad,false)
		return
	if id==JOY_BUTTON_BACK:
		if event.pressed:pad._view_down=true;pad._view_used=false;pad._view_time=0
		elif pad._view_down:
			pad._view_down=false
			if not pad._view_used:pad.shortcut("dispatch")
		return
	if pad._seat_hold_down:
		# Hold R3 + RB / LB: the wiper switch a step on / back (game/windshield_rain.gd).
		if event.pressed and id in [JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_LEFT_SHOULDER] and wipers(pad,1 if id==JOY_BUTTON_RIGHT_SHOULDER else -1):return
		if event.pressed:Shift.chord(pad,id)
		return
	if not event.pressed or pad._operation_down or pad._dpad_button!=-1:return
	if id==JOY_BUTTON_A and trouble(pad):return
	match id:
		JOY_BUTTON_A:
			if Camera.moving_tied(g):Camera.release(g);pad.last_outside="free";pad.neutralize()
			elif g.walker.active:g.walker.interact()
			elif g.cam.mode==2:g.walker.toggle_seat()
			elif _acknowledged(g):pass # a warning in the cab comes before the doors
			elif not g.train.automatic:pad.shortcut("doors")
		JOY_BUTTON_B:
			if not g.walker.active and not g._passenger_seated() and g.cam.mode!=2 and not Motion.is_free(g.cam):pad.shortcut("horn")
		JOY_BUTTON_Y:
			if not g.walker.active:g.walker.stand()
			else:
				var seat: Dictionary=g.walker._seat_target(false) if not g.walker.platform.outside else {}
				if seat.get("kind","")=="driver":g.walker.sit(seat)
				elif untied(g):g.on_foot.refuse("seat")
				else:g.hud.toast("A sits in a passenger seat · hold D-pad up/down to return to the loco")
		JOY_BUTTON_RIGHT_SHOULDER:
			if g.walker.active:g.walker.toggle_lamp()


## A warning of the cab's protection acknowledged (game/cab_desk.gd); false when there is none.
static func _acknowledged(g) -> bool:
	var cab=preload("res://game/cab_desk.gd").of(g)
	return cab!=null and cab.acknowledge()

## The card that says what is wrong answered (game/disruption_screens.gd); false when A is free.
static func trouble(pad, chord: bool=false) -> bool:
	var screens=preload("res://game/disruption_screens.gd").of(pad.game)
	return screens!=null and screens.press(chord)

## The windscreen wipers' switch from the pad; false when there is no train to work them on.
static func wipers(pad, step: int) -> bool:
	var g=pad.game
	if untied(g):return false
	var glass=preload("res://game/windshield_rain.gd").of(g)
	if glass==null:return false
	glass.switch(step)
	# Keep the camera shift going (R3 is still held) without a view change on release.
	pad._seat_hold_used=true
	pad._seat_hold_time=maxf(pad._seat_hold_time,.5)
	return true

static func process(pad, left: Vector2, right: Vector2, delta: float) -> void:
	var g=pad.game
	if pad._seat_hold_down:
		pad._seat_hold_time+=delta
		Shift.process(pad,left,right,delta)
		return
	if Shape.handle(pad._axes[5],pad._axes[4])==0:pad._coast_direction=0
	else:pad._coast_time+=delta
	if pad._operation_down:
		pad._operation_time+=delta
		if pad._operation_time>=HOLD and not pad._operation_used:
			pad._operation_used=true;driver(pad,true)
		return
	if pad._dpad_button!=-1:
		Camera.hold(pad,delta)
		return
	if pad._view_down:
		pad._view_time+=delta
		if pad._view_time>=HOLD and not pad._view_used:
			pad._view_used=true;g._toggle_progress()
		return
	var look: Vector2=right*pad.sensitivity
	if pad.invert_y:look.y=-look.y
	if g.cam.mode==0 and g.cam.free_flight and g.cam.get("tether_held")==true:
		# Held on the train: the view turns and LS zooms, as from the cab; triggers drive.
		Camera.apply(g.cam,look,Vector2.ZERO,0.0,delta)
		g.cam.free_fov=clampf(g.cam.free_fov+left.y*38*delta,18,85)
	elif g.cam.mode==0 and not g.cam.follow:
		var triggers: float=Shape.trigger(pad._axes[5])-Shape.trigger(pad._axes[4])
		Camera.apply(g.cam,look,left,triggers,delta)
		if g.cam.free_flight and triggers!=0.0:
			var now:=Time.get_ticks_msec()
			if now-int(pad.get_meta("speed_shown",0))>250:
				pad.set_meta("speed_shown",now)
				g.hud.toast("Free camera speed %d km/h · RT faster · LT slower" % roundi(g.cam.free_speed*3.6))
	elif g.cam.mode==0:
		# Following cameras stay attached while the stick adjusts the composition.
		look.x+=left.x*.6
		Camera.apply(g.cam,look,Vector2.ZERO,-left.y,delta)
	else:
		# TSW loco layout: LS up/down zooms the inside view (on foot LS walks).
		Camera.apply(g.cam,look,Vector2.ZERO,0.0 if g.walker.active else -left.y,delta)

static func hint(pad) -> String:
	if untied(pad.game):
		if pad.game.walker.active:return "On foot · LS walk · RT run · RS look · A board at a door · hold View boards · View dispatch · R3 + ▲ free camera · Menu"
		return "On no train · LS move · RS look · RT faster / LT slower · R3 or hold D-pad ←/→ back on foot · View dispatch · Menu"
	if pad.game._passenger_seated():return "AI driving · LS zoom · R3 outside camera · hold R3 camera shift · D-pad left/right row head-outs · Y stand"
	if pad.game.walker.active:return "AI driving · LS walk · RT run · L3 crouch · RS look · A interact/sit · Y driver seat · D-pad right headlamp"
	return "RT/LT handle · B horn · Y stand · X AI / hold X manual · LS zoom · R3 camera / hold R3 camera shift · RB/LB to coast · Menu controls"
