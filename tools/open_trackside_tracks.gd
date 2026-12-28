extends SceneTree
## Headless: every track and platform of the map, for tools/maps/open_trackside.py, which keeps houses and trees off them
## (docs/open-trackside-data.md). The loops and yard roads are laid by the simulation, no file has them.
##   <godot> --headless --path . --script res://tools/open_trackside_tracks.gd -- --out=<file.json>
func _initialize() -> void:
	var out:=""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):out=a.trim_prefix("--out=")
	var world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var tracks:=[];var platforms:=[]
	for id: String in world.graph.edges:
		var line:=[]
		for p: Vector3 in world.graph.edges[id].points:line.append([snappedf(p.x,.01),snappedf(p.z,.01)])
		tracks.append(line)
	for station in world.stations: # as game/vegetation_clearance.gd
		for face in preload("res://sim/platform_faces.gd").entries(station):
			var span:=preload("res://sim/berth_clearance.gd").platform_span(world,face.edge)
			var near:=[];var far:=[]
			for s in range(floori(span.x),ceili(span.y)+12,12):
				var at:=minf(s,span.y)
				var a: Vector3=world.graph.position(face.edge,at)
				var right: Vector3=world.graph.tangent(face.edge,at,1).cross(Vector3.UP)*face.platform_side
				var p: Vector3=a+right*1.7;var q: Vector3=a+right*(2.1+face.platform_width)
				near.append([snappedf(p.x,.01),snappedf(p.z,.01)]);far.push_front([snappedf(q.x,.01),snappedf(q.z,.01)])
			platforms.append(near+far)
	var file:=FileAccess.open(out,FileAccess.WRITE)
	file.store_string(JSON.stringify({tracks=tracks,platforms=platforms}))
	file.close()
	print("TRACKS %d pieces of track, %d platforms -> %s" % [tracks.size(),platforms.size(),out])
	quit()
