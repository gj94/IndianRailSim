extends SceneTree
## Walk a whole rake from the leading cab to the far end using only ordinary
## movement and the interact action. Closed VB saloon doors must stop the walker
## until opened. Run windowed to also save screenshots in .local/.
##   & $g --path . --script res://tools/check_walk_full_length.gd -- --fleet=vb16
var game
var walk
var family:="vb16"
var checks:=0
var failures:=0
var shots:=0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fleet="): family=arg.trim_prefix("--fleet=")
	set_meta("imported_fleet",family)
	set_meta("traffic_drive",false)
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: "+message)

func shot(name: String) -> void:
	if DisplayServer.get_name()=="headless" or shots>=10:return
	shots+=1
	walk.update(.016)
	game.cam._process(.016)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.local/walk-length-"+family+"-"+name+".png")

## Breadth-first route over the car's walk grid (ignores doors: they are found by walking).
func route(nav, from: Vector2, goal: Vector2) -> Array:
	var start: Vector2i=nav.cell(from)
	var target: Vector2i=nav.cell(nav.nearest(goal,false,2.0).point)
	var prev:={start:start}
	var queue:=[start];var cursor:=0
	while cursor<queue.size():
		var at: Vector2i=queue[cursor];cursor+=1
		if at==target:break
		for d in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var n: Vector2i=at+d
			if prev.has(n) or not nav.valid(n):continue
			if absf(nav.floor_height(nav.center(n))-nav.floor_height(nav.center(at)))>.21:continue
			prev[n]=at;queue.append(n)
	if not prev.has(target):return []
	var out:=[];var c: Vector2i=target
	while c!=start:out.push_front(nav.center(c));c=prev[c]
	return out

func run() -> void:
	root.size=Vector2i(1280,720)
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;walk=game.walker
	game.set_process(false);game.set_physics_process(false);game.cam.set_process(false)
	game.controller.set_process(false);game.dispatcher.set_process(false)
	for sound in game.train_audio.values():sound.set_process(false)
	game.train.automatic=true
	var Link=load("res://game/gangway_connection.gd")
	if Link.connected_ends(game.tv.formation,0).is_empty():
		# A locomotive has no gangway: start in the first passenger coach.
		game.tv.passenger_coach=game.tv.passenger_coaches()[0];game.tv.passenger_seat=false
		game._enter_passenger()
	check(walk.stand(),"stand at the leading end")
	var first: int=walk.car
	var Doors=load("res://game/passage_doors.gd")
	var n: int=game.tv.cars.size()
	var dir:=1 if walk.car<n/2 else -1
	var last:=n-1 if dir>0 else 0
	var doors_expected:=0
	for c in n:doors_expected+=Doors.doors(game.tv.formation[c].model).size()
	var opened:=0
	var blocked_seen:=0
	var guard:=0
	while walk.car!=last and guard<64:
		guard+=1
		var car: int=walk.car
		var end: int=Link.end_for(game.tv.formation,car,car+dir)
		var join: float=Link.load_profiles()[game.tv.formation[car].model].gangway_join
		# Skip grid cells beyond the join we just arrived through.
		var path:=route(walk.nav,walk.position,Vector2(0,end*(join-.06))).filter(func(p):return absf(p.y)<join-.03 or signf(p.y)==end)
		check(not path.is_empty(),"route to the gangway in car %d" % car)
		if path.is_empty():break
		var k:=0
		var idle:=0
		while k<path.size() and walk.car==car and walk.bridge.is_empty():
			var wp: Vector2=path[k]
			if walk.position.distance_to(wp)<.015:k+=1;idle=0;continue
			var d: Vector2=(wp-walk.position).limit_length(.02)
			game.cam._look=Vector2(atan2(-d.x,-d.y),0)
			var before: Vector2=walk.position
			walk.move_inside(d)
			if walk.position.distance_to(before)>.001:idle=0;continue
			idle+=1
			if idle<3:continue
			# Stopped: it must be a closed sliding door that we can open.
			game.cam._look=Vector2(atan2(-d.x,-d.y),0)
			var target: Dictionary=walk._interaction()
			check(target.get("kind","")=="passage_door","walker in car %d at %s stopped by %s" % [car,walk.position,target])
			if target.get("kind","")!="passage_door":break
			blocked_seen+=1
			var stand: Vector2=walk.position
			var back: Vector2=stand-d.normalized()*1.4
			var wide: bool=opened==2 and walk.nav.allowed(back)
			if wide:walk.position=back;game.cam._look.y=-.05;await shot("door-closed")
			walk.toggle_door(target.car,target.door);opened+=1
			for i in 4:walk.update(.1)
			if wide:await shot("door-opening")
			for i in 12:walk.update(.1)
			if wide:await shot("door-open")
			walk.position=stand;game.cam._look.y=0
			idle=0
		if walk.car==car and walk.bridge.is_empty():
			for i in 80:
				walk.move_inside(Vector2(0,end*.02))
				if not walk.bridge.is_empty() or walk.car!=car:break
		while not walk.bridge.is_empty():
			walk.move_inside(Vector2(-walk.bridge.lateral*.2,.02))
		check(walk.car==car+dir,"crossed from car %d to %d (now %d)" % [car,car+dir,walk.car])
		if walk.car!=car+dir:break
	check(walk.car==last,"reached the far end of the train")
	# Doors facing the walk direction: every car has one on the route except where
	# the route enters from the cab side. All encountered doors were closed first.
	check(blocked_seen==opened and (doors_expected==0 or opened>=n-1-first),"opened %d of %d saloon doors on the way" % [opened,doors_expected])
	# Closing behind: the last opened door can be shut again from outside the doorway.
	print("Walk length %s: %.1f m, %d doors opened, %d checks, %d failures" % [family,walk.walked_metres,opened,checks,failures])
	quit(1 if failures else 0)
