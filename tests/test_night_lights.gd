extends RefCounted
## Night pass, 5 December 2026: the headlight lights the track, not the trees;
## far trains show their lamps from one batch.
const NightLights := preload("res://game/train_night_lights.gd")
const FarLights := preload("res://game/far_train_lights.gd")

func _lamp() -> Array:
	var car:=Node3D.new()
	var lamp: SpotLight3D=NightLights.headlight(car,0.0,false)
	return [car,lamp,lamp.get_node("HeadlightFlood")]

func test_headlight_beam_is_narrow_and_the_flood_stays_below_the_tree_crowns():
	var made:=_lamp()
	var lamp: SpotLight3D=made[1];var flood: SpotLight3D=made[2]
	# The main beam: a narrow pencil, just dipped onto the track.
	var ok: bool=lamp.spot_angle<=NightLights.BEAM_HALF_ANGLE+.01 and lamp.rotation.x<0.0 and lamp.rotation.x>-.05
	# The flood's cone tops out about level with the lamp, and it reaches no further than about 75 m.
	var top: float=deg_to_rad(flood.spot_angle)+lamp.rotation.x+flood.rotation.x
	ok=ok and top<=.05 and flood.spot_range<=80.0   # within 3 degrees of level; its soft edge leaves that dark
	# No new shadow-casting light: only the main beam may cast one.
	ok=ok and not flood.shadow_enabled
	made[0].free()
	return ok if ok else "beam %.1f deg, flood top %.3f rad, range %.0f" % [lamp.spot_angle,top,flood.spot_range]

func test_projector_only_with_the_shadow_that_draws_it():
	# Godot 4.7 lights nothing through a projector of a lamp that casts no shadow.
	var made:=_lamp()
	var lamp: SpotLight3D=made[1]
	var was: float=NightLights._night
	NightLights.set_night(1.0)
	var ok: bool=lamp.shadow_enabled and lamp.light_projector!=null
	NightLights.set_near(lamp,false)
	ok=ok and not lamp.shadow_enabled and lamp.light_projector==null
	NightLights.set_near(lamp,true)
	ok=ok and lamp.shadow_enabled and lamp.light_projector!=null
	NightLights.set_night(0.0)
	ok=ok and not lamp.shadow_enabled and lamp.light_projector==null
	NightLights.set_night(was)
	made[0].free()
	return ok

func test_beam_pattern_is_dark_above_the_cut_off_and_off_the_track():
	var image: Image=NightLights._beam_pattern().get_image()
	var n: int=image.get_width()
	var centre: float=image.get_pixel(n/2,n/2+1).r
	var above: float=image.get_pixel(n/2,n/4).r          # well above the axis: tree crowns
	var aside: float=image.get_pixel(n/2+n*3/8,n/2+1).r  # about 9 degrees off the track
	return centre>.8 and above<.02 and aside<.1

func test_far_lamps_pick_the_nearest_trains_without_a_model():
	var world:=RailWorld.new()
	world.graph.add_node("a",Vector3.ZERO)
	world.graph.add_node("b",Vector3(20000,0,0))
	world.graph.add_edge("main","a","b")
	world.trains.clear()
	for i in 40:
		var t:=Train.new("T%d" % i,100.0)
		world.place_train(t,"main",400.0+i*400.0,1)
		t.lifecycle="active"
		world.trains[t.id]=t
	var views:={"T0":null}
	var ids: Array[String]=FarLights.pick(world,views,Vector3.ZERO,FarLights.RANGE)
	# Drawn trains show their own lamps; beyond RANGE nothing; nearest first; bounded.
	var ok: bool=not ids.has("T0") and ids.size()<=FarLights.MAX_TRAINS and ids[0]=="T1"
	for id in ids:ok=ok and world.graph.position("main",world.trains[id].head_s).x<FarLights.RANGE
	return ok

func test_far_lamps_draw_head_and_tail_from_one_batch():
	var world:=RailWorld.new()
	world.graph.add_node("a",Vector3.ZERO)
	world.graph.add_node("b",Vector3(9000,0,0))
	world.graph.add_edge("main","a","b")
	world.trains.clear()
	var t:=Train.new("T1",200.0)
	world.place_train(t,"main",3000.0,-1)
	t.lifecycle="active"
	world.trains[t.id]=t
	var head: Transform3D=FarLights.lamp_pose(world.graph,t,0.0,Vector3.ZERO)
	var tail: Transform3D=FarLights.lamp_pose(world.graph,t,t.length,Vector3.ZERO)
	# Facing -x along the track: the headlight points -x, the tail lamp +x, 200 m apart.
	var ok: bool=(-head.basis.z).normalized().x<-.99 and (-tail.basis.z).normalized().x>.99
	ok=ok and absf(head.origin.x-3000.0)<.01 and absf(tail.origin.x-3200.0)<.01 and head.origin.y>tail.origin.y
	# One batch: the far lamps are one MultiMesh, made once.
	var far:=FarLights.new()
	far._ready()
	ok=ok and far.get_child_count()==1 and far.multimesh.instance_count==FarLights.MAX_TRAINS*2
	far.free()
	return ok if ok else "head %s tail %s" % [head,tail]
