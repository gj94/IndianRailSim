extends RefCounted
## Shared low-cost, bent 3D blades; no billboard grass cards or flat planes.
##
## Rank railway grass (docs/lineside-growth.md): every photo of the Kerala lines shows
## 0.6-1.5 m rank grass and weeds on railway land, not a mown lawn. The patch is a few
## tussocks of tall arching blades (the patch's own vertical scale, .6-1.4, takes them
## to about 1.4 m), each its own tone from deep green to yellowing and straw, a few dry
## seed stalks over them, short blades between, and one broad-leaved weed (Chromolaena,
## the commonest lineside shrub-weed in Kerala) as a whorl of leaves. Darker at the foot
## than the tips, so a clump reads as dense from the cab. The triangle count is the
## agreed budget (3 a blade); every detail level keeps all tussocks (blade i belongs to
## tussock i % TUSSOCKS), so the hand-over at 50 and 90 m keeps the same clumps.
const TUSSOCKS := 5
## Blades per patch, in quarters of the lawn's count (384 / 96 / 24 by detail level).
const RANK_SHARE := 3
const TONES := [Color(.060,.125,.026),Color(.095,.160,.034),Color(.150,.170,.046),Color(.235,.205,.090)]
## Dry country grass (the new lines, docs/regional-scenery.md): the same tussocks in straw tones.
const DRY_TONES := [Color(.120,.115,.040),Color(.190,.160,.060),Color(.250,.205,.090),Color(.300,.250,.130)]
static func mesh(material: Material,blades: int=384,width_scale: float=1.0,tones: Array=TONES) -> ArrayMesh:
	if OS.get_environment("TRAIN_GAME_OLD_LINESIDE") in ["1","grass"]:return lawn_mesh(material,blades,width_scale)
	# Three quarters of the lawn's blades, a little wider: the tall blades cover more
	# of the screen, and the triangles saved pay for that fill (docs/lineside-growth.md).
	blades=blades*RANK_SHARE/4
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng:=RandomNumberGenerator.new();rng.seed=90613
	var tussocks:=[]
	for t in TUSSOCKS:
		var theta:=rng.randf()*TAU
		var radius:=sqrt(rng.randf())*.85
		var roll:=rng.randf()
		var tone: Color=tones[0 if roll<.36 else (1 if roll<.68 else (2 if roll<.87 else 3))]
		tussocks.append({centre=Vector3(cos(theta)*radius,-.025,sin(theta)*radius),spread=rng.randf_range(.30,.55),
			height=rng.randf_range(.40,.85),tone=tone*rng.randf_range(.85,1.12),weed=t==TUSSOCKS-1})
	for i in blades:
		var tussock: Dictionary=tussocks[i%TUSSOCKS]
		var centre: Vector3=tussock.centre
		var theta:=rng.randf()*TAU
		var spread:=sqrt(rng.randf())
		var weed: bool=tussock.weed
		var spread_radius: float=tussock.spread
		var tussock_height: float=tussock.height
		var scattered:=i%4==3 and not weed
		var base:=centre+Vector3(cos(theta),0,sin(theta))*spread*spread_radius
		if scattered:
			var a:=rng.randf()*TAU;var r:=sqrt(rng.randf())*1.45
			base=Vector3(cos(a)*r,-.025,sin(a)*r)
		# Blades fountain out of the tussock: outward from its centre, a little random.
		var outward:=Vector3(cos(theta),0,sin(theta))
		var angle:=rng.randf()*TAU
		var direction:=(outward*.8+Vector3(cos(angle),0,sin(angle))*.6).normalized()
		var height: float=tussock_height*rng.randf_range(.55,1.15)
		var width:=rng.randf_range(.010,.025)*width_scale
		var lean:=rng.randf_range(.18,.45)
		var colour: Color=tussock.tone*rng.randf_range(.80,1.18)
		if scattered:
			height=rng.randf_range(.22,.50);colour=tones[1 if i%3 else 2]*rng.randf_range(.8,1.15)
		elif rng.randf()<.07:
			# A dry seed stalk standing over the clump.
			height*=1.25;lean=rng.randf_range(.06,.16);width*=.55;colour=tones[3]*rng.randf_range(.95,1.2)
		if weed:
			# Broad leaves in whorls up a stem: lie out and droop a little.
			var rise:=rng.randf_range(.08,.62)*tussock_height
			base=centre+Vector3.UP*rise
			height=rng.randf_range(.03,.10)*(1.0+rise)
			lean=rng.randf_range(.22,.40)/maxf(height,.01)
			width=rng.randf_range(.030,.055)*sqrt(width_scale)
			colour=tones[0]*rng.randf_range(.75,1.05)
		colour.a=1
		var bend:=direction*height*lean
		var across:=direction.cross(Vector3.UP)*width
		var middle: Vector3=base+Vector3.UP*height*.62+bend*.38
		var tip: Vector3=base+Vector3.UP*height+bend
		var normal: Vector3=direction.lerp(Vector3.UP,.45).normalized()
		var foot:=colour*(.85 if weed else .42);foot.a=1
		var waist:=colour*.82;waist.a=1
		var top:=colour*1.08;top.a=1
		var shoulder:=.55 if not weed else .9
		for v: Array in [[base-across,foot],[base+across,foot],[middle-across*shoulder,waist],
				[base+across,foot],[middle+across*shoulder,waist],[middle-across*shoulder,waist],
				[middle-across*shoulder,waist],[middle+across*shoulder,waist],[tip,top]]:
			st.set_normal(normal);st.set_color(v[1]);st.set_uv(Vector2(v[0].x,v[0].z));st.add_vertex(v[0])
	st.index()
	var result:=st.commit();result.surface_set_material(0,material)
	return result

## The mown-lawn patch before 5 Dec 2026, for paired measurements only
## (TRAIN_GAME_OLD_LINESIDE=1, with the ground's railway strip left out).
static func lawn_mesh(material: Material,blades: int=384,width_scale: float=1.0) -> ArrayMesh:
	var batch=preload("res://game/geographic_mesh.gd").new()
	var rng:=RandomNumberGenerator.new();rng.seed=90613
	for i in blades:
		var theta:=rng.randf()*TAU
		var radius:=sqrt(rng.randf())*1.75
		var base:=Vector3(cos(theta)*radius,-.025,sin(theta)*radius)
		var angle:=rng.randf()*TAU
		var direction:=Vector3(cos(angle),0,sin(angle))
		var across:=direction.cross(Vector3.UP)*rng.randf_range(.004,.012)*width_scale
		var height:=rng.randf_range(.09,.29)
		var bend:=direction*rng.randf_range(.035,.13)
		var middle:=base+Vector3.UP*height*.66+bend*.30
		var tip:=base+Vector3.UP*height+bend
		var color:=Color(.075,.145,.028) if i%11 else Color(.16,.15,.052)
		color*=rng.randf_range(.72,1.22);color.a=1
		var normal: Vector3=direction.lerp(Vector3.UP,.45).normalized()
		batch.triangle("grass",base-across,base+across,middle-across*.55,normal,color)
		batch.triangle("grass",base+across,middle+across*.55,middle-across*.55,normal,color)
		batch.triangle("grass",middle-across*.55,middle+across*.55,tip,normal,color)
	var st: SurfaceTool=batch.surfaces.grass
	st.generate_tangents();st.index()
	var result:=st.commit();result.surface_set_material(0,material)
	return result

static func flush(library,kind: String="coastal_grass") -> void:
	var kinds:=[kind,kind+"_medium",kind+"_far"]
	var starts:=[0.0,50.0,90.0];var ends:=[50.0,90.0,125.0]
	var parts:=[]
	for level_kind in kinds:parts.append({mesh=library.meshes[level_kind][0].mesh,transform=Transform3D.IDENTITY})
	for group in preload("res://game/scenery_lod.gd").groups(library.placements[kind],parts,48):
		for level in 3:
			var node:=preload("res://game/scenery_lod.gd").instance(group,parts[level])
			node.name="GrassLOD_"+str(level);node.set_meta("grass_lod",level)
			node.set_meta("scenery_kind",kind)
			node.visibility_range_begin=starts[level];node.visibility_range_end=ends[level]
			node.visibility_range_begin_margin=12;node.visibility_range_end_margin=35 if level==2 else 12
			node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			library.view.root.add_child(node)

static func set_reference(root: Node,enabled: bool) -> void:
	for node in root.find_children("GrassLOD_*","MultiMeshInstance3D",true,false):
		var level: int=node.get_meta("grass_lod")
		if level==0:
			node.visibility_range_end=125.0 if enabled else 50.0
			node.visibility_range_end_margin=35 if enabled else 12
		else:node.visible=not enabled
