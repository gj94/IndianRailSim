extends RefCounted
## Level-crossing gates (game/level_crossing_view.gd, data/terrain/level_crossings.json):
## the shipped sites are well formed, and the barriers close for a train coming along the
## crossing's own track and stay up for one far off or on a line alongside.
const Gates := preload("res://game/level_crossing_view.gd")

func _world() -> RailWorld:
	var w:=RailWorld.new();var g:=w.graph
	g.add_node("a",Vector3.ZERO);g.add_node("b",Vector3(3000,0,0))
	g.add_node("c",Vector3(0,0,60));g.add_node("d",Vector3(3000,0,60))
	g.add_edge("L","a","b");g.add_edge("P","c","d")
	return w

func _crossing(at: float) -> Dictionary:
	var assembly:=Node3D.new()
	var job:={span=0.0,width=5.5,lodge=[4.0,7.0]}
	var batch:=preload("res://game/geographic_mesh.gd").new()
	var pivots:=Gates.build(assembly,batch,job)
	return {node=assembly,entry={pivots=pivots,point=Vector2(at,0),track=Vector2(1,0)}}

func _train(w: RailWorld, edge: String, s: float, speed: float) -> Train:
	var t:=Train.new("T%d" % w.trains.size(),200.0)
	w.place_train(t,edge,s,1);t.speed=speed;w.trains[t.id]=t
	return t

func _settle(crossings: Dictionary, w: RailWorld) -> void:
	for i in 20:Gates.refresh(crossings,w)

func _closed(entry: Dictionary) -> bool:
	return entry.pivots.all(func(p):return is_zero_approx(p.rotation.z))

func _open(entry: Dictionary) -> bool:
	return entry.pivots.all(func(p):return is_equal_approx(p.rotation.z,float(p.get_meta("open"))))

func test_shipped_sites_are_well_formed():
	var jobs:=Gates.jobs()
	if jobs.size()<200:return "Only %d crossings" % jobs.size()
	var ids:={}
	var boards:=0
	for job: Dictionary in jobs:
		if ids.has(job.id):return "Duplicate "+job.id
		ids[job.id]=true
		if job.item=="whistle_board":boards+=1;continue
		if absf(job.road.length()-1.0)>.01 or job.width<2.0 or job.span<0:return "Bad site %s" % job
	return true if boards>100 else "Only %d W/L boards" % boards

func test_barriers_close_for_an_approaching_train_and_rise_after_it():
	var w:=_world();var x:=_crossing(1500.0)
	var crossings:={lc=x.entry}
	var t:=_train(w,"L",1000.0,20.0)
	_settle(crossings,w)
	var result: Variant=true
	if not _closed(x.entry):result="Open with a train 500 m away"
	else:
		w.place_train(t,"L",1600.0,1)   # the head 100 m past, its 200 m body still on it
		_settle(crossings,w)
		if not _closed(x.entry):result="Opened under the train"
		else:
			w.place_train(t,"L",1900.0,1)
			_settle(crossings,w)
			if not _open(x.entry):result="Still down after the train has gone"
	x.node.free()
	return result

func test_a_far_train_or_one_on_another_line_leaves_them_up():
	var w:=_world();var x:=_crossing(1500.0)
	var crossings:={lc=x.entry}
	_train(w,"L",200.0,20.0)      # 1.3 km off
	_train(w,"P",1450.0,20.0)     # 60 m away, on the line alongside
	_settle(crossings,w)
	var result: Variant=true
	if not _open(x.entry):result="Closed for a train that is not coming"
	x.node.free()
	return result

## A road crossing a double line at 40°, with the map's span missing the second track:
## the fitted gates, their posts and the closed booms stand clear of both tracks, with
## both tracks between the gates and the deck over both.
func test_gates_fit_clear_of_every_track_on_a_skewed_crossing():
	var w:=RailWorld.new();var g:=w.graph
	g.add_node("a",Vector3(-500,0,0));g.add_node("b",Vector3(500,0,0))
	g.add_node("c",Vector3(-500,0,4.5));g.add_node("d",Vector3(500,0,4.5))
	g.add_edge("U","a","b");g.add_edge("D","c","d")
	var tracks:=preload("res://game/scenery_clearance.gd").new(g)
	var road:=Vector3(cos(deg_to_rad(40.0)),0,sin(deg_to_rad(40.0)))
	var job:={point=Vector3.ZERO,forward=road,width=5.5,span=0.0,lodge=[]}
	Gates.fit(job,tracks)
	var basis:=Basis.looking_at(road,Vector3.UP)
	var half:=5.5*.5+.7
	for spot: Dictionary in Gates.gate_spots(job):
		for i in 9:
			var p: Vector3=basis*Vector3(lerpf(-half,half,i/8.0),0,spot.z)
			if absf(p.z)<Gates.GATE_CLEAR-.01 or absf(p.z-4.5)<Gates.GATE_CLEAR-.01:return "Gate at z=%.2f fouls a track (%.2f m off)" % [spot.z,minf(absf(p.z),absf(p.z-4.5))]
	# The second track crosses the road about 7 m along it: inside the gates and under the deck.
	var second: float=-4.5/sin(deg_to_rad(40.0))
	var zs: Array=Gates.gate_spots(job).map(func(s):return s.z)
	if second<zs.min() or second>zs.max():return "The second track (z=%.1f) is outside the gates %s" % [second,zs]
	if second<job.deck[0] or second>job.deck[1]:return "No deck over the second track: %s" % [job.deck]
	return true

func test_shipped_crossings_have_fitted_gates():
	for job: Dictionary in Gates.jobs():
		if job.item!="level_crossing":continue
		if not job.has("gates") or job.gates.size()!=2:return "No fitted gates at "+job.id
	return true

## The deck, panels and check rails are the only things within GATE_CLEAR of a track
## centre, and they never rise above the rail top (local .70): nothing stands in the
## train's path. A double line crossed at 40°, with the gates fitted to it.
func test_nothing_rises_into_the_train_path_on_a_skewed_double_line():
	var w:=RailWorld.new();var g:=w.graph
	g.add_node("a",Vector3(-500,0,0));g.add_node("b",Vector3(500,0,0))
	g.add_node("c",Vector3(-500,0,4.5));g.add_node("d",Vector3(500,0,4.5))
	g.add_edge("U","a","b");g.add_edge("D","c","d")
	var tracks:=preload("res://game/scenery_clearance.gd").new(g)
	var road:=Vector3(cos(deg_to_rad(40.0)),0,sin(deg_to_rad(40.0)))
	var job:={point=Vector3.ZERO,forward=road,width=5.5,span=0.0,lodge=[4.0,9.0],track=Vector2(1,0)}
	Gates.fit(job,tracks)
	if (job.rails as Array).size()!=2:return "Expected two tracks across the road, got %s" % [job.rails]
	var assembly:=Node3D.new()
	var batch:=preload("res://game/geographic_mesh.gd").new()
	var pivots:=Gates.build(assembly,batch,job)
	for piece: Callable in assembly.get_meta("later",[]):piece.call(batch)
	var basis:=Basis.looking_at(road,Vector3.UP)
	var result: Variant=true
	var panels:=0
	for kind: String in batch.surfaces:
		var arrays: Array=(batch.surfaces[kind] as SurfaceTool).commit_to_arrays()
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			var p:=basis*Vector3(v.x,0,v.z)
			var near:=minf(absf(p.z),absf(p.z-4.5))
			if kind=="lc_panel" and near<.7:panels+=1
			if near<Gates.GATE_CLEAR-.01 and v.y>.701:result="%s at %.2f m from a track rises to %.2f" % [kind,near,v.y];break
		if result is String:break
	for holder in assembly.get_children():
		if holder.has_meta("batch") and not holder in pivots:
			for kind: String in holder.get_meta("batch").surfaces:
				for v: Vector3 in (holder.get_meta("batch").surfaces[kind] as SurfaceTool).commit_to_arrays()[Mesh.ARRAY_VERTEX]:
					var p:=basis*Vector3(v.x,0,v.z)
					if minf(absf(p.z),absf(p.z-4.5))<Gates.GATE_CLEAR-.01:result="Road lamp within the gauge"
	assembly.free()
	if result is String:return result
	return true if panels>0 else "No RCC panels over the tracks"

## A crossing built before the file knew its tracks still gets a deck, and its lamps and
## lamp post are handed back for refresh().
func test_old_rows_build_and_hand_back_lamps():
	var x:=_crossing(0.0)
	var lamps: Array=x.node.get_meta("lamps",[])
	for piece: Callable in x.node.get_meta("later",[]):piece.call(preload("res://game/geographic_mesh.gd").new())
	var light=x.node.get_meta("light",null)
	var result: Variant=true if (lamps.size()==2 and light is OmniLight3D) else "Lamps %s, light %s" % [lamps,light]
	x.node.free()
	return result

const Boards := preload("res://game/level_crossing_boards.gd")

## Two one-way lines 4.5 m apart (trains run on the left: +X on the line at z=0, -X on the
## line at z=4.5), each in two edges so the walk back from the crossing passes a node
## against the line's direction: one W/L board for each way, 600 m before the crossing,
## on the driver's left.
func test_whistle_boards_stand_600_m_back_on_the_drivers_left_of_a_double_line():
	var w:=RailWorld.new();var g:=w.graph
	g.add_node("a",Vector3(0,0,0));g.add_node("m",Vector3(1000,0,0));g.add_node("b",Vector3(3000,0,0))
	g.add_node("c",Vector3(3000,0,4.5));g.add_node("n",Vector3(2000,0,4.5));g.add_node("d",Vector3(0,0,4.5))
	g.add_edge("U1","a","m",[],30.0,1);g.add_edge("U2","m","b",[],30.0,1)
	g.add_edge("D1","c","n",[],30.0,1);g.add_edge("D2","n","d",[],30.0,1)
	var boards: Array=Boards.new(g).boards(Vector2(1500,2.25),Vector2(0,1),8.0)
	if boards.size()!=2:return "Expected two boards, got %s" % [boards]
	var up: Dictionary={};var down: Dictionary={}
	for b: Dictionary in boards:
		if b.forward[0]>.9:up=b
		elif b.forward[0]<-.9:down=b
	if up.is_empty() or down.is_empty():return "Boards do not face both ways: %s" % [boards]
	if absf(up.point[0]-900.0)>1.0 or up.point[2]>-3.0 or up.point[2]<-6.5:return "Up board at %s" % [up.point]
	if absf(down.point[0]-2100.0)>1.0 or down.point[2]<7.5 or down.point[2]>11.0:return "Down board at %s" % [down.point]
	return true

## A single line: a board each way, one on each side of the track.
func test_whistle_boards_on_a_single_line_stand_either_side():
	var w:=RailWorld.new();var g:=w.graph
	g.add_node("a",Vector3(0,0,0));g.add_node("b",Vector3(3000,0,0))
	g.add_edge("S","a","b")
	var boards: Array=Boards.new(g).boards(Vector2(1500,0),Vector2(.6,.8),8.0)
	if boards.size()!=2:return "Expected two boards, got %s" % [boards]
	var sides:=boards.map(func(b):return signf(b.point[2])*signf(b.forward[0]))
	# Left of a train running +X is -Z; running -X, +Z.
	return true if (sides==[-1.0,-1.0]) else "Boards not on the drivers' left: %s" % [boards]

## No board on a platform road: the walk back ends in a station, so the board comes nearer.
func test_whistle_board_moves_nearer_rather_than_onto_a_platform():
	var w:=RailWorld.new();var g:=w.graph
	g.add_node("a",Vector3(0,0,0));g.add_node("p",Vector3(800,0,0));g.add_node("q",Vector3(1000,0,0));g.add_node("b",Vector3(3000,0,0))
	g.add_edge("X_Y_U1","p","q");g.add_edge("X_P1","a","p");g.add_edge("X_Y_U2","q","b")
	var boards: Array=Boards.new(g).boards(Vector2(1300,0),Vector2(0,1),8.0)
	for b: Dictionary in boards:
		if b.point[0]<800.0:return "Board on the platform road at %s" % [b.point]
	var up:=boards.filter(func(b):return b.forward[0]>0)
	if up.is_empty():return "No board for trains running +X"
	return true if (up[0].point[0]>=800.0 and up[0].point[0]<=1100.0) else "Up board at %s" % [up[0].point]

## Approach furniture follows the mapped road where it bends, and stands nowhere on a side
## where the map has no road.
func test_approach_items_follow_the_mapped_road():
	var job:={span=0.0,width=4.5,lodge=[],approaches=[[],[[0,2],[0,10],[6,18],[14,24],[22,30]]]}
	var deck=Gates._deck(job,Callable())
	if not deck.frame(-1,10.0).is_empty():return "Furniture placed on a side with no road"
	var item: Dictionary=deck.frame(1,20.0)
	if item.is_empty():return "No place 20 m along a 34 m road"
	var at: Vector2=Gates._at(item,0.0,0.0)
	# 20 m along: past the bend at (0, 10), on the leg towards (6, 18).
	if at.distance_to(Vector2(6,18))>.5:return "Item at %s, not on the road" % at
	var across: Vector3=(item.turn as Basis)*Vector3(1,0,0)
	if absf(Vector2(across.x,across.z).dot(Vector2(6,8)/10.0))>.01:return "Item not square to the road"
	return true if deck.frame(1,50.0).is_empty() else "Placed beyond the end of the mapped road"

## The ramp from the deck down to the road is laid along the road, also where that turns off right behind the gate
## (it ran on straight across the grass), and what stands on it stands at its height.
func test_a_ramp_follows_a_road_that_turns_off():
	var side:=[];for k in 20:side.append([-minf(12.0,maxf(0.0,k-3)*1.2),2.0+minf(k,3)*2.0+maxf(0.0,k-3)*1.6,-1.0])
	var straight:=[];for k in 20:straight.append([0.0,-2.0-2.0*k,-1.0])
	var deck=Gates._deck({span=0.0,width=4.5,lodge=[],approaches=[straight,side]},Callable())
	if deck.bends(-1) or not deck.bends(1):return "Bent: %s %s" % [deck.bends(-1),deck.bends(1)]
	var ramp: Dictionary=deck.ramps[1]
	var start: float=deck.on(0,float(ramp.edge)).y
	for k in 5:
		var at: Vector2=deck.ramp_at(1,0.0,k*.25);var want: Vector2=deck.frame(1,start+float(ramp.length)*k*.25).at
		if at.distance_to(want)>.01:return "%.0f %% down the ramp: %s, the road at %s" % [k*25.0,at,want]
		var y: float=deck.surface(at);var due:=lerpf(Gates.DECK_TOP,-.92,smoothstep(0.0,1.0,k*.25))
		if absf(y-due)>.06:return "%.2f high at %.0f %% of the ramp, not %.2f" % [y,k*25.0,due]
	if absf(deck.ramp_at(1,2.0,0.0).distance_to(deck.on(2.0,float(ramp.edge))))>.02:return "The ramp leaves the deck's edge"
	var foot: Vector2=deck.ramp_at(1,0.0,1.0);var count:=0;var bent:=0
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(Gates.PATH)).crossings:
		var d=Gates._deck({span=float(row.span),width=float(row.width),lodge=[],deck=row.deck,rails=row.rails,approaches=row.approaches},Callable())
		for s in [-1,1]:
			count+=1
			if d.paths.get(s,[]).size()>1 and d.bends(s):bent+=1
	print("Ramps along a bend: %d of %d" % [bent,count])
	return true if absf(foot.x)>2.0 else "The foot at %s" % foot

## The wing wall of a railway bridge right beside a gate does not stand in the gate's road (31543,63817 near Tirur).
func test_no_wing_wall_stands_in_a_gates_road():
	var dress:=preload("res://game/crossing_dressing_bridges.gd");const Sites:=preload("res://game/geographic_level_crossings.gd")
	var site: Dictionary={}
	for cell: Array in Sites.site_cells().values():
		if not cell.is_empty() and cell[0].row.approaches[1].size()>8:site=cell[0];break
	var p: Vector2=site.point-site.road*6.0;var side:=Vector2(-site.road.y,site.road.x)
	var wall:=func(x: float)->bool:
		var a: Vector2=p+side*x;var b: Vector2=a+side*4.0
		return dress.on_gate_road(Vector3(a.x,0,a.y),Vector3(b.x,0,b.y))
	if not wall.call(-2.0):return "A wall across the road stands"
	return true if not wall.call(40.0) else "A wall 40 m off is taken away"
