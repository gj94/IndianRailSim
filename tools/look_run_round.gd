extends "res://tools/look.gd"
## A hauled train's run-round at its reversing call, from the installed day (no game, no
## HUD): the time state before it is loaded, the railway runs on with every train on the AI
## until the service arrives and turns (sim/time_skip.gd), then the scenery is built round it
## and pictures are taken as the clock moves through the turn (the view draws the run-round
## from the clock: game/run_round_view.gd), then the railway runs on to its departure.
##   <godot> --path . --resolution 1600x900 --script res://tools/look_run_round.gd --
##       --service=M136 --stop=9 --from=08:40 [--every=75] [--out=res://.local/look/rr] [--time-of-day=...]
## Pictures: overview-NN (300 m over the middle of the train), loco-NN (60 m over the
## locomotive), then tail-standing and tail-departing (behind the last coach).
const Times := preload("res://persistence/railway_times.gd")
const Skip := preload("res://sim/time_skip.gd")
const View := preload("res://game/ported_train_view.gd")
const Motion := preload("res://game/train_motion.gd")
const Clock := preload("res://sim/world_clock.gd")

var _view
var _motion
var side_sign := 1.0
var _parent: Node3D

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	var id: String=str(args.get("service","M136"))
	var stop: int=int(str(args.get("stop","9")))
	var from: float=_clock(str(args.get("from","08:40")))
	var out: String=str(args.get("out","res://.local/look/run-round"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	var catalogue:=Times.catalogue()
	if not catalogue.ok:printerr("RR no time states: ",catalogue.reason);quit(2);return
	var row: Dictionary={}
	for r: Dictionary in catalogue.data.states:
		if float(r.clock)<=from:row=r
	var state:=Times.load_state(row)
	if not state.ok:printerr("RR state does not load");quit(2);return
	world=state.world
	print("RR loaded %s at %s" % [row.id,world.clock_text()])
	var skip=Skip.new(world)
	var asked: Dictionary=skip.to_stop(id,stop)
	if not asked.ok:printerr("RR ",asked.reason);quit(2);return
	var began:=Time.get_ticks_msec()
	while not skip.done:skip.step(.2)
	var t: Train=world.trains[id]
	var tt=t.timetable
	print("RR %s: %s at %s (%.0f s); stop %s reversed %s" % [id,skip.report,world.clock_text(),(Time.get_ticks_msec()-began)*.001,tt.stops[stop].name,tt.stops[stop].get("reversed",false)])
	# A few seconds on, so the turn is made.
	for i in 25:world.step(.2)
	var arrived: float=tt.actual_arrivals[stop]
	View.world_for_tools=world
	stage=Node3D.new();stage.name="RunRound";root.add_child(stage)
	wv=preload("res://game/geographic_world.gd").new()
	wv.selected_train=id
	wv.build(world,stage)
	cam=Fly.new();cam.far=Budget.VIEW_DISTANCE;cam.fov=60.0
	stage.add_child(cam);cam.make_current()
	lamp_car=Node3D.new();stage.add_child(lamp_car)
	var streamer:=Streamer.new();streamer.wv=wv;stage.add_child(streamer)
	_parent=Node3D.new();_parent.name="Service_"+id;stage.add_child(_parent)
	_motion=Motion.new(t,world.graph)
	_motion.coordinate_origin=wv.coordinate_origin
	_view=View.new()
	_view.motion=_motion
	_view.build(t,world.graph,_parent,wv)
	await _settle(true)
	var every: float=float(args.get("every","75"))
	side_sign=float(str(args.get("side","1")))
	var shots:=0
	var turn: float=float(tt.stops[stop].get("reverse_minutes",15.0))*60.0
	print("RR arrived %s, run-round planned: %s" % [Clock.format_time(arrived),_view._run!=null])
	var elapsed:=0.0
	while elapsed<=turn+30.0:
		world.time=arrived+elapsed-world.clock_start
		await _pose()
		var n:="%02d" % shots
		var along: Vector3=(_view.cars[-1].global_position-_view.cars[1].global_position).normalized()
		var side: Vector3=along.cross(Vector3.UP).normalized()
		await _picture(out,"overview-"+n,_middle()+side*side_sign*150.0+Vector3.UP*80.0,_middle())
		var loco: Vector3=_view.cars[0].global_position
		await _picture(out,"loco-"+n,loco+side*side_sign*32.0+Vector3.UP*22.0,loco+Vector3.UP*2.0)
		print("RR %s +%.0f s: leg %d u %.0f eased %.2f" % [world.clock_text(),elapsed,_view._run_leg,_view._run_u,_view._run_eased])
		shots+=1
		elapsed+=every
	# Standing ready to go: the marks on the new last coach.
	await _pose()
	var tail: Node3D=_view.cars[_view.tail_shown[0]]
	var inward: Vector3=(_view.cars[_view.tail_shown[0]-1 if _view.tail_shown[0]>0 else 1].global_position-tail.global_position).normalized()
	var eye: Vector3=tail.global_position-inward*17.0+Vector3.UP*1.6+inward.cross(Vector3.UP)*2.0
	await _picture(out,"tail-standing",eye,tail.global_position+Vector3.UP*1.2)
	# On to its departure and a little after.
	var leave: float=float(tt.planned_departure(stop)) if tt.has_method("planned_departure") else arrived+turn
	var guard:=0
	while world.trains[id].speed<3.0 and guard<20000:
		world.step(.2);guard+=1
	for i in 60:world.step(.2)
	_motion.reset()
	await _pose()
	await _picture(out,"tail-departing",eye,_view.cars[_view.tail_shown[0]].global_position+Vector3.UP*1.2)
	print("RR departed %s (booked %s)" % [world.clock_text(),Clock.format_time(leave)])
	quit()

func _middle() -> Vector3:
	return _view.cars[_view.cars.size()/2].global_position

func _pose() -> void:
	_motion.coordinate_origin=wv.coordinate_origin
	_view.update()
	for i in 4:await process_frame

func _picture(out: String, label: String, eye: Vector3, target: Vector3) -> void:
	cam.aim(eye,target)
	for i in 10:await process_frame
	# A camera moved far enough brings its scenery in behind the loading picture.
	var began:=Time.get_ticks_msec()
	while (wv.loading or wv.has_pending_work()) and Time.get_ticks_msec()-began<90000:await process_frame
	for i in 6:await process_frame
	await RenderingServer.frame_post_draw
	var file:="%s/%s.png" % [out,label]
	root.get_texture().get_image().save_png(file)
	print("LOOK %s -> %s" % [label,ProjectSettings.globalize_path(file)])
