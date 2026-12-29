extends RefCounted
## Verified source PBR meshes, authored tree LODs and baked distant silhouettes.
const ROOT:="res://assets/models/trackside/"
const Cells:=preload("res://game/spatial_batches.gd")
const Lod:=preload("res://game/scenery_lod.gd")
const ALIASES:={
	"coconut_palm":"KL_LS_Coconut_Tall_A","young_palm":"KL_LS_Coconut_Juvenile_C",
	"mango_tree":"KL_LS_Jackfruit_Tree","banana_clump":"KL_LS_Banana_Clump",
	"kerala_veranda":"BLD_Home_Verandah_01","laterite_cottage":"BLD_Cottage_Hipped_01",
	"coastal_shop":"BLD_TeaShop_Open_01","workshop":"BLD_Workshop_Corrugated_01",
	"courtyard_well":"BLD_Well_Roofed_01","country_canoe":"KL_LS_Country_Canoe",
	"rice_green":"KL_LS_Rice_Tuft_Green","rice_ripe":"KL_LS_Rice_Tuft_Ripe"}
const TREES:=["KL_LS_Coconut_Tall_A","KL_LS_Coconut_Leaning_B","KL_LS_Coconut_Juvenile_C","KL_LS_Jackfruit_Tree"]
const Models:=preload("res://game/tree_models.gd") # the trees made for this game (docs/trees.md)
static var catalog: Dictionary={}
static var atlases: Dictionary={}

static func resolve(kind: String) -> String:
	return "tf3_"+ALIASES[kind] if ALIASES.has(kind) else kind

static func prepare(library) -> void:
	catalog=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"manifest.json")).assets
	atlases=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"impostors/catalog.json"))
	Models.prepare(library) # before the catalogue: what stands in `meshes` already is not read again
	for kind in catalog:
		if Models.replaces(kind):continue
		preload("res://game/start_screen.gd").beat()
		library.asset(kind)
		library.catalog[kind]=catalog[kind]
	for name in TREES:
		var kind: String="tf3_"+name
		if Models.replaces(kind):continue
		var shadow_path: String=ROOT+"batched/"+name+"_shadow.res"
		library.meshes["shadow:"+kind]=[{mesh=load(shadow_path),transform=Transform3D.IDENTITY}] if library.use_batches and ResourceLoader.exists(shadow_path) else preload("res://game/scenery_shadow.gd").build(library.asset(kind+"_LOD2"))
		preload("res://game/world_motion.gd").dress_shadow(kind,library.meshes["shadow:"+kind]) # agent motion: a palm's shadow rides with its fronds (docs/world-motion.md)
		# Lighter levels away from the eye (tools/build_tree_middle.gd): a fourth of the model, and of the shadow.
		var coarsest: Array=library.asset(kind+"_LOD2")
		library.meshes[kind+"_LOD3"]=_lighter(name,"far",coarsest,coarsest)
		var caster: Array=library.meshes["shadow:"+kind]
		library.meshes["shadow:"+kind]=_lighter(name,"shadow_near",caster,caster)
		for step in SHADOW_STEPS.slice(1):
			var light: Array=_lighter(name,step.name,caster,[])
			if not light.is_empty():library.meshes[step.name+":"+kind]=light
	for alias in ALIASES:
		library.catalog[alias]=catalog["tf3_"+ALIASES[alias]]
	for kind in atlases:
		if Models.replaces(kind):continue
		preload("res://game/start_screen.gd").beat()
		var entry: Dictionary=atlases[kind]
		var mesh:=QuadMesh.new();mesh.size=Vector2.ONE*float(entry.width)
		mesh.center_offset=Vector3(0,float(entry.centre[1]),0)
		var mat:=ShaderMaterial.new();mat.shader=load("res://game/shaders/scenery_impostor.gdshader");mat.render_priority=-2 # (before the mist: docs/ground-mist.md)
		mat.set_shader_parameter("centre_y",0.0)
		mat.set_shader_parameter("view_count",float(entry.get("views",8)))
		mat.set_shader_parameter("atlas_columns",float(entry.get("columns",4)))
		mat.set_shader_parameter("blend_views",true) # 8-view atlases snapped 45 degrees at a time
		if kind.begins_with("tf3_BLD_"):mat.set_shader_parameter("building_wear",preload("res://game/house_wear.gd").strength()) # the near kit houses' wear, on average (docs/house-weathering.md)
		var name: String=kind.trim_prefix("tf3_")
		mat.set_shader_parameter("colour_atlas",load(ROOT+"impostors/"+name+"_albedo.png"))
		mat.set_shader_parameter("normal_atlas",load(ROOT+"impostors/"+name+"_normal.png"))
		if ResourceLoader.exists(ROOT+"impostors/"+name+"_windows.png"):
			mat.set_shader_parameter("window_mask",load(ROOT+"impostors/"+name+"_windows.png"))
			mat.set_shader_parameter("has_window_mask",true)
		mesh.material=mat;library.impostors[kind]=mesh
	Models.prepare_cards(library,atlases)

## A lighter mesh with the surfaces' materials of `like`, or `otherwise` where there is none.
static func _lighter(name: String,step: String,like: Array,otherwise: Array) -> Array:
	var path:="res://assets/models/scenery/middle/%s_%s.res" % [name.trim_prefix("KL_LS_"),step]
	if like.size()!=1 or not ResourceLoader.exists(path) or OS.get_environment("TRAIN_GAME_NO_TREE_MIDDLE")=="1":return otherwise
	var mesh: ArrayMesh=load(path).duplicate()
	if mesh.get_surface_count()!=like[0].mesh.get_surface_count():return otherwise
	for s in mesh.get_surface_count():mesh.surface_set_material(s,like[0].mesh.surface_get_material(s))
	return [{mesh=mesh,transform=like[0].transform}]

static func levels(kind: String) -> Array:
	if Models.has(kind):return Models.levels(kind)
	var name:=kind.trim_prefix("tf3_")
	if name in TREES:return [{kind=kind,begin=0.0,end=45.0},{kind=kind+"_LOD1",begin=45.0,end=95.0},{kind=kind+"_LOD2",begin=95.0,end=130.0},{kind=kind+"_LOD3",begin=130.0,end=190.0}]
	if atlases.has(kind):return [{kind=kind,begin=0.0,end=180.0 if name.begins_with("BLD_") else 85.0}]
	var distance:=220.0
	if "Rice_Tuft" in name:distance=100.0
	elif name in ["KR_U01","KR_U02","KR_U03"]:distance=650.0
	elif name.begins_with("BLD_"):distance=380.0
	return [{kind=kind,begin=0.0,end=distance}]

const LOD_FADE:=10.0 # fade-out band of kinds with no billboard, at the end of their range

## A tree's casters, by metres from the eye to the batch's middle. The last also stands for the
## tree in the bounced light, which takes no notice of distance.
const SHADOW_STEPS:=[{name="shadow",from=0.0},{name="shadow_far",from=45.0},{name="shadow_least",from=100.0}]
const SHADOW_END:=300.0
static func casters(library,kind: String,otherwise: Array) -> Array:
	var out:=[]
	var last: float=Models.shadow_end(kind) if Models.shadow_end(kind)>0.0 else SHADOW_END
	for step in SHADOW_STEPS:
		var parts: Array=library.meshes.get(step.name+":"+kind,otherwise if step.from==0.0 else [])
		if parts.is_empty():continue
		if not out.is_empty():out[-1].end=step.from
		out.append({parts=parts,begin=step.from,end=last})
	return out
static func dress_caster(node: GeometryInstance3D,kind: String,step: Dictionary,last: bool) -> void:
	node.name="TreeShadow_"+kind;node.set_meta("scenery_shadow",true)
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if step.begin>0.0 or not last:node.set_meta("shadow_band",Vector2(step.begin,step.end)) # kept by graphics_options.gd
	if not last:node.set_meta("gi_out",true)

const CARD_CELL := 256.0
## A near level or shadow of one of the made trees; `last` is where its batch's last level ends.
static func dress_near(node: MultiMeshInstance3D,kind: String,part: Dictionary,last: float) -> void:
	node.name="Trackside_"+kind
	node.set_meta("scenery_kind",kind);node.set_meta("impostor",false)
	if part.get("shadow",false):
		var small: float=Models.shadow_end(kind);var final: bool=part.end==(small if small>0.0 else SHADOW_END)
		dress_caster(node,kind,part,final)
		Lod.joined(node,part.begin,part.end,final)
		if final and small==0.0:node.visibility_range_end_margin=40.0
		# A crown's shadow is a solid shape: in the bounced light it kept the sky from all that stands under the tree,
		# and the ground there was black. Broad-leaved trees were never in it (gi_participation.gd); a palm's is slight.
		if Models.MODELS[kind].look!="palm":node.set_meta("gi_out",true)
	else:
		var ends: bool=part.end==Models.model_end(kind)
		Lod.joined(node,part.begin,last if ends else part.end,ends)
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

static func flush(library,kind: String) -> void:
	var chain:=levels(kind)
	var parts:=[]
	var tree: bool=kind.trim_prefix("tf3_") in TREES or Models.has(kind)
	for level in chain:
		for part in library.asset(level.kind):
			var entry: Dictionary=part.duplicate()
			entry.begin=level.begin;entry.end=level.end;entry.impostor=false
			parts.append(entry)
	if atlases.has(kind) and library.impostors.has(kind):
		var centre: Array=atlases[kind].centre
		parts.append({mesh=library.impostors[kind],transform=Transform3D(Basis.IDENTITY,Vector3(centre[0],0,centre[2])),
			begin=chain[-1].end,end=1800.0 if kind.contains("BLD_") else ((Models.card_end(kind) if Models.has(kind) else 2700.0) if tree else 420.0),impostor=true})
	if tree:
		# One inexpensive, stable caster survives the visual LOD transitions.
		# This replaces the expensive near-tree shadows rather than adding them.
		for step in casters(library,kind,library.asset(chain[-1].kind)):
			for part in step.parts:
				var entry: Dictionary=part.duplicate()
				entry.begin=step.begin;entry.end=step.end;entry.impostor=false;entry.shadow=true
				parts.append(entry)
	if Models.has(kind) and atlases.has(kind) and library.impostors.has(kind):
		# The trees made for this game: billboards in wide batches, the near models when the camera comes (near_trees.gd).
		var near:=parts.filter(func(part):return not part.impostor);var card: Dictionary=parts.filter(func(part):return part.impostor)[0]
		var groups:=Lod.groups(library.placements[kind],parts,64.0)
		for group in groups:preload("res://game/near_trees.gd").plan(library.view.root,kind,group,near,Lod.model_end(group,chain[-1].end))
		for node: MultiMeshInstance3D in Lod.billboards(groups,card,chain[-1].end,card.end,kind,CARD_CELL):
			node.name="Impostor_"+kind;node.set_meta("scenery_kind",kind);node.set_meta("impostor",true)
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			library.view.root.add_child(node)
		return
	var handed: bool=atlases.has(kind) # model levels switch outright, the billboard dithers in (scenery_lod.gd)
	for group in Lod.groups(library.placements[kind],parts,32.0 if "Rice_Tuft" in kind else 64.0):
		for part in parts:
			var node:=Lod.instance(group,part)
			node.name=("Impostor_" if part.impostor else "Trackside_")+kind
			node.set_meta("scenery_kind",kind);node.set_meta("impostor",part.impostor)
			# The last model level may stay a little longer than its nominal range (Lod.model_end).
			var last: float=Lod.model_end(group,chain[-1].end)
			if part.impostor:Lod.billboard(node,group,last,part.end,kind)
			elif handed:
				var shaded: bool=part.get("shadow",false);var ends: bool=part.end==(SHADOW_END if shaded else chain[-1].end)
				Lod.joined(node,part.begin,last if ends and not shaded else part.end,ends)
			else:
				# No billboard to hand over to: the kind fades out at the end of its
				# range (small things; the engine's fade is soft enough for them).
				node.visibility_range_begin=part.begin;node.visibility_range_end=part.end
				node.visibility_range_begin_margin=LOD_FADE;node.visibility_range_end_margin=LOD_FADE
				node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			if part.get("shadow",false):
				dress_caster(node,kind,part,part.end==SHADOW_END)
				if handed:Lod.joined(node,part.begin,part.end,part.end==SHADOW_END) # (again: the band is known now)
				node.visibility_range_end_margin=40.0 if part.end==SHADOW_END else node.visibility_range_end_margin
			elif tree or part.impostor or "Rice_Tuft" in kind:
				node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			library.view.root.add_child(node)
