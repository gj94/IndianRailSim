extends RefCounted
## Junction route indicators (display only): sim/route_feathers.gd.
const Feathers := preload("res://sim/route_feathers.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

## Trains run along +X (driver's left is -Z). Point J leads left to B1 (reverse),
## point K further on leads left again to B2; the straight road ends at M.
func fixture() -> RailWorld:
	var w := RailWorld.new();var g := w.graph
	w.scenery.geographic = true
	g.add_node("s", Vector3.ZERO);g.add_node("J", Vector3(500,0,0));g.add_node("K", Vector3(700,0,0))
	g.add_node("m", Vector3(1200,0,0));g.add_node("b1", Vector3(1000,0,-60));g.add_node("b2", Vector3(1200,0,-60))
	g.add_edge("T","s","J");g.add_edge("M1","J","K");g.add_edge("B1","J","b1")
	g.add_edge("M2","K","m");g.add_edge("B2","K","b2")
	g.add_switch("J","T","M1","B1");g.add_switch("K","M1","M2","B2")
	w.add_signal("S1","T",1)
	w.add_signal("S2","B1",-1)
	return w

func test_straight_road_shows_no_feather_and_diverging_roads_lean_to_their_side():
	var w := fixture()
	if not Feathers.for_route(w,"S1","BUFFER:m").is_empty():return "Feather on the straight road"
	var f1 := Feathers.for_route(w,"S1","BUFFER:b1")
	var f2 := Feathers.for_route(w,"S1","BUFFER:b2")
	if f1.get("side")!="left" or f1.get("position")!=1 or f1.get("switch")!="J":return "Nearest divergence %s" % f1
	if f2.get("side")!="left" or f2.get("position")!=2 or f2.get("switch")!="K":return "Second divergence %s" % f2
	if Feathers.arms(w,"S1")!=[{side="left",position=1},{side="left",position=2}] and Feathers.arms(w,"S1")!=[{side="left",position=2},{side="left",position=1}]:return "Arms %s" % [Feathers.arms(w,"S1")]
	return is_equal_approx(f1.distance,10.0) and is_equal_approx(f2.distance,210.0)

func test_side_follows_the_geometry_not_the_names():
	var w := fixture()
	# Mirror the world: the same points now lead to the driver's right.
	for id in w.graph.nodes:w.graph.nodes[id].pos.z*=-1
	for id in w.graph.edges:
		var e: Dictionary=w.graph.edges[id]
		for i in e.points.size():e.points[i].z*=-1
	w._feather_cache.clear()
	return Feathers.for_route(w,"S1","BUFFER:b1").get("side")=="right" and Feathers.side_of(w.graph,"K")=="right"

func test_trailing_through_reversed_points_shows_no_feather():
	var w := fixture()
	var options: Array=w.route_options("S2")
	if options.is_empty():return "No route from S2"
	for o in options:
		if not Feathers.for_route(w,"S2",o.destination).is_empty():return "Feather on a trailing move"
	return true

func test_lit_only_while_the_signal_is_off():
	var w := fixture()
	if not Feathers.lit(w,"S1").is_empty():return "Lit before any route"
	var r:=w.set_route("S1","BUFFER:b1")
	if not r.ok:return r.reason
	if w.aspect("S1")==RailWorld.Aspect.RED:return "Signal did not clear"
	if Feathers.lit(w,"S1").get("side")!="left":return "Not lit with the route set"
	w.set_signal("S1",false)
	if w.aspect("S1")!=RailWorld.Aspect.RED:return "Signal did not return to danger"
	return Feathers.lit(w,"S1").is_empty()

## On the shipped map: every feather is well formed, most signals with points
## have one, and asking changes nothing in the railway.
func test_kerala_feathers_are_well_formed_and_read_only():
	var w: RailWorld=Kerala.build()
	var points_before:=[];for id in w.graph.switches:points_before.append(w.graph.switches[id].reversed)
	var cleared_before:=[];for id in w.signals:cleared_before.append(w.signals[id].cleared)
	var count:=0
	for sid in w.signals:
		for o in w.route_options(sid):
			var f:=Feathers.for_route(w,sid,o.destination)
			if f.is_empty():continue
			count+=1
			if not f.side in ["left","right"] or f.position<1 or f.position>Feathers.MAX_POSITION:return "Bad feather %s %s" % [sid,f]
			var sw: Dictionary=w.graph.switches[f.switch]
			if not o.edges.any(func(e):return e.switch==f.switch and e.edge==sw.reverse):return "Feather point not reversed on the route %s" % sid
	var points_after:=[];for id in w.graph.switches:points_after.append(w.graph.switches[id].reversed)
	var cleared_after:=[];for id in w.signals:cleared_after.append(w.signals[id].cleared)
	if points_after!=points_before or cleared_after!=cleared_before:return "Feathers changed the railway"
	return true if count>1000 else "Only %d diverging routes" % count
