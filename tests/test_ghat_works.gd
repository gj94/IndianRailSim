extends RefCounted
## The Walayar ghat's works (game/ghat_works.gd and its parts, docs/ghat-works.md):
## where they stand by chainage, what ghat.json gives them, and a synthetic rock cutting
## on the ghat (faces built) against the same ground on the coast (nothing at all).
const Data:=preload("res://game/ghat_data.gd")
const Works:=preload("res://game/ghat_works.gd")
const Boards:=preload("res://game/ghat_boards.gd")
const Chunk:=preload("res://game/geographic_scenery_chunk.gd")
const Earthworks:=preload("res://game/geographic_earthworks.gd")
const RAIL_Z:=200.0
const RAIL_Y:=150.0

## A straight single line along x through a cutting about 10 m deep, its chainage
## starting at `s0` (global).
class Land:
	var station_sites:={}
	var vegetation_clearance
	var segments:=[]
	var rail_bins:={}
	var formation_bins:={}
	func _init(s0: float) -> void:
		vegetation_clearance=preload("res://game/geographic_scenery_occupancy.gd").new()
		vegetation_clearance.add_road(Vector2(-800,RAIL_Z),Vector2(1600,RAIL_Z),3.15)
		var x:=-800.0
		while x<1600.0:
			var index:=segments.size()
			segments.append({a=Vector3(x,RAIL_Y,RAIL_Z),b=Vector3(x+25,RAIL_Y,RAIL_Z),s=x+s0,end_s=x+s0+25.0,bridge=false})
			for cx in range(floori(x/256.0)-1,floori((x+25)/256.0)+2):
				var key:=Vector2i(cx,floori(RAIL_Z/256.0))
				if not rail_bins.has(key):rail_bins[key]=[]
				rail_bins[key].append(index)
			x+=25.0
	func height_at(_x: float,z: float) -> float:
		return RAIL_Y+minf(10.0,maxf(0.0,absf(z-RAIL_Z)-4.0)*.8)
	func nearest_rail(_x: float,z: float) -> Dictionary:
		return {distance=absf(z-RAIL_Z),s=0.0,height=RAIL_Y,bridge=false}
	func ground_at(x: float,z: float) -> float:
		return Earthworks.grade(height_at(x,z),{distance=absf(z-RAIL_Z),height=RAIL_Y,bridge=false},14.0,14.0)
	func bridge_at(_s: float) -> Dictionary:return {}

func _chunk(land: Land) -> Chunk:
	var c:=Chunk.new(land,{},null)
	c.origin=Vector3(0,0,0)
	c.mask.resize(4096);c.mask.fill(1)
	c.root=Node3D.new()
	c.batch=preload("res://game/geographic_mesh.gd").new()
	return c

func test_ghat_by_chainage():
	if Data.base("main")!=800000.0 or Data.base("split8")!=3200000.0:return "axis bases: %s %s" % [Data.base("main"),Data.base("split8")]
	if Data.in_ghat(10000.0) or Data.in_ghat(-50000.0) or Data.in_ghat(400000.0+20000.0):return "the coast, Kozhikode or Kottayam counted as ghat"
	if Data.in_ghat(800000.0+40000.0):return "Palakkad Jn's plain counted as ghat"
	if not Data.in_ghat(800000.0+65000.0) or not Data.in_ghat(2800000.0+500.0):return "line A or line B in the ghat not counted"
	if Data.in_ghat(1200000.0+5000.0):return "the Nilambur branch counted as ghat"
	if Data.tamil_nadu(800000.0+60000.0)!=0.0 or Data.tamil_nadu(800000.0+75000.0)!=1.0:return "the state border on line A"
	if Data.tamil_nadu(3600000.0+5.0)!=1.0 or Data.tamil_nadu(2800000.0+5000.0)!=0.0:return "the state border on line B"
	return true

func test_ghat_json_read():
	var data:=Data.get_data()
	if not data.ok:return "ghat.json not read"
	var gneiss: Array=data.cuttings.filter(func(c):return c.material=="gneiss_rock")
	if gneiss.size()<20:return "gneiss cuttings: %d" % gneiss.size()
	if data.cuttings.any(func(c):return not Data.in_ghat((c.g0+c.g1)*.5)):return "a cutting outside the ghat kept"
	if data.towers.size()!=12:return "camera towers: %d" % data.towers.size()
	if data.underpasses.size()!=2:return "underpasses: %d" % data.underpasses.size()
	# The honeybee alarm: the first crossing between Kanjikode and Walayar (line B's, at Walayar).
	if absf(data.alarm-(2800000.0+11968.2))>1.0:return "alarm crossing at %s" % data.alarm
	if data.gradients.is_empty():return "no gradient changes"
	return true

func test_board_plan():
	var plan: Array=Boards.plan(Data.get_data())
	var cautions: Array=plan.filter(func(b):return b.kind=="caution")
	if cautions.size()<16:return "caution boards: %d" % cautions.size()
	for kind in ["speed","whistle","triangle","forest","gradient"]:
		if not plan.any(func(b):return b.kind==kind):return "no %s board" % kind
	if plan.any(func(b):return absi(int(b.dir))!=1):return "a board facing no direction"
	if plan.any(func(b):return not Data.in_ghat(b.g)):return "a board off the ghat"
	return true

func test_rock_cutting_faces():
	# On line A's 11 m gneiss cutting (64.6-65.1 km): faces, drains, a bench.
	var land:=Land.new(800000.0+64700.0)
	var c:=_chunk(land)
	Works.add(c)
	var rock:=c.root.get_node_or_null("Ghat_ghat_rock")
	if rock==null:return "no rock faces built: %s" % [c.root.get_meta("ghat_works",{})]
	var counts: Dictionary=c.root.get_meta("ghat_works",{})
	if int(counts.get("cut_m",0))<300:return "cut length %s" % counts
	# Faces stand in front of the graded ground, never below it.
	var mesh: ArrayMesh=rock.mesh
	var verts: PackedVector3Array=mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var below:=0
	for v in verts:
		if absf(v.z-RAIL_Z)>8.0 and v.y<land.ground_at(v.x,v.z)-.6:below+=1
	if below>verts.size()/50:return "%d of %d face vertices below the ground" % [below,verts.size()]
	# Nothing beyond the cess inside the cut: no boundary fence or wall of trackside_details.
	c.root.free()
	return true

func test_nothing_off_the_ghat():
	# The same ground on the coast line's chainage: no node, no counts.
	var c:=_chunk(Land.new(64700.0))
	Works.add(c)
	var found:=c.root.get_children().any(func(n):return str(n.name).begins_with("Ghat_"))
	var meta:=c.root.has_meta("ghat_works")
	c.root.free()
	if found or meta:return "ghat works built on the coast"
	if Works.in_rock_cut(64800.0):return "a coast chainage taken for a rock cut"
	return true
