extends RefCounted
## TSW-style camera controls for gamepads (Dovetail's published Xbox layout):
## tap R3 switches between the inside view and the last outside camera; hold R3
## is "camera shift", which turns the other inputs into camera functions:
##   LS zoom · LT lower / RT raise · L3 reset view
##   D-pad Left cycle inside cameras · D-pad Right cycle outside cameras
##   D-pad Up free camera · D-pad Down hide HUD · Y saved passenger seat · B cab lamps
## The flag reuses the pad's former R3-hold state so every existing guard
## (no traction, no walking while R3 is held) keeps working.
const Camera := preload("res://game/controller_camera.gd")
const INSIDE := ["pilot","passenger","head_left","head_right"]
const OUTSIDE := ["follow_close","follow_far","follow_tail","free"]
const EYE_LIMIT := .40      # metres the inside camera can be raised or lowered
## Zoomed right in (24 degrees) a signal 600 m away is as large as one 200 m away unzoomed.
const FOV_RANGE := Vector2(24.0,82.0)

static func inside(g) -> bool:
	return g.cam.mode in [1,2,3,4]

## Name of the inside view the player is in now (for returning to it later).
static func inside_view(g) -> String:
	if g.cam.mode==3:return "head_left" if g.cam.head_out_side<0 else "head_right"
	if g.cam.mode==2:return "passenger"
	return "pilot"

static func select_inside(g, view: String) -> void:
	if view=="passenger" and g._has_passengers():
		if g.walker.active:g.walker.stop()
		g._enter_passenger()
	else:Camera.select(g,view if view in ["head_left","head_right"] else "pilot")

## Tap R3: inside <-> outside, remembering where each side was.
static func switch(pad) -> void:
	var g=pad.game
	if g.walker.active:
		g.cam._look.y=0.0;return # On foot the tap only levels the view.
	if g.get("player_tied")==false:
		# On no train "inside" is on foot again (docs/on-foot.md).
		g.on_foot.refuse("pilot");pad.neutralize();return
	if inside(g):
		pad.last_inside=inside_view(g)
		Camera.select(g,pad.last_outside)
	else:
		if Camera.current(g) in OUTSIDE:pad.last_outside=Camera.current(g)
		select_inside(g,pad.last_inside)
	g.hud.toast(label(g))
	pad.neutralize()

static func cycle(pad, outside: bool) -> void:
	var g=pad.game
	if g.get("player_tied")==false:
		# On no train: the free camera is the only outside view, on foot the only inside one.
		if outside:
			Camera.select(g,"free");pad.last_outside="free";g.hud.toast("Free camera · R3 returns you on foot")
		else:g.on_foot.refuse("pilot")
		return
	var list: Array=(OUTSIDE if outside else INSIDE).filter(func(v):return v!="passenger" or g._has_passengers())
	var now: String=Camera.current(g) if not inside(g) else inside_view(g)
	var index:=list.find(now)
	var next: String=list[posmod(index+1,list.size())] if index>=0 else list[0]
	if outside:
		pad.last_outside=next
		Camera.select(g,next)
	else:
		pad.last_inside=next
		select_inside(g,next)
	g.hud.toast(label(g))

static func label(g) -> String:
	return {"pilot":"Driver's view","passenger":"Passenger view","head_left":"Head-out left","head_right":"Head-out right",
		"follow_close":"Chase camera","follow_far":"Far chase camera","follow_tail":"Rear camera","free":"Free camera"}.get(Camera.current(g) if not inside(g) else inside_view(g),"Camera")

## A face/D-pad/stick-click pressed while R3 is held. Returns true if used.
static func chord(pad, id: int) -> bool:
	var g=pad.game
	match id:
		JOY_BUTTON_DPAD_LEFT:cycle(pad,false)
		JOY_BUTTON_DPAD_RIGHT:cycle(pad,true)
		JOY_BUTTON_DPAD_UP:
			Camera.select(g,"free");pad.last_outside="free";g.hud.toast("Free camera · LS move · RS look · R3 back inside")
		JOY_BUTTON_DPAD_DOWN:g._toggle_clean()
		JOY_BUTTON_LEFT_STICK:reset(pad)
		JOY_BUTTON_A:
			if not preload("res://game/controller_tsw.gd").trouble(pad,true):return false
		JOY_BUTTON_B:
			if g.get("player_tied")==false:g.on_foot.refuse("pilot")
			else:g._toggle_cab_lamp()
		JOY_BUTTON_Y:
			if g.get("player_tied")==false:g.on_foot.refuse("seat")
			else:g.passenger_bookmark.hold_shortcut()
		_:return false
	# View changes neutralize the pad (so held inputs cannot leak into the new
	# context). R3 is still physically held: keep the shift going so chords can
	# chain, and re-arm unless a trigger is down (the handle must not jump).
	pad._seat_hold_down=pad._buttons.has(JOY_BUTTON_RIGHT_STICK)
	pad._seat_hold_used=true
	pad._seat_hold_time=maxf(pad._seat_hold_time,.5)
	if pad._seat_hold_down and pad.trigger(4)<.05 and pad.trigger(5)<.05:pad._armed=true
	return true

static func reset(pad) -> void:
	var g=pad.game
	if pad.home_fov<0:pad.home_fov=g.cam.cab_fov
	g.cam.cab_fov=pad.home_fov
	g.cam.eye_offset=0.0
	g.cam._look=Vector2.ZERO
	if g.cam.mode==0 and g.cam.follow:Camera.select(g,Camera.current(g))
	g.hud.toast("View reset")

## Held R3: LS zooms, triggers raise/lower. Called every frame while held.
static func process(pad, left: Vector2, right: Vector2, delta: float) -> void:
	var g=pad.game
	var height: float=pad.trigger(5)-pad.trigger(4)
	var zoom:=-left.y
	if absf(zoom)>.01 or absf(height)>.01:pad._seat_hold_used=true
	if pad.home_fov<0:pad.home_fov=g.cam.cab_fov
	if g.cam.mode==0 and g.cam.follow:
		g.cam.distance=clampf(g.cam.distance*exp(-zoom*1.2*delta),3,160)
		g.cam.pitch=clampf(g.cam.pitch-height*.9*delta,-1.45,-.03)
	elif g.cam.mode==0:
		g.cam.free_fov=clampf(g.cam.free_fov-zoom*38*delta,18,85)
		g.cam.pivot+=Vector3.UP*height*6.0*delta
	else:
		g.cam.cab_fov=clampf(g.cam.cab_fov-zoom*32*delta,FOV_RANGE.x,FOV_RANGE.y)
		if g.cam.mode!=4:g.cam.eye_offset=clampf(g.cam.eye_offset+height*.5*delta,-EYE_LIMIT,EYE_LIMIT)
	# The view still turns while the shift is held.
	var look: Vector2=right*pad.sensitivity
	if pad.invert_y:look.y=-look.y
	Camera.apply(g.cam,look,Vector2.ZERO,0,delta)
