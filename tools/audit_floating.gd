extends SceneTree
## Things standing in the air near stations: every scenery instance and small mesh within
## --radius of each station (default 300 m) whose base is more than --gap above both the
## ground (geo.ground_at, earthworks included) and every drawn surface under it.
## Headless; writes .local/world/floating-<tag>.json and prints a summary by mesh.
##   godot --headless --path . --script res://tools/audit_floating.gd -- --codes=KTYM,ERS [--all] [--tag=x]
var game
var codes:=["KTYM"]
var radius:=300.0
var gap:=.5
var tag:="audit"
const CELL:=4.0
const IGNORE:=["OHE_","Indicator_","Lineside_","Rails","Sleepers","HLOD_","Fastenings","Fishplates","LooseGranite","Label"]
func _initialize() -> void:
	set_meta("route","kerala_coast");set_meta("traffic_seed",0)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--codes="):codes=Array(arg.trim_prefix("--codes=").split(","))
		if arg.begins_with("--radius="):radius=float(arg.trim_prefix("--radius="))
		if arg.begins_with("--gap="):gap=float(arg.trim_prefix("--gap="))
		if arg.begins_with("--tag="):tag=arg.trim_prefix("--tag=")
	call_deferred("run")

func settle(code: String) -> void:
	var started:=Time.get_ticks_msec()
	for i in 8:await process_frame
	while (game.wv.loading or not game.wv.loaded.has("station:"+code) or game.wv.has_pending_work()) and Time.get_ticks_msec()-started<180000:await process_frame
	for i in 20:await process_frame

func run() -> void:
	change_scene_to_file("res://game/main.tscn")
	await process_frame;await process_frame
	game=current_scene;game.set_physics_process(false)
	await settle("ERS")
	game._set_paused(true)
	if "--all" in OS.get_cmdline_user_args():
		codes=game.world.stations.map(func(s):return s.code)
	var report:={radius=radius,gap=gap,stations={}}
	var totals:={}
	for code: String in codes:
		var found: Array=game.world.stations.filter(func(s):return s.code==code)
		if found.is_empty():continue
		var station: Dictionary=found[0]
		game._visit_station(game.world.stations.find(station));await settle(code)
		var rows:=audit(station)
		report.stations[code]=rows
		var by:={}
		for r in rows:by[r.mesh]=by.get(r.mesh,0)+1;totals[r.mesh]=totals.get(r.mesh,0)+1
		print("FLOATING ",code," ",rows.size()," ",JSON.stringify(by))
		var file:=FileAccess.open("res://.local/world/floating-%s.json" % tag,FileAccess.WRITE)
		file.store_string(JSON.stringify(report,"\t"));file.close()
	print("FLOATING_TOTAL ",JSON.stringify(totals))
	print("DONE")
	OS.kill(OS.get_process_id())

func _centre(station: Dictionary) -> Vector3:
	var placement:=preload("res://game/coastal_station_placement.gd")
	if placement.available(station.code):
		return placement.site(game.world,station,game.wv.coordinate_origin).position
	return station.origin-game.wv.coordinate_origin

func audit(station: Dictionary) -> Array:
	var centre:=_centre(station)
	var cells:={}            # Vector2i -> Array of [a,b,c,owner]
	var items:=[]            # {box, mesh, owner}
	var stack:=[game]
	while not stack.is_empty():
		var n: Node=stack.pop_back()
		for c in n.get_children():stack.append(c)
		if not n is GeometryInstance3D or not n.is_visible_in_tree():continue
		var g: GeometryInstance3D=n
		var path:=str(g.get_path())
		if path.contains("/Service_"):continue
		if g is MultiMeshInstance3D:
			var mm: MultiMesh=g.multimesh
			if mm==null or mm.mesh==null:continue
			var name:=_mesh_name(mm.mesh,g)
			if _ignored(name,g):continue
			var local:=mm.mesh.get_aabb()
			var count:=mm.instance_count if mm.visible_instance_count<0 else mm.visible_instance_count
			for i in count:
				var box: AABB=(g.global_transform*mm.get_instance_transform(i))*local
				if _near(box,centre):items.append({box=box,mesh=name,owner=g.get_instance_id()})
		elif g is MeshInstance3D and g.mesh!=null:
			var box: AABB=g.global_transform*g.mesh.get_aabb()
			if not _near(box,centre,80.0):continue
			var faces: PackedVector3Array=g.mesh.get_faces()
			var xf: Transform3D=g.global_transform
			var owner:=g.get_instance_id()
			for t in range(0,faces.size(),3):
				var a: Vector3=xf*faces[t];var b: Vector3=xf*faces[t+1];var c: Vector3=xf*faces[t+2]
				# Upward-facing or flat-ish surfaces only (things stand on them).
				if absf((b-a).cross(c-a).normalized().y)<.3:continue
				var lo:=Vector2i(floori(minf(a.x,minf(b.x,c.x))/CELL),floori(minf(a.z,minf(b.z,c.z))/CELL))
				var hi:=Vector2i(floori(maxf(a.x,maxf(b.x,c.x))/CELL),floori(maxf(a.z,maxf(b.z,c.z))/CELL))
				if (hi.x-lo.x+1)*(hi.y-lo.y+1)>400:continue
				for x in range(lo.x,hi.x+1):
					for z in range(lo.y,hi.y+1):
						var key:=Vector2i(x,z)
						if not cells.has(key):cells[key]=[]
						cells[key].append([a,b,c,owner])
			var name:=_mesh_name(g.mesh,g)
			if not _ignored(name,g) and box.size.x<12 and box.size.z<12:
				items.append({box=box,mesh=name,owner=owner})
	var rows:=[]
	for item in items:
		var box: AABB=item.box
		# Lamp glows, boards and small fittings hang from posts and canopies by design.
		if item.mesh.ends_with("QuadMesh") or item.mesh=="StationBoard":continue
		if maxf(box.size.x,maxf(box.size.y,box.size.z))<.6:continue
		var bottom:=box.position.y
		var c:=box.get_center()
		var worst:=INF
		for offset in [Vector2.ZERO,Vector2(-.3,-.3),Vector2(.3,-.3),Vector2(-.3,.3),Vector2(.3,.3)]:
			var p:=Vector2(c.x+offset.x*box.size.x,c.z+offset.y*box.size.z)
			var under: float=bottom-game.wv.terrain_height(p.x,p.y)
			for tri in cells.get(Vector2i(floori(p.x/CELL),floori(p.y/CELL)),[]):
				if tri[3]==item.owner:continue
				var y:=_height(p,tri[0],tri[1],tri[2])
				if is_nan(y) or y>bottom+.35:continue
				under=minf(under,bottom-y)
			worst=minf(worst,under)
			if worst<=gap:break
		if worst>gap:
			var at: Vector3=c+game.wv.coordinate_origin
			rows.append({mesh=item.mesh,gap=snappedf(worst,.01),at=[snappedf(at.x,.1),snappedf(box.position.y+game.wv.coordinate_origin.y,.01),snappedf(at.z,.1)],size=[snappedf(box.size.x,.1),snappedf(box.size.y,.1),snappedf(box.size.z,.1)]})
	rows.sort_custom(func(a,b):return a.gap>b.gap)
	return rows

func _near(box: AABB,centre: Vector3,margin: float=0.0) -> bool:
	var c:=box.get_center()
	return Vector2(c.x-centre.x,c.z-centre.z).length()<radius+margin+box.size.length()*.5

func _ignored(name: String,g: Node) -> bool:
	for prefix in IGNORE:
		if name.begins_with(prefix) or str(g.name).begins_with(prefix):return true
	return g is Label3D

func _mesh_name(mesh: Mesh,g: Node) -> String:
	var name:=mesh.resource_name
	if name.is_empty():name=mesh.resource_path.get_file()
	if name.is_empty():name=str(g.name).get_slice("@",0)
	if name.is_empty():name=str(g.get_parent().name).get_slice("@",0)+"/"+mesh.get_class()
	return name.left(60)

## Height of the triangle abc above p (x,z), or NAN outside it.
static func _height(p: Vector2,a: Vector3,b: Vector3,c: Vector3) -> float:
	var v0:=Vector2(b.x-a.x,b.z-a.z);var v1:=Vector2(c.x-a.x,c.z-a.z);var v2:=Vector2(p.x-a.x,p.y-a.z)
	var d:=v0.x*v1.y-v1.x*v0.y
	if absf(d)<.000001:return NAN
	var u:=(v2.x*v1.y-v1.x*v2.y)/d;var v:=(v0.x*v2.y-v2.x*v0.y)/d
	if u<-.001 or v<-.001 or u+v>1.002:return NAN
	return a.y+u*(b.y-a.y)+v*(c.y-a.y)
