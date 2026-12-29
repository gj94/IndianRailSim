extends RefCounted
## Immutable rendered-footprint exclusion shared by scenery workers.
static func build(world: RailWorld):
	var result=preload("res://game/geographic_scenery_occupancy.gd").new()
	for edge in world.graph.edges.values():
		result.add_line(edge.points,3.15)
	for station in world.stations:
		for face in preload("res://sim/platform_faces.gd").entries(station):
			var span:=preload("res://sim/berth_clearance.gd").platform_span(world,face.edge)
			for s in range(floori(span.x),ceili(span.y),12):
				var a:=world.graph.position(face.edge,s);var b:=world.graph.position(face.edge,minf(s+12,span.y))
				var right: Vector3=world.graph.tangent(face.edge,s,1).cross(Vector3.UP)*face.platform_side
				var polygon:=PackedVector2Array()
				for p in [a+right*1.9,b+right*1.9,b+right*(2.02+face.platform_width+.3),a+right*(2.02+face.platform_width+.3)]:
					polygon.append(Vector2(p.x,p.z))
				result.add_polygon(polygon,.15)
	for sig in world.signals.values():
		var p:=world.graph.position(sig.edge,sig.s)
		var right:=world.graph.tangent(sig.edge,sig.s,sig.dir).cross(Vector3.UP)
		p+=right*3.3
		result.add_road(Vector2(p.x,p.z),Vector2(p.x,p.z),1.2)
	return result

## The strips of floor behind the platforms (game/platform_back.gd), after the speed boards and the lineside
## furniture have found their places: the strips were cut round those (tools/bake_platform_backs.gd), and none moves.
static func add_backs(result,world: RailWorld) -> void:
	const Back:=preload("res://game/platform_back.gd")
	for station in world.stations:
		for face in preload("res://sim/platform_faces.gd").entries(station):
			for piece: Array in Back.pieces(Back.strip(station,face.edge,face.platform_side)):
				var ring:=PackedVector2Array()
				for corner: Array in [[piece[0],0.0],[piece[1],0.0],[piece[1],piece[3]],[piece[0],piece[2]]]:
					# (No corner twice: a ring with one counts far places as inside it.)
					if corner[1]==0.0 and ring.size()>1:continue
					var p: Vector3=world.graph.position(face.edge,corner[0])+world.graph.tangent(face.edge,corner[0],1).cross(Vector3.UP)*face.platform_side*(2.02+face.platform_width+corner[1]+.3)
					ring.append(Vector2(p.x,p.z))
				result.add_polygon(ring,.15,Back.OWNER)
