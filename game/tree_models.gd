extends RefCounted
## The trees made for this game (docs/trees.md): which models there are, how each is drawn at every distance,
## which of them stands where a kind of tree is asked for. Built by tools/blender/trees/*.py and
## tools/build_trees.gd, their billboards by tools/bake_tree_cards.gd.
##
## A kind keeps the name it always had ("coconut_palm", "tf3_KL_LS_Coconut_Leaning_B"), so what is planted needs no
## change: `choose` turns it into one of several models by place and by the height asked for, and scales
## that model evenly. TRAIN_GAME_OLD_TREES=1 starts the game with the models before these, for comparing.
const ROOT := "res://assets/models/scenery/trees/"

## Heights as made (metres, ground to the top of the highest leaf); `crown` the point a palm's wind bends about.
const MODELS := {
	"tf3_KL_LS_Coconut_Tall_A": {file="Coconut_Tall_A",look="palm",height=15.35,crown=Vector3(1.0,11.9,0),reach=4.7},
	"tf3_KL_LS_Coconut_Leaning_B": {file="Coconut_Leaning_B",look="palm",height=12.45,crown=Vector3(3.05,8.95,0),reach=4.6},
	"tf3_KL_LS_Coconut_Juvenile_C": {file="Coconut_Juvenile_C",look="palm",height=3.95,crown=Vector3(.05,.9,0),reach=3.2},
	"tree_Coconut_Old_D": {file="Coconut_Old_D",look="palm",height=19.95,crown=Vector3(1.9,17.2,0),reach=4.0},
	"tree_Coconut_Garden_E": {file="Coconut_Garden_E",look="palm",height=8.95,crown=Vector3(.45,5.6,0),reach=4.8},
	"tree_Mango_A": {file="Mango_A",look="broad",height=10.45,width=10.97},
	"tree_Mango_B": {file="Mango_B",look="broad",height=14.17,width=10.34},
	"tree_Jackfruit_A": {file="Jackfruit_A",look="broad",height=12.35,width=8.77},
	"tree_Forest_A": {file="Forest_A",look="broad",height=17.31,width=10.60},
	"tree_Rain_A": {file="Rain_A",look="broad",height=13.39,width=18.57},
	"tree_Tamarind_A": {file="Tamarind_A",look="broad",height=12.24,width=12.79},
	"tree_Rubber_A": {file="Rubber_A",look="broad",height=14.75,width=7.22},
	"tree_Rubber_B": {file="Rubber_B",look="broad",height=13.02,width=6.78},
	"tree_Neem_A": {file="Neem_A",look="broad",height=10.56,width=9.91},
	"tree_Neem_B": {file="Neem_B",look="broad",height=12.95,width=11.31},
	"tree_Thorn_A": {file="Thorn_A",look="broad",height=5.09,width=6.93,airy=true},
	"tree_Thorn_B": {file="Thorn_B",look="broad",height=6.97,width=6.88,airy=true},
	"tree_Teak_A": {file="Teak_A",look="broad",height=15.32,width=7.33},
	"tree_Banyan_A": {file="Banyan_A",look="broad",height=14.56,width=18.45},
	"tree_Cashew_A": {file="Cashew_A",look="broad",height=5.91,width=8.58},
	"tree_Garden_A": {file="Garden_A",look="broad",height=5.18,width=4.70},
	"tree_Garden_B": {file="Garden_B",look="broad",height=5.69,width=4.65},
	"tree_Casuarina_A": {file="Casuarina_A",look="broad",height=15.85,width=6.16,airy=true},
	"tree_Palmyra_A": {file="Palmyra_A",look="garden",height=18.05,width=5.34},
	"tree_Banana_A": {file="Banana_A",look="garden",height=4.65,width=4.59,near=true},
	"tree_Banana_B": {file="Banana_B",look="garden",height=4.60,width=4.24,near=true},
	"tree_Bamboo_A": {file="Bamboo_A",look="garden",height=10.35,width=12.06},
	"tree_Areca_A": {file="Areca_A",look="palm",height=14.06,crown=Vector3(.35,12.6,0),reach=2.4},
	"tree_Pepper_A": {file="Pepper_A",look="broad",height=8.31,width=1.77,low=true}, # on an areca's trunk
	"tree_Bush_A": {file="Bush_A",look="broad",height=2.24,width=2.72,low=true},
	"tree_Bush_B": {file="Bush_B",look="broad",height=2.12,width=2.60,low=true},
	"tree_Bush_C": {file="Bush_C",look="broad",height=2.17,width=3.08,low=true},
	# Plants of damp ground and shade (tools/blender/trees/damp_plants.py), small: their own distances below.
	"tree_Taro_A": {file="Taro_A",look="damp",height=1.22,width=2.42,low=true,sway=.55,pale=.24}, # Colocasia, leaves hang
	"tree_Taro_B": {file="Taro_B",look="damp",height=1.34,width=2.69,low=true,sway=.5,pale=.12}, # Alocasia, leaves held up
	"tree_Fern_A": {file="Fern_A",look="damp",height=.82,width=1.81,low=true,sway=.5,pale=.12}, # Christella, ditches
	"tree_Fern_B": {file="Fern_B",look="damp",height=.64,width=1.76,low=true,sway=.5,pale=.08}, # Nephrolepis, shade and banks
	"tree_Screwpine_A": {file="Screwpine_A",look="damp",height=2.19,width=2.73,low=true,sway=.35,pale=.10}, # Pandanus on stilts
	"tree_Screwpine_B": {file="Screwpine_B",look="damp",height=1.36,width=3.16,low=true,sway=.35,pale=.10}, # a low bank of it
	# What grows wild between the ballast and the trees (tools/blender/trees/weed_plants.py, track_edges.gd): shapes, each
	# worn by up to eight plants (weeds.json).
	"tree_Weed_Heap": {file="Weed_Heap",look="edge",height=2.89,width=4.81,low=true,sway=.5,pale=.12}, # bushes smothered in creepers
	"tree_Weed_Hump": {file="Weed_Hump",look="edge",height=3.71,width=3.62,low=true,sway=.6,pale=.12}, # a young tree they have climbed
	"tree_Weed_Mat": {file="Weed_Mat",look="edge",height=1.52,width=4.74,low=true,sway=.4,pale=.12}, # a low heap
	"tree_Weed_Shrub": {file="Weed_Shrub",look="edge",height=2.01,width=2.24,low=true,sway=.7,pale=.15}, # upright, many stems
	"tree_Weed_Broad": {file="Weed_Broad",look="edge",height=3.95,width=2.83,low=true,sway=.8,pale=.22}, # few large leaves
	"tree_Weed_Thorn": {file="Weed_Thorn",look="edge",height=2.34,width=3.24,low=true,sway=.5}, # thin stems, small leaves
	"tree_Weed_Cane": {file="Weed_Cane",look="edge",height=2.57,width=3.11,low=true,sway=1.3,pale=.08}, # tall grass
	"tree_Weed_Tuft": {file="Weed_Tuft",look="edge",height=1.54,width=2.06,low=true,sway=1.2,pale=.05},
	"tree_Weed_Pear": {file="Weed_Pear",look="edge",height=1.38,width=2.58,low=true,sway=0.0}, # Opuntia
	"tree_Weed_Palmyra": {file="Weed_Palmyra",look="edge",height=1.39,width=2.17,low=true,sway=.25,pale=.05}, # Borassus before its trunk
	"tree_Weed_Cut": {file="Weed_Cut",look="edge",height=.64,width=2.61,low=true,sway=0.0}, # what a clearing gang leaves
	"tree_Weed_Climb": {file="Weed_Climb",look="edge",height=2.44,width=1.68,low=true,sway=.15,pale=.12}, # creepers up a mast
}
## Where each level begins, metres from the eye to the batch's middle; the billboard follows the last.
## TRAIN_GAME_TREE_LEVELS=0,30,60,110 tries others, for measuring.
static var LEVELS: Array = Array(OS.get_environment("TRAIN_GAME_TREE_LEVELS").split_floats(",")) if OS.has_environment("TRAIN_GAME_TREE_LEVELS") else [0.0,30.0,60.0,110.0]
const MODEL_END := 230.0
## The small plants of damp ground: levels, where the model ends, where its picture ends and where its shadow does
## (the older models of them: one level to 85 m, the picture to 420 m).
const DAMP := {levels=[0.0,15.0,34.0,64.0],model_end=90.0,card_end=420.0,shadow_end=70.0}
const CARD_END := 2700.0
## The wild growth beside the line, seen past at speed: nearly all of it stands within 60 m of the eye.
const EDGE := {levels=[0.0,17.0,38.0,70.0],model_end=105.0,card_end=700.0,shadow_end=85.0}
const SMALL := {damp=DAMP,edge=EDGE}
static func model_end(kind: String) -> float:return SMALL[MODELS[kind].look].model_end if SMALL.has(MODELS[kind].look) else MODEL_END
static func card_end(kind: String) -> float:return SMALL[MODELS[kind].look].card_end if SMALL.has(MODELS[kind].look) else CARD_END
## 0: as far as every tree's (trackside_assets.gd SHADOW_END).
static func shadow_end(kind: String) -> float:return SMALL[MODELS[kind].look].shadow_end if MODELS.has(kind) and SMALL.has(MODELS[kind].look) else 0.0
static func shadows(kind: String) -> Array:return ["shadow"] if SMALL.has(MODELS[kind].look) else SHADOWS
## The plants each of those shapes can be (weeds.json: the same for tools/blender/trees/cpu_cards.py): a row of
## the leaf map, how many of its leaves flower and are dead, its colour. Which one a plant is rides in the ratio of its level
## scales, z over x: DRESS for the first, DRESS_STEP more for each next (shaders/weed.gdshaderinc).
const DRESS := .80
const DRESS_STEP := .05
static var _weeds := {}
static func weeds(kind: String) -> Dictionary:
	if _weeds.is_empty():_weeds=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"weeds.json"))
	return _weeds.get(MODELS[kind].file,{}) if MODELS.has(kind) else {}
## Some flower in the dry, fair months only (communist green, Mikania): `fair` 0..1.
static var _season := 1.0
static func season(fair: float) -> void:
	if is_equal_approx(fair,_season):return
	_season=fair
	for key: String in _materials:
		if key.begins_with("leaf tree_Weed"):_materials[key].set_shader_parameter("weed_season",fair)
const SHADOWS := ["shadow","shadow_far","shadow_least"] # trackside_assets.gd SHADOW_STEPS

static var off := OS.get_environment("TRAIN_GAME_OLD_TREES")=="1"
static var _materials := {}

## What the planting code asks for, and how tall its scale of 1 used to stand; farther out some kinds were drawn
## as another's billboard (scenery_library.gd FAR_ALIASES), so their scale meant that one's height.
const ASKED := {"coconut_palm":14.77,"tf3_KL_LS_Coconut_Tall_A":14.77,"tf3_KL_LS_Coconut_Leaning_B":11.67,"young_palm":4.28,"tf3_KL_LS_Coconut_Juvenile_C":4.28}
const ASKED_FAR := {"young_palm":11.67}

## The broad-leaved kinds the planting code knows: how tall and wide a scale of 1 stood, and what may stand there now
## with its share. Among those the one nearest the shape asked for is the likeliest.
const BROAD := {
	"rain_tree":{size=Vector2(9.1,12.3),of={"tree_Mango_A":.30,"tree_Mango_B":.14,"tree_Jackfruit_A":.24,"tree_Rain_A":.14,"tree_Tamarind_A":.09,"tree_Forest_A":.09}},
	"mango_tree":{size=Vector2(8.41,9.2),of={"tree_Mango_A":.36,"tree_Mango_B":.16,"tree_Jackfruit_A":.34,"tree_Forest_A":.08,"tree_Cashew_A":.06}},
	"tree_small_02":{size=Vector2(4.55,4.3),of={"tree_Garden_A":.44,"tree_Garden_B":.32,"tree_Cashew_A":.14,"tree_Mango_A":.10}},
	"land_rubber_tree":{size=Vector2(13.13,6.6),of={"tree_Rubber_A":.55,"tree_Rubber_B":.45}},
	"neem_tree":{size=Vector2(9.33,10.3),of={"tree_Neem_A":.55,"tree_Neem_B":.45}},
	"thorn_scrub":{size=Vector2(4.17,5.8),of={"tree_Thorn_A":.6,"tree_Thorn_B":.4}},
	"teak_tree":{size=Vector2(14.58,6.75),of={"tree_Teak_A":1.0}},
	"land_areca_palm":{size=Vector2(15.77,0),of={"tree_Areca_A":1.0}},
	"land_areca_pepper_palm":{size=Vector2(15.77,0),of={"tree_Areca_A":1.0}},
	"palmyra_palm":{size=Vector2(19.33,0),of={"tree_Palmyra_A":1.0}},
	"banana_clump":{size=Vector2(4.66,0),of={"tree_Banana_A":.6,"tree_Banana_B":.4}},
	"tf3_KL_LS_Banana_Clump":{size=Vector2(4.66,0),of={"tree_Banana_A":.6,"tree_Banana_B":.4}},
	"tf3_KL_LS_Jackfruit_Tree":{size=Vector2(8.41,9.2),of={"tree_Jackfruit_A":1.0}},
	"tf3_KL_LS_Colocasia_Clump":{size=Vector2(1.39,2.4),of={"tree_Taro_A":.75,"tree_Taro_B":.25}},
	"tf3_KL_LS_Fern_Clump":{size=Vector2(.78,1.6),of={"tree_Fern_A":.5,"tree_Fern_B":.5}},
	"tf3_KL_LS_Pandanus_Clump":{size=Vector2(2.2,2.8),of={"tree_Screwpine_A":.6,"tree_Screwpine_B":.4}},
	"bamboo_clump":{size=Vector2(13.19,13.3),of={"tree_Bamboo_A":1.0}},
	"shrub":{size=Vector2(1.76,1.9),of={"tree_Bush_A":.44,"tree_Bush_B":.18,"tree_Bush_C":.38,"tree_Garden_A":.22}},
}

static func _broad(kind: String,position: Vector3,scale: Vector3,far: bool) -> Array:
	var asked: Dictionary=BROAD["mango_tree" if far and kind in ["rain_tree","tree_small_02"] else kind] # (far out they were the jackfruit's billboard)
	var tall: float=scale.y*asked.size.x;var wide: float=(scale.x+scale.z)*.5*asked.size.y
	var sum:=0.0;var weights:=[]
	for name: String in asked.of:
		var model: Dictionary=MODELS[name]
		var fit:=2.2*absf(log(tall/float(model.height)))+(1.4*absf(log(wide/float(model.width))) if wide>0.0 else 0.0)
		if tall<.45*float(model.height) or tall>1.6*float(model.height):fit+=40.0 # only where nothing else fits
		sum+=float(asked.of[name])*exp(-fit)
		weights.append(sum)
	var roll:=_roll(position,3)*sum;var k:=0
	while k<weights.size()-1 and roll>weights[k]:k+=1
	var pick: String=asked.of.keys()[k];var made: Dictionary=MODELS[pick]
	var up:=clampf(tall/float(made.height),.3,1.6) # nothing is blown up: a bush of 5 m is a small tree
	if asked.size.y==0.0: # a palm or a banana: no wider for being taller
		var even:=clampf(up,.72,1.12)*lerpf(.92,1.08,_roll(position,5))
		return [pick,Vector3(even,up,even)]
	var over:=clampf(wide/float(made.width),up*.72,up*1.36)/maxf(wide/float(asked.size.y),.01)
	return [pick,Vector3(scale.x*over,up,scale.z*over)]

## Which model stands for `kind` at a place, and its scale: by height first (a palm of 18 m is an old one with a
## bare, slender trunk, not a stretched young one), then by a number of the place's own. A name of MODELS
## that is not in ASKED ("tree_Coconut_Old_D") is taken as it is. Returns [kind, scale].
static func choose(kind: String,position: Vector3,scale: Vector3,far:=false) -> Array:
	if off:return [kind,scale]
	if BROAD.has(kind):return _broad(kind,position,scale,far)
	if not ASKED.has(kind):return [kind,scale]
	var tall: float=scale.y*float(ASKED_FAR.get(kind,ASKED[kind]) if far else ASKED[kind])
	var roll:=_roll(position,3);var pick:="tf3_KL_LS_Coconut_Tall_A"
	if tall<5.6:pick="tf3_KL_LS_Coconut_Juvenile_C"
	elif tall<10.2:pick="tree_Coconut_Garden_E" if roll<.75 else "tf3_KL_LS_Coconut_Leaning_B"
	elif tall<13.6:pick="tf3_KL_LS_Coconut_Leaning_B" if roll<(.8 if kind.ends_with("Leaning_B") else .45) else "tf3_KL_LS_Coconut_Tall_A"
	elif tall<17.0:pick="tf3_KL_LS_Coconut_Tall_A" if roll<.62 else ("tree_Coconut_Old_D" if roll<.84 else "tf3_KL_LS_Coconut_Leaning_B")
	else:pick="tree_Coconut_Old_D" if roll<.7 else "tf3_KL_LS_Coconut_Tall_A"
	var up: float=clampf(tall/float(MODELS[pick].height),.62,1.32)
	var wide:=clampf(up,.72 if pick.ends_with("Juvenile_C") else .84,1.02)*lerpf(.94,1.05,_roll(position,5))
	return [pick,Vector3(wide,up,wide)]

## A pepper vine climbs about every fourth areca palm, and each one that was asked for with it.
const PEPPER := .26
static func vine(asked: String,chosen: String,position: Vector3) -> bool:
	return chosen=="tree_Areca_A" and (asked=="land_areca_pepper_palm" or _roll(position,7)<PEPPER)

static func _roll(p: Vector3,salt: int) -> float:
	return fposmod(sin(floorf(p.x*4.0)*12.9898+floorf(p.z*4.0)*78.233+salt*37.719)*43758.5453,1.0)

static func has(kind: String) -> bool:
	return not off and MODELS.has(kind)

## A level of an older model that one of these stands for: it need not be read.
static func replaces(kind: String) -> bool:
	var base:=kind.get_slice("_LOD",0)
	return not off and (MODELS.has(base) or BROAD.has(base) or ASKED.has(base))

static func _texture(name: String) -> Texture2D:
	return load(ROOT+name+".png")

## One material for each surface of a look; a palm's also knows its own crown.
static func material(kind: String,surface: String) -> ShaderMaterial:
	var model: Dictionary=MODELS[kind]
	var key: String=surface+" "+kind
	if _materials.has(key):return _materials[key]
	var mat:=ShaderMaterial.new();mat.resource_name="TREE_"+key
	if model.look!="palm":
		match surface:
			"wood":
				mat.shader=load("res://game/shaders/tree_bark.gdshader")
				mat.set_shader_parameter("bark_albedo",_texture("bark_albedo"))
				mat.set_shader_parameter("bark_normal",_texture("bark_normal"))
				if model.look=="edge":mat.set_shader_parameter("weed",true);mat.set_shader_parameter("weed_warp",weeds(kind).warp)
			"leaf":
				mat.shader=load("res://game/shaders/%s_leaf.gdshader" % ("weed" if model.look=="edge" else "tree"))
				var maps: String=weeds(kind).map if model.look=="edge" else {broad="twig",damp="damp"}.get(model.look,"garden")
				mat.set_shader_parameter("leaf_albedo",_texture(maps+"_albedo"))
				mat.set_shader_parameter("leaf_normal",_texture(maps+"_normal"))
				if kind.begins_with("tree_Fern"):mat.set_shader_parameter("leaf_tint",Vector3.ONE*.87) # (they grow in the shade; in rain they were too light)
				if model.has("pale"):mat.set_shader_parameter("pale_back",model.pale)
				if kind.begins_with("tree_Bush"):mat.set_shader_parameter("crown_forward",1.6);mat.set_shader_parameter("crown_glow",.17)
				if model.look=="damp": # Both stand in the shade of others, where hardly any of a low sun comes to shine through them.
					mat.set_shader_parameter("crown_forward",1.0);mat.set_shader_parameter("crown_glow",.15);mat.set_shader_parameter("through",.4)
				if model.look=="edge": # as the carpet beside them, in the sun and in the trees' shade
					mat.set_shader_parameter("crown_forward",.5);mat.set_shader_parameter("crown_glow",.055);mat.set_shader_parameter("through",.42)
					var worn: Dictionary=weeds(kind);var dress:=PackedVector4Array();var tint:=PackedVector3Array()
					for i in 8:
						var d: Dictionary=worn.dresses[i%worn.dresses.size()]
						dress.append(Vector4(d.row,d.flower,d.dead,d.season));tint.append(Vector3(d.tint[0],d.tint[1],d.tint[2]))
					mat.set_shader_parameter("weed_dress",dress);mat.set_shader_parameter("weed_tint",tint);mat.set_shader_parameter("weed_warp",worn.warp)
					mat.set_shader_parameter("weed_mode",{weed=0,edge=1}.get(worn.map,2));mat.set_shader_parameter("weed_season",_season)
			"shadow":
				mat.shader=load("res://game/shaders/%s_shadow.gdshader" % ("weed" if model.look=="edge" else "world_motion"))
				if model.look=="edge":mat.set_shader_parameter("weed_warp",weeds(kind).warp)
		if surface!="shadow":
			mat.set_shader_parameter("crown_top",float(model.height))
			if model.has("sway"):mat.set_shader_parameter("crown_sway",model.sway)
	else:match surface:
		"wood":
			mat.shader=load("res://game/shaders/tree_bark.gdshader")
			mat.set_shader_parameter("bark_albedo",_texture("palm_bark_albedo"))
			mat.set_shader_parameter("bark_normal",_texture("palm_bark_normal"))
			mat.set_shader_parameter("palm",true)
		"leaf":
			mat.shader=load("res://game/shaders/tree_frond.gdshader");mat.render_priority=-2 # (before the mist: docs/ground-mist.md)
			mat.set_shader_parameter("leaf_albedo",_texture("palm_leaf_albedo"))
			mat.set_shader_parameter("leaf_normal",_texture("palm_leaf_normal"))
		"shadow":
			mat.shader=load("res://game/shaders/world_motion_shadow.gdshader")
	if model.look=="palm":
		mat.set_shader_parameter("frond_crown",model.crown)
		mat.set_shader_parameter("frond_reach",model.reach)
	if model.look=="palm" or surface!="shadow":preload("res://game/world_motion.gd").opt_in(mat)
	_materials[key]=mat
	return mat

static func mesh(kind: String,level: String) -> ArrayMesh:
	var made: ArrayMesh=load(ROOT+"%s_%s.res" % [MODELS[kind].file,level])
	for s in made.get_surface_count():made.surface_set_material(s,material(kind,made.surface_get_name(s)))
	return made

const CROWN_SHARE := .35 # tree_frond.gdshader
const LEAF_TINT := Vector3(.86,.95,.84) # as the palms' pictures were taken; the shader is a shade darker since, CARD_LIGHT holds that
## The point a crown's leaves are lit away from (crown_normal in the leaf shaders).
static func crown_middle(kind: String) -> Vector3:
	return MODELS[kind].crown-Vector3(0,1.6,0) if MODELS[kind].has("crown") else Vector3.ZERO

static func level_kind(kind: String,level: int) -> String:
	return kind if level==0 else "%s_LOD%d" % [kind,level]

## Loads every model on the main thread, before the tile builders start; trackside_assets.gd calls it first.
static func prepare(library) -> void:
	if off:return
	for kind: String in MODELS:
		preload("res://game/start_screen.gd").beat()
		for level in LEVELS.size():
			library.meshes[level_kind(kind,level)]=[{mesh=mesh(kind,str(level)),transform=Transform3D.IDENTITY}]
		for step: String in shadows(kind):
			library.meshes[step+":"+kind]=[{mesh=mesh(kind,step),transform=Transform3D.IDENTITY}]

## The billboards, in the tables the older trees keep theirs in (trackside_assets.gd prepare).
static func prepare_cards(library,atlases: Dictionary) -> void:
	if off:return
	for kind: String in MODELS:
		library.impostors[kind]=card(kind);atlases[kind]=catalog()[kind]
		if not library.catalog.has(kind):library.catalog[kind]={title=MODELS[kind].file}

static func levels(kind: String) -> Array:
	var out:=[];var steps: Array=SMALL[MODELS[kind].look].levels if SMALL.has(MODELS[kind].look) else LEVELS
	for level in steps.size():
		out.append({kind=level_kind(kind,level),begin=steps[level],end=steps[level+1] if level+1<steps.size() else model_end(kind)})
	return out

## The billboard of a kind: a quad with the pictures tools/bake_tree_cards.gd took of its near model.
static var _cards := {}
static var _catalog := {}
static func catalog() -> Dictionary:
	if _catalog.is_empty() and FileAccess.file_exists(ROOT+"cards.json"):_catalog=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"cards.json"))
	return _catalog
## How light each billboard's picture is made, so that it is as light as its model where they change over: measured at
## 12:00, 07:06 and 17:45 with tools/tree_stand.gd --measure (a card takes no shadow, not even its own crown's).
const CARD_LIGHT := {
	"tf3_KL_LS_Coconut_Juvenile_C":0.71,"tf3_KL_LS_Coconut_Leaning_B":0.65,"tf3_KL_LS_Coconut_Tall_A":0.52,"tree_Areca_A":0.76,"tree_Bamboo_A":0.60,
	"tree_Banana_A":0.62,"tree_Banana_B":0.67,"tree_Banyan_A":0.80,"tree_Bush_A":0.72,"tree_Bush_B":0.87,
	"tree_Bush_C":0.81,"tree_Cashew_A":0.81,"tree_Casuarina_A":0.50,"tree_Coconut_Garden_E":0.63,"tree_Coconut_Old_D":0.50,
	"tree_Forest_A":0.71,"tree_Garden_A":0.74,"tree_Garden_B":0.86,"tree_Jackfruit_A":0.61,"tree_Mango_A":0.77,
	"tree_Mango_B":0.81,"tree_Neem_A":0.89,"tree_Neem_B":0.82,"tree_Palmyra_A":0.63,"tree_Pepper_A":0.50,
	"tree_Rain_A":0.80,"tree_Rubber_A":0.61,"tree_Rubber_B":0.64,"tree_Tamarind_A":0.90,"tree_Teak_A":0.69,
	"tree_Thorn_A":0.84,"tree_Thorn_B":0.84,
	"tree_Weed_Heap":0.95,"tree_Weed_Hump":0.82,"tree_Weed_Mat":0.86,"tree_Weed_Shrub":1.0,"tree_Weed_Broad":0.80,"tree_Weed_Thorn":1.0,"tree_Weed_Cane":1.0,"tree_Weed_Tuft":1.08,
	"tree_Weed_Pear":0.72,"tree_Weed_Palmyra":0.85,"tree_Weed_Cut":0.78,"tree_Weed_Climb":0.83,
	"tree_Taro_A":0.82,"tree_Taro_B":0.86,"tree_Fern_A":0.92,"tree_Fern_B":0.92,"tree_Screwpine_A":1.0,"tree_Screwpine_B":0.85,
}
static func card(kind: String) -> QuadMesh:
	if _cards.has(kind):return _cards[kind]
	var entry: Dictionary=catalog()[kind]
	var quad:=QuadMesh.new();quad.size=Vector2.ONE*float(entry.width)
	quad.center_offset=Vector3(0,float(entry.centre[1]),0)
	var mat:=ShaderMaterial.new();mat.shader=load("res://game/shaders/%s_card.gdshader" % ("weed" if MODELS[kind].look=="edge" else "tree"));mat.render_priority=-2 # (before the mist: docs/ground-mist.md)
	if entry.has("palettes"):mat.set_shader_parameter("palettes",float(entry.palettes));mat.set_shader_parameter("weed_warp",weeds(kind).warp)
	mat.set_shader_parameter("centre_y",0.0)
	mat.set_shader_parameter("view_count",float(entry.views));mat.set_shader_parameter("atlas_columns",float(entry.columns))
	mat.set_shader_parameter("blend_views",true)
	mat.set_shader_parameter("foliage",true)
	mat.set_shader_parameter("leaf_through",.3)
	mat.set_shader_parameter("skyward",.25 if MODELS[kind].look=="palm" else .5)
	mat.set_shader_parameter("outward",MODELS[kind].look!="palm")
	mat.set_shader_parameter("own_shadow",float(CARD_LIGHT.get(kind,1.0)))
	if SMALL.has(MODELS[kind].look):mat.set_shader_parameter("against_sun",.2);mat.set_shader_parameter("leaf_through",.18)
	mat.set_shader_parameter("cover_edge",.32 if kind.begins_with("tree_Screwpine") else .42) # (its leaves are thin) the pictures' own edge: at the older .24 crowns came out fat
	mat.set_shader_parameter("wood_tint",Vector3(.58,.62,.70) if MODELS[kind].look!="edge" else Vector3.ONE) # (what is brown on a wild plant is dead leaves in the sun) a card takes no shadow; the trunk stands in its crown's
	mat.set_shader_parameter("surface_roughness",.62);mat.set_shader_parameter("surface_specular",.18)
	mat.set_shader_parameter("colour_atlas",_texture(MODELS[kind].file+"_card_albedo"))
	mat.set_shader_parameter("normal_atlas",_texture(MODELS[kind].file+"_card_normal"))
	quad.material=mat;_cards[kind]=quad
	return quad
static func card_pose(kind: String) -> Transform3D:
	var centre: Array=catalog()[kind].centre
	return Transform3D(Basis.IDENTITY,Vector3(centre[0],0,centre[2]))
