extends SceneTree
## Builds the middle detail level of the scanned broadleaf trees (docs/open-trackside-data.md, "Cost"):
## the same model with fewer, slightly larger leaves, the ones hidden inside the crown left out first,
## and simpler wood. scenery_library.gd shows it from about 20 m and lets it cast the shadow.
## The trees had one level: 65,000 triangles and, on a rain tree, some 16 layers of leaf cards at any distance.
##   <godot> --headless --path . --script res://tools/build_tree_middle.gd
## Writes assets/models/scenery/middle/<kind>.res (derived from the CC0 models beside it).
const OUT := "res://assets/models/scenery/middle/"
const PLAN := { # share of the leaves kept, how much larger each is, share of the wood's triangles
	"rain_tree":{leaves=.36,grow=1.24,wood=.30},
	"mango_tree":{leaves=.36,grow=1.24,wood=.30},
	"tree_small_02":{leaves=.26,grow=1.75,wood=.30},
}

const KIT_ROOT := "res://assets/models/trackside/batched/KL_LS_"
const PALM := {
	far={leaves=.34,grow=1.6,whole=12,wood=.34},
	shadow_far={leaves=.25,grow=1.8,whole=12},
	shadow_least={leaves=.07,grow=3.7,whole=100,least=20}}
const KIT := { # `whole`: pieces of so many triangles stay as they are; `least`: those between it and `whole` go
	"Coconut_Tall_A":PALM,"Coconut_Leaning_B":PALM,"Coconut_Juvenile_C":PALM,
	"Jackfruit_Tree":{
		far={leaves=.40,grow=1.55,whole=12},
		shadow_near={leaves=.34,grow=1.65,whole=12},
		shadow_far={leaves=.12,grow=2.7,whole=12},
		shadow_least={leaves=.07,grow=3.2,whole=12}}}

## The same surfaces in the same order, lighter. A surface without leaves keeps its shape.
func _write(source: ArrayMesh,name: String,plan: Dictionary) -> void:
	var made:=ArrayMesh.new();var before:=0;var after:=0
	for s in source.get_surface_count():
		var arrays: Array=source.surface_get_arrays(s)
		var material:=source.surface_get_material(s)
		var label: String=(material.resource_name if material!=null else source.surface_get_name(s)).to_lower()
		before+=arrays[Mesh.ARRAY_INDEX].size()/3
		# On the kit trees every surface is loose pieces; on the scanned ones the bark is one skin.
		if plan.has("limbs") and not ("leaf" in label or "leaves" in label):arrays=_limbs(arrays,plan.limbs)
		elif "bark" in label and plan.has("wood"):arrays=_wood(arrays,plan.wood)
		else:
			arrays=_leaves(arrays,plan)
			if plan.has("wood") and "treevertex" in label:arrays=_wood(arrays,plan.wood) # a palm's midribs
		made.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		made.surface_set_name(made.get_surface_count()-1,source.surface_get_name(s))
		after+=arrays[Mesh.ARRAY_INDEX].size()/3
	print("MIDDLE %s: %d -> %d triangles" % [name,before,after])
	assert(ResourceSaver.save(made,OUT+name+".res",ResourceSaver.FLAG_COMPRESS)==OK)

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for kind: String in PLAN:
		var scene: Node=load("res://assets/models/scenery/%s.glb" % kind).instantiate()
		var holders:=scene.find_children("*","MeshInstance3D",true,false)
		if scene is MeshInstance3D:holders.append(scene)
		assert(holders.size()==1,kind+": one mesh expected")
		var source: ArrayMesh=holders[0].mesh
		var made:=ImporterMesh.new()
		for s in source.get_surface_count():
			var name: String=source.surface_get_material(s).resource_name
			var arrays: Array=source.surface_get_arrays(s)
			var before: int=arrays[Mesh.ARRAY_INDEX].size()/3
			arrays=_leaves(arrays,PLAN[kind]) if "leaf" in name or "leaves" in name else _wood(arrays,PLAN[kind].wood)
			made.add_surface(Mesh.PRIMITIVE_TRIANGLES,arrays,[],{},null,name)
			print("MIDDLE %s %s: %d -> %d triangles" % [kind,name,before,arrays[Mesh.ARRAY_INDEX].size()/3])
		var failed:=ResourceSaver.save(made.get_mesh(),OUT+kind+".res",ResourceSaver.FLAG_COMPRESS)
		assert(failed==OK)
		scene.free()
		# Its shadow far from the eye (trackside_assets.gd SHADOW_FAR): the same leaves again, a third of them.
		_write(made.get_mesh(),kind+"_shadow_far",{leaves=.34,grow=1.65,wood=.4,limbs=.30})
		_write(made.get_mesh(),kind+"_shadow_least",{leaves=.09,grow=3.0,wood=.4,limbs=.10})
	# The kit trees (coconut palms, jackfruit) come with three levels, of which the coarsest still had 15,000
	# triangles for a palm and 63,500 for a jackfruit. `_far` is a fourth, from about 130 m to the billboard;
	# the shadows are lighter with every step away from the eye.
	for name: String in KIT:
		var level: ArrayMesh=load(KIT_ROOT+"%s_LOD2.res" % name)
		var shadow: ArrayMesh=load(KIT_ROOT+"%s_shadow.res" % name)
		for level_name: String in KIT[name]:
			_write(level if level_name=="far" else shadow,name+"_"+level_name,KIT[name][level_name])
	quit()

func _wood(arrays: Array,share: float) -> Array:
	var maker:=ImporterMesh.new()
	maker.add_surface(Mesh.PRIMITIVE_TRIANGLES,arrays)
	maker.generate_lods(60.0,-1.0,[])
	var target: float=arrays[Mesh.ARRAY_INDEX].size()*share
	var best: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	for i in maker.get_surface_lod_count(0):
		var lod:=maker.get_surface_lod_indices(0,i)
		# The coarser levels drop the foot of the trunk: the tree would float.
		if _lowest(arrays,lod)>_lowest(arrays,arrays[Mesh.ARRAY_INDEX])+.05:continue
		if absf(lod.size()-target)<absf(best.size()-target):best=lod
	return _picked(arrays,best)

## A scanned tree's wood is one capped cylinder for every length of branch: the thickest and longest
## of them, the share given, always with the trunk's own.
func _limbs(arrays: Array,share: float) -> Array:
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var index: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var parent:=PackedInt32Array();parent.resize(points.size())
	for i in points.size():parent[i]=i
	for i in range(0,index.size(),3):
		var a:=_find(parent,index[i])
		parent[_find(parent,index[i+1])]=a;parent[_find(parent,index[i+2])]=a
	var area:={};var foot:={}
	for i in range(0,index.size(),3):
		var r:=_find(parent,index[i]);var p:=points[index[i]]
		area[r]=area.get(r,0.0)+(points[index[i+1]]-p).cross(points[index[i+2]]-p).length()
		foot[r]=minf(foot.get(r,INF),p.y)
	var order:=area.keys();order.sort_custom(func(a,b):return area[a]>area[b])
	var ground:=_lowest(arrays,index);var kept:={};var left:=index.size()*share
	var faces:={}
	for i in range(0,index.size(),3):
		var r:=_find(parent,index[i]);faces[r]=faces.get(r,0)+3
	for r in order:
		if left>0.0 or foot[r]<ground+.05:kept[r]=true;left-=faces[r]
	print("MIDDLE   wood in %d pieces, %d kept" % [order.size(),kept.size()])
	var picked:=PackedInt32Array()
	for i in range(0,index.size(),3):
		if kept.has(_find(parent,index[i])):picked.append_array(index.slice(i,i+3))
	return _picked(arrays,picked)

func _lowest(arrays: Array,index: PackedInt32Array) -> float:
	var y:=INF
	for i in index:y=minf(y,arrays[Mesh.ARRAY_VERTEX][i].y)
	return y

## Whole leaves (connected pieces): the share kept is highest at the outside of the crown.
func _leaves(arrays: Array,plan: Dictionary) -> Array:
	var points: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
	var parent:=PackedInt32Array();parent.resize(points.size())
	for i in points.size():parent[i]=i
	for i in range(0,index.size(),3):
		var a:=_find(parent,index[i])
		parent[_find(parent,index[i+1])]=a;parent[_find(parent,index[i+2])]=a
	var pieces:={}
	for i in points.size():
		var r:=_find(parent,i)
		if not pieces.has(r):pieces[r]=[Vector3.ZERO,0]
		pieces[r][0]+=points[i];pieces[r][1]+=1
	var box:=AABB(points[0],Vector3.ZERO)
	for p in points:box=box.expand(p)
	var faces:={} # with `whole`: pieces of so many triangles (trunk, midribs) stay as they are
	for i in range(0,index.size(),3):
		var r:=_find(parent,index[i]);faces[r]=faces.get(r,0)+1
	var kept:={}
	var order:=[]
	for r in pieces:
		if plan.has("least") and faces.get(r,0)>=int(plan.least) and faces.get(r,0)<int(plan.whole):continue
		if plan.has("whole") and faces.get(r,0)>=int(plan.whole):
			kept[r]=1.0;pieces[r][0]/=float(pieces[r][1]);continue
		var c: Vector3=pieces[r][0]/float(pieces[r][1])
		pieces[r][0]=c
		var q:=(c-box.get_center())/(box.size*.5)
		var chance:=fposmod(sin(c.x*127.1+c.y*311.7+c.z*74.7)*43758.5453,1.0)
		order.append([chance*lerpf(1.0,.30,clampf(1.0-q.length(),0.0,1.0)*1.6),r])
	order.sort_custom(func(a,b):return a[0]>b[0])
	for i in roundi(order.size()*float(plan.leaves)):kept[order[i][1]]=float(plan.grow)
	print("MIDDLE   %d leaves, %d kept" % [order.size(),kept.size()])
	for i in points.size():
		var r:=_find(parent,i)
		var c: Vector3=pieces[r][0]
		points[i]=c+(points[i]-c)*float(kept.get(r,1.0))
	arrays[Mesh.ARRAY_VERTEX]=points
	var picked:=PackedInt32Array()
	for i in range(0,index.size(),3):
		if kept.has(_find(parent,index[i])):picked.append_array(index.slice(i,i+3))
	return _picked(arrays,picked)

func _find(parent: PackedInt32Array,i: int) -> int:
	while parent[i]!=i:
		parent[i]=parent[parent[i]];i=parent[i]
	return i

## Only the vertices the triangles use.
func _picked(arrays: Array,index: PackedInt32Array) -> Array:
	var place:={};var order:=PackedInt32Array();var renumbered:=PackedInt32Array()
	for i in index:
		if not place.has(i):place[i]=order.size();order.append(i)
		renumbered.append(place[i])
	var out:=[];out.resize(Mesh.ARRAY_MAX)
	var count: int=arrays[Mesh.ARRAY_VERTEX].size()
	for kind in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TANGENT,Mesh.ARRAY_COLOR,Mesh.ARRAY_TEX_UV]:
		if arrays[kind]==null:continue
		var width: int=arrays[kind].size()/count
		var part=arrays[kind].duplicate();part.resize(order.size()*width)
		for i in order.size():
			for w in width:part[i*width+w]=arrays[kind][order[i]*width+w]
		out[kind]=part
	out[Mesh.ARRAY_INDEX]=renumbered
	return out
