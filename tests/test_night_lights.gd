extends RefCounted
## Night pass, 5 December 2026: the headlight lights the track, not the trees;
## far trains show their lamps from one batch.
const NightLights := preload("res://game/train_night_lights.gd")
const FarLights := preload("res://game/far_train_lights.gd")

func _lamp() -> Array:
	var car:=Node3D.new()
	var lamp: SpotLight3D=NightLights.headlight(car,0.0,false)
	return [car,lamp,lamp.get_node("HeadlightFlood")]

## The real figure (docs/headlights.md): RDSO asks 3.2 lux on the track 305 m ahead. Godot's lamp
## gives energy x (1 - (d / range)^4)^2 / d^2, times the projector, on its axis.
func test_headlight_gives_the_railways_own_light_on_the_track():
	var was: float=NightLights._night
	NightLights.set_night(1.0)
	var made:=_lamp()
	var lamp: SpotLight3D=made[1];var flood: SpotLight3D=made[2]
	var d:=NightLights.AIM
	var fade:=pow(1.0-pow(d/lamp.spot_range,4.0),2.0)
	var lux:=lamp.light_energy/NightLights.NIGHT_EXPOSURE*fade/(d*d)
	var ok: bool=absf(lux-3.2)<.1 and lamp.spot_attenuation==2.0 and flood.spot_attenuation==2.0
	# The axis meets the rails there, whatever the lamp's height.
	ok=ok and absf(lamp.position.y-tan(-lamp.rotation.x)*d)<.01
	# Dim is weaker and points lower.
	var bright: float=lamp.rotation.x
	NightLights.set_mode(lamp,1)
	ok=ok and lamp.rotation.x<bright-.02 and lamp.light_energy<NightLights.beam_energy(2)*.5
	# No second light casts a shadow, and the wide light stays short.
	ok=ok and not flood.shadow_enabled and flood.spot_range<=80.0
	# By day it is as nothing beside the sun, even ten metres ahead.
	NightLights.set_night(0.0)
	ok=ok and NightLights.beam_energy(2)/100.0<.1
	NightLights.set_night(was)
	made[0].free()
	return ok if ok else "%.2f lux at %.0f m" % [lux,d]

## Every vehicle that can lead shines from the lamps on its own model, both ends.
func test_every_headlight_stands_at_the_lamps_of_its_model():
	var Places:=preload("res://game/headlamp_places.gd")
	var Stock:=preload("res://sim/stock/ported_stock.gd")
	var wrong:=[]
	for choice: String in Stock.CHOICES:
		var cars:=Stock.formation(choice)
		for entry: Dictionary in [cars[0],cars[-1]]:
			if cars.size()>1 and entry==cars[-1] and not Places.PLACES.has(entry.model):continue # (a hauled train's last coach)
			if not Places.PLACES.has(entry.model):wrong.append("%s: no place"%entry.model)
	for model: String in Places.PLACES:
		var lenses:=_lenses(model)
		for end: String in Places.PLACES[model]:
			var place: Array=Places.PLACES[model][end]
			# The lamp's glass lies round the place: as much above as below it.
			var box:=AABB();var count:=0
			for p: Vector3 in lenses:
				if absf(p.y-float(place[0]))>.16 or absf(p.z-float(place[1]))>.2 or (absf(p.x)>.35 and model!="vb_dtc"):continue
				box=AABB(p,Vector3.ZERO) if count==0 else box.expand(p)
				count+=1
			if count<24 or absf(box.get_center().y-float(place[0]))>.06:wrong.append("%s %s: %d points of glass round %s, middle at %.2f"%[model,end,count,str(place),box.get_center().y])
	return true if wrong.is_empty() else ", ".join(wrong)

## The points of a model's lamp glasses, in the car's frame.
func _lenses(model: String) -> Array:
	var root: Node3D=load("res://assets/models/ported/%s.glb"%model).instantiate()
	var out:=[]
	for mesh: MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
		if "INTERIOR" in str(mesh.name) or "PANTO" in str(mesh.name):continue
		var xf:=Transform3D.IDENTITY;var n: Node=mesh
		while n!=null and n!=root:
			if n is Node3D:xf=(n as Node3D).transform*xf
			n=n.get_parent()
		for s in mesh.mesh.get_surface_count():
			var m:=mesh.mesh.surface_get_material(s)
			var name:=m.resource_name.to_lower() if m!=null else ""
			if not ("headlamp" in name or "lamp_white" in name or name.ends_with("vb02_emissive") or "moulded_optical_glass" in name):continue
			for v in (mesh.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):out.append(xf*v)
	root.free()
	return out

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

## The beam is round, as a reflector's: half its strength 2.3 degrees off the axis, about a
## hundredth at 7.5 with the wide light added, and nothing at the cone's edge.
func test_beam_pattern_is_a_reflectors():
	var image: Image=NightLights._beam_pattern().get_image()
	var n: int=image.get_width()
	var t:=tan(deg_to_rad(NightLights.BEAM_HALF_ANGLE))
	var at:=func(off: float,up: bool)->float:
		var k:=int(n*.5+n*.5*tan(deg_to_rad(off))/t)
		return image.get_pixel(n/2,n-1-k).srgb_to_linear().r if up else image.get_pixel(k,n/2).srgb_to_linear().r
	var half: float=at.call(2.3,false)
	var up: float=at.call(2.3,true)
	var aside: float=at.call(7.5,false)
	var ok: bool=at.call(0.0,false)>.95 and absf(half-.5)<.08 and absf(up-half)<.05 and aside>.004 and aside<.013 and at.call(11.8,false)<.002
	return ok if ok else "half %.2f up %.2f at 7.5 %.4f" % [half,up,aside]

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

## The Vande Bharat's headlamps are either side of its nose (the user, 7 December 2026: "VBs
## only have lights on either side"): the lamp clusters are found on the model, the glare and the
## beam's glow in the rain come from them, and the light itself stays on the centre line.
func test_vande_bharat_lamps_shine_from_either_side():
	var View := preload("res://game/ported_train_view.gd")
	var car := Node3D.new()
	var model: Node3D = (load("res://assets/models/ported/vb_dtc.glb") as PackedScene).instantiate()
	car.add_child(model)
	var heads := []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for s in mesh.mesh.get_surface_count():
			if View.is_head_lamp(mesh.mesh.surface_get_material(s)): heads.append({node = mesh, surface = s})
	var sides: Dictionary = View.lamp_sides("vb_dtc", heads, car)
	var front: Array = sides.get("front", [])
	if front.size() != 2: car.free(); return "vb_dtc: lamp clusters found %s" % str(sides)
	if absf(front[0].x + 1.3) > 0.15 or absf(front[1].x - 1.3) > 0.15: car.free(); return "vb_dtc lamps at x %.2f, %.2f (want about -1.3 and 1.3)" % [front[0].x, front[1].x]
	var lamp: SpotLight3D = NightLights.headlight(car, -11.7, false, front)
	var glares := lamp.find_children("HeadlightGlare*", "", false, false)
	var glows: Array = lamp.get_meta("glows", [])
	var centre := lamp.position.x
	car.free()
	if glares.size() != 2: return "%d glares, want 2" % glares.size()
	if glows.size() != 2 or absf(absf(float(glows[0].x)) - 1.3) > 0.15: return "beam glows from %s" % str(glows)
	if absf(centre) > 0.01: return "The light left the centre line (%.2f)" % centre
	# A train with its lamp on the centre line keeps one glare and no glows.
	var plain := Node3D.new()
	var one: SpotLight3D = NightLights.headlight(plain, 0.0, false)
	var single := one.find_children("HeadlightGlare*", "", false, false).size()
	var has_glows := one.has_meta("glows")
	plain.free()
	if single != 1 or has_glows: return "A centre lamp: %d glares, glows %s" % [single, has_glows]
	return true

## A lamp's glint in the wet (weather_reflections.gd) follows the way it points: full head on, none
## from a lamp pointing away (your own train's headlights laid a white sheet over the wet ballast
## ahead, the user, 7 December 2026).
func test_a_lamp_pointing_away_does_not_glint_in_the_wet():
	var Reflections := preload("res://game/weather_reflections.gd")
	var car := Node3D.new()
	var lamp: SpotLight3D = NightLights.headlight(car, 0.0, false)
	var glare: Node3D = lamp.find_children("HeadlightGlare*", "", false, false)[0]
	# The lamp points along -z; the eye in front of it (oncoming) and beside and behind it (head out).
	var oncoming := Reflections.lamp_facing(glare, Vector3(0, 0, -80))
	var head_out := Reflections.lamp_facing(glare, Vector3(1.6, 0.4, 2.0))
	var side_on := Reflections.lamp_facing(glare, Vector3(40, 0, 0))
	car.free()
	if oncoming < .99: return "Head on: %.2f" % oncoming
	if head_out > .01: return "Your own lamp, from head out: %.2f" % head_out
	if side_on > .5: return "Side on: %.2f" % side_on
	return true

## By day a headlight lights a tunnel as at night, and none of it falls on the land beyond the mouth.
func test_in_a_tunnel_by_day_the_beam_is_the_nights():
	var Tunnels := preload("res://game/geographic_tunnels.gd")
	var kept: Dictionary = Tunnels.bores
	Tunnels.bores = {"t": {box = Rect2(-10, -210, 20, 220), half = 3.4, line = PackedVector3Array([Vector3(0, 5, 0), Vector3(0, 5, -100), Vector3(0, 5, -200)])}}
	var ahead := Vector3(0, 0, -1)
	var way: Vector2 = Tunnels.depth(Vector3(0, 7, -60), ahead)
	var back: Vector2 = Tunnels.depth(Vector3(0, 7, -60), -ahead)
	var ok := way.is_equal_approx(Vector2(60, 140)) and back.is_equal_approx(Vector2(140, 60))
	for outside in [Vector3(0, 7, 5), Vector3(0, 7, -205), Vector3(8, 7, -60), Vector3(0, 40, -60)]:
		ok = ok and Tunnels.depth(outside, ahead).x < 0.0
	Tunnels.bores = kept
	if not ok: return "where a lamp is in a bore: %s %s" % [way, back]
	var was: float = NightLights._night
	NightLights.set_night(1.0)
	var made := _lamp()
	var lamp: SpotLight3D = made[1]; var flood: SpotLight3D = made[2]
	var night := lamp.light_energy; var night_flood := flood.light_energy
	NightLights.set_bore(lamp, Vector2(60, 140))
	var same := lamp.light_energy == night and lamp.spot_range == NightLights.BEAM_RANGE
	NightLights.set_night(0.0)
	var day := lamp.light_energy
	NightLights.set_bore(lamp, Vector2(60, 140))
	var bore := is_equal_approx(lamp.light_energy, night * NightLights.BORE_BEAM) and is_equal_approx(flood.light_energy, night_flood * NightLights.BORE_FLOOD)
	# No projector and no shadow map come on at the mouth: they would build new shaders there.
	bore = bore and not lamp.shadow_enabled and lamp.light_projector == null
	var short := lamp.spot_range <= 140.0 and flood.spot_range <= 75.0
	NightLights.set_mode(lamp, 1)
	var dim := is_equal_approx(lamp.light_energy, night * NightLights.BORE_BEAM * .33)
	NightLights.set_mode(lamp, 0)
	var off := lamp.light_energy == 0.0 and flood.light_energy == 0.0
	NightLights.set_mode(lamp, 2)
	# From mouth to mouth: no step, and by day again on the way out with its light ended at the mouth.
	var last := 0.0; var smooth := true
	for i in 401:
		var s := i * .5
		var dark: float = NightLights.bore_dark(Vector2(s, 200.0 - s))
		smooth = smooth and absf(dark - last) < .06; last = dark
	NightLights.set_bore(lamp, Vector2(-1, -1))
	var out := is_equal_approx(lamp.light_energy, day) and lamp.spot_range == NightLights.BEAM_RANGE and lamp.spot_angle == 7.0
	NightLights.set_night(was)
	made[0].free()
	if not same: return "the night's beam changed in a tunnel"
	if not bore or not short: return "in the bore: energy %.0f of %.0f, reach %.0f" % [day, night, 140.0]
	if not dim or not off: return "dim or off does nothing in a bore"
	return true if smooth and out else "the beam jumps at a mouth, or stays on after it"

func test_coach_lamps_come_up_under_rain_cloud():
	var View := preload("res://game/ported_train_view.gd")
	var clear: float = View.saloon_lamps(0.0, 0.0); var overcast: float = View.saloon_lamps(0.0, .08)
	var light: float = View.saloon_lamps(0.0, .2); var heavy: float = View.saloon_lamps(0.0, .54); var night: float = View.saloon_lamps(1.0, 0.0)
	return true if is_equal_approx(clear, .4) and overcast < .42 and light > overcast and light < heavy and is_equal_approx(heavy, night) and is_equal_approx(View.saloon_lamps(1.0, .54), night) else "%s" % [[clear, overcast, light, heavy, night]]

func test_only_coaches_with_berths_have_lighter_lamp_shadows():
	var View := preload("res://game/ported_train_view.gd")
	for key: String in ["lhb_3a", "lhb_sl", "icf_sl"]:
		if View.lamp_shadow(key) > .8 or View.lamp_shadow(key) < .3: return "%s: %.2f" % [key, View.lamp_shadow(key)]
	for key: String in ["ir_memu_dmc", "ir_demu_dpc", "wap7", ""]:
		if View.lamp_shadow(key) != 1.0: return "%s has no berths, its lamps throw %.2f" % [key, View.lamp_shadow(key)]
	return true
