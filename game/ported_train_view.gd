extends RefCounted
## Adapter for the user's Blender fleet. Simulation owns motion and occupancy.
const Stock := preload("res://sim/stock/ported_stock.gd")
const CabViewPrefs := preload("res://game/cab_view_preferences.gd")
const FarTrain := preload("res://game/far_train.gd")
const CabClasses := preload("res://game/cab/classes.gd")
const Orange := preload("res://game/orange_vande_bharat.gd")
const RAIL_TOP := .5
const CONTACT_HEIGHT := 5.6
var train: Train
var motion
var ride
## False while the sway is not being worked out (another train too far to see it): the pose then has none.
var ride_shown := true
var graph: TrackGraph
var choice := ""
var cars: Array[Node3D] = []
var models: Array[Node3D] = []
var passenger_portals := []
var gangways
var specs: Array = []
var formation: Array = []
var bogies: Array = []
var axles: Array = []
var pantographs: Array = []
## Per car, where each raised pantograph meets the contact wire (car space); counted up
## whenever one is raised or lowered (game/pantograph_arcs.gd, docs/night-effects.md).
var panto_contacts: Array = []
var panto_revision := 0
var glass: Array = []
var interior_meshes: Array = []
var interior_visible: Array = []
var shadow_parts: Array = []
var shadow_proxies: Array = []
var shadow_detail: Array = []
## Per car, the simple form drawn for it when it is far away (game/far_train.gd).
var far_forms: Array = []
static var _shadow_box: BoxMesh
var lamps: Array = []
## The models' own white lamps (authored emissive *headlamp* surfaces of the gj94 units
## and locomotives) per car: lit only on the car that leads. A trailing cab showed two
## white lamps and its headlamps at the rear of the train, by day and by night.
var head_lamps: Array = []
## Plain red tail glares [front end, rear end] per car (null until wanted): lit on the outer
## end of the last vehicle when it has no marks or cab tail lamps of its own there
## (game/coach_ends.gd draws those and show_tail() picks the end).
var tail_lamps: Array = []
## The last vehicle as drawn: [car index, model end], set with the lamps.
var tail_shown := [-1, 0]
var headlight_mode := 2
## Beyond this camera distance wheelsets and couplers are not drawn (engine
## visibility range): a 0.9 m wheel is ~3 px at 1080p; bogie frames remain.
const FAR_PARTS_RANGE := 300.0
## Set each frame by main: far from the camera, skip bogie steering and wheel
## spin. Bodies still follow the track exactly.
var distant := false
## Only an in-process A/B benchmark turns this off.
static var far_detail_enabled := true

## The cab's ceiling lamps (I; pad hold R3 + B). Off, the cab is dark at night as a driver
## keeps it and only the desk's instrument lamps burn (the user, 9 Dec 2026).
var cab_lamp := true
func toggle_cab_lamp() -> bool:
	cab_lamp=not cab_lamp
	tune_interior_lighting()
	return cab_lamp

func cycle_headlights() -> String:
	headlight_mode=(headlight_mode+1)%3
	apply_headlights()
	return ["OFF","DIM","BRIGHT"][headlight_mode]

func apply_headlights() -> void:
	for pair in lamps:
		for lamp in pair:preload("res://game/train_night_lights.gd").set_mode(lamp,headlight_mode)
var passenger_coach := 0
var passenger_bay := 0
var passenger_seat := false
var passenger_head_out := false
var passenger_seat_index := -1
var walk_car := -1
var walk_eye := Vector3.ZERO
var passenger_on := false
var cab_on := false
var cab_position := 0
var _last_odometer := 0.0
var _wheel_angles: Array[float] = []
var _interior_light: Node3D
var _interior_fixtures: Array[OmniLight3D] = []
var _window_fills: Array[SpotLight3D] = []   # daylight through a cab windscreen
var _instrument_lamps: Array[OmniLight3D] = []   # the desk's lamps over the gauges
var _cab_bounce: Array[OmniLight3D] = []      # that daylight bounced off desk and floor
var _lit_car := -1
var _equipment_cab := 0
var _build_parent: Node3D
var _build_catalog: Dictionary = {}


func build(t: Train, g: TrackGraph, parent: Node3D, _world_view) -> void:
	begin_build(t,g,parent)
	while not build_next_car():pass
	finish_build()

var build_profile:={}
## The material step of assembling a coach.
static func apply_materials(model: Node3D,model_name: String,spec: Dictionary) -> void:
	if model_name != "wap7" and spec.get("detailed_materials",false):
		preload("res://game/authored_vehicle_materials.gd").apply(model,model_name,not spec.passengers.is_empty())
	else:
		preload("res://game/fleet_surface.gd").apply(model, model_name.begins_with("vb_") or Stock.gj94(model_name), model_name not in Stock.LOCOMOTIVES and not model_name.begins_with("wag"), model_name)

## The same step on a throwaway copy, run on a worker thread ahead of assembly
## (train_build_queue.gd). It leaves the model's materials and compiled shaders
## in their caches, so the first coach of a type no longer stalls a frame: the
## WAP-7 took about two seconds on the main thread, an LHB coach half a second.
## The door and gangway cut-outs go with it (passenger_portals.gd keeps their shader
## variants and materials by model): the first coach of a type spent 25-50 ms on them,
## and up to 0.8 s when the renderer was busy.
static func prepare_materials(scene: PackedScene,model_name: String,spec: Dictionary,dress: String="") -> void:
	var model: Node3D=scene.instantiate()
	apply_materials(model,model_name,spec)
	if dress=="orange":Orange.letter(model,model_name)
	if Stock.gj94(model_name): preload("res://game/stone_guards.gd").apply(model)
	preload("res://game/passenger_portals.gd").new(model,model_name,spec,[])
	if dress=="orange":Orange.paint(model,model_name)
	# Where its route boards are (coach_route_boards.gd reads the side meshes' triangles for them:
	# 120-230 ms a model, which was a frame of that length the first time an LHB coach of each
	# class came into view; found 13 Dec 2026 on a night arrival at Ernakulam Junction).
	preload("res://game/coach_route_boards.gd").boards(model,model_name)
	FarTrain.form(model_name,dress)
	preload("res://game/turned_panes.gd").add(model,model_name)
	if not preload("res://game/train_shapes.gd").off: preload("res://game/train_shadow_shapes.gd").ready(model_name)
	# The unlit copies of its lamps too (dark_lamp), for the cars that do not lead.
	for mesh: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		for surface in mesh.mesh.get_surface_count():
			var material: Material=mesh.get_active_material(surface)
			if is_head_lamp(mesh.mesh.surface_get_material(surface)):dark_lamp(material)
			# And its windows as seen from inside: copying a glass asks the renderer for its settings.
			if seen_through(material,model_name,spec):clear_glass(material);preload("res://game/fleet_surface.gd").with_lamps(material)
	model.free()

func begin_build(t: Train,g: TrackGraph,parent: Node3D) -> void:
	_build_parent=parent
	train = t
	graph = g
	preload("res://game/cab/floors.gd").add()
	choice = t.stock_kind.trim_prefix("ported:")
	formation = Stock.formation(choice, t.rake_profile)
	_build_catalog=JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))

func build_next_car() -> bool:
	if cars.size()>=formation.size():return true
	var entry: Dictionary=formation[cars.size()]
	var catalog:=_build_catalog
	var parent:=_build_parent
	var t:=train
	var spec: Dictionary = catalog[entry.model]
	specs.append(spec)
	var car := Node3D.new()
	car.name = "%s_%s_%d" % [t.id, entry.model, cars.size()]
	parent.add_child(car)
	cars.append(car)
	var _t0:=Time.get_ticks_usec()
	var model: Node3D = (load("res://assets/models/ported/%s.glb" % entry.model) as PackedScene).instantiate()
	var _t1:=Time.get_ticks_usec()
	car.add_child(model)
	var _t2:=Time.get_ticks_usec()
	apply_materials(model,entry.model,spec)
	if Stock.gj94(entry.model): preload("res://game/stone_guards.gd").apply(model)
	var _t3:=Time.get_ticks_usec()
	models.append(model)
	var orange: bool=entry.get("dress","")=="orange"
	if orange:Orange.letter(model,entry.model)
	var outside:=model.find_children("*","MeshInstance3D",true,false).filter(FarTrain.replaced)
	passenger_portals.append(preload("res://game/passenger_portals.gd").new(model,entry.model,spec,preload("res://game/gangway_connection.gd").connected_ends(formation,cars.size()-1)))
	if orange:Orange.paint(model,entry.model)
	var turned:=preload("res://game/turned_panes.gd").add(model,entry.model)
	if turned!=null:outside.append(turned);passenger_portals[-1].meshes.append(turned)
	preload("res://game/train_shadow_shapes.gd").dress(model,entry.model,passenger_portals[-1])
	preload("res://game/coach_ends.gd").dress(model,entry.model,formation,cars.size()-1)
	preload("res://game/coach_route_boards.gd").dress(model,entry.model,t)
	# Its own service wear (docs/stock-weathering.md): a seed per car, no material copied.
	if preload("res://game/stock_wear.gd").strength()>0.0:
		preload("res://game/stock_wear.gd").mark(model,preload("res://game/stock_wear.gd").seed(t.id,cars.size()-1))
	var _t4:=Time.get_ticks_usec()
	var car_bogies := []
	for pivot in spec.bogies:
		car_bogies.append(model.find_child(pivot.node, true, false))
	bogies.append(car_bogies)
	var car_axles := []
	for pivot in spec.axles:
		car_axles.append(model.find_child(pivot.node, true, false))
	axles.append(car_axles)
	_wheel_angles.append(0.0)
	var car_pantos := []
	for mechanism in spec.pantographs:
		var pivots := []
		for node_name in mechanism.nodes:
			pivots.append(model.find_child(node_name, true, false))
		car_pantos.append(pivots)
	pantographs.append(car_pantos)
	panto_contacts.append(PackedVector3Array())
	var car_glass := []
	var car_heads := []
	var car_interiors := []
	var car_shadows := []
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		# Most stock isolates its interior. ICF shell/roof batches also carry
		# the inner lining; LHB/VB body batches also hold the floor. Keep lamps
		# off bogies and exterior locomotive paint.
		# (A resting desk, tools/cab_desk_split.py, is treated as the cab interior it was taken from.)
		var part_name:=preload("res://game/wap7_detail.gd").finished_as(str(mesh.name))
		var shared_lining: bool=(entry.model.begins_with("icf_") and ("SHELL_SIDE" in part_name or "ROOF_ASSEMBLY" in part_name or "END_" in part_name)) or ((entry.model.begins_with("lhb_") or entry.model.begins_with("vb_") or Stock.gj94(entry.model)) and "BODY" in part_name)
		if "INTERIOR" in part_name or "door" in part_name.to_lower() or shared_lining:
			mesh.layers |= 2
		if entry.model=="wap7" and part_name.begins_with("Visual_CAB_") and "INTERIOR" in part_name:
			mesh.material_overlay=cab_wear(mesh,car)
		if in_the_way(part_name):mesh.layers |= IN_THE_WAY
		car_shadows.append({node=mesh,mode=mesh.cast_shadow})
		if far_part(mesh):
			mesh.visibility_range_end = FAR_PARTS_RANGE
			mesh.visibility_range_end_margin = 10.0
		# Engine-generated mesh LODs handle distant views. Interior-only groups
		# disappear beyond 100 m, keeping full detail for onboard cameras.
		if "INTERIOR" in part_name and not part_name.begins_with("Shadow_"):
			car_interiors.append(mesh)
			mesh.visibility_range_end = 100.0
			mesh.visibility_range_end_margin = 15.0
		for surface in mesh.mesh.get_surface_count():
			var material: Material = mesh.get_active_material(surface)
			if is_head_lamp(mesh.mesh.surface_get_material(surface)):
				car_heads.append({node=mesh,surface=surface,lit=material,dark=dark_lamp(material)})
			if seen_through(material,entry.model,spec):
				car_glass.append({node=mesh,surface=surface,clear=clear_glass(material),exterior=material,lit=preload("res://game/fleet_surface.gd").with_lamps(material)})
	var _t5:=Time.get_ticks_usec()
	glass.append(car_glass)
	head_lamps.append(car_heads)
	interior_meshes.append(car_interiors)
	interior_visible.append(true)
	shadow_parts.append(car_shadows)
	shadow_detail.append(true)
	if _shadow_box==null:_shadow_box=BoxMesh.new();_shadow_box.size=Vector3.ONE
	var proxy:=MeshInstance3D.new();proxy.name="DistantShadowHull";proxy.mesh=_shadow_box
	proxy.scale=Vector3(3.05,2.9,entry.pitch-1.4);proxy.position=Vector3(0,2.7,0)
	proxy.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	proxy.visible=false;proxy.visibility_range_end=400.0
	car.add_child(proxy);shadow_proxies.append(proxy)
	far_forms.append(FarTrain.dress(car,model,entry.model,outside,entry.get("dress","")))
	var _t6:=Time.get_ticks_usec()
	var NightLights:=preload("res://game/train_night_lights.gd")
	var sides: Dictionary=lamp_sides(entry.model,car_heads,car) if entry.model.begins_with("vb_") else {}
	var Places:=preload("res://game/headlamp_places.gd")
	var ahead: Array=Places.at(entry.model,false,entry.pitch)
	var behind: Array=Places.at(entry.model,true,entry.pitch)
	var front: SpotLight3D=NightLights.headlight(car,ahead[1],false,sides.get("front",[]),ahead[0])
	var rear: SpotLight3D=NightLights.headlight(car,behind[1],true,sides.get("rear",[]),behind[0])
	front.visible=false;rear.visible=false
	lamps.append([front, rear])
	tail_lamps.append([null,null])
	if not spec.passengers.is_empty():NightLights.window_spill(car,entry.pitch)
	# Where this coach's assembly went, for the loading profile (train_build_queue.gd).
	build_profile={instantiate_ms=(_t1-_t0)*.001,enter_tree_ms=(_t2-_t1)*.001,materials_ms=(_t3-_t2)*.001,portals_ms=(_t4-_t3)*.001,parts_ms=(Time.get_ticks_usec()-_t4)*.001,
		meshes_ms=(_t5-_t4)*.001,proxy_ms=(_t6-_t5)*.001,lights_ms=(Time.get_ticks_usec()-_t6)*.001}
	return cars.size()==formation.size()

func finish_build() -> void:
	assert(cars.size()==formation.size())
	ride=preload("res://game/vehicle_ride.gd").new(self)
	_interior_setup(_build_parent)
	gangways=preload("res://game/gangway_view.gd").new(self,_build_parent)
	# The first vehicle with seats: behind the locomotive (and its power car).
	passenger_coach=0
	for i in formation.size():
		if not _build_catalog.get(formation[i].model,{}).get("passengers",[]).is_empty():
			passenger_coach=i;break
	_build_parent=null;_build_catalog={}
	# A hauled rake: a locomotive leading coaches; its reversals are run-rounds.
	_hauled=formation.size()>1 and str(formation[0].model) in Stock.LOCOMOTIVES and not str(formation[1].model) in Stock.LOCOMOTIVES
	if _hauled:
		var first: Dictionary=formation[1]
		_rake_start=float(first.center)-Stock.lead(Stock.geometry(first.model),bool(first.reverse))
	update()
	# The people seen on it from outside (docs/train-life.md); TRAIN_GAME_NO_TRAIN_LIFE=1 for none.
	preload("res://game/train_life.gd").attach(self)


## The see-through copy of a glass material, shown from inside the vehicle. One copy
## for each material, shared by every vehicle that carries it: it is only ever swapped
## in, never changed. (A copy for each pane of each coach cost about 100 ms a coach:
## copying a material asks the renderer for its shader's parameters, and with the
## renderer on its own thread every question waits for it.)
static var _clear_glass := {}

## What can stand between a lamp in a car and what it lights: the shell, doors, insides and people. A lamp that lights
## nothing but insides drew everything in reach into its shadow, for six sides: wheels, underframe, ballast, rails,
## platform and road (29 December 2026; docs/performance.md).
const IN_THE_WAY := 1 << 10
static func in_the_way(part: String) -> bool:
	for below in ["BOGIE","AXLE","PANTO","COUPL","CBC_","SCREW_","ALTERNATOR","UNDERF","PMICRO"]:
		if below in part.to_upper():return false
	return true
static func seen_through(material: Material,model_name: String,spec: Dictionary) -> bool:
	if material is ShaderMaterial and material.get_meta("optical_glass",false):
		var role := material.resource_name.to_lower()
		return (model_name != "wap7" and spec.get("detailed_materials",false)) or "laminated_cab_glass" in role or "windscreen" in role
	# (Plain glass in a body whose doorways are cut is a shader material by now, passenger_portals.gd.)
	if material is ShaderMaterial and material.has_meta("plain_glass"): return true
	return material is StandardMaterial3D and material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED

static func clear_glass(material: Material) -> Material:
	var found: Material = _clear_glass.get(material)
	if found != null: return found
	var clear: Material = preload("res://game/material_copy.gd").of(material)
	if clear.has_meta("plain_glass") and clear is ShaderMaterial:
		var pane := clear as ShaderMaterial
		var tone: Color = pane.get_shader_parameter("albedo")
		# From inside its night glow is off; a toilet's frosted pane stays frosted.
		if not "frost" in pane.resource_name.to_lower(): tone.a = 0
		pane.set_shader_parameter("albedo", tone)
		pane.set_shader_parameter("emission_energy", 0.0)
	elif clear is ShaderMaterial: (clear as ShaderMaterial).set_shader_parameter("onboard_glass",true)
	elif clear is StandardMaterial3D: (clear as StandardMaterial3D).albedo_color.a = 0
	_clear_glass[material] = clear
	return clear

## The authored material of a vehicle's white lamps: the gj94 units' and locomotives'
## emissive *headlamp* surfaces, the Vande Bharat cab's VB02_emissive lamp cluster.
## The lamp clusters either side of a nose (the Vande Bharat's: the user, 7 December 2026, "VBs
## only have lights on either side"), from the car's lamp surfaces, in the car's frame:
## {front: [left, right], rear: [...]} for the ends that have them. The lit strip on the centre
## line (the Vande Bharat's sign over the windscreen) is not a headlamp. Once per model.
static var _lamp_sides := {}
static var _lamp_sides_lock := Mutex.new()
static func lamp_sides(model_name: String, heads: Array, car: Node3D) -> Dictionary:
	_lamp_sides_lock.lock()
	var known = _lamp_sides.get(model_name)
	_lamp_sides_lock.unlock()
	if known == null: known = preload("res://game/train_shapes.gd").of("lamps").get(model_name) # as the build found them
	if known != null: return known
	var groups := {}
	for h: Dictionary in heads:
		var mesh: MeshInstance3D = h.node
		var xf := Transform3D.IDENTITY
		var n: Node = mesh
		while n != null and n != car:
			if n is Node3D: xf = (n as Node3D).transform * xf
			n = n.get_parent()
		var verts: PackedVector3Array = mesh.mesh.surface_get_arrays(int(h.surface))[Mesh.ARRAY_VERTEX]
		for v in verts:
			var p := xf * v
			if absf(p.x) < .4: continue
			var key := ("front" if p.z < 0.0 else "rear") + ("L" if p.x < 0.0 else "R")
			if not groups.has(key): groups[key] = [AABB(p, Vector3.ZERO), 0]
			groups[key][0] = (groups[key][0] as AABB).expand(p)
			groups[key][1] += 1
	var out := {}
	for end: String in ["front", "rear"]:
		if int(groups.get(end + "L", [null, 0])[1]) >= 24 and int(groups.get(end + "R", [null, 0])[1]) >= 24:
			out[end] = [(groups[end + "L"][0] as AABB).get_center(), (groups[end + "R"][0] as AABB).get_center()]
	_lamp_sides_lock.lock()
	_lamp_sides[model_name] = out
	_lamp_sides_lock.unlock()
	return out

static func is_head_lamp(authored: Material) -> bool:
	if authored == null: return false
	var label := authored.resource_name.to_lower()
	if label.ends_with("vb02_emissive"): return true
	return authored is StandardMaterial3D and (authored as StandardMaterial3D).emission_enabled and "headlamp" in label

## A lamp material with its light off, shared by every car that carries it: the same
## material without its emission where it has one to turn off, otherwise dark lamp glass.
static var _dark_lamps := {}
static var _lamp_glass: StandardMaterial3D
static func dark_lamp(material: Material) -> Material:
	if material == null: return null
	var found: Material = _dark_lamps.get(material)
	if found != null: return found
	var dark: Material
	if material is StandardMaterial3D:
		dark = material.duplicate()
		(dark as StandardMaterial3D).emission_enabled = false
		(dark as StandardMaterial3D).albedo_color = (dark as StandardMaterial3D).albedo_color.darkened(.35)
	elif material is ShaderMaterial and (material as ShaderMaterial).shader != null and "uniform vec4 emission" in (material as ShaderMaterial).shader.code:
		dark = preload("res://game/material_copy.gd").of(material)
		(dark as ShaderMaterial).set_shader_parameter("emission", Color.BLACK)
		(dark as ShaderMaterial).set_shader_parameter("emission_energy", 0.0)
	else:
		if _lamp_glass == null:
			_lamp_glass = StandardMaterial3D.new()
			_lamp_glass.albedo_color = Color(.10, .11, .12)
			_lamp_glass.metallic = .6
			_lamp_glass.roughness = .18
		dark = _lamp_glass
	_dark_lamps[material] = dark
	return dark

## Wheelsets, axle-driven alternators and couplers (incl. their shadow-only
## copies): small rotating/underframe parts that vanish into a few pixels.
static func far_part(mesh: MeshInstance3D) -> bool:
	var node: Node = mesh
	for i in 3:
		if node == null: break
		var label := str(node.name).to_upper()
		if "AXLE" in label or "COUPLING" in label or "SCREW_" in label or "ALTERNATOR" in label: return true
		node = node.get_parent()
	return false


## Grime/scuff pass over a locomotive cab interior (game/shaders/cab_wear.gdshader),
## expressed in car space so floor height and wall runs line up with the cab.
static func cab_wear(mesh: MeshInstance3D,car: Node3D) -> ShaderMaterial:
	var to_car:=mesh.transform
	var node: Node=mesh.get_parent()
	while node!=null and node!=car:
		if node is Node3D:to_car=(node as Node3D).transform*to_car
		node=node.get_parent()
	var wear:=ShaderMaterial.new()
	wear.shader=preload("res://game/shaders/cab_wear.gdshader")
	wear.set_shader_parameter("to_car",Projection(to_car))
	return wear

func _interior_setup(parent: Node3D) -> void:
	_interior_light = Node3D.new()
	_interior_light.name = "InteriorFixtures"
	_interior_light.visible = false
	parent.add_child(_interior_light)
	# One bounded rig follows the occupied carriage. Sources stay at ceiling
	# fittings, rather than acting as a torch attached to the camera.
	for i in 4:
		var fixture:=OmniLight3D.new()
		fixture.name="CeilingLight%d"%i
		fixture.light_color=Color("f4f0e6")
		# Approximate a broad fluorescent diffuser, not a point-bulb glint.
		fixture.light_specular=0.0   # glossy partition glass mirrored the soft source as a large oval
		fixture.light_volumetric_fog_energy=0.0  # no haze inside the coach
		# The two middle fittings cast soft shadows (passengers, seat backs,
		# luggage racks); the end ones stay cheap fill. Without any, the saloon
		# read as flat, evenly painted surfaces.
		fixture.shadow_enabled=i in [1,2]
		fixture.light_size=0.0   # soft-light sampling shimmered; blur instead
		fixture.shadow_blur=1.6
		fixture.shadow_bias=.03;fixture.shadow_normal_bias=1.2
		fixture.omni_attenuation=1.0
		fixture.light_cull_mask=2
		if not preload("res://game/train_shadow_shapes.gd").OLD:fixture.shadow_caster_mask=2|IN_THE_WAY
		_interior_light.add_child(fixture)
		_interior_fixtures.append(fixture)
	# A locomotive cab is lit by day mostly through its big windscreen. One
	# sky-coloured spot per cab end stands in for that daylight; without it the
	# cab ceiling and walls rendered black around a bright windscreen.
	for i in 2:
		var fill:=SpotLight3D.new()
		fill.name="WindscreenDaylight%d"%i
		fill.light_color=Color(.86,.91,1.0)
		fill.light_specular=0.0
		fill.light_volumetric_fog_energy=0.0
		fill.shadow_enabled=false
		fill.spot_range=4.2;fill.spot_angle=72.0;fill.spot_attenuation=.7
		fill.light_cull_mask=2
		fill.visible=false
		_interior_light.add_child(fill)
		_window_fills.append(fill)
		var bounce:=OmniLight3D.new()
		bounce.name="CabDaylightBounce%d"%i
		bounce.light_color=Color(.96,.94,.9)
		bounce.light_specular=0.0;bounce.light_volumetric_fog_energy=0.0
		bounce.shadow_enabled=false;bounce.omni_range=2.6;bounce.omni_attenuation=.8
		bounce.light_cull_mask=2;bounce.visible=false
		_interior_light.add_child(bounce)
		_cab_bounce.append(bounce)
		# The desk's own lamps: a small warm pool over the gauges and handles, lit at night
		# whether the ceiling lamps are on or not.
		var desk:=OmniLight3D.new()
		desk.name="InstrumentLight%d"%i
		desk.light_color=Color(1.0,.80,.52)
		desk.light_specular=0.0;desk.light_volumetric_fog_energy=0.0
		desk.shadow_enabled=false;desk.omni_range=1.15;desk.omni_attenuation=1.4
		desk.light_cull_mask=2;desk.visible=false
		_interior_light.add_child(desk)
		_instrument_lamps.append(desk)

	# What the floor and the seats throw back of the light in a coach: the undersides of the berths
	# face neither a lamp nor a window and were pure black. A light from below without shadow, the
	# same all along the rake, so nothing changes when one walks into the next coach.
	_returned=DirectionalLight3D.new()
	_returned.name="ReturnedLight"
	_returned.light_color=Color(1.0,.965,.90)
	# (With a sheen: the undersides of the LHB berths are satin steel, which shows nothing else of a light.)
	_returned.light_specular=1.5;_returned.light_volumetric_fog_energy=0.0
	_returned.shadow_enabled=false;_returned.light_bake_mode=Light3D.BAKE_DISABLED
	_returned.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_returned.light_cull_mask=2;_returned.visible=false
	_returned.rotation.x=PI*.5
	_interior_light.add_child(_returned)

## Light thrown back from floor and seats onto the undersides of berths (docs/coach-detail.md): by day, and
## under the lamps at night. The units (MEMU, EMU, Vande Bharat) have no berths and are right without it.
var _returned: DirectionalLight3D
static var returned_day:=.22
static var returned_night:=.10
## How dark a shadow the ceiling lamps throw where there are berths: walls and berths throw light into it. With a full
## shadow the bays of the LHB coaches were black from the top berth down, at night and in heavy rain.
static var berth_shadow:=.6
static func lamp_shadow(key: String) -> float:return berth_shadow if _berths_overhead(key) else 1.0
static func _berths_overhead(key: String) -> bool:
	if key.is_empty() or _cab_only(key):return false
	for unit in ["vb_","ir_memu","ir_emu","ir_chn","ir_demu","memu"]:
		if key.begins_with(unit):return false
	return true

## Lit as a locomotive: a cab at an end and a machine room, no saloon. (The WAGs are not in the simulation's list of
## locomotives yet; until they are, they were lit as a coach is, without the daylight of the windscreens.)
static func _cab_only(key: String) -> bool:return key in Stock.LOCOMOTIVES or key.begins_with("wag")

func update_interior_lighting() -> void:
	if _interior_light==null:return
	var active:=walk_car if walk_car>=0 else (camera_car if camera_car>=0 else (passenger_coach if passenger_on else (cars.size()-1 if train.cab_end==2 else 0)))
	if active==_lit_car:return
	_lit_car=active;_cab_lit=false
	_interior_light.reparent(cars[active],false)
	_interior_light.transform=Transform3D.IDENTITY
	var key: String=formation[active].model
	for i in _interior_fixtures.size():
		var fixture:=_interior_fixtures[i]
		if _cab_only(key):
			# Cab lamps just below their diffusers (cab ceiling 3.6 m); the two
			# machine-room fittings never cast shadows.
			fixture.position=Vector3(0,3.28 if i in [0,3] else 3.55,[-8.3,-5.0,5.0,8.3][i])
			fixture.omni_range=3.4 if i in [0,3] else 3.8;fixture.light_energy=.85 if i in [0,3] else .50
			if i in [0,3]:_own_cab_light(fixture,key,i==3)
			fixture.shadow_enabled=i in [0,3];fixture.light_size=0.0
		else:
			fixture.shadow_enabled=i in [1,2];fixture.light_size=0.0
			# Just below the diffuser housings: a source inside them shadowed the saloon.
			fixture.position=Vector3(0,(3.15 if key.begins_with("icf_") else 3.42)-.28,[-8.1,-2.7,2.7,8.1][i])
			fixture.omni_range=6.6;fixture.light_energy=.95
		fixture.set_meta("base_energy",fixture.light_energy)
	_returned.visible=_berths_overhead(key)
	for i in [1,2]:_interior_fixtures[i].shadow_opacity=lamp_shadow(key)
	for i in _window_fills.size():
		var fill:=_window_fills[i]
		fill.visible=_cab_only(key)
		# Just inside each windscreen, shining back into the cab and slightly down.
		var end:=-1.0 if i==0 else 1.0
		fill.position=Vector3(0,2.85,end*9.2)
		fill.rotation=Vector3(deg_to_rad(-18),0.0 if end>0 else PI,0)
		# Bounce source just above the desk, lighting ceiling and upper walls.
		_cab_bounce[i].visible=_cab_only(key)
		_cab_bounce[i].position=Vector3(0,2.35,end*8.55)
		# (`desk_lamp` of a working cab's description puts it where that desk wants it: docs/cabs/system.md.)
		var own: Dictionary=CabClasses.desk(key).get("desk_lamp",{})
		var at: Vector3=own.get("at",Vector3(0,2.55,-8.75))
		_instrument_lamps[i].visible=_cab_only(key) or (not own.is_empty() and (end<0.0 or specs[active].eyes.size()>1))
		_instrument_lamps[i].position=at if end<0.0 else Vector3(-at.x,at.y,-at.z)
		_instrument_lamps[i].omni_range=own.get("range",1.15)
		_instrument_lamps[i].set_meta("night_energy",own.get("energy",.7))
	_light_neighbours(active,true)
	tune_interior_lighting()

## A locomotive's cab lamp where the description of its working cab hangs it (`cab_light`: docs/cabs/system.md).
static func _own_cab_light(lamp: OmniLight3D,key: String,back: bool) -> void:
	var own: Dictionary=CabClasses.desk(key).get("cab_light",{})
	if own.is_empty():return
	lamp.position=Vector3(-own.at.x,own.at.y,-own.at.z) if back else own.at
	lamp.omni_range=own.get("range",3.4);lamp.light_energy=own.get("energy",.85)

## The same for a unit, while the player is in its cab: the saloon's first lamp hangs there then, before the
## cab's rear wall, and the light of the next one ends at that wall.
var _cab_lit:=false
func _light_unit_cab(on: bool) -> void:
	_cab_lit=on
	var d: Dictionary=CabClasses.desk(formation[_lit_car].model)
	if not d.has("cab_light"):return
	var lamp:=_interior_fixtures[0]
	if on:
		_own_cab_light(lamp,formation[_lit_car].model,false)
		lamp.set_meta("base_energy",lamp.light_energy)
		if d.has("room"):_interior_fixtures[1].omni_range=minf(6.6,_interior_fixtures[1].position.z-d.room.to.z)
	else:
		lamp.position=Vector3(0,3.14,-8.1);lamp.omni_range=6.6;lamp.set_meta("base_energy",.95)
		_interior_fixtures[1].omni_range=6.6

## The two cars either side of the lit one keep their ceiling lamps on as well (the user,
## 8 December 2026: "keep at least the 2 coaches before and after camera lit to not suddenly
## light up when I move there"): four plain rigs of four lamps, no shadows, moved to those cars.
var _near_rigs: Array[Node3D] = []
func _light_neighbours(active: int, on: bool) -> void:
	if _interior_light==null:return
	var offsets:=[-1,1,-2,2]
	for k in offsets.size():
		var index: int=active+int(offsets[k])
		var wanted:=on and index>=0 and index<cars.size() and is_instance_valid(cars[index])
		if k>=_near_rigs.size():
			if not wanted:continue
			while _near_rigs.size()<=k:
				var made:=Node3D.new();made.name="NeighbourFixtures%d"%_near_rigs.size();made.visible=false
				for i in 4:
					var lamp:=OmniLight3D.new()
					lamp.light_color=Color("f4f0e6");lamp.light_specular=0.0;lamp.light_volumetric_fog_energy=0.0
					lamp.shadow_enabled=false;lamp.omni_attenuation=1.0;lamp.light_cull_mask=2
					made.add_child(lamp)
				_interior_light.get_parent().add_child(made)
				_near_rigs.append(made)
		var rig:=_near_rigs[k]
		if not wanted:
			rig.visible=false;continue
		if rig.get_parent()!=cars[index]:
			rig.reparent(cars[index],false);rig.transform=Transform3D.IDENTITY
		var key: String=formation[index].model if index<formation.size() else ""
		var loco:=_cab_only(key)
		rig.set_meta("cab",loco)
		for i in rig.get_child_count():
			var lamp:=rig.get_child(i) as OmniLight3D
			if loco:
				lamp.position=Vector3(0,3.28 if i in [0,3] else 3.55,[-8.3,-5.0,5.0,8.3][i])
				lamp.omni_range=3.4 if i in [0,3] else 3.8;lamp.light_energy=.85 if i in [0,3] else .50
				if i in [0,3]:_own_cab_light(lamp,key,i==3)
				lamp.set_meta("base_energy",lamp.light_energy)
			else:
				lamp.position=Vector3(0,(3.15 if key.begins_with("icf_") else 3.42)-.28,[-8.1,-2.7,2.7,8.1][i])
				lamp.omni_range=6.6;lamp.set_meta("base_energy",.95)
		rig.visible=true

## Daylight through the windows dominates by day; the tube lights take over at
## dusk. Called every update while an interior is shown.
func tune_interior_lighting() -> void:
	# In a tunnel by day the lamps are what is left, as at night.
	var night: float=maxf(NightLightsScript._night,Weather.shelter)
	# In dark weather the saloon's lamps do what the windows no longer do.
	var saloon:=saloon_lamps(night,Weather.darkness)
	var cab: bool=not _window_fills.is_empty() and _window_fills[0].visible
	for fixture in _interior_fixtures:
		# Cab lamps are barely used by day; saloon tubes stay on but faint.
		fixture.light_energy=float(fixture.get_meta("base_energy",.95))*(lerpf(.15,1.0,night) if cab else saloon)
		# The locomotive's lamps switched off: the cab ones and the machine room's behind them.
		if cab and not cab_lamp:fixture.light_energy=0.0
	# In a unit's driving cab it is the first lamp of the car, just behind the driver (its other three light the saloon).
	var in_unit:=not cab and _in_unit_cab()
	if in_unit!=_cab_lit:_light_unit_cab(in_unit)
	if in_unit and not cab_lamp:_interior_fixtures[0].light_energy=0.0
	for desk in _instrument_lamps:
		desk.light_energy=float(desk.get_meta("night_energy",.7))*night
	for rig in _near_rigs:
		if not rig.visible:continue
		var in_cab: bool=rig.get_meta("cab",false)
		for lamp in rig.get_children():
			(lamp as OmniLight3D).light_energy=float(lamp.get_meta("base_energy",.95))*(lerpf(.15,1.0,night) if in_cab else saloon)
	_returned.light_energy=lerpf(returned_day,returned_night,night)
	for fill in _window_fills:
		fill.light_energy=2.0*(1.0-night)
	for bounce in _cab_bounce:
		bounce.light_energy=.9*(1.0-night)


const Weather := preload("res://game/weather_state.gd")
## The saloon's lamps, times their own strength: faint by a bright day, full at night, in a tunnel and under rain
## cloud (`darkness`: overcast .08, light rain .2, medium .36, heavy .54). They went by the hour alone, and an AC
## coach was nearly black in heavy rain at 10:20.
static func saloon_lamps(night: float,darkness: float) -> float:
	return lerpf(.4,1.15,maxf(night,smoothstep(.05,.5,darkness)))

## The player is in the driving cab of a unit, or looks at that car from outside: not in its saloon.
func _in_unit_cab() -> bool:
	if _lit_car<0 or _lit_car>=specs.size() or specs[_lit_car].eyes.is_empty():return false
	if walk_car>=0:return walk_eye.z<float(specs[_lit_car].eyes[0].position[2])+1.0
	return not passenger_on and camera_car<0

## The lit headlight's beam is shaped by a projector that needs the lamp's
## shadow, which ends 140 m from the camera; beyond, the lamp is a plain cone.
## One distance a frame per train.
func _lamps_near() -> void:
	if lamps.is_empty():return
	var lead:=cars.size()-1 if train.cab_end==2 else 0
	for lamp: SpotLight3D in lamps[lead]:
		if not lamp.visible or not lamp.is_inside_tree():continue
		var camera:=lamp.get_viewport().get_camera_3d()
		if camera==null:continue
		var reach:=NightLightsScript.SHADOW_REACH-10.0
		preload("res://game/train_night_lights.gd").set_near(lamp,camera.global_position.distance_squared_to(lamp.global_position)<reach*reach)
		var origin: Vector3=motion.coordinate_origin if motion!=null else Vector3.ZERO
		NightLightsScript.set_bore(lamp,Tunnels.depth(lamp.global_position+origin,-lamp.global_basis.z))

const Tunnels := preload("res://game/geographic_tunnels.gd")
const NightLightsScript := preload("res://game/train_night_lights.gd")

func _point(back: float) -> Vector3:
	var distance := clampf(back, 0.0, train.length)
	if motion != null: return motion.point(distance)
	var loc: Dictionary = train.locate_behind(graph, distance)
	return graph.position(loc.edge, loc.s)


func _center(index: int) -> float:
	var x := _drawn_x(index)
	return train.length - x if train.cab_end == 2 else x


func _direction(index: int) -> float:
	if index == 0 and _run != null: return _run_sign
	var sign_dir := -1.0 if bool(formation[index].reverse) != (train.cab_end == 2) else 1.0
	# After a run-round every vehicle keeps its way on the ground: the path turned under it.
	return -sign_dir if _flip else sign_dir


## Where a vehicle's origin is drawn behind the formation's front. A hauled rake whose
## locomotive has run round an odd number of times stands as it did: the coaches in their
## places and order on the ground (mirrored in the formation, which runs from the new
## head), the locomotive at the other end; during a run-round being drawn the coaches
## are where they came in until the coupled train eases back (game/run_round_view.gd).
func _drawn_x(index: int) -> float:
	var c: float = formation[index].center
	if not _hauled or index == 0: return c
	var mirror := _rake_start + train.length
	if _run != null:
		var before := c if _flip else mirror - c
		return train.length - before + _run.setback * _run_eased
	return mirror - c if _flip else c


# ---- locomotive run-rounds (docs/reversing.md; game/run_round_view.gd) ----
const RunRound := preload("res://game/run_round_view.gd")
const CoachEnds := preload("res://game/coach_ends.gd")
var _hauled := false
var _rake_start := 0.0          # where the coaches begin behind the front: the locomotive's place
var _flip := false              # odd number of run-rounds made: drawn turned (see _drawn_x)
var _run = null                 # the run-round being drawn
var _run_began := 0.0           # world clock of the turn
var _run_u := -1.0              # the locomotive's leading end along its leg
var _run_leg := 0
var _run_eased := 0.0           # 0..1 of the set-back once coupled
var _run_sign := 1.0
var _run_ref := Vector3.ZERO    # the locomotive's way on the ground (it never turns)
var _rounds := -1               # run-rounds counted from the timetable
var _run_driver: Node
## Off for a check that wants the rake as the simulation has it at once.
static var run_rounds_drawn := true

## Run-rounds made by this train: its reversing calls passed, not propelled moves.
var rounds_override := -1      # checks: as if this many had been made
var _rounds_head := -1.0
func _count_rounds() -> int:
	if rounds_override >= 0: return rounds_override
	if not _hauled or train.can_change_ends or train.timetable == null: return 0
	var n := 0
	for stop: Dictionary in train.timetable.stops:
		if stop.get("reverse",false) and stop.get("reversed",false) and not stop.get("propel",false): n+=1
	return n

## The world clock, from the game scene, or the world a tool draws trains of
## (world_for_tools, tools/look_run_round.gd); none otherwise.
static var world_for_tools: RailWorld
func _world() -> RailWorld:
	if not cars.is_empty() and cars[0].is_inside_tree():
		var scene: Node=cars[0].get_tree().current_scene
		var w=scene.get("world") if scene!=null else null
		if w is RailWorld: return w
	return world_for_tools

func _clock() -> float:
	var w:=_world()
	return w.clock_seconds() if w!=null else -1.0

## Brings the run-round state up to date; true when something drawn changed.
func _run_round_tick() -> bool:
	if not _hauled: return false
	# A train changes ends only at a stand, and then its head moves to the old tail:
	# the calls are counted again only then (not every frame for every hauled train).
	var rounds:=_rounds
	if _rounds<0 or rounds_override>=0 or (train.speed<=.05 and train.head_s!=_rounds_head):
		_rounds_head=train.head_s
		rounds=_count_rounds()
	var changed:=false
	if rounds!=_rounds:
		_rounds=rounds
		_flip=rounds%2==1
		_end_run()
		changed=true
		if rounds>0 and run_rounds_drawn and train.automatic: _begin_run()
	if _run==null: return changed
	var now:=_clock()
	var state: Dictionary=_run.at(now-_run_began) if now>=0.0 else {done=true}
	if state.done or train.speed>.05 or not train.timetable.at_stop:
		_end_run()
		return true
	if state.leg!=_run_leg or not is_equal_approx(state.u,_run_u) or not is_equal_approx(state.setback,_run_eased):
		_run_leg=state.leg;_run_u=state.u;_run_eased=state.setback
		changed=true
	return changed

## The reversing call this train stands at, turned, with its arrival time; or {}.
func _turn_call() -> Dictionary:
	var tt=train.timetable
	if tt==null or not tt.at_stop or tt.index>=tt.stops.size(): return {}
	var stop: Dictionary=tt.stops[tt.index]
	if not (stop.get("reverse",false) and stop.get("reversed",false)) or stop.get("propel",false): return {}
	return {stop=stop,arrived=float(tt.actual_arrivals[tt.index]) if tt.index<tt.actual_arrivals.size() else -1.0}

func _begin_run() -> void:
	var call:=_turn_call()
	var now:=_clock()
	if call.is_empty() or now<0.0: return
	# An AI train changes ends as it comes to a stand (sim/reversal.gd).
	var began: float=float(call.arrived)
	if began<0.0: return
	var available: float=float(call.stop.get("reverse_minutes",15.0))*60.0
	if now-began>=available: return
	var loco: Dictionary=formation[0]
	var blocked:={}
	var w:=_world()
	if w!=null:
		for other: Train in w.active_trains():
			if other==train: continue
			for seg in other.path: blocked[seg.edge]=true
	var plan=RunRound.plan(graph,train,float(loco.pitch),_rake_start,available,blocked)
	if plan==null or now-began>=plan.duration: return
	_run=plan;_run_began=began;_run_leg=-1;_run_u=-1.0;_run_eased=0.0
	# The way the locomotive faces on the ground: as it came in (its old sign on the
	# old path, the way it ran in, which is the way the first leg runs out).
	var a: Vector3=plan.point(0,0.0,Vector3.ZERO);var b: Vector3=plan.point(0,float(loco.pitch),Vector3.ZERO)
	var old_sign:=-1.0 if bool(loco.reverse) else 1.0
	if not _flip: old_sign=-old_sign   # it had run round before: it came in turned
	_run_ref=(b-a).normalized()*old_sign
	_run_sign=old_sign
	if _run_driver==null:
		_run_driver=RunRoundDriver.new();_run_driver.view=self;_run_driver.name="RunRound"
		cars[0].get_parent().add_child(_run_driver)

func _end_run() -> void:
	_run=null;_run_u=-1.0;_run_eased=0.0
	if _run_driver!=null and is_instance_valid(_run_driver): _run_driver.queue_free()
	_run_driver=null

## Draws the run-round every frame while it lasts: main.gd stops posing a train that has
## stood for three seconds, and this one stands the whole time.
class RunRoundDriver extends Node:
	var view
	func _process(_delta: float) -> void:
		if view==null or view._run==null: queue_free();return
		# Out of sight (main.gd hides a train's cars beyond 2.2 km) it waits: where the
		# locomotive is comes from the clock whenever it is drawn again.
		if view.cars.is_empty() or not view.cars[0].visible: return
		view.update()

## The locomotive's poses along its way round: body and bogie spots in place of the ones
## on the train's path (`_spots` from index 0, in update()'s order).
func _run_round_spots(skip_parts: bool) -> void:
	var half: float=_half[0]
	var length: float=float(formation[0].pitch)
	var centre: float=_run_u-length*.5
	var origin: Vector3=motion.coordinate_origin if motion!=null else Vector3.ZERO
	var ahead: Vector3=_run.point(_run_leg,centre+half,origin)
	var behind: Vector3=_run.point(_run_leg,centre-half,origin)
	# Facing as it always has: whichever way along the road that is now.
	_run_sign=1.0 if (ahead-behind).dot(_run_ref)>=0.0 else -1.0
	_spots[0]=ahead;_spots[1]=behind
	if skip_parts: return
	var k:=2
	for position: Vector3 in _bogie_at[0]:
		var at: float=centre-_run_sign*position.z
		_spots[k]=_run.point(_run_leg,at+1.0,origin)
		_spots[k+1]=_run.point(_run_leg,at-1.0,origin)
		_spots[k+2]=_run.point(_run_leg,at,origin)
		k+=3


## Section timings for the frame tracer (frame_trace.gd turns this on): microseconds, summed.
static var profiling := false
static var part_us := {}
static func _part(key: String,since: int) -> int:
	var now:=Time.get_ticks_usec()
	part_us[key]=int(part_us.get(key,0))+now-since
	return now

## Per vehicle, fixed once built: half the bogie-centre spacing, bogie pivots, wheel radius.
var _half := PackedFloat64Array()
var _bogie_at: Array = []
var _radius := PackedFloat64Array()
## This frame's distances behind the head and their track positions (reused buffers).
var _backs := PackedFloat64Array()
var _spots := PackedVector3Array()
## What placed the vehicles at the last update (update()): unchanged, nothing moves.
var _still_key: Array = []

func _fixed_parts() -> void:
	if _half.size()==cars.size(): return
	_half.resize(cars.size());_radius.resize(cars.size());_bogie_at.clear()
	for i in cars.size():
		_half[i]=float(Stock.geometry(formation[i].model).bogie)
		_radius[i]=float(specs[i].axles[0].radius) if not specs[i].axles.is_empty() else 1.0
		var at:=[]
		for pivot in specs[i].bogies:at.append(_v(pivot.position))
		_bogie_at.append(at)

## Track positions for `_backs`, into `_spots`: one walk of the route for the whole rake.
func _positions() -> void:
	if motion!=null and motion.has_method("points_into"):
		motion.points_into(_backs,_spots)
		return
	_spots.resize(_backs.size())
	for k in _backs.size():_spots[k]=_point(_backs[k])

func update() -> void:
	var _p:=Time.get_ticks_usec() if profiling else 0
	if profiling:part_us.n_trains=int(part_us.get("n_trains",0))+1000
	var equipment_changed:=_equipment_cab!=train.cab_end
	if _run_round_tick():equipment_changed=true
	var distance: float = motion.odometer() if motion != null else train.odometer
	var travelled := distance - _last_odometer
	_last_odometer = distance
	# Nothing that places a vehicle has changed since the last update (a train at a stand,
	# settled on its springs): every pose would come out the same, so none is worked out.
	var key:=[distance,train.head_s,train.cab_end,distant,ride_shown,ride.version if ride!=null else -1,_flip,_run_u,_run_eased]
	if motion!=null:key.append_array([motion.coordinate_origin,motion.get("version")])
	else:key.append(train.path.hash())
	if key==_still_key and not equipment_changed:
		if profiling:_p=_part("view_still",_p)
		_lamps_near()
		if cab_on or passenger_on or walk_car>=0 or camera_car>=0:update_interior_lighting();tune_interior_lighting()
		return
	var moved:=0
	_fixed_parts()
	var skip_parts:=distant and not equipment_changed
	var length:=train.length
	# First every distance this frame needs (car bogie centres, each bogie's ends and
	# centre), then their positions in one walk, then the poses: as _point() each.
	_backs.resize(0)
	for i in cars.size():
		var back := _center(i)
		_backs.append(clampf(back-_half[i],0.0,length));_backs.append(clampf(back+_half[i],0.0,length))
		if skip_parts: continue
		var sign_dir := _direction(i)
		for position: Vector3 in _bogie_at[i]:
			var bogie_back := back + sign_dir * position.z
			_backs.append(clampf(bogie_back-1.0,0.0,length));_backs.append(clampf(bogie_back+1.0,0.0,length));_backs.append(clampf(bogie_back,0.0,length))
	_positions()
	if _run!=null and _run_u>=0.0:_run_round_spots(skip_parts)
	if profiling:_p=_part("view_track",_p)
	var k:=0
	for i in cars.size():
		var sign_dir := _direction(i)
		var front := _spots[k]
		var rear := _spots[k+1]
		k+=2
		var bogie_count: int=0 if skip_parts else _bogie_at[i].size()
		if front.distance_squared_to(rear) < .0001:
			k+=3*bogie_count;continue
		var pose:=Transform3D(Basis.looking_at((front - rear) * sign_dir, Vector3.UP), (front + rear) * .5 + Vector3.UP * RAIL_TOP)
		if ride!=null and ride_shown:pose*=ride.offset(i)
		if cars[i].global_transform!=pose:
			cars[i].global_transform=pose
			moved+=1
		if skip_parts: continue
		for j in bogie_count:
			var position: Vector3 = _bogie_at[i][j]
			var a := _spots[k]
			var b := _spots[k+1]
			var centre := _spots[k+2]
			k+=3
			if a.distance_squared_to(b) > .0001:
				var bogie_pose:=Transform3D(Basis.looking_at((a - b) * sign_dir, Vector3.UP), centre + Vector3.UP * (RAIL_TOP + position.y))
				if bogies[i][j].global_transform!=bogie_pose:bogies[i][j].global_transform=bogie_pose
		var turned := travelled
		if i == 0 and _run != null:
			# The locomotive running round: its wheels turn with its own way.
			turned = 0.0 if _run_wheel_u < 0.0 else (_run_u - _run_wheel_u) * sign_dir
			_run_wheel_u = _run_u
		_wheel_angles[i] -= turned * sign_dir / _radius[i]
		if turned!=0:
			for axle in axles[i]:axle.rotation.x=_wheel_angles[i]
		if equipment_changed:
			_update_pantographs(i)
			var leading := i == (cars.size() - 1 if train.cab_end == 2 else 0)
			lamps[i][0].visible = leading and sign_dir > 0
			lamps[i][1].visible = leading and sign_dir < 0
			for lamp: Dictionary in head_lamps[i]:
				lamp.node.set_surface_override_material(lamp.surface, lamp.lit if leading else lamp.dark)
	if equipment_changed:_show_tail()
	if _run == null:_run_wheel_u = -1.0
	_equipment_cab=train.cab_end
	_still_key=key
	if profiling:
		# A count, not a time: vehicles moved this frame (the tracer shows "n_moved 23.00").
		part_us.n_moved=int(part_us.get("n_moved",0))+moved*1000
		_p=_part("view_cars",_p)
	_lamps_near()
	if profiling:_p=_part("view_lamps",_p)
	if gangways!=null:gangways.update()
	if profiling:_p=_part("view_gangways",_p)
	if cab_on or passenger_on or walk_car>=0 or camera_car>=0:update_interior_lighting();tune_interior_lighting()
	if profiling:_p=_part("view_interior",_p)


var _run_wheel_u := -1.0

## The last vehicle and its outer end: the car drawn furthest from the head, and the end
## of it facing away. While a run-round is drawn the marks stay where they came in (on the
## old tail, now at the head end); the guard moves them once the locomotive is on.
func tail_end_shown() -> Array:
	if _run != null and _hauled:
		# Before the turn the tail was the old layout's: the last coach's rear, or after an
		# earlier run-round the first coach's front.
		var old_flip := not _flip
		var car := 1 if old_flip else cars.size() - 1
		var rear := -1.0 if bool(formation[car].reverse) else 1.0
		return [car, int(-rear if old_flip else rear)]
	var last := 0
	for i in cars.size():
		if _center(i) > _center(last):last = i
	return [last, 1 if _direction(last) > 0 else -1]

## Shows the last-vehicle marks and tail lamps on the last vehicle's outer end only.
func _show_tail() -> void:
	var shown := tail_end_shown()
	tail_shown = shown
	for i in cars.size():
		var end: int = shown[1] if i == shown[0] else 0
		var own := CoachEnds.show_tail(models[i], end)
		for side in 2:
			var want := end != 0 and not own and end == (-1 if side == 0 else 1)
			if want and tail_lamps[i][side] == null:
				var pitch: float = float(formation[i].pitch)
				tail_lamps[i][side] = preload("res://game/train_night_lights.gd").tail_lamp(cars[i], -pitch*.5+.1 if side == 0 else pitch*.5-.1, side == 1)
			if tail_lamps[i][side] != null:tail_lamps[i][side].visible = want

func _update_pantographs(index: int) -> void:
	var contacts := PackedVector3Array()
	for j in pantographs[index].size():
		var mechanism: Dictionary = specs[index].pantographs[j]
		if mechanism.has("rotations"):
			# Solved poses from the converter (raised to the wire / housed).
			# Each locomotive raises the pantograph trailing in the direction
			# of travel, so both push-pull WAP-5s run on their rear one.
			var up: bool = bool(mechanism.rear) == (_direction(index) > 0)
			var pose: Array = mechanism.rotations[0 if up else 1]
			for k in 3:pantographs[index][j][k].rotation.x = float(pose[k])
			if up and pantographs[index][j][2] != null: contacts.append(_contact_point(index, pantographs[index][j][2]))
			continue
		var raised := true
		if pantographs[index].size() == 2:
			# The trailing one: a locomotive that has run round leads with its other end.
			raised = ("REAR" in mechanism.nodes[0]) == (_direction(index) > 0)
		elif choice == "wag12":
			raised = index == (1 if train.cab_end == 1 else 0)
		var angle: float = asin((CONTACT_HEIGHT - mechanism.base) / mechanism.arms) if raised else mechanism.lower_angle
		for k in 3:
			# Source Y axis maps to Godot -X. The centre joint counter-rotates.
			pantographs[index][j][k].rotation.x = -mechanism.sign * angle * (-2.0 if k == 1 else 1.0)
		if raised and pantographs[index][j][2] != null: contacts.append(_contact_point(index, pantographs[index][j][2]))
	if panto_contacts.size() > index and panto_contacts[index] != contacts:
		panto_contacts[index] = contacts
		panto_revision += 1

## Where a raised pantograph's head meets the contact wire, in its car's space (from the
## head's own pivot, without the scene tree). Read by game/pantograph_arcs.gd.
func _contact_point(index: int, head: Node3D) -> Vector3:
	var to_car := head.transform
	var node: Node = head.get_parent()
	while node != null and node != cars[index]:
		if node is Node3D: to_car = (node as Node3D).transform * to_car
		node = node.get_parent()
	return Vector3(to_car.origin.x, CONTACT_HEIGHT, to_car.origin.z)


func cab_transform() -> Transform3D:
	var i := cars.size() - 1 if train.cab_end == 2 else 0
	# Driven from the model's rear cab: a light engine run backwards, or a locomotive that
	# has run round its rake (it leads with its other end).
	var opposite := _direction(i) < 0
	var eye := CabClasses.eye(formation[i].model, specs[i].eyes, opposite)
	var look := Vector3(0, -.06, 1 if opposite else -1)
	if formation[i].model=="wap7" and specs[i].get("detailed_materials", false):
		# Driver and assistant sit 1.4 m behind the windscreen (was 1.7 m: the screen was a
		# narrow band above the desk and signals were hard to see).
		var positions := [Vector3(-.78,3.10,-8.25),Vector3(.90,3.10,-8.25),Vector3(0,3.13,-7.47),Vector3(0,3.0,-6.6)]
		eye = positions[cab_position]
		if opposite: eye = Vector3(-eye.x,eye.y,-eye.z)
		if cab_position == 3: look.z *= -1.0
	# The player's own seat adjustment for this class of cab (game/cab_view_preferences.gd):
	# to the driver's right, up and forward, whichever way the cab faces.
	var own: Vector3 = CabViewPrefs.offset(str(formation[i].get("model", ""))) if i < formation.size() else Vector3.ZERO
	if own != Vector3.ZERO and not (formation[i].model == "wap7" and cab_position == 3):
		var facing := 1.0 if opposite else -1.0
		eye += Vector3(-own.x * facing, own.y, own.z * facing)
	var transform := cars[i].global_transform
	return Transform3D(Basis.looking_at(transform.basis * look, transform.basis.y), transform * eye)


func head_out_transform(side: int) -> Transform3D:
	if passenger_head_out:
		var car: Node3D=cars[passenger_coach]
		var eye: Vector3=car.to_local(passenger_transform().origin)
		var direction: float=_direction(passenger_coach)
		eye.x=side*1.90*direction
		var forward: Vector3=car.global_basis*Vector3(0,-.025,-direction)
		return Transform3D(Basis.looking_at(forward,car.global_basis.y),car.to_global(eye))
	var i := cars.size() - 1 if train.cab_end == 2 else 0
	var opposite := _direction(i) < 0
	var eye := CabClasses.eye(formation[i].model, specs[i].eyes, opposite)
	if formation[i].model=="wap7" and specs[i].get("detailed_materials", false):
		eye = Vector3(0, 3.05, 7.8 if opposite else -7.8)
	eye.x = side * 1.90 * (-1.0 if opposite else 1.0)
	var transform := cars[i].global_transform
	var forward := transform.basis * Vector3(0, -.025, 1 if opposite else -1)
	return Transform3D(Basis.looking_at(forward, transform.basis.y), transform * eye)


func cycle_cab_position() -> String:
	var i := cars.size()-1 if train.cab_end==2 else 0
	if formation[i].model!="wap7" or not specs[i].get("detailed_materials", false): return ""
	cab_position = (cab_position+1)%4
	return ["WAP-7 driver seat", "WAP-7 assistant seat", "WAP-7 cab overview", "WAP-7 machinery aisle"][cab_position]


func set_cab_view(on: bool) -> void:
	cab_on = on
	_apply_glass()


func set_passenger_view(on: bool) -> void:
	passenger_on = on
	_apply_glass()


## An outside camera flown in through the wall (the user, 8 December 2026: "why is the interior of
## trains dark when going in via external cam?"): the coach's lamps are lit only for the car you
## sit or walk in, so a camera inside another found it dark. The car the camera is inside (-1:
## none) gets them, and its clear glass, while it is there.
## The same for a camera that comes near: the nearest car within CAMERA_NEAR metres is lit with
## its two neighbours either side, so coaches do not light up as the camera reaches them.
## Looked at every sixth frame.
const CAMERA_NEAR := 14.0
var camera_car := -1
var camera_inside := false
var _look_frame := 0
func look_inside(eye: Vector3) -> void:
	if _interior_light == null: return
	_look_frame += 1
	if _look_frame % 6 != 0: return
	var found := -1
	var inside := false
	if not (cab_on or passenger_on or walk_car >= 0) and not cars.is_empty() and is_instance_valid(cars[0]) and (cars[0] as Node3D).global_position.distance_to(eye) < cars.size() * 26.0 + CAMERA_NEAR:
		var nearest := CAMERA_NEAR
		for i in cars.size():
			var car = cars[i]
			if not is_instance_valid(car): continue
			var p: Vector3 = (car as Node3D).to_local(eye)
			var half: float = float(formation[i].get("pitch", 23.5)) * .5 if i < formation.size() else 11.7
			if absf(p.x) < 1.6 and p.y > .9 and p.y < 4.1 and absf(p.z) < half - .3:
				found = i; inside = true; break
			# Distance to the car's body, as a box.
			var d := Vector3(maxf(absf(p.x) - 1.6, 0.0), maxf(maxf(.5 - p.y, p.y - 4.2), 0.0), maxf(absf(p.z) - half, 0.0)).length()
			if d < nearest: nearest = d; found = i
	if found == camera_car and inside == camera_inside: return
	camera_car = found; camera_inside = inside
	_apply_glass()


func _apply_glass() -> void:
	var active := walk_car if walk_car>=0 else (camera_car if camera_car>=0 else (passenger_coach if passenger_on else (cars.size() - 1 if train.cab_end == 2 else 0)))
	var inside := cab_on or passenger_on or walk_car>=0 or camera_car>=0
	# (Clear glass only for the car you are in: a camera that is merely near keeps the outside glass.)
	var see_out := cab_on or passenger_on or walk_car>=0 or (camera_car>=0 and camera_inside)
	for i in glass.size():
		for pane in glass[i]:
			pane.node.set_surface_override_material(pane.surface, pane.clear if i == active and see_out else (pane.lit if inside and absi(i - active) <= 2 else pane.exterior))
	_interior_light.visible = inside
	if inside: _light_neighbours(active, true)
	else: _light_neighbours(0, false)
	if _interior_light.visible:update_interior_lighting()


func passenger_coaches() -> Array:
	var result := []
	for i in cars.size():
		if not specs[i].passengers.is_empty(): result.append(i)
	# From the head back, as drawn (a rake whose locomotive ran round is the other way).
	result.sort_custom(func(a, b): return _center(a) < _center(b))
	return result


func change_passenger_coach(delta: int) -> void:
	passenger_coach = posmod(passenger_coach + delta, cars.size())
	while specs[passenger_coach].passengers.is_empty():
		passenger_coach = posmod(passenger_coach + delta, cars.size())
	passenger_bay = 0
	passenger_seat_index = -1
	_apply_glass()


func change_passenger_bay(delta: int) -> void:
	passenger_seat_index = -1
	passenger_bay = posmod(passenger_bay + delta, 9)


func passenger_transform() -> Transform3D:
	var model: String = formation[passenger_coach].model
	var aisle := 0.0
	if specs[passenger_coach].has("aisle"): aisle = float(specs[passenger_coach].aisle)
	elif model.ends_with("_1a"): aisle = -1.05
	elif model.right(2) in ["2a", "3a", "sl"]: aisle = -.60
	var eye := Vector3(aisle, 2.65, 6.5 - passenger_bay * 1.6)
	var look := Vector3(0, -.02, -1)
	if passenger_seat:
		var seats: Array = specs[passenger_coach].passengers
		var seat: Dictionary = seats[clampi(passenger_seat_index,0,seats.size()-1) if passenger_seat_index>=0 else mini(passenger_bay*maxi(1,seats.size()/9),seats.size()-1)]
		eye = _v(seat.position) + Vector3.UP * 1.12
		look = _v(seat.forward) + Vector3.DOWN * .04
	var transform := cars[passenger_coach].global_transform
	return Transform3D(Basis.looking_at(transform.basis * look, transform.basis.y), transform * eye)


func passenger_name() -> String:
	return "%s · CAR %d · %s %d" % [str(formation[passenger_coach].model).to_upper().replace("_", " "), passenger_coach + 1, "SEAT" if passenger_seat else "AISLE", passenger_seat_index+1 if passenger_seat and passenger_seat_index>=0 else passenger_bay+1]


func interior_audio_position() -> Vector2:
	if walk_car>=0: return Vector2(_center(walk_car)+_direction(walk_car)*walk_eye.z,maxf(.8,walk_eye.y-.5))
	var i := passenger_coach if passenger_on else (cars.size() - 1 if train.cab_end == 2 else 0)
	var camera := passenger_transform() if passenger_on else cab_transform()
	var eye := cars[i].to_local(camera.origin)
	return Vector2(_center(i) + _direction(i) * eye.z, maxf(.8, eye.y - .5))


func passenger_audio_position() -> Vector2:
	return interior_audio_position()


func head_position() -> Vector3:
	return _point(0)


func overview_position() -> Vector3:
	return _point(train.length * .5)


func sound_axles() -> Array:
	return Stock.sound_axles(choice, train.cab_end == 2, train.rake_profile)


func _v(value: Array) -> Vector3:
	return Vector3(value[0], value[1], value[2])
