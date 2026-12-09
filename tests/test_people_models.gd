extends RefCounted
## MPFB passengers: every crowd kind exists, is budgeted and carries walk pivots.
const Crowd:=preload("res://game/passenger_crowd.gd")

func _manifest() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/people/manifest.json"))

func test_every_crowd_kind_has_a_model_and_manifest_entry():
	var manifest:=_manifest()
	if Crowd.KINDS.size()!=Crowd.PEOPLE.size()*2:return "kinds are not standing+seated per person"
	for kind in Crowd.KINDS:
		if not ResourceLoader.exists("res://assets/models/people/"+kind+".glb"):return "missing model "+kind
		if not manifest.has(kind):return "missing manifest "+kind
		var tris: int=manifest[kind].triangles
		if tris<3000 or tris>20000:return "%s has %d triangles" % [kind,tris]
	return true

func test_seated_figures_sit_on_the_seat_plane():
	var manifest:=_manifest()
	for person in Crowd.PEOPLE:
		var standing: Dictionary=manifest["pax_"+person]
		var seated: Dictionary=manifest["pax_seated_"+person]
		if seated.seated!=true or standing.seated!=false:return person+" seated flags"
		# Feet on the floor, never below it; standing height of a real adult.
		if absf(standing.godot_min[1])>.02:return person+" standing feet off the floor"
		if standing.godot_max[1]<1.45 or standing.godot_max[1]>1.95:return person+" standing height %.2f" % standing.godot_max[1]
		if seated.godot_min[1]<-.03:return person+" seated below the floor"
		if seated.godot_max[1]>1.5:return person+" seated too tall"
	return true

func test_walk_pivots_are_mirrored_hips_and_shoulders():
	var manifest:=_manifest()
	for person in Crowd.PEOPLE:
		var p: Dictionary=manifest["pax_"+person].pivots
		if signf(p.hip_L[0])==signf(p.hip_R[0]):return person+" hips not on both sides"
		if p.shoulder_L[1]<p.hip_L[1]+.3:return person+" shoulders below hips"
	return true

func test_style_table_mixes_men_and_women():
	var women:=0
	for style in Crowd.STYLE:
		if str(Crowd.PEOPLE[style]).begins_with("woman"):women+=1
	return true if women*2==Crowd.STYLE.size() else "women %d of %d" % [women,Crowd.STYLE.size()]

# ---- levels of detail, gait and colours (game/passenger_figures.gd)
const Figures:=preload("res://game/passenger_figures.gd")

func test_every_figure_has_reduced_meshes_and_joints():
	var manifest:=_manifest()
	for person in Figures.PEOPLE:
		for seated in [false,true]:
			if seated and Figures.PEOPLE.find(person)>=Figures.RIDERS:continue
			var kind:=Figures.kind(person,seated)
			if not manifest.has(kind):return "missing manifest "+kind
			var info: Dictionary=manifest[kind]
			var lods: Array=info.get("lod_triangles",[])
			if lods.size()!=2:return kind+" has no reduced meshes"
			if lods[0]<1500 or lods[0]>3200:return "%s mid mesh has %d triangles" % [kind,lods[0]]
			if lods[1]<300 or lods[1]>900:return "%s low mesh has %d triangles" % [kind,lods[1]]
			var p: Dictionary=info.pivots
			for joint in ["hip_L","knee_L","ankle_L","shoulder_R","elbow_R","neck","head"]:
				if not p.has(joint):return kind+" lacks joint "+joint
			if not seated:
				if not (p.ankle_L[1]<p.knee_L[1] and p.knee_L[1]<p.hip_L[1]):return kind+" leg joints out of order"
				if p.elbow_L[1]>=p.shoulder_L[1]:return kind+" elbow above shoulder"
			if p.head[1]<=p.neck[1]:return kind+" head below neck"
	return true

func test_level_of_detail_follows_distance_with_slack():
	Figures.detail=1.0
	if Figures.lod_for(5)!=0 or Figures.lod_for(Figures.LOD_NEAR+1)!=1 or Figures.lod_for(Figures.LOD_MID+1)!=2 or Figures.lod_for(Figures.LOD_END+1)!=3:return "levels by distance"
	# Just past a boundary a person keeps the finer mesh they had, and one coming nearer
	# does not get it until inside the boundary: no flicker for a camera on the line.
	var d:=Figures.LOD_NEAR*1.04
	if Figures.lod_for(d,0)!=0:return "full mesh dropped without slack"
	if Figures.lod_for(d,1)!=1 or Figures.lod_for(d)!=1:return "full mesh given beyond its distance"
	if Figures.lod_for(Figures.LOD_NEAR*1.2,0)!=1:return "slack too wide"
	# The passengers graphics option pulls every boundary in.
	Figures.detail=.5
	var half:=Figures.lod_for(Figures.LOD_NEAR*.6)
	Figures.detail=1.0
	return true if half==1 else "detail option does not scale the distances"

func test_gait_phase_follows_distance_not_time():
	var step:=Figures.step_length(1.2,.3,false)
	if absf(Figures.gait_cycles(2.0*step,step)-1.0)>.0001:return "two steps are not one cycle"
	if Figures.step_length(1.2,.3,true)>=step:return "a mundu or sari does not shorten the step"
	if Figures.step_length(.4,.3,false)>=step:return "a slow walk does not shorten the step"
	# A boarding path: along it, cycles grow exactly with distance over twice the step of
	# that leg, whatever the time the exchange takes.
	var points: Array[Vector3]=[Vector3(0,0,0),Vector3(0,0,6),Vector3(1,0,6),Vector3(2.4,0,6),Vector3(4,0,6),Vector3(4,0,9)]
	for duration in [8.0,22.0]:
		var previous:=-1.0;var previous_point:=Vector3.ZERO
		for i in 201:
			var ratio:=i/200.0
			var gait: Dictionary=Crowd.walk_gait(points,3,ratio,false,duration,.3,false)
			var at: Vector3=Crowd._walk_path(points,3,ratio,false).point
			if previous>=0:
				var moved:=at.distance_to(previous_point)
				var cycles: float=gait.cycles-previous
				if cycles<-.0001:return "gait ran backwards"
				# Within a leg of the path: distance = cycles x 2 steps (a corner cuts a little).
				if moved>.001 and absf(cycles*2.0*gait.step-moved)>.012+moved*.25:return "feet slide at %.2f: moved %.3f, strode %.3f" % [ratio,moved,cycles*2.0*gait.step]
			previous=gait.cycles;previous_point=at
	return true

func test_instance_data_carries_seed_step_phase_and_fade():
	var c:=Figures.custom(.25,.6,.5,3.4,.8,true)
	if absf(c.r-.25)>.0001 or absf(c.g-.3)>.0001:return "seed or eased step"
	if absf(c.b-fposmod(3.4+.25,1.0))>.0001:return "phase"
	if absf(c.a-2.8)>.0001:return "fade and attention"
	return true

func test_garment_palettes_are_believable():
	for person in Figures.PEOPLE:
		if not Figures.PALETTES.has(person):return person+" has no palette"
		var sets: Array=Figures.PALETTES[person]
		if sets[0].size()!=12 or sets[1].size()!=8:return person+" palette sizes"
		for group in sets:
			for hex: String in group:
				var c:=Color(hex)
				# Nothing neon: a fully saturated colour is never also fully bright.
				if c.s>.9 and c.v>.75:return "%s: %s is neon" % [person,hex]
				if c.s*c.v>.72:return "%s: %s is too loud" % [person,hex]
	# Mundus are white or cream with the odd coloured one; an elder's always pale.
	var pale:=0
	for hex: String in Figures.MUNDUS:
		if Color(hex).s<.16 and Color(hex).v>.85:pale+=1
	if pale<6:return "too few white mundus"
	for hex: String in Figures.ELDER_MUNDUS+Figures.ELDER_SHIRTS:
		if Color(hex).v<.8 or Color(hex).s>.3:return "elder in "+hex
	# A tint never brightens the baked cloth much: the atlas is baked light.
	var tints:=Figures.tints(Figures.SARIS,[.9216,.9216,.9216])
	for t in tints:
		if maxf(t.x,maxf(t.y,t.z))>1.15:return "tint above the baked reference"
	return true

func test_waiting_crowd_view_sorts_people_into_levels():
	var view=preload("res://game/platform_crowd_view.gd").new()
	for i in 40:view.add(Transform3D(Basis(),Vector3(i*8.0,0,0)),1000+i*13,i%9==0)
	var counts: Array=view.census(Vector3.ZERO)
	var total:=0
	for c in counts:total+=c
	view.free()
	if total!=40:return "people lost"
	# 8 m apart: 0-24 m full, 32-64 m mid, 72-240 m low, the rest not drawn.
	return true if counts==[4,5,22,9] else "census %s" % [counts]
