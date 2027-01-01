extends RefCounted
## Route boards on coach sides carry the train's own service, as on Indian Railways:
## the train number and kind on the first line, where it runs from and to on the
## second. The models' boards (the stainless LHB name panels lettered "INDIAN RAILWAYS", the
## blank yellow ICF route board) are found by their material and shape, covered with a fresh
## plate of the same paint and lettered at load. Presentation only.
## The board's paint: LHB stainless name panels (lettered INDIAN RAILWAYS), the ICF
## yellow route board. Only side pieces of board shape are taken (see boards()).
const Words := preload("res://game/label_words.gd")
const MATERIALS := ["Satin_stainless", "Warning yellow"]
const MIN_LENGTH := 1.0
static var _found := {}   # model key -> [{centre, size, side}]

## The side boards of one model, in the model's own frame.
static func boards(model: Node3D, key: String) -> Array:
	if _found.has(key):return _found[key]
	var kept = preload("res://game/train_shapes.gd").of("boards").get(key) # as the build found them
	if kept is Array and kept.all(func(b):return model.has_node(NodePath(b.from[0]))):
		_found[key]=kept.map(func(b):return b.merged({material=(model.get_node(NodePath(b.from[0])) as MeshInstance3D).get_active_material(b.from[1])}))
		return _found[key]
	var pieces := []   # connected pieces of board paint: [{box: AABB, material}]
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var part := str(mesh.name)
		# ICF ends are painted warning yellow too; only the side shells hold route boards.
		if key.begins_with("icf_") and not "SHELL_SIDE" in part:continue
		if mesh.mesh==null:continue
		var to_model := Transform3D()
		var node: Node=mesh
		while node!=null and node!=model:
			if node is Node3D:to_model=(node as Node3D).transform*to_model
			node=node.get_parent()
		for surface in mesh.mesh.get_surface_count():
			var material: Material=mesh.get_active_material(surface)
			if material==null or not MATERIALS.any(func(m):return m in material.resource_name):continue
			if "Satin_stainless" in material.resource_name and not key.begins_with("lhb_"):continue
			var arrays: Array=mesh.mesh.surface_get_arrays(surface)
			var verts: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
			var index: PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array(range(verts.size()))
			# Vertices joined by triangles (union-find), then merged where they touch.
			var parent := PackedInt32Array(range(verts.size()))
			var find := func(x: int) -> int:
				while parent[x]!=x:parent[x]=parent[parent[x]];x=parent[x]
				return x
			for t in range(0,index.size(),3):
				var a: int=find.call(index[t])
				for k in [1,2]:
					var b: int=find.call(index[t+k])
					if a!=b:parent[b]=a
			var boxes := {}
			for v in verts.size():
				var r: int=find.call(v)
				var p: Vector3=to_model*verts[v]
				boxes[r]=AABB(p,Vector3.ZERO) if not boxes.has(r) else (boxes[r] as AABB).expand(p)
			for box: AABB in boxes.values():
				if absf(box.get_center().x)>1.2:pieces.append({box=box,material=material,from=[str(model.get_path_to(mesh)),surface]})
	var result := []
	for piece: Dictionary in pieces:
		var box: AABB=piece.box
		var side:=signf(box.get_center().x)
		if box.size.z>=MIN_LENGTH and box.size.y>.12 and box.size.y<.9 and box.size.z>box.size.y*2.5:
			# One board where pieces of it overlap (its panel and its rim): the larger.
			var twin:=-1
			for k in result.size():
				if result[k].side==side and absf(result[k].centre.z-box.get_center().z)<.3 and absf(result[k].centre.y-box.get_center().y)<.2:twin=k;break
			var entry:={centre=box.get_center(),size=box.size,side=side,outer=box.end.x if side>0 else box.position.x,material=piece.material,from=piece.from}
			if twin<0:result.append(entry)
			elif absf(entry.outer)>absf(result[twin].outer):result[twin]=entry   # its outer face
	_found[key]=result
	return result

## The two lines a board reads, from the train's service; [] when it has none.
static func text(train) -> Array:
	if train==null:return []
	var journey: Dictionary=train.get("journey") if train.get("journey") is Dictionary else {}
	var from := str(journey.get("origin", ""));var to := str(journey.get("destination", ""))
	if from.is_empty() or to.is_empty():return []
	var kind := str(train.service_name)
	# "Origin–Destination Mail / Express": the kind is what follows the route.
	var dash := kind.find("–")
	if dash>=0:
		var after := kind.substr(dash+1)
		kind = after.trim_prefix(to).strip_edges() if after.begins_with(to) else ""
	return [str(train.id), "%s – %s" % [_place(from), _place(to)], kind.to_upper()]

## One line for a board: the number and the route, as the narrow side boards carry.
static func line(train) -> String:
	var parts := text(train)
	return "" if parts.is_empty() else "%s  %s" % [parts[0], parts[1]]

static func _place(name: String) -> String:
	return name.to_upper().replace(" JUNCTION", " JN").replace(" CENTRAL", " CENTRAL").replace(" TOWN", " TOWN")

## Covers each board of `model` and letters it with the train's number and route.
static func dress(model: Node3D, key: String, train) -> void:
	var shown := line(train)
	if shown.is_empty():return
	for board: Dictionary in boards(model, key):
		var plate := MeshInstance3D.new();plate.name="RouteBoardPlate"
		var box := BoxMesh.new()
		box.size=Vector3(.012, board.size.y*.98, board.size.z*.99)
		plate.mesh=box;plate.material_override=board.material
		plate.position=Vector3(board.outer+board.side*.014, board.centre.y, board.centre.z)
		plate.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plate.visibility_range_end=140.0
		model.add_child(plate)
		var label := Label3D.new();label.name="RouteBoardText"
		Words.put(label,&"text",shown);Words.put(label,&"font_size",64);Words.put(label,&"outline_size",0)
		Words.put(label,&"horizontal_alignment",HORIZONTAL_ALIGNMENT_CENTER)
		# Fit the line to the board's length and height.
		Words.put(label,&"pixel_size",minf(board.size.z*.92/(maxi(1,shown.length())*64*.56), board.size.y*.72/64.0))
		Words.put(label,&"modulate",Color("15140f"));Words.put(label,&"double_sided",false);Words.put(label,&"shaded",true)
		label.position=Vector3(board.outer+board.side*.0215, board.centre.y, board.centre.z)
		label.rotation.y=PI*.5*board.side
		label.visibility_range_end=120.0
		model.add_child(label)
