extends "res://tools/night_light_count.gd"
## tools/look.gd with trains, for judging the light trains give at night.
##   --train=<stock>       a train of that stock (sim/stock/ported_stock.gd CHOICES) standing
##                         with its tail `--tail=<m>` (default 25) past the place, facing on:
##                         cab views look at its tail lamp, side/low/aerial at the train
##   --facing=-1           that train faces the camera instead (its headlight towards the cab)
##   --oncoming=<m>[,<m>]  trains on the other running line, their heads <m> metres past the
##                         place, facing the cab (one per distance)
##   --far-only            the oncoming trains get no model: only the far lamps show them
##                         (game/far_train_lights.gd), as for a train beyond model range
## Same arguments as tools/look.gd otherwise (and the LOOKLIGHTS line with --gpu).
const Stock := preload("res://sim/stock/ported_stock.gd")
const Motion := preload("res://game/train_motion.gd")
var _spawned: Array = []        # [view or null, parent, motion or null]
var _for_place := {}
var _far: Node3D

class Source extends RefCounted:
	var world: RailWorld
	var wv
	var train_views := {}

func _frame(place: Dictionary, view: String) -> bool:
	if _for_place!=place:
		_for_place=place
		_spawn(place)
	for entry in _spawned:
		if entry[2]!=null:entry[2].coordinate_origin=wv.coordinate_origin
		if entry[0]!=null:entry[0].update()
	return super(place,view)

func _spawn(place: Dictionary) -> void:
	for entry in _spawned:
		if entry[0]!=null:world.trains.erase(entry[0].train.id)
		entry[1].queue_free()
	for id in world.trains.keys():
		if str(id).begins_with("ONC"):world.trains.erase(id)
	_spawned.clear()
	if _far==null:
		_far=root.find_child("FarTrainLights",true,false)
		if _far!=null:
			var source:=Source.new();source.world=world;source.wv=wv
			_far.source=source
	var dir: int=int(place.get("dir",int(str(args.get("dir","1")).to_int())))
	var views: Dictionary=_far.source.train_views if _far!=null else {}
	views.clear()
	views["LOOK"]=null   # look.gd's stand-in: no lamps
	if args.has("train"):
		var t:=Train.new("OWN",100.0)
		Stock.configure(t,str(args.train))
		var facing:=int(str(args.get("facing","1")))
		var tail_at: float=float(args.get("tail","25"))
		# Facing on: the head is the train's length beyond its tail. Facing back: the head is nearest.
		var at:=_along(place.edge,place.s,dir,tail_at+t.length if facing>0 else tail_at)
		world.place_train(t,at.edge,at.s,at.dir*facing)
		world.trains[t.id]=t
		_spawned.append(_view(t))
		views[t.id]=_spawned[-1][0]
	if args.has("oncoming"):
		var k:=0
		for text: String in str(args.oncoming).split(",",false):
			var ahead: float=text.to_float()
			var at:=_along(place.edge,place.s,dir,ahead)
			var g: TrackGraph=world.graph
			var p: Vector3=g.position(at.edge,at.s)
			var f: Vector3=g.tangent(at.edge,at.s,at.dir)
			var other:=_other_line(p,at.edge)
			# Single line: the oncoming train stands on the same track.
			if other.is_empty():other={edge=at.edge,s=at.s}
			var d2:=1 if g.tangent(other.edge,other.s,1).dot(f)<0 else -1
			var t:=Train.new("ONC%d" % k,100.0);k+=1
			Stock.configure(t,str(args.get("stock","lhb")))
			world.place_train(t,other.edge,other.s,d2)
			t.lifecycle="active"
			world.trains[t.id]=t
			if args.has("far-only"):
				print("LOOK oncoming %s on %s at %.0f m (far lamps only)" % [t.id,other.edge,ahead])
				continue
			_spawned.append(_view(t))
			views[t.id]=_spawned[-1][0]
			print("LOOK oncoming %s on %s at %.0f m" % [t.id,other.edge,ahead])

func _view(t: Train) -> Array:
	t.lifecycle="active"
	var parent:=Node3D.new();parent.name="Train_"+t.id
	stage.add_child(parent)
	var motion=Motion.new(t,world.graph)
	motion.coordinate_origin=wv.coordinate_origin
	var view=preload("res://game/ported_train_view.gd").new()
	view.motion=motion
	view.build(t,world.graph,parent,wv)
	view.update()
	print("LOOK train %s: %d cars, first at %s (origin %s, head %s)" % [t.id,view.cars.size(),view.cars[0].global_position if not view.cars.is_empty() else Vector3.ZERO,wv.coordinate_origin,world.graph.position(t.path[0].edge,t.head_s)])
	return [view,parent,motion]

## The nearest point on another track than `edge`, within 8 m of `p`.
func _other_line(p: Vector3, edge: String) -> Dictionary:
	var g: TrackGraph=world.graph
	var best:=64.0;var found:={}
	var q:=Vector2(p.x,p.z)
	for id: String in g.edges:
		if id==edge:continue
		var e: Dictionary=g.edges[id]
		var pts: PackedVector3Array=e.points
		for i in range(1,pts.size()):
			var a:=Vector2(pts[i-1].x,pts[i-1].z);var b:=Vector2(pts[i].x,pts[i].z)
			var c:=Geometry2D.get_closest_point_to_segment(q,a,b)
			var d:=q.distance_squared_to(c)
			if d<best:
				best=d
				var t:=0.0 if a.distance_squared_to(b)<.0001 else a.distance_to(c)/a.distance_to(b)
				found={edge=id,s=lerpf(e.cum[i-1],e.cum[i],t)}
	return found
