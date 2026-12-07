extends "res://tools/night_trains.gd"
## The rear of a train standing on the line, as someone on the platform or the next
## train's driver sees it go: tools/night_trains.gd (its --train=<stock>, --tail=<m>,
## the train facing on, away from the camera) with views at its tail.
##   <godot> --path . --resolution 1600x900 --script res://tools/look_train_rear.gd --
##       --at=between:TUVR-VAY --train=icf --tail=0 --views=rear,rear-far,cab --time=22:00
## Views (besides look.gd's):
##   rear        14 m behind the last vehicle, 2.4 m to the side, at platform eye height
##   rear-close  6 m behind it, eye level with the end boards
##   rear-far    80 m behind it, at a driver's eye height
## --flash: before each picture wait until the flashing tail lamp is lit (it blinks
## about once a second; a picture caught dark says nothing about it).
## --view-script=<res path>: draw the train with another copy of ported_train_view.gd
## (a "before" picture of a change to it).

func _view(t: Train) -> Array:
	if not args.has("view-script"):return super(t)
	t.lifecycle="active"
	var parent:=Node3D.new();parent.name="Train_"+t.id
	stage.add_child(parent)
	var motion=Motion.new(t,world.graph)
	motion.coordinate_origin=wv.coordinate_origin
	var view=load(str(args["view-script"])).new()
	view.motion=motion
	view.build(t,world.graph,parent,wv)
	view.update()
	return [view,parent,motion]

func _frame(place: Dictionary, view: String) -> bool:
	if not view.begins_with("rear"):return super(place,view)
	if _for_place!=place:
		_for_place=place
		_spawn(place)
	for entry in _spawned:
		if entry[2]!=null:entry[2].coordinate_origin=wv.coordinate_origin
		if entry[0]!=null:entry[0].update()
	var g: TrackGraph=world.graph
	var origin: Vector3=wv.coordinate_origin
	var dir: int=int(place.get("dir",int(str(args.get("dir","1")).to_int())))
	var tail_at: float=float(args.get("tail","25"))
	var at:=_along(place.edge,place.s,dir,tail_at)
	var tail: Vector3=g.position(at.edge,at.s)
	var f: Vector3=g.tangent(at.edge,at.s,at.dir);f.y=0;f=f.normalized()
	var side:=f.cross(Vector3.UP)
	var back:=14.0;var across:=2.4;var up:=2.6
	match view:
		"rear-close":back=6.0;across=1.2;up=2.2
		"rear-far":back=80.0;across=0.0;up=RAIL_TOP+CAB_HEIGHT
	lamp_car.visible=false
	var eye:=tail-f*back+side*across+Vector3.UP*up
	cam.aim(eye-origin,tail+Vector3.UP*2.0-origin)
	return true

func _settle(first: bool) -> void:
	await super(first)
	if not args.has("flash"):return
	# Wait for the lamp's lit half (the shaders blink on TIME, the engine's running time:
	# lit while fract(TIME * .85) >= .5).
	var began:=Time.get_ticks_msec()
	while Time.get_ticks_msec()-began<3000:
		var phase:=fposmod(Time.get_ticks_msec()*.001*.85,1.0)
		if phase>.62 and phase<.8:break
		await process_frame
