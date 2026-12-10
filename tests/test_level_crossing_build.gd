extends RefCounted
## A level crossing is built by a builder thread and costs the main thread almost nothing
## when it arrives (game/level_crossing_view.gd build_on_worker(), arrive();
## game/geographic_world.gd _worker, _on_main). docs/crossings-and-bridges.md "Built off the
## main thread".
const Gates := preload("res://game/level_crossing_view.gd")
const Lineside := preload("res://game/lineside_furniture_view.gd")
const Dressing := preload("res://game/crossing_dressing.gd")

var _lineside

func _view():
	if _lineside==null:_lineside=Lineside.new(RailWorld.new())
	return _lineside

## Shipped crossings: the one V011 meets first, and a spread of others.
func _picks(count: int) -> Array:
	var jobs: Array=Gates.jobs().filter(func(j):return j.item=="level_crossing")
	var out:=[]
	for i in range(0,jobs.size(),maxi(1,jobs.size()/count)):out.append(jobs[i])
	return out.slice(0,count)

func _on_thread(job: Dictionary) -> Dictionary:
	var thread:=Thread.new()
	thread.start(Gates.build_on_worker.bind(_view(),job,null))
	return thread.wait_to_finish()

## Every node by class and name (unnamed ones by class), with its vertices and its text:
## what a crossing draws.
func _shape(node: Node) -> Array:
	var out:=[]
	for child in node.find_children("*","",true,false):
		var name:=str(child.name)
		var n:=0
		if child is MeshInstance3D and child.mesh!=null:
			for s in child.mesh.get_surface_count():n+=child.mesh.surface_get_array_len(s)
		out.append("%s %s %d %s" % [child.get_class(),"" if name.begins_with("@") else name,n,child.text if child is Label3D else ""])
	out.sort()
	return out

## The main thread's part (into the tree, then registered with its barriers set) stays far
## under a frame: 21-28 ms on the main thread before (V011, 10 Dec 2026), ~0.2 ms now.
## The bound is generous (a slow or busy test machine), well under the 16.7 ms frame.
func test_main_thread_part_of_a_crossing_stays_small():
	var holder:=Node3D.new()
	Engine.get_main_loop().root.add_child(holder)
	var world:=RailWorld.new()
	var worst:=0.0
	for job in _picks(6):
		var result: Dictionary=_on_thread(job)
		var began:=Time.get_ticks_usec()
		var top: Node=result.node.get_child(0)
		result.node.remove_child(top);holder.add_child(top);result.node.free()
		Gates.arrive(result.crossing,world)
		worst=maxf(worst,(Time.get_ticks_usec()-began)*.001)
	holder.free()
	return worst<4.0 or "Main-thread part of a crossing took %.2f ms" % worst

## A builder's crossing is whole: nothing deferred to the main thread, the lamps, lamp posts'
## lights and barriers handed back, and the same nodes and vertices as one built on the main
## thread (dressing on and off).
func test_a_crossing_built_on_a_builder_is_the_same_and_complete():
	var saved:=OS.get_environment("TRAIN_GAME_NO_CROSSING_DRESSING")
	var result: Variant=true
	for off in ["0","1"]:
		OS.set_environment("TRAIN_GAME_NO_CROSSING_DRESSING",off)
		for job in _picks(3):
			var threaded: Dictionary=_on_thread(job)
			var entry: Dictionary=threaded.crossing
			var main: Dictionary=_view().build(job,null)
			while not (main.crossing.later as Array).is_empty():Gates.finish_later(main.crossing)
			if not (entry.later as Array).is_empty():result="Pieces left for the main thread at %s" % job.id
			elif entry.pivots.size()!=2 or entry.lamps.size()!=2 or (entry.lights as Array).size()!=2:result="Incomplete at %s: %d pivots, %d lamps, %d lights" % [job.id,entry.pivots.size(),entry.lamps.size(),(entry.lights as Array).size()]
			elif _shape(threaded.node)!=_shape(main.node):result="Built differently on a builder at %s (dressing %s)" % [job.id,"off" if off=="1" else "on"]
			threaded.node.free();main.node.free()
			if result is String:break
		if result is String:break
	OS.set_environment("TRAIN_GAME_NO_CROSSING_DRESSING",saved)
	return result

## Thread rules (docs/thread-audit.md): the materials a crossing's builder uses exist before
## any builder starts (made by jobs() on the main thread) and a build on a builder makes none
## of its own; the world hands crossings, and only crossings, of the lineside jobs to builders.
func test_crossing_builders_share_only_materials_made_first():
	Gates.jobs()
	var groove=Gates._groove_material;var skirt=Dressing._skirt_material;var template=Dressing._template
	if groove==null or skirt==null or template.is_empty():return "jobs() left a shared material or the skirt template unmade"
	# Builders one after another (the headless test renderer's mesh table is not thread-safe;
	# the game's renderer's is, and the world runs several at once).
	for job in _picks(2):(_on_thread(job).node as Node).free()
	if Gates._groove_material!=groove or Dressing._skirt_material!=skirt or Dressing._template!=template:return "A builder replaced a shared material"
	if not Gates.off_thread({item="level_crossing"}):return "Crossings are not built off the main thread"
	if Gates.off_thread({item="whistle_board"}) or Gates.off_thread({item="km_post"}):return "Other lineside furniture moved off the main thread"
	var source:=FileAccess.get_file_as_string("res://game/geographic_world.gd")
	if not "\"lineside\": return LevelCrossingView.build_on_worker(lineside,job,data)" in source:return "The world's builders do not build crossings"
	if not "if _on_main(job):" in source:return "The world still builds crossings on the main thread"
	return true

## A crossing that arrives with a train already near has its barriers down from its first
## frame (arrive()), not swinging down from open.
func test_a_crossing_arriving_beside_a_train_is_closed_at_once():
	var w:=RailWorld.new();var g:=w.graph
	g.add_node("a",Vector3.ZERO);g.add_node("b",Vector3(3000,0,0));g.add_edge("L","a","b")
	var t:=Train.new("T",200.0);w.place_train(t,"L",1300.0,1);t.speed=20.0;w.trains[t.id]=t
	var assembly:=Node3D.new()
	var pivots:=Gates.build(assembly,preload("res://game/geographic_mesh.gd").new(),{span=0.0,width=5.5,lodge=[4.0,7.0]})
	var entry:={pivots=pivots,point=Vector2(1500,0),track=Vector2(1,0)}
	Gates.arrive(entry,w)
	var closed:=pivots.all(func(p):return is_zero_approx(p.rotation.z))
	assembly.free()
	return closed or "Barriers not down on arrival beside a train"
