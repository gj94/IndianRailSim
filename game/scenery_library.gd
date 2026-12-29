extends RefCounted
## Shared, spatially instanced original assets with consistent PBR materials.
const ROOT := "res://assets/models/scenery/"
const Cells := preload("res://game/spatial_batches.gd")
const Trees := preload("res://game/tree_models.gd") # the trees made for this game (docs/trees.md)
var _view_ref: WeakRef
var view: Variant:
	get: return _view_ref.get_ref() if _view_ref!=null else null
var meshes := {}
var finishes := {}
var placements := {}
var far_placements := {} # impostor-only canopy beyond the detailed corridor
var counts := {}
var impostors := {}
const LOD_FADE := 16.0 # fade-out band of small ground cover at the end of its range (not trees: see scenery_lod.gd)
const TREES := {
	"coconut_palm":Vector2(13.644375,6.201989),
	"young_palm":Vector2(12.346182,3.796909),
	"mango_tree":Vector2(12.399399,3.950090),
	"rain_tree":Vector2(15.785943,4.540256),
	"tree_small_02":Vector2(6.295639,2.275827),
	# The new lines' plants (tools/blender/build_regional_flora.py, docs/regional-scenery.md).
	"palmyra_palm":Vector2(21.258170,9.662805),
	"neem_tree":Vector2(11.679230,4.654997),
	"thorn_scrub":Vector2(7.213543,2.069438),
	"teak_tree":Vector2(16.027405,7.285184),
	"land_rubber_tree":Vector2(14.304613,6.502097),"land_areca_palm":Vector2(17.349618,7.886190),"land_areca_pepper_palm":Vector2(17.383616,7.901644), # agent land (tools/blender/build_land_scenery.py)
	"bamboo_clump":Vector2(16.835464,6.590507)}
const TREE_DETAIL_DISTANCE := 95.0
var bounds := []
var catalog: Dictionary = {}
var use_batches:=true
var _requested:={}
func _init(world_view=null) -> void:
	_view_ref=weakref(world_view) if world_view!=null else null
func place(kind: String,position: Vector3,angle: float=0.0,scale: Vector3=Vector3.ONE) -> void:
	if meshes.has("tree_Mango_A"): # (a station's own library has no catalogue, but these)
		var chosen: Array=Trees.choose(kind,position,scale)
		if Trees.vine(kind,chosen[0],position):_put("tree_Pepper_A",position,angle,chosen[1])
		kind=chosen[0];scale=chosen[1]
	if catalog.has("tf3_BLD_Home_Verandah_01"):
		kind=preload("res://game/trackside_assets.gd").resolve(kind)
	_put(kind,position,angle,scale)
func _put(kind: String,position: Vector3,angle: float,scale: Vector3) -> void:
	if not placements.has(kind): placements[kind]=[]
	placements[kind].append(Transform3D(Basis(Vector3.UP,angle).scaled_local(scale),position))
	counts[kind]=counts.get(kind,0)+1
## Distant canopy: billboard impostor only (no mesh LOD), for the outer band.
## Kinds resolve to the same baked trackside species as the near trees
## (coconut_palm -> tf3 coconut, mango_tree -> jackfruit ...), so the canopy
## beyond the corridor matches the trees beside the line in colour and shape.
## Scale may be non-uniform: y lifts palms to 18-25 m, a narrow x/z makes
## an areca-like palm from the coconut atlas.
func place_far(kind: String,position: Vector3,angle: float=0.0,scale: Vector3=Vector3.ONE) -> void:
	var chosen: Array=Trees.choose(kind,position,scale,true)
	if Trees.has(chosen[0]) and impostors.has(chosen[0]):kind=chosen[0];scale=chosen[1]
	else:kind=far_kind(kind)
	if kind.is_empty():return
	if not far_placements.has(kind):far_placements[kind]=[]
	far_placements[kind].append(Transform3D(Basis(Vector3.UP,angle).scaled_local(scale),position))
	counts[kind]=counts.get(kind,0)+1

const FAR_ALIASES:={"coconut_palm":"tf3_KL_LS_Coconut_Tall_A","young_palm":"tf3_KL_LS_Coconut_Leaning_B",
	"mango_tree":"tf3_KL_LS_Jackfruit_Tree","rain_tree":"tf3_KL_LS_Jackfruit_Tree","tree_small_02":"tf3_KL_LS_Jackfruit_Tree",
	"banana_clump":"tf3_KL_LS_Banana_Clump"}
## The impostor kind drawn for a canopy placement ("" when there is none).
func far_kind(kind: String) -> String:
	var resolved: String=FAR_ALIASES.get(kind,kind)
	if impostors.has(resolved):return resolved
	return kind if TREES.has(kind) else ""

## Cell size of the impostor-only canopy batches: one batch per kind per tile
## keeps the draw count flat however dense the canopy is (vertex work of a
## quad per tree is negligible; covered pixels are what cost).
const FAR_CELL := 512.0
var single_view_canopy:=false # set for tiles away from the line (see _far_mesh)
const FAR_RANGE := 2700.0
func _flush_far() -> void:
	var Lod:=preload("res://game/scenery_lod.gd")
	tune_foliage(impostors)
	for kind in far_placements:
		var offset:=Vector3.ZERO
		if kind.begins_with("tf3_") or Trees.has(kind):
			var atlas: Dictionary=preload("res://game/trackside_assets.gd").atlases.get(kind,{})
			if atlas.has("centre"):offset=Vector3(float(atlas.centre[0]),0,float(atlas.centre[2]))
		var part:={mesh=_far_mesh(kind) if single_view_canopy else (impostors[kind] if impostors.has(kind) else _impostor_mesh(kind)),transform=Transform3D(Basis.IDENTITY,offset),impostor=true}
		for group in Lod.groups(far_placements[kind],[part],FAR_CELL):
			var node:=Lod.instance(group,part)
			node.name="FarCanopy_"+kind
			node.set_meta("scenery_kind",kind);node.set_meta("impostor",true)
			# No engine fade: it never showed on these (the shader's ALPHA replaces
			# it) and only moved the cards into the transparent pass.
			node.visibility_range_end=FAR_RANGE
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			view.root.add_child(node)
	far_placements.clear()

## The canopy billboards' own copy of a species' impostor: one atlas view per
## pixel (no cross-fade between neighbouring views). Thousands of small,
## layered cards near the horizon made the cross-fade's second albedo and
## normal fetch the dearest part of the canopy in the cab view; at their size
## the 5.6 degree view step of the 64-view atlases does not show.
static var _far_meshes:={}
## All of them during the set-up, on the main thread: made by a builder they ask the renderer something with the lock
## held, and the renderer answers only when the main thread comes round. Had that one wanted the lock then, both waited for good.
func prepare_far() -> void:
	for kind: String in impostors:
		if impostors[kind] is QuadMesh and (Trees.has(kind) or TREES.has(kind) or kind.begins_with("tf3_KL_")):_far_mesh(kind)
func _far_mesh(kind: String) -> Mesh:
	if not impostors.has(kind):return _impostor_mesh(kind)
	_tune_lock.lock()
	if not _far_meshes.has(kind):
		var mesh: Mesh=impostors[kind].duplicate()
		var source: Material=impostors[kind].material if impostors[kind] is PrimitiveMesh else null
		if source is ShaderMaterial and mesh is PrimitiveMesh:
			var mat: ShaderMaterial=source.duplicate()
			mat.set_shader_parameter("blend_views",false)
			mesh.material=mat
		mesh.get_aabb() # built here, in the lock: two threads building it at once left it with no surface (build_primitives)
		_far_meshes[kind]=mesh
	var result: Mesh=_far_meshes[kind]
	_tune_lock.unlock()
	return result

## Kerala foliage is a deep, glossy green: the baked coconut fronds and
## jackfruit leaves read pale and sky-blue ("feather dusters"). Darken the
## shared leaf materials of the meshes and the matching impostor atlases once.
const FROND_TINT := Color(.52,.63,.38)
const LEAF_TINT := Color(.74,.80,.66)
static var _tuned_meshes:={}
static var _tuned_impostors:={}
static var _tune_lock:=Mutex.new()
## Each palm's crown (its trunk top, model space): the frond and midrib wind bends about it
## (scenery_frond.gdshader frond_wind(), docs/weather.md "Wind in the vegetation").
const PALM_CROWNS := {"Coconut_Tall_A":Vector3(.99,11.74,0.0),"Coconut_Leaning_B":Vector3(3.05,8.70,0.0),"Coconut_Juvenile_C":Vector3(.11,2.28,0.0)}
static func _palm_crown(kind: String) -> Vector3:
	for model in PALM_CROWNS:
		if kind.contains(model):return PALM_CROWNS[model]
	return PALM_CROWNS.Coconut_Tall_A
static var _palettes:={}
static func tune_mesh(kind: String,mesh: Mesh) -> void:
	var banana:=kind.contains("KL_LS_Banana_Clump")
	if not kind.contains("KL_LS_Coconut") and not kind.contains("KL_LS_Jackfruit") and not banana:return
	_tune_lock.lock()
	if not _tuned_meshes.has(mesh.get_instance_id()):
		_tuned_meshes[mesh.get_instance_id()]=true
		var crown:=_palm_crown(kind)
		for surface in mesh.get_surface_count():
			var mat:=mesh.surface_get_material(surface)
			# The palm's midribs, nuts and crown parts (vertex-colour palette): they move with
			# the leaflets. One material per palm model (LOD0-2 share it).
			if kind.contains("KL_LS_Coconut") and mat is ShaderMaterial and mat.shader!=null and mat.shader.resource_path.ends_with("scenery_palette.gdshader"):
				var key:="%s %s" % [mat.get_rid(),crown]
				if not _palettes.has(key):
					var moving: ShaderMaterial=mat.duplicate()
					moving.set_shader_parameter("frond_wind_on",true)
					moving.set_shader_parameter("frond_crown",crown)
					preload("res://game/world_motion.gd").opt_in(moving) # agent motion (docs/world-motion.md)
					_palettes[key]=moving
				mesh.surface_set_material(surface,_palettes[key])
				continue
			if not mat is StandardMaterial3D:continue
			var name: String=mat.resource_name
			if name.ends_with("Coconut_Frond") and kind.contains("KL_LS_Coconut"):
				mesh.surface_set_material(surface,_frond(mat,FROND_TINT,.72,.2,crown))
			elif name.ends_with("Coconut_Old_Fawn") and kind.contains("KL_LS_Coconut"):
				mesh.surface_set_material(surface,_frond(mat,Color.WHITE,mat.roughness,mat.metallic_specular,crown))
			elif name.ends_with("Elliptic_Leaf"):
				mat.albedo_color=LEAF_TINT;mat.roughness=.6;mat.metallic_specular=.3
		# Banana clumps and jackfruit trees sway in the wind (game/shaders/scenery_sway.gdshader):
		# every surface of the model alike, so leaves, stalks and fruit stay together.
		if banana or kind.contains("KL_LS_Jackfruit"):
			for surface in mesh.get_surface_count():
				var mat:=mesh.surface_get_material(surface)
				if mat is StandardMaterial3D:mesh.surface_set_material(surface,_sway(mat,banana))
				elif mat is ShaderMaterial and mat.shader!=null and mat.shader.resource_path.ends_with("scenery_palette.gdshader"):
					mesh.surface_set_material(surface,_sway_palette(mat,banana))
	_tune_lock.unlock()
## Coconut leaflets are strips a few centimetres wide: beyond about 40 m they are
## thinner than a pixel, and with TAA the crowns read half transparent and smeared
## against the sky. The frond shader keeps each strip at least about a pixel wide.
## One material per source material (LOD0-2 of a palm share theirs).
static var _fronds:={}
static func _frond(source: StandardMaterial3D,tint: Color,roughness: float,specular: float,crown:=PALM_CROWNS.Coconut_Tall_A) -> ShaderMaterial:
	var key:="%s %s %s %s" % [source.resource_name,tint,source.albedo_texture.get_rid() if source.albedo_texture else 0,crown]
	if _fronds.has(key):return _fronds[key]
	var mat:=ShaderMaterial.new();mat.resource_name=source.resource_name
	mat.shader=load("res://game/shaders/scenery_frond.gdshader")
	mat.set_shader_parameter("frond_crown",crown)
	mat.set_shader_parameter("albedo_texture",source.albedo_texture)
	mat.set_shader_parameter("normal_texture",source.normal_texture)
	mat.set_shader_parameter("albedo_tint",Vector3(tint.r,tint.g,tint.b)*Vector3(source.albedo_color.r,source.albedo_color.g,source.albedo_color.b))
	mat.set_shader_parameter("roughness",roughness);mat.set_shader_parameter("specular",specular)
	mat.set_shader_parameter("normal_depth",source.normal_scale if source.normal_enabled else 0.0)
	preload("res://game/world_motion.gd").opt_in(mat) # agent motion: fronds bob, crowns nod (docs/world-motion.md)
	_fronds[key]=mat
	return mat
## The swaying TF3 plants (game/shaders/scenery_sway.gdshader): height of the model's top,
## the breeze sway there, the lean downwind at 10 m/s and the gust flap, metres.
const SWAY := {true:[4.7,.06,.10,.05], false:[8.4,.07,.12,.03]} # banana clump, jackfruit
static var _sways:={}
static func _sway_params(mat: ShaderMaterial,banana: bool) -> void:
	var s: Array=SWAY[banana]
	mat.set_shader_parameter("sway_height",s[0]);mat.set_shader_parameter("sway_amp",s[1])
	mat.set_shader_parameter("sway_lean",s[2]);mat.set_shader_parameter("sway_flap",s[3])
	preload("res://game/world_motion.gd").opt_in(mat) # agent motion: the leaves lift and turn at their own moments (docs/world-motion.md)
## The StandardMaterial3D look (albedo colour x texture, roughness, specular, normal map:
## all these models use) in a shader that sways. One material per source material.
static func _sway(source: StandardMaterial3D,banana: bool) -> ShaderMaterial:
	var key:="%s %s" % [source.get_rid(),banana]
	if _sways.has(key):return _sways[key]
	var mat:=ShaderMaterial.new();mat.resource_name=source.resource_name
	mat.shader=load("res://game/shaders/scenery_sway.gdshader")
	mat.set_shader_parameter("albedo",source.albedo_color)
	mat.set_shader_parameter("use_albedo_texture",source.albedo_texture!=null)
	if source.albedo_texture!=null:mat.set_shader_parameter("texture_albedo",source.albedo_texture)
	mat.set_shader_parameter("roughness",source.roughness)
	mat.set_shader_parameter("specular",source.metallic_specular)
	mat.set_shader_parameter("use_normal_map",source.normal_enabled and source.normal_texture!=null)
	if source.normal_texture!=null:mat.set_shader_parameter("texture_normal",source.normal_texture)
	mat.set_shader_parameter("normal_scale",source.normal_scale)
	_sway_params(mat,banana)
	_sways[key]=mat
	return mat
static func _sway_palette(source: ShaderMaterial,banana: bool) -> ShaderMaterial:
	var key:="palette %s %s" % [source.get_rid(),banana]
	if _sways.has(key):return _sways[key]
	var mat: ShaderMaterial=source.duplicate()
	mat.set_shader_parameter("sway_on",true)
	_sway_params(mat,banana)
	_sways[key]=mat
	return mat
static func tune_foliage(atlas_meshes: Dictionary) -> void:
	_tune_lock.lock()
	for kind in atlas_meshes:
		if _tuned_impostors.has(kind) or Trees.has(kind):continue
		var tint:=Color.WHITE
		if kind.contains("KL_LS_Coconut"):tint=FROND_TINT
		elif kind.contains("KL_LS_Jackfruit"):tint=LEAF_TINT
		# The banana's picture is its model's own colour; what made the model read
		# pale beside a flat green billboard is its waxy blades catching the sky
		# (roughness .51, specular .5 in the source), so the billboard takes those.
		elif kind.contains("KL_LS_Banana"):tint=Color.WHITE
		# The older baked broadleaf atlases are much darker than their meshes
		# and the Kerala species: lift them to the jackfruit's green.
		elif kind in ["rain_tree","mango_tree","tree_small_02"]:tint=Color(1.3,1.45,1.05)
		# The new lines' plants: their baked atlases read darker than their models.
		elif kind in ["palmyra_palm","neem_tree","thorn_scrub","teak_tree","bamboo_clump"]:tint=Color(1.4,1.45,1.15)
		else:continue
		_tuned_impostors[kind]=true
		var mesh: Mesh=atlas_meshes[kind]
		var mat: ShaderMaterial=mesh.material if mesh is PrimitiveMesh else null
		if mat!=null:
			mat.set_shader_parameter("albedo_tint",Vector3(tint.r,tint.g,tint.b))
			mat.set_shader_parameter("foliage",true)
			if kind in ["rain_tree","mango_tree","tree_small_02"]:mat.set_shader_parameter("crown_share",.6)
			if kind.contains("KL_LS_Banana"):
				mat.set_shader_parameter("surface_roughness",.51);mat.set_shader_parameter("surface_specular",.5)
	_tune_lock.unlock()

func material(kind: String) -> Material:
	if finishes.has(kind): return finishes[kind]
	var mat:=ShaderMaterial.new()
	mat.shader=load("res://game/shaders/scenery_surface.gdshader")
	if kind=="banana_leaf":
		mat.shader=load("res://game/shaders/scenery_banana.gdshader")
		finishes[kind]=mat
		return mat
	if kind=="architecture":
		mat.shader=load("res://game/shaders/scenery_architecture.gdshader")
		for pair in [["wall","plastered_wall"],["roof","roof_tiles"]]:
			for suffix in [["albedo","diff"],["normal","nor_gl"],["rough","rough"]]:
				mat.set_shader_parameter(pair[0]+"_"+suffix[0],view.ph_tex(pair[1],suffix[1]))
		mat.set_shader_parameter("aged_wall",view.ph_tex("red_brick_plaster_patch_02","diff"))
		mat.set_shader_parameter("aged_normal",view.ph_tex("red_brick_plaster_patch_02","nor_gl"))
		mat.set_shader_parameter("house_wear",preload("res://game/house_wear.gd").strength()) # TRAIN_GAME_NO_HOUSE_WEAR=1 turns it off
		finishes[kind]=mat
		return mat
	if kind=="broadleaf":
		mat.shader=load("res://game/shaders/scenery_scanned_leaf.gdshader");mat.render_priority=-2 # (before the mist: docs/ground-mist.md)
		mat.set_shader_parameter("leaf_albedo",load(ROOT+"tree_small_02_tree_small_02_leaves_diff_1k.png"))
		mat.set_shader_parameter("leaf_normal",load(ROOT+"tree_small_02_tree_small_02_leaves_nor_gl_1k.png"))
		mat.set_shader_parameter("use_vertex_tint",true)
		preload("res://game/world_motion.gd").opt_in(mat) # agent motion: boughs ride, wind fronts pass through the crown (docs/world-motion.md)
		finishes[kind]=mat
		return mat
	if kind in ["leaves","grass"]:
		mat.shader=load("res://game/shaders/scenery_foliage.gdshader")
		if kind=="grass":
			mat.set_shader_parameter("height_scale",1.5)
			mat.set_shader_parameter("wind_strength",.09)
		preload("res://game/world_motion.gd").opt_in(mat,true) # agent motion: wind fronts, the train's slipstream (docs/world-motion.md)
		finishes[kind]=mat
		return mat
	var texture_name:=""
	var metres:=2.0
	match kind:
		"masonry":
			texture_name="plastered_wall"
			mat.set_shader_parameter("weathering",.62)
			mat.set_shader_parameter("paint_variation",.85)
		"bark":
			mat.set_shader_parameter("bark_surface",true)
			mat.set_shader_parameter("material_tint",Vector3(.60,.57,.50))
			mat.set_shader_parameter("weathering",.34)
		"roof":
			texture_name="roof_tiles"
			metres=1.15
			mat.set_shader_parameter("weathering",.18)
		"metal":
			mat.set_shader_parameter("metallic_value",.45)
			mat.set_shader_parameter("roughness_value",.63)
			mat.set_shader_parameter("weathering",.22)
		"glass":
			mat.set_shader_parameter("metallic_value",.27)
			mat.set_shader_parameter("roughness_value",.24)
			mat.set_shader_parameter("weathering",.045)
		"sign":
			mat.set_shader_parameter("roughness_value",.68)
			mat.set_shader_parameter("weathering",.1)
		_:
			mat.set_shader_parameter("weathering",.16)
	if not texture_name.is_empty():
		mat.set_shader_parameter("textured",true)
		mat.set_shader_parameter("metres",metres)
		for pair in [["surface_albedo","diff"],["surface_normal","nor_gl"],["surface_roughness","rough"]]:
			mat.set_shader_parameter(pair[0],view.ph_tex(texture_name,pair[1]))
	if kind in ["masonry","roof","metal","wood"]: # house weathering (docs/house-weathering.md)
		mat.set_shader_parameter("wear_category",{"masonry":1,"roof":2,"metal":3,"wood":9}[kind]);mat.set_shader_parameter("house_wear",preload("res://game/house_wear.gd").strength())
	finishes[kind]=mat
	return mat
static func _path(kind: String) -> String:
	return "res://assets/models/trackside/"+kind.trim_prefix("tf3_")+".gltf" if kind.begins_with("tf3_") else ROOT+kind+".glb"

## Starts reading these models on background threads; asset() then collects
## each one (waiting only if it is not read yet). At start-up the main thread
## read some four seconds of model files one after another.
func request(kinds: Array) -> void:
	if DisplayServer.get_name()=="headless":return
	for kind: String in kinds:
		if meshes.has(kind):continue
		if use_batches and kind.begins_with("tf3_") and ResourceLoader.exists("res://assets/models/trackside/batched/"+kind.trim_prefix("tf3_")+".res"):continue
		var path:=_path(kind)
		if _requested.has(path) or not ResourceLoader.exists(path):continue
		if ResourceLoader.load_threaded_request(path)==OK:_requested[path]=true

func asset(kind: String) -> Array:
	if meshes.has(kind): return meshes[kind]
	if use_batches and kind.begins_with("tf3_"):
		var batch_path: String="res://assets/models/trackside/batched/"+kind.trim_prefix("tf3_")+".res"
		if ResourceLoader.exists(batch_path):
			var batched: Mesh=load(batch_path)
			tune_mesh(kind,batched)
			meshes[kind]=[{mesh=batched,transform=Transform3D.IDENTITY}]
			return meshes[kind]
	var path:=_path(kind)
	var scene: PackedScene=ResourceLoader.load_threaded_get(path) if _requested.erase(path) else load(path)
	assert(scene!=null,"Scenery asset missing: "+kind)
	var instance:=scene.instantiate()
	var parts:=[]
	_collect(instance,Transform3D.IDENTITY,parts,kind)
	instance.free()
	for part in parts:tune_mesh(kind,part.mesh)
	meshes[kind]=parts
	return parts
func _collect(node: Node,parent: Transform3D,parts: Array,asset_kind: String="") -> void:
	var pose:=parent
	if node is Node3D: pose=parent*node.transform
	if node is MeshInstance3D:
		var mesh: Mesh=node.mesh.duplicate()
		for surface in mesh.get_surface_count():
			var source: Material=node.get_active_material(surface)
			if source is StandardMaterial3D and source.resource_name.begins_with("TF3_"):
				var retained: StandardMaterial3D=source.duplicate()
				retained.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				var windows:=preload("res://game/night_windows.gd")
				var shutter: bool=windows.is_shutter(asset_kind,source.resource_name)
				# The shop's glass includes cups/bottles. Only the residential
				# masters use this material for a small fixed lamp lens.
				var home: bool=asset_kind.begins_with("tf3_BLD_Home_") or asset_kind=="tf3_BLD_Cottage_Hipped_01"
				if (home and source.resource_name.ends_with("_glass")) or shutter:
					mesh.surface_set_material(surface,windows.window_material(retained,shutter))
				else:mesh.surface_set_material(surface,preload("res://game/house_wear.gd").standard(retained,asset_kind)) # kit buildings' wear (docs/house-weathering.md)
			elif source!=null and source.resource_name.begins_with("PH_"):
				var original: StandardMaterial3D=source.duplicate()
				original.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				if original.resource_name.contains("leaves"):
					original.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					original.alpha_scissor_threshold=.28
					original.alpha_antialiasing_mode=BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
					original.alpha_antialiasing_edge=.20
					original.cull_mode=BaseMaterial3D.CULL_DISABLED
				if original.resource_name.contains("leaves"):
					var leaves:=ShaderMaterial.new()
					leaves.shader=load("res://game/shaders/scenery_scanned_leaf.gdshader");leaves.render_priority=-2 # (before the mist: docs/ground-mist.md)
					leaves.set_shader_parameter("leaf_albedo",original.albedo_texture)
					leaves.set_shader_parameter("leaf_normal",original.normal_texture)
					leaves.set_shader_parameter("crown_height",3.0) # tree_small_02: a lower crown than the broadleaf trees
					preload("res://game/world_motion.gd").opt_in(leaves) # agent motion (docs/world-motion.md)
					mesh.surface_set_material(surface,leaves)
				else: mesh.surface_set_material(surface,original)
			else:
				var kind: String=source.resource_name.trim_prefix("SC_") if source!=null else "detail"
				mesh.surface_set_material(surface,material(kind))
		parts.append({mesh=mesh,transform=pose})
	for child in node.get_children(): _collect(child,pose,parts,asset_kind)
func flush() -> void:
	_flush_geometry()
	_flush_far()
	placements.clear()
func _flush_geometry() -> void:
	for kind in placements:
		if TREES.has(kind):
			_flush_tree(kind)
			continue
		if preload("res://game/building_impostors.gd").catalog.has(kind) and impostors.has(kind):
			preload("res://game/building_impostors.gd").flush(self,kind)
			continue
		if kind=="coastal_grass" and meshes.has("coastal_grass_medium"):
			preload("res://game/coastal_groundcover.gd").flush(self)
			continue
		if kind=="dry_grass":
			if meshes.has("dry_grass_medium"):preload("res://game/coastal_groundcover.gd").flush(self,kind)
			continue
		if kind.begins_with("tf3_") or Trees.has(kind):
			preload("res://game/trackside_assets.gd").flush(self,kind)
			continue
		for part in asset(kind):
			var transforms:=[]
			for placement in placements[kind]: transforms.append(placement*part.transform)
			for group in Cells.split(transforms,48.0 if kind in ["coastal_grass","rice_green","rice_ripe"] else (64.0 if TREES.has(kind) else (128.0 if kind in ["grass_tuft","verge_patch","reeds","shrub","banana_clump"] else 256.0))).values():
				var InstanceBuffer:=preload("res://game/instance_buffer.gd")
				var mm:=InstanceBuffer.make(part.mesh,group.transforms,InstanceBuffer.seeds(group.transforms,group.origin))
				preload("res://game/draw_pace.gd").mesh(part.mesh)
				var batch:=MultiMeshInstance3D.new()
				batch.name="District_"+kind
				batch.set_meta("scenery_kind",kind)
				batch.position=group.origin
				batch.multimesh=mm
				batch.visibility_range_end=_range(kind)
				batch.visibility_range_end_margin=LOD_FADE if TREES.has(kind) else 35
				if TREES.has(kind) or kind in ["verge_patch","coastal_grass","rice_green","rice_ripe","banana_clump"]: batch.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				if kind in ["grass_tuft","verge_patch","coastal_grass","reeds","rice_green","rice_ripe"]: batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				if kind in ["mango_tree","rain_tree"]: batch.lod_bias=1.0
				view.root.add_child(batch)
func _range(kind: String) -> float:
	if kind in ["tree_small_02","mango_tree","rain_tree","neem_tree","bamboo_clump"]: return 75.0
	if TREES.has(kind): return TREE_DETAIL_DISTANCE
	if kind.begins_with("passenger_") or kind.begins_with("villager_"): return 350.0
	if kind.begins_with("cow_"): return 480.0
	if kind.begins_with("goat_") or kind.begins_with("egret_"): return 260.0
	if kind=="telecom_mast": return 3500
	if kind=="coastal_grass": return 125
	if kind=="verge_patch": return 150
	if kind=="grass_tuft": return 135
	if kind=="reeds": return 210
	if kind=="shrub": return 430
	if kind=="banana_clump": return 300
	if kind in ["rice_green","rice_ripe"]:return 145
	if kind in ["country_canoe","fishing_skiff","courtyard_well","fishing_net_rack"]:return 500
	if kind in ["hatchback","auto_rickshaw","motorcycle","motorcycle_rider","tea_kiosk","produce_cart"]: return 650
	if kind in ["utility_pole","transformer","bus_shelter"]: return 850
	return 1800
func prepare_impostors() -> void:
	for kind in TREES:
		if not Trees.replaces(kind):impostors[kind]=_impostor_mesh(kind)
	_prepare_middle()
	# The dry country's grass (game/coastal_vegetation.gd): the rank grass in straw tones.
	if meshes.has("coastal_grass") and not meshes.has("dry_grass"):
		var Cover:=preload("res://game/coastal_groundcover.gd")
		var grass:=material("grass")
		meshes["dry_grass"]=[{mesh=Cover.mesh(grass,384,1.0,Cover.DRY_TONES),transform=Transform3D.IDENTITY}]
		meshes["dry_grass_medium"]=[{mesh=Cover.mesh(grass,96,2.0,Cover.DRY_TONES),transform=Transform3D.IDENTITY}]
		meshes["dry_grass_far"]=[{mesh=Cover.mesh(grass,24,4.0,Cover.DRY_TONES),transform=Transform3D.IDENTITY}]
	preload("res://game/building_impostors.gd").prepare(self)
	preload("res://game/village_scenery.gd").prepare(self) # agent village (docs/village-scenery.md)

## A QuadMesh or BoxMesh is only made at its first use, with no lock: used first by two
## builder threads at once it lost its material, and white cards stood among the trees ("p_surface
## = 0 is out of bounds"). Made here, on the main thread, before the builders start.
static func build_primitives(shared: Array) -> int:
	var made:=0
	for item in shared:
		if item is Array:made+=build_primitives(item);continue
		var mesh=item.get("mesh") if item is Dictionary else item
		if mesh is PrimitiveMesh:mesh.get_aabb();made+=1
	return made

func _impostor_mesh(kind: String) -> QuadMesh:
	var size: Vector2=TREES[kind]
	var mesh:=QuadMesh.new()
	mesh.size=Vector2.ONE*size.x
	mesh.center_offset=Vector3(0,size.y,0)
	var mat:=ShaderMaterial.new()
	mat.shader=load("res://game/shaders/scenery_impostor.gdshader");mat.render_priority=-2 # (before the mist: docs/ground-mist.md)
	mat.set_shader_parameter("centre_y",0.0)
	# Only 8 baked views (45 degrees apart): crossfade neighbouring views. Snapping
	# made crowns jump as a train passed, which read as shimmer just before the
	# billboard handed over to the full tree.
	mat.set_shader_parameter("blend_views",true)
	mat.set_shader_parameter("colour_atlas",load(ROOT+"impostors/"+kind+"_albedo.png"))
	mat.set_shader_parameter("normal_atlas",load(ROOT+"impostors/"+kind+"_normal.png"))
	mesh.material=mat
	return mesh

func _flush_tree(kind: String) -> void:
	var Lod:=preload("res://game/scenery_lod.gd")
	var mesh: QuadMesh=impostors[kind] if impostors.has(kind) else _impostor_mesh(kind)
	var parts: Array=asset(kind).duplicate()
	var middle: Array=middle_level(kind)
	if not middle.is_empty():
		_flush_levelled(kind,parts,middle,mesh)
		return
	parts.append({mesh=mesh,transform=Transform3D.IDENTITY,impostor=true})
	for group in Lod.groups(placements[kind],parts):
		for part in parts:
			var silhouette: bool=part.get("impostor",false)
			var node:=Lod.instance(group,part)
			node.name=("Canopy_" if silhouette else "District_")+kind
			node.set_meta("scenery_kind",kind);node.set_meta("impostor",silhouette)
			if silhouette:Lod.billboard(node,group,Lod.model_end(group,_range(kind)),2700,kind)
			else:Lod.level(node,0,Lod.model_end(group,_range(kind)))
			if silhouette:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			view.root.add_child(node)

## The scanned broadleaf trees' middle level (tools/build_tree_middle.gd): fewer, larger
## leaves and simpler wood. Loaded with the other models (prepare_impostors, main thread).
const MIDDLE := ["rain_tree","mango_tree","tree_small_02"]
const MIDDLE_CELL := 24.0 # small batches: a batch changes level as one, by its middle
const MIDDLE_REACH := 20.0 # no tree stands farther from the middle of such a batch
const MIDDLE_FROM := 38.0 # from a batch's middle, so no tree changes nearer than about 20 m
func middle_level(kind: String) -> Array:
	return meshes.get("middle:"+kind,[]) # in `meshes`, which every tile builder shares
func _prepare_middle() -> void:
	if OS.get_environment("TRAIN_GAME_NO_TREE_MIDDLE")=="1":return # for comparing
	for kind: String in MIDDLE:
		if Trees.replaces(kind):continue
		var whole: Array=asset(kind)
		if whole.size()!=1:continue
		var mesh: ArrayMesh=load(ROOT+"middle/"+kind+".res").duplicate()
		for s in mesh.get_surface_count():mesh.surface_set_material(s,whole[0].mesh.surface_get_material(s))
		meshes["middle:"+kind]=[{mesh=mesh,transform=whole[0].transform}]
		for step in ["shadow_far","shadow_least"]:
			var light: ArrayMesh=load(ROOT+"middle/"+kind+"_"+step+".res").duplicate()
			for s in light.get_surface_count():light.surface_set_material(s,whole[0].mesh.surface_get_material(s))
			meshes[step+":"+kind]=[{mesh=light,transform=whole[0].transform}]

## Full model near, middle level beyond, billboard last; the middle level casts the shadow
## at every distance, so it does not change when the model does (as the palms do it).
func _flush_levelled(kind: String,near: Array,middle: Array,card: Mesh) -> void:
	var TracksideAssets:=preload("res://game/trackside_assets.gd")
	var Lod:=preload("res://game/scenery_lod.gd")
	var parts:=near.duplicate();parts.append({mesh=card,transform=Transform3D.IDENTITY,impostor=true})
	var end: float=Lod.model_end({reach=MIDDLE_REACH},_range(kind))
	for group in Lod.groups(placements[kind],parts,MIDDLE_CELL):
		for role in 2:
			var part: Dictionary=[near[0],middle[0]][role]
			var node:=Lod.instance(group,part)
			node.name=["District_","Middle_"][role]+kind
			node.set_meta("scenery_kind",kind);node.set_meta("impostor",false)
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			Lod.joined(node,[0.0,MIDDLE_FROM][role],[MIDDLE_FROM,end][role],role==1)
			view.root.add_child(node)
	# One shadow and one billboard batch for the ground of many small ones. A billboard's own
	# numbers must describe the model batch it takes over from, so a small batch's end is counted
	# from the large one's: every tree's billboard is whole before its model can go.
	for group in Lod.groups(placements[kind],parts):
		for step in TracksideAssets.casters(self,kind,middle):
			var shadow:=Lod.instance(group,step.parts[0])
			TracksideAssets.dress_caster(shadow,kind,step,step.end==TracksideAssets.SHADOW_END)
			shadow.set_meta("scenery_kind",kind);shadow.set_meta("impostor",false)
			shadow.set_meta("gi_out",true) # these trees were never in the bounced light
			Lod.joined(shadow,step.begin,step.end,step.end==TracksideAssets.SHADOW_END)
			view.root.add_child(shadow)
		var silhouette:=Lod.instance(group,parts[-1])
		silhouette.name="Canopy_"+kind;silhouette.set_meta("scenery_kind",kind);silhouette.set_meta("impostor",true)
		silhouette.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Lod.billboard(silhouette,group,end,2700,kind,false,MIDDLE_REACH)
		view.root.add_child(silhouette)
