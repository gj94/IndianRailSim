extends RefCounted
## Rice standing in rows on the plots of kerala_paddy.gdshader (docs/ground-as-it-is.md "Paddy").
## One instance is 2 m square: eight rows a quarter of a metre apart, along the rows the field draws.
const RiceShader:=preload("res://game/shaders/paddy_rice.gdshader")
const CELL := 48.0   # MultiMesh cells (m)
const RANGE := 142.0 # the rows have sunk into the field by here (the shader)
const ROWS := 8
const TUFTS := 3     # cards along a row's 2 m
static var _mesh: ArrayMesh
static var _material: ShaderMaterial

## On the main thread before the tile builders start (verge_growth.gd prepare).
static func prepare(sprigs: Texture2D,noise: Texture2D) -> void:
	if _mesh==null:
		_material=ShaderMaterial.new();_material.shader=RiceShader;_material.render_priority=-2 # (before the mist: docs/ground-mist.md)
		_material.set_shader_parameter("sprigs",sprigs)
		preload("res://game/world_motion.gd").opt_in(_material,true)
		_mesh=_rows()
	if noise!=null:_material.set_shader_parameter("macro_noise",noise)

static func _rows() -> ArrayMesh:
	var rng:=RandomNumberGenerator.new();rng.seed=951
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in ROWS:
		for k in TUFTS:
			var turn:=rng.randf_range(-.42,.42)
			var along:=Vector3(cos(turn),0,sin(turn));var out:=along.cross(Vector3.UP)
			var middle:=Vector3((k+.5)*2.0/TUFTS-1.0+(row%2)*.33+rng.randf_range(-.12,.12),0,(row+.5)*2.0/ROWS-1.0+rng.randf_range(-.03,.03))
			var wide:=rng.randf_range(.46,.58);var lean:=out*rng.randf_range(-.12,.12)
			# The two pictures of guinea grass (cells 4 and 5 of the sprigs), without the air over them.
			var cell:=rng.randi()%2;var flip:=rng.randi()%2==1;var seed:=rng.randf()
			for i in [0,1,2,0,2,3]:
				var q: Vector2=[Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)][i]
				var u:=1.0-q.x if flip else q.x
				st.set_normal(out)
				st.set_uv((Vector2(cell,1)+Vector2(lerpf(.004,.996,u),lerpf(.996,.105,q.y)))*.25)
				st.set_uv2(Vector2(row,seed))
				st.add_vertex(middle+along*(q.x*2.0-1.0)*wide+(Vector3.UP+lean)*q.y)
	st.index()
	var m:=st.commit();m.surface_set_material(0,_material)
	m.custom_aabb=AABB(Vector3(-1.7,-.1,-1.4),Vector3(3.4,1.2,2.8))
	return m

## items: [place in the tile, plot (kerala_scenery.gd parcel), a number of its own].
static func add(c,items: Array) -> void:
	var cells:={}
	for item in items:
		var at: Vector3=item[0]
		var key:=Vector2i(floori(at.x/CELL),floori(at.z/CELL))
		if not cells.has(key):cells[key]=[]
		cells[key].append(item)
	for key: Vector2i in cells:
		var list: Array=cells[key]
		var origin:=Vector3((key.x+.5)*CELL,list[0][0].y,(key.y+.5)*CELL)
		var poses:=[];var customs:=PackedColorArray()
		for item in list:
			var h: int=item[2]
			# The field's rows run along x or z, by the plot; half the squares are turned round.
			var turn:=(0.0 if fposmod(float(item[1].seed)*7.31,1.0)>.5 else PI*.5)+(PI if h&1 else 0.0)
			poses.append(Transform3D(Basis(Vector3.UP,turn),item[0]-origin))
			customs.append(Color(item[1].stage,item[1].seed,float((h>>1)&255)/255.0,0))
		var node:=MultiMeshInstance3D.new()
		node.name="Rice_%d_%d" % [key.x,key.y]
		node.set_meta("scenery_kind","rice")
		node.multimesh=preload("res://game/instance_buffer.gd").make(_mesh,poses,customs)
		node.position=origin
		node.visibility_range_end=RANGE+CELL*.75
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.root.add_child(node)
