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
	# The new people have levels of their own.
	if Figures.lod_for(Figures.LOD_NEAR_NEW-.5,-1,true)!=0 or Figures.lod_for(Figures.LOD_NEAR_NEW+1,-1,true)!=1 or Figures.lod_for(Figures.LOD_MID_NEW+1,-1,true)!=2 or Figures.lod_for(Figures.LOD_FAR_NEW+1,-1,true)!=Figures.FAR or Figures.lod_for(Figures.LOD_FAR_NEW+1,2,true)!=2 or Figures.lod_for(Figures.LOD_FAR_NEW-.5,Figures.FAR,true)!=2 or Figures.lod_for(Figures.LOD_END+1,Figures.FAR,true)!=Figures.FAR or Figures.lod_for(Figures.LOD_END+1,-1,true)!=3:return "levels of the new people"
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
	# 8 m apart: full to 16 m, mid to 64 m, low to 240 m, the rest not drawn (a view not built yet counts by the old people's levels).
	return true if counts==[3,6,22,9,0] else "census %s" % [counts]

# ---- second pass, 10 December 2026: planted feet setting off, corners, pairs, umbrellas, what some wear
func test_feet_stay_planted_setting_off_and_stopping():
	# A platform walker: the stride drawn (step x walk) times the cycles covered is the distance moved, frame by frame.
	var state:={};var pace:=0.0
	for frame in 240:
		var wanted:=1.3 if frame<150 else 0.0
		pace=move_toward(pace,wanted,2.2/60.0)
		var moved:=pace/60.0
		var before: float=state.get("cycles",0.0)
		state=Figures.stride(state,moved,pace,1.0/60.0,.37,false)
		var strode: float=(state.cycles-before)*2.0*state.step*state.walk
		if moved>.0006 and absf(strode-moved)>.0005+moved*.02:return "foot slides at frame %d: moved %.4f, strode %.4f" % [frame,moved,strode]
	return true

func test_boarding_path_eases_in_and_out_with_planted_feet():
	var points: Array[Vector3]=[Vector3(0,0,0),Vector3(0,0,6),Vector3(1,0,6),Vector3(2.4,0,6),Vector3(4,0,6),Vector3(4,0,9)]
	for boarding in [false,true]:
		for duration in [6.0,22.0]:
			var previous:=-1.0;var previous_point:=Vector3.ZERO;var slid:=0.0
			for i in 801:
				var ratio:=i/800.0
				var eased: Vector2=Crowd.ease_ends(ratio,duration)
				var gait: Dictionary=Crowd.route_gait(points,3,ratio,boarding,duration,.3,false)
				var at: Vector3=Crowd._walk_route(points,3,eased.x,boarding).point
				if i==0 and at.distance_to(points[5] if boarding else points[0])>.001:return "does not start at the start"
				if i==800 and at.distance_to(points[0] if boarding else points[5])>.001:return "does not end at the end"
				if previous>=0:
					var moved:=at.distance_to(previous_point)
					var strode: float=(gait.cycles-previous)*2.0*gait.step*eased.y
					if gait.cycles<previous-.0001:return "gait ran backwards"
					slid+=absf(strode-moved)
				previous=gait.cycles;previous_point=at
			# Over the whole path the feet lose a few centimetres at the corners and where the pace changes, no more.
			if slid>.45:return "feet slide %.2f m over a path walked in %.0f s" % [slid,duration]
	# Nobody sets off or arrives at full pace.
	if Crowd.ease_ends(0.0,22.0).y>.001 or Crowd.ease_ends(1.0,22.0).y>.001:return "no easing at the ends"
	if absf(Crowd.ease_ends(.5,22.0).y-1.0)>.001:return "not at full pace in the middle"
	return true

func test_heading_turns_through_a_corner():
	var points: Array[Vector3]=[Vector3(0,0,0),Vector3(0,0,6),Vector3(1,0,6),Vector3(2.4,0,6),Vector3(4,0,6),Vector3(4,0,9)]
	var previous:=Vector3.ZERO
	for i in 2001:
		var heading: Vector3=Crowd._walk_route(points,3,i/2000.0,false).direction
		if previous!=Vector3.ZERO and heading!=Vector3.ZERO and previous.angle_to(heading)>.35:return "heading snaps %.0f degrees at %.3f" % [rad_to_deg(previous.angle_to(heading)),i/2000.0]
		if heading!=Vector3.ZERO:previous=heading
	return true

func test_instance_data_flags_do_not_collide():
	var c:=Figures.custom(.25,0,0,.4,.5,true,5,2)
	if absf(c.a-(.5+2.0+20.0+64.0))>.0001:return "flags %.2f" % c.a
	if absf(c.b-.4)>.0001:return "a pair's phase must be the pair's own, not shifted by the seed"
	return true if absf(Figures.custom(.25,0,0,.4).b-.65)<.0001 else "a walker's phase"

func test_people_talk_in_pairs_facing_each_other():
	var View=preload("res://game/platform_crowd_view.gd")
	var spots:=[]
	for i in 60:spots.append([Vector3(i*.9,1.27,float(i%3)*.4),i%10==0,5000+i*71,i%9])
	var pairs: Dictionary=View.talkers(spots)
	if pairs.is_empty():return "nobody talks"
	if pairs!=View.talkers(spots):return "pairs change between calls"
	var roles:=[0,0,0]
	for i: int in pairs:
		var mine: Dictionary=pairs[i]
		roles[mine.role]+=1
		if spots[i][1]:return "a seated person was paired"
		if spots[i][3]==2:return "the man on his phone was paired"
		var partner:=-1
		for j: int in pairs:
			if j!=i and is_equal_approx(pairs[j].phase,mine.phase) and pairs[j].role!=mine.role and (spots[j][0]-spots[i][0]).length()<1.3:partner=j
		if partner<0:return "someone talks to nobody"
		var to: Vector3=(spots[partner][0]-spots[i][0]).normalized()
		if (mine.facing as Vector3).dot(to)<.8:return "a talker looks away from their partner"
	if roles[1]!=roles[2]:return "pairs are not two by two"
	if pairs.size()>spots.size()*.8:return "everybody talks"
	return true

func test_umbrella_hand_is_the_persons_own():
	# Raised in front of the shoulder, below the head; a schoolboy's is lower than a man's.
	var man: Dictionary=Figures.hold_point("pax_man_trousers",.3)
	var boy: Dictionary=Figures.hold_point("pax_school_boy",.3)
	for who in [man,boy]:
		if who.hand.y<who.head*.6 or who.hand.y>who.head-.15:return "hand at %.2f under a head at %.2f" % [who.hand.y,who.head]
		if who.hand.z>-.1:return "hand not in front (%.2f)" % who.hand.z
	if boy.head>man.head-.1 or boy.hand.y>man.hand.y-.05:return "the schoolboy's umbrella would float"
	# The man with the phone in his right hand holds it in the left.
	var phone: Dictionary=Figures.hold_point("pax_man_phone",.3)
	if signf(phone.hand.x)==signf(man.hand.x):return "the phone hand holds the umbrella"
	var seated: Dictionary=Figures.hold_point("pax_seated_woman_sari",.3)
	return true if seated.hand.y>.6 and seated.hand.y<seated.head else "seated hand at %.2f" % seated.hand.y

func test_spectacles_watch_and_paper_are_in_the_full_mesh_only():
	# Vertex colour R = .4 marks what the shader gives to some people only.
	for person in Figures.PEOPLE:
		var figure: Dictionary=Figures.figure(Figures.kind(person,false))
		for level in 3:
			var marked:=0;var towel:=0
			var colours: PackedColorArray=(figure.meshes[level] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			for c in colours:
				if absf(c.r-.4)<.04:
					# (With a leg's code it is the towel over a shoulder, which the first reduced mesh keeps.)
					if absf(c.g-.2)<.05:towel+=1
					else:marked+=1
			if level==0 and marked<100:return "%s has no spectacles or watch (%d vertices)" % [person,marked]
			if level>0 and marked>0:return "%s keeps them in a reduced mesh" % person
			if Figures.wears_skirt(person) and person!="woman_sari" and level<2 and towel<8:return "%s has no towel at level %d" % [person,level]
			if level==2 and towel>0:return "%s keeps the towel in the lowest mesh" % person
		if not Figures.WEARS.has(person):return person+" has no shares"
	return true

# --- luggage beside the waiting crowd (agent bags, game/platform_luggage.gd) ---

func _bags() -> Array:
	var Plan:=preload("res://game/platform_crowd_plan.gd")
	var out:=[]
	var rng:=RandomNumberGenerator.new();rng.seed=4242
	for i in 400:
		var size_v:=Vector3(.42,.58,.24) if i%2==0 else Vector3(.55,.30,.30)
		out.append({s=rng.randf_range(0,600),across=rng.randf_range(-3,3),size=size_v,colour=Plan.BAG_COLOURS[i%Plan.BAG_COLOURS.size()]})
	return out

func test_luggage_choice_is_the_bags_own():
	var Luggage:=preload("res://game/platform_luggage.gd")
	var kinds:={}
	for bag in _bags():
		var a: Dictionary=Luggage.choose(bag)
		var b: Dictionary=Luggage.choose(bag.duplicate(true))
		if a.kind!=b.kind or a.tint!=b.tint or a.topper!=b.topper or a.flip!=b.flip or absf(a.scale-b.scale)>1e-6:return "the same bag chose differently"
		var upright: bool=bag.size.y>=maxf(bag.size.x,bag.size.z)*.9
		if upright!=(a.kind<5):return "kind %d for a %s box" % [a.kind,"upright" if upright else "flat"]
		kinds[a.kind]=true
	if kinds.size()<Luggage.KINDS.size():return "only %d of %d kinds in 400 bags" % [kinds.size(),Luggage.KINDS.size()]
	return true

func test_luggage_stays_inside_the_planned_box():
	var Luggage:=preload("res://game/platform_luggage.gd")
	for bag in _bags():
		var box: AABB=Luggage.bounds(bag)
		var half: Vector3=bag.size*.5+Vector3.ONE*.002
		if box.position.y< -.002 or box.end.y>bag.size.y+.002:return "kind %d height %.3f..%.3f in %.2f" % [Luggage.choose(bag).kind,box.position.y,box.end.y,bag.size.y]
		# The piece may be turned half round: its footprint must fit either way.
		for v in [box.position,box.end]:
			if absf(v.x)>half.x or absf(v.z)>half.z:return "kind %d footprint %s outside %s" % [Luggage.choose(bag).kind,str(box),str(bag.size)]
	return true

func test_luggage_models_are_low_poly():
	var Luggage:=preload("res://game/platform_luggage.gd")
	var t: Array=Luggage.templates()
	for k in t.size():
		var tris: int=t[k].v.size()/3
		if tris<12 or tris>320:return "kind %d has %d triangles" % [k,tris]
	return true

func test_open_sky_flag_does_not_collide():
	# platform_crowd_view adds 128 for someone under open sky; the shader takes it off first.
	var c:=Figures.custom(.25,0,0,.4,.5,true,7,2)
	return true if c.a<128.0 else "flags reach %.1f" % c.a

func test_leggings_stay_under_the_kurta_of_a_seated_woman():
	# They stood out of it on each thigh, a white patch in every coach. At all three levels
	# whatever is legging above the seat has the kurta's skirt over it.
	var scene: Node=load("res://assets/models/people/pax_seated_woman_churidar.glb").instantiate()
	var seen:=0; var bad:=""
	for node: MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
		seen+=1
		var arrays:=node.mesh.surface_get_arrays(0)
		var at: PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]; var tag: PackedColorArray=arrays[Mesh.ARRAY_COLOR]; var index: PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		var skirt:=PackedVector3Array(); var legs:=PackedVector3Array()
		for i in range(0,index.size(),3):
			var a:=index[i]; var b:=index[i+1]; var c:=index[i+2]
			if minf(tag[a].r,minf(tag[b].r,tag[c].r))>.9 and minf(tag[a].g,minf(tag[b].g,tag[c].g))>.9:skirt.append_array([at[a],at[b],at[c]])
			elif absf(tag[a].r-.75)<.1 and absf(tag[b].r-.75)<.1 and absf(tag[c].r-.75)<.1 and (at[a].y+at[b].y+at[c].y)/3.0>.47:legs.append((at[a]+at[b]+at[c])/3.0)
		if skirt.is_empty():bad="%s has no skirt" % node.name
		for q in legs:
			var over:=false
			for i in range(0,skirt.size(),3):
				if Geometry3D.ray_intersects_triangle(q,Vector3.UP,skirt[i],skirt[i+1],skirt[i+2])!=null:
					over=true
					break
			if not over:bad="%s: leggings through the skirt at %s" % [node.name,q]
	scene.free()
	if seen!=3:return "%d meshes" % seen
	return true if bad.is_empty() else bad
