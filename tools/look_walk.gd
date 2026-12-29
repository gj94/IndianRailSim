extends "res://tools/look.gd"
## Pictures from the eyes of a person on foot at a station (docs/walking.md), standing where the
## walker can stand (game/station_walk.gd), with a train on the road beside or below:
##   <godot> --path . --resolution 1600x900 --script res://tools/look_walk.gd -- --at="walk:TCR:up;walk:TCR:deck"
## Spots of the way from platform to platform: foot, up (on the stair), head, deck (over the
## line), down (coming down the other side), under (beside the stair), last (its foot); crossing,
## over (on the crossing); gate, path, front (the way to the station's front); island. A number
## after another colon takes another way (walk:SRR:up:1). Every option of tools/look.gd holds, and:
##   --train=<family>   what stands there (default lhb; none for no train)
##   --compare          from a station's second picture on: every place the walker can stand, half a
##                      metre apart round the walker, against the meshes drawn there
##   --marks            small red pegs on the floor where the surface says it is, a metre apart
const Walk := preload("res://game/station_walk.gd")
const Civil := preload("res://game/station_platform_civil.gd")
var nets := {}
var shown := ""
var stock_view
var pegs: Node3D
var seen := {}

func _place(text: String) -> Dictionary:
	if not text.begins_with("walk:"): return super._place(text)
	args["views"] = "eye"
	var bits := text.split(":")
	var place := super._place(bits[1])
	if place.is_empty(): return place
	place.tag = text.trim_prefix("walk:").replace(":", "-")
	place.code = bits[1]; place.spot = bits[2] if bits.size() > 2 else "up"; place.way = int(bits[3]) if bits.size() > 3 else 0
	return place

func _frame(place: Dictionary, view: String) -> bool:
	if view != "eye": return super._frame(place, view)
	var station: Dictionary = world.stations.filter(func(s): return s.code == place.code)[0]
	if not nets.has(place.code): nets[place.code] = Walk.build(world, station, wv._worker_data())
	var net = nets[place.code]
	var ways: Array = net.ways()
	var at := Vector3.INF; var look := Vector3.INF
	if place.spot in ["foot", "up", "head", "deck", "down", "under", "last", "over"] and not ways.is_empty():
		var way: Array = ways[mini(place.way, ways.size() - 1)]
		match place.spot:
			"foot": at = way[0] + (way[0] - way[1]).normalized() * Vector3(1, 0, 1) * 1.5; look = way[1] + Vector3.UP
			"up": at = way[0].lerp(way[1], .4); look = way[1] + Vector3.UP
			"head": at = way[1]; look = way[0].lerp(way[1], .3)
			"deck": at = way[1].lerp(way[2], .5); look = at + net.stair_line.f * -8.0 + (way[2] - way[1]).normalized() * 3.0 - Vector3.UP * 3.0
			"over": at = way[1].lerp(way[2], .3); look = way[2] + Vector3.UP
			"down": at = way[2].lerp(way[3], .25); look = way[3] + (way[3] - way[2]) * .2
			"last": at = way[3]; look = way[2] + Vector3.UP
			"under": at = way[0] + (way[1] - way[0]) * Vector3(1, 0, 1) * .3 + (way[2] - way[1]).normalized() * 1.7; look = at + (way[1] - way[0]) * Vector3(1, 0, 1)
	elif place.spot == "island":
		var nav = net.navs[mini(place.way, net.navs.size() - 1)]
		var s: float = (nav.start + nav.end) * .5 - 60.0
		at = nav.point(Vector2(s, 2.02 + nav.width - .3), net.origin); look = nav.point(Vector2(s + 12.0, 2.6), net.origin) + Vector3.UP
	elif place.spot in ["gate", "path", "front"] and net.gate.is_finite():
		var inward: Vector3 = (net.gate - net.entrance).normalized()
		match place.spot:
			"gate": at = net.gate + inward * 1.2; look = net.gate - inward * 6.0
			"path": at = net.gate - inward * 5.0; look = net.gate + Vector3.UP
			"front": at = net.entrance; look = net.gate.lerp(net.entrance, .5) + Vector3.UP * 2
	if not at.is_finite(): printerr("LOOK no such spot: ", place.tag); return false
	var feet := Vector3.INF
	for ring in 60:
		for k in maxi(1, ring * 5):
			var o := Vector2.from_angle(TAU * k / maxi(1, ring * 5)) * ring * .2
			if not feet.is_finite(): feet = net.stand(at.x + o.x, at.z + o.y, at.y)
			if not feet.is_finite(): feet = net.stand(at.x + o.x, at.z + o.y, at.y + .3)
			# (Beside the building, not in its closed rooms, which nobody can walk into.)
			if place.spot == "path" and feet.is_finite() and net.under(feet).get("kind") != "path": feet = Vector3.INF
	if not feet.is_finite(): printerr("LOOK nobody can stand at ", place.tag, " ", at); return false
	print("LOOK feet at ", feet + net.origin, " on ", net.under(feet).get("kind"), " asked ", at + net.origin)
	if args.has("compare") and seen.has(place.code): _compare(net, feet, place.tag)
	seen[place.code] = true
	_stock(place, station, net, feet)
	_pegs(net, feet)
	var shift: Vector3 = net.origin - wv.coordinate_origin
	cam.fov = 75.0
	lamp_car.visible = false
	cam.aim(feet + shift + Vector3.UP * 1.58, look + shift)
	return true

## A train on the road nearest to the walker, so that it stands below or beside.
func _stock(place: Dictionary, station: Dictionary, net, feet: Vector3) -> void:
	if str(args.get("train", "lhb")) == "none" or shown == place.code: return
	shown = place.code
	var roads: Array = station.platform_tracks.duplicate()
	roads.sort_custom(func(a, b): return _gap(a, feet + net.origin) < _gap(b, feet + net.origin))
	var road: String = roads[0]
	var t := Train.new("BELOW", 100.0)
	preload("res://sim/stock/ported_stock.gd").configure(t, str(args.get("train", "lhb")))
	var s: float = preload("res://game/station_platform_bands.gd").closest_s(world.graph, road, feet + net.origin)
	world.place_train(t, road, minf(s + 120.0, world.graph.edges[road].length - 20.0), 1)
	var parent := Node3D.new(); stage.add_child(parent)
	stock_view = preload("res://game/ported_train_view.gd").new()
	stock_view.build(t, world.graph, parent, wv)
	parent.position = -wv.coordinate_origin   # (without main.gd's motion it stands in absolute metres)
	stock_view.update()
	print("LOOK ", args.get("train", "lhb"), " on ", road, ", ", stock_view.cars.size(), " cars, the first at ", stock_view.cars[0].global_position + wv.coordinate_origin)

func _gap(road: String, at: Vector3) -> float:
	return world.graph.position(road, preload("res://game/station_platform_bands.gd").closest_s(world.graph, road, at)).distance_to(at)

## How far the walked floor is from the drawn one: the nearest face looking up at each place.
func _compare(net, feet: Vector3, tag: String) -> void:
	var shift: Vector3 = net.origin - wv.coordinate_origin
	var cells := {}
	var here := AABB(feet + shift - Vector3(16, 12, 16), Vector3(32, 24, 32))
	for node: MeshInstance3D in stage.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null or not (node.mesh is ArrayMesh) or not node.is_visible_in_tree(): continue
		if not (node.global_transform * node.mesh.get_aabb()).intersects(here): continue
		for k in node.mesh.get_surface_count():
			var arrays: Array = node.mesh.surface_get_arrays(k)
			if arrays.is_empty(): continue
			var v: PackedVector3Array = node.global_transform * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var index = arrays[Mesh.ARRAY_INDEX]
			var count: int = v.size() if index == null else index.size()
			for t in range(0, count - 2, 3):
				var a: Vector3 = v[t] if index == null else v[index[t]]; var b: Vector3 = v[t + 1] if index == null else v[index[t + 1]]; var c: Vector3 = v[t + 2] if index == null else v[index[t + 2]]
				var n := (c - a).cross(b - a)
				if n.y < .6 * n.length() or n.length() < 1e-7: continue
				for x in range(floori(minf(a.x, minf(b.x, c.x))), floori(maxf(a.x, maxf(b.x, c.x))) + 1):
					if absf(x - feet.x - shift.x) > 16: continue
					for z in range(floori(minf(a.z, minf(b.z, c.z))), floori(maxf(a.z, maxf(b.z, c.z))) + 1):
						if absf(z - feet.z - shift.z) > 16: continue
						var key := Vector2i(x, z)
						if not cells.has(key): cells[key] = []
						cells[key].append([a, b, c])
	var by := {}
	for i in range(-28, 29):
		for j in range(-28, 29):
			for up in [0.0, 1.5, -1.5, 3.0, -3.0, 5.0, -5.0, 7.0, -7.0]:
				var p: Vector3 = net.stand(feet.x + i * .5, feet.z + j * .5, feet.y + up, false)
				if not p.is_finite(): continue
				var q := p + shift
				var kind: String = net.under(p).get("kind", "?")
				var least := INF
				for tri: Array in cells.get(Vector2i(floori(q.x), floori(q.z)), []):
					# (Four rays, a finger apart: one alone can fall through the seam of two panels.)
					for o: Vector2 in [Vector2.ZERO, Vector2(.03, .01), Vector2(-.02, .03), Vector2(-.01, -.03)]:
						var hit = Geometry3D.ray_intersects_triangle(Vector3(q.x + o.x, q.y + 1.0, q.z + o.y), Vector3.DOWN, tri[0], tri[1], tri[2])
						if hit != null and absf(hit.y - q.y) < absf(least): least = hit.y - q.y
				if not by.has(kind): by[kind] = {places = 0, off = 0, most = 0.0, none = 0, where = Vector3.ZERO}
				var row: Dictionary = by[kind]
				row.places += 1
				if least == INF: row.none += 1; row.where = p + net.origin; continue
				if absf(least) > absf(row.most): row.most = least; if absf(least) > .12: row.where = p + net.origin
				if absf(least) > .12: row.off += 1
	for kind: String in by: print("LOOK compare %s %s: %d places, %d with no drawn floor within a metre, %d more than 12 cm off, at most %.3f m %s" % [tag, kind, by[kind].places, by[kind].none, by[kind].off, by[kind].most, by[kind].where if by[kind].none + by[kind].off > 0 else ""])

func _pegs(net, feet: Vector3) -> void:
	if not args.has("marks"): return
	if pegs != null: pegs.queue_free()
	pegs = Node3D.new(); stage.add_child(pegs)
	var mesh := BoxMesh.new(); mesh.size = Vector3(.05, .3, .05)
	var red := StandardMaterial3D.new(); red.albedo_color = Color.RED; red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = red
	for x in range(-14, 15):
		for z in range(-14, 15):
			for up in [0.0, 1.5, -1.5, 3.0, -3.0, 5.0, -5.0]:
				var p: Vector3 = net.stand(feet.x + x, feet.z + z, feet.y + up)
				if not p.is_finite(): continue
				var peg := MeshInstance3D.new(); peg.mesh = mesh
				peg.position = p + net.origin - wv.coordinate_origin   # half of it over the floor
				pegs.add_child(peg)
