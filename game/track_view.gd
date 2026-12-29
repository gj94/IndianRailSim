extends RefCounted
## Metre-scale permanent way. Rendering only; the simulation owns alignment/points.
const RAIL_TOP := .5
const HEAD_WIDTH := .072
const RAIL_CENTRE := (1.676 + HEAD_WIDTH) * .5
const SLEEPER_PITCH := 1000.0 / 1660.0
const CHUNK := 64.0
const JointLayout := preload("res://game/rail_joint_layout.gd")
const AxleJoint := preload("res://game/axle_joint.gd")
const Wear := preload("res://game/track_wear.gd")
const PROFILE := [Vector2(-.075,.328),Vector2(-.075,.340),Vector2(-.016,.356),
	Vector2(-.00825,.365),Vector2(-.00825,.447),Vector2(-.032,.456),
	Vector2(-.036,.467),Vector2(-.036,.491),Vector2(-.025,.499),
	Vector2(0,.5),Vector2(.025,.499),Vector2(.036,.491),Vector2(.036,.467),
	Vector2(.032,.456),Vector2(.00825,.447),Vector2(.00825,.365),
	Vector2(.016,.356),Vector2(.075,.340),Vector2(.075,.328)]
var wv
var graph: TrackGraph
var root: Node3D
var junctions := {}
var contact_layout
var single_fishplate: ArrayMesh
var point_blades := {}
var point_rods := {}
var _point_tick := 0
var materials := {}
var sleeper: ArrayMesh
var bearer: ArrayMesh
var fastening: ArrayMesh
var stone: ArrayMesh
var fishplate: ArrayMesh
var stats := {chunks=0, sleepers=0, stones=0, crossings=0, joints=0}

func build(view) -> void:
	wv = view
	graph = view.world.graph
	root = Node3D.new()
	root.name = "PermanentWay"
	view.root.add_child(root)
	_materials()
	sleeper = _sleeper_mesh()
	bearer = _sleeper_mesh(true)
	fastening = _fastening_mesh()
	stone = _stone_mesh()
	fishplate = _fishplate_mesh()
	single_fishplate = _fishplate_mesh(true)
	_find_junctions()
	for eid in graph.edges:
		var length: float = graph.edges[eid].length
		for chunk in ceili(length / CHUNK):
			_build_chunk(eid, chunk * CHUNK, minf(length, (chunk+1)*CHUNK))
	_build_check_rails()
	_build_points()
	update_points(true)
	root.set_meta("track_stats", stats)
	wv = null # WorldView retains this adapter; do not create a RefCounted cycle.

func _materials() -> void:
	preload("res://game/track_detail.gd").prepare()
	for side in [-1.0,1.0]: rods_mesh(side)
	for kind in ["ballast", "concrete", "rail"]:
		var m := ShaderMaterial.new()
		m.shader = load("res://game/shaders/track_" + kind + ".gdshader")
		var asset := "brushed_concrete" if kind == "concrete" else "gravel_floor_02"
		m.set_shader_parameter("albedo_tex", wv.ph_tex(asset,"diff"))
		m.set_shader_parameter("normal_tex", wv.ph_tex(asset,"nor_gl"))
		m.set_shader_parameter("rough_tex", wv.ph_tex(asset,"rough"))
		m.set_shader_parameter("track_wear", 1.0 if Wear.on() else 0.0) # docs/track-wear.md
		if kind=="ballast": m.set_shader_parameter("wear_noise_tex", wv._noise_tex) # weed tufts (no new texture)
		materials[kind] = m
	var hardware := StandardMaterial3D.new()
	hardware.albedo_color = Color("403a32")
	hardware.metallic = .5
	hardware.roughness = .78
	materials.hardware = hardware
	# Point machines and cast crossings: one vertex-coloured material, so each
	# assembly stays a single draw (grey-green housing, concrete, cast steel).
	var fittings := StandardMaterial3D.new()
	fittings.vertex_color_use_as_albedo = true
	fittings.vertex_color_is_srgb = true
	fittings.metallic = .3
	fittings.roughness = .74
	materials.fittings = fittings
	var stones := StandardMaterial3D.new()
	stones.vertex_color_use_as_albedo = true
	stones.albedo_color = Color("5f5851") # weathered granite, darker than the PSC sleepers
	stones.roughness = .96
	materials.stone = stones
	var shoulder := ShaderMaterial.new()
	shoulder.shader = load("res://game/shaders/track_shoulder.gdshader")
	shoulder.set_shader_parameter("soil_albedo", wv.ph_tex("red_laterite_soil_stones","diff"))
	shoulder.set_shader_parameter("soil_normal", wv.ph_tex("red_laterite_soil_stones","nor_gl"))
	shoulder.set_shader_parameter("gravel_albedo", wv.ph_tex("gravel_floor_02","diff"))
	shoulder.set_shader_parameter("noise_tex", wv._noise_tex)
	shoulder.set_shader_parameter("track_wear", 1.0 if Wear.on() else 0.0)
	materials.shoulder = shoulder
	# Shared mesh (with its own surface materials) for every dead end.
	materials.buffer_stop = preload("res://game/buffer_stop.gd").build_mesh()

func _find_junctions() -> void:
	contact_layout = preload("res://game/track_contacts.gd").new(graph)
	junctions = contact_layout.junctions




func _from_node(eid: String, nid: String, d: float) -> Dictionary:
	var direction := 1 if graph.edges[eid].a == nid else -1
	var s := graph.entry_s(eid,direction) + direction*d
	var f := graph.tangent(eid,s,direction)
	return {pos=graph.position(eid,s), fwd=f, right=f.cross(Vector3.UP), s=s, direction=direction}

func _sample(eid: String, s: float) -> Dictionary:
	var f := graph.tangent(eid,s,1)
	var p := {pos=graph.position(eid,s), fwd=f, right=f.cross(Vector3.UP), s=s,
		gap=0.0, shared=false, primary=true, frog=-1000.0, node_distance=0.0, toe=0.0, heel=0.0}
	for j in junctions.get(eid,[]):
		var d: float = s if graph.edges[eid].a==j.node else graph.edges[eid].length-s
		if d > j.extent: continue
		var other := _from_node(j.other,j.node,d)
		p.gap = (other.pos-p.pos).dot(p.right)
		p.shared = true
		p.primary = j.primary
		p.frog = j.frog
		p.node_distance = d
		p.toe = j.toe
		p.heel = j.heel
		break
	return p

## Bed, formation and rails of several pieces of one road in a row are one mesh each: a piece of 64 m of its own for each
## was 750 of the 4,100 draw calls at Ernakulam (29 December 2026). {base, bed, soil, rails, faces of each} while one is open.
static var RUN := 1 if OS.get_environment("TRAIN_GAME_OLD_TRAIN_SHADOWS") == "1" else 4 # (one, for measuring only)
var run := {}
func open_run(base: Vector3) -> void:
	run = {base=base,bed=SurfaceTool.new(),soil=SurfaceTool.new(),rails=SurfaceTool.new(),faces=[0,0,0]}
	for st in [run.bed,run.soil,run.rails]: st.begin(Mesh.PRIMITIVE_TRIANGLES)
func close_run(parent: Node3D) -> void:
	if run.faces[0]: _finish(run.bed,parent,materials.ballast,"Ballast")
	if run.faces[1]: _finish(run.soil,parent,materials.shoulder,"Formation")
	if run.faces[2]: _finish(run.rails,parent,materials.rail,"Rails")
	run = {}

func _build_chunk(eid: String, start: float, end: float) -> void:
	var node := Node3D.new()
	node.name = eid + "_" + str(int(start))
	root.add_child(node)
	# Local coordinates keep bounds tight and retain precision over the 22 km route.
	node.position = graph.position(eid,(start+end)*.5)
	const Works := preload("res://game/rail_bridge_works.gd")
	# (a depot's roads have no bridge: they lie on the ground beside it)
	var on_ground := Works.on_bank(eid)
	var steps := ceili((end-start)/(.5 if junctions.has(eid) and (start<280 or end>graph.edges[eid].length-280) else 2.0))
	var distances := []
	for i in steps+1: distances.append(lerpf(start,end,i/float(steps)))
	var joints := []
	var joint_contacts: Array = contact_layout.gaps(eid,start-JointLayout.GAP,end+JointLayout.GAP)
	for contact in joint_contacts:
		var s: float = contact.s
		for edge in [s-JointLayout.GAP*.5,s+JointLayout.GAP*.5]:
			if edge>start and edge<end: distances.append(edge)
		if s>=start and s<end and not s in joints: joints.append(s)
	distances.sort()
	var pts := []
	for s in distances:
		if not pts.is_empty() and absf(pts[-1].s-s)<.00001: continue
		pts.append(_sample(eid,s))
	for p in pts:
		p.fill = _fill_at(eid,p)
		# On a bridge only the tracks of one deck share their ballast: nothing lies between two decks.
		if maxf(p.fill.x,p.fill.y)>=Works.JOIN and not on_ground and graph.edges[eid].has("chainage_start"):
			var bridge := Works.over(Wear.chainage(graph.edges[eid],p.s))
			if not bridge.is_empty(): p.fill = Vector2(p.fill.x if p.fill.x<Works.limit(bridge,eid,0) else 0.0,p.fill.y if p.fill.y<Works.limit(bridge,eid,1) else 0.0)
	var count := pts.size()-1
	var alone := run.is_empty()
	if alone: open_run(node.position)
	var base: Vector3 = run.base
	var bed: SurfaceTool = run.bed
	var soil: SurfaceTool = run.soil
	var rails: SurfaceTool = run.rails
	var faces: Array = run.faces
	# Track wear (game/track_wear.gd): colours only, from the road's own data.
	var worn := Wear.on()
	var road: Dictionary = graph.edges[eid]
	var use := Wear.use_of(eid,road)
	for i in count:
		var a: Dictionary = pts[i]
		var b: Dictionary = pts[i+1]
		var mid := _sample(eid,(a.s+b.s)*.5)
		var stand := Wear.standing(eid,road,mid.s) if worn else 0.0
		if not mid.shared or mid.primary or absf(mid.gap)>=4.95:
			_bed_segment(bed,a,b,base,false,eid if worn else "")
			# No strip of earth along a bridge: there the ballast lies in the deck's trough.
			if on_ground or not Works.carried(lerpf(road.get("chainage_start",0.0),road.get("chainage_end",0.0),mid.s/road.length)):
				_bed_segment(soil,a,b,base,true)
				faces[1] += 1
			faces[0] += 1
		for side in [-1.0,1.0]:
			if contact_layout.at_gap(eid,mid.s,side): continue
			# Stock rails follow the two OUTSIDE routes. The two inside tongues
			# are separate hinged meshes, controlled by the interlocking state.
			if mid.shared and mid.node_distance<mid.heel and side==signf(mid.gap): continue
			# A flange passage through the crossing, rather than solid intersecting heads.
			if mid.shared and signf(mid.gap)==side and absf(absf(mid.gap)-2*RAIL_CENTRE)<.045:
				continue
			var taper := 1.0
			for k in PROFILE.size()-1:
				var v0: Vector2 = PROFILE[k]
				var v1: Vector2 = PROFILE[k+1]
				var color := Color.WHITE if k>=7 and k<=10 else Color.BLACK
				if worn: color = Wear.rail_color(color.r,use,stand)
				_quad(rails, [a.pos+a.right*(side*RAIL_CENTRE+v0.x*taper)+Vector3.UP*v0.y-base,
					b.pos+b.right*(side*RAIL_CENTRE+v0.x*taper)+Vector3.UP*v0.y-base,
					a.pos+a.right*(side*RAIL_CENTRE+v1.x*taper)+Vector3.UP*v1.y-base,
					b.pos+b.right*(side*RAIL_CENTRE+v1.x*taper)+Vector3.UP*v1.y-base],
					[Vector2(v0.x,a.s),Vector2(v0.x,b.s),Vector2(v1.x,a.s),Vector2(v1.x,b.s)],color)
			faces[2] += 1
	for s in joints:
		for direction in [-1.0,1.0]:
			var p := _sample(eid,s+direction*JointLayout.GAP*.5)
			if p.s<start or p.s>end: continue
			for side in [-1.0,1.0]:
				if not contact_layout.at_gap(eid,s,side): continue
				if p.shared and p.node_distance<p.heel and side==signf(p.gap): continue
				_cap_rail(rails,p,side,base,-direction)
	if alone: close_run(node)
	var plates := []
	var single_plates := []
	for contact in joint_contacts:
		if contact.s<start or contact.s>=end: continue
		var p := _sample(eid,contact.s)
		# Shared stock rails receive one plate assembly, not coincident duplicates.
		if p.shared and not p.primary and absf(p.gap)<.095: continue
		if contact.side==0:
			plates.append(Transform3D(Basis.looking_at(p.fwd,Vector3.UP),p.pos-node.position))
		else:
			single_plates.append(Transform3D(Basis.looking_at(p.fwd,Vector3.UP),p.pos+p.right*contact.side*RAIL_CENTRE-node.position))
	_instances(fishplate,plates,node,materials.hardware,"Fishplates",160)
	_instances(single_fishplate,single_plates,node,materials.hardware,"PointFishplates",160)
	stats.joints += plates.size()+single_plates.size()
	var ties := []
	var bearers := []
	var tie_colors := []
	var bearer_colors := []
	var clips := []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(eid+str(start))
	for i in range(maxi(0,ceili(start/SLEEPER_PITCH-.5)),ceili(end/SLEEPER_PITCH-.5)):
		var s := (i+.5)*SLEEPER_PITCH
		if s >= end: continue
		var p := _sample(eid,s)
		var basis := Basis.looking_at(p.fwd,Vector3.UP)
		var gap: float = p.gap if p.shared and absf(p.gap)<3.0 else 0.0
		if gap==0 or p.primary:
			var width := 2.75+absf(gap)
			var transform := Transform3D(basis.scaled_local(Vector3(width/2.75,1,1)),p.pos+p.right*gap*.5-node.position)
			if gap!=0: bearers.append(transform)
			else: ties.append(transform)
			if worn:
				var list: Array = bearer_colors if gap!=0 else tie_colors
				list.append(Wear.sleeper_color(_tone(list.size()),eid,road,p))
		if not p.shared or p.primary or absf(p.gap)>.30:
			clips.append(Transform3D(basis,p.pos-node.position))
	_instances(sleeper,ties,node,materials.concrete,"Sleepers",650,tie_colors)
	_instances(bearer,bearers,node,materials.concrete,"TurnoutBearers",650,bearer_colors)
	_instances(fastening,clips,node,materials.hardware,"Fastenings",110)
	stats.sleepers += ties.size()+bearers.size()
	var stones := []
	for i in int((end-start)*7):
		var s := rng.randf_range(start,end)
		var p := _sample(eid,s)
		if p.shared: continue # keep points/slide chairs and overlapping beds free
		var offset := rng.randf_range(-2.45,2.45)
		# Granite in cribs and shoulders, never floating on sleeper crowns.
		if absf(offset)<1.40 and absf(fposmod(s,SLEEPER_PITCH)-SLEEPER_PITCH*.5)<.17: continue
		var y := bed_height(offset)
		var size := rng.randf_range(.035,.072)
		var basis := Basis.from_euler(Vector3(rng.randf()*2,rng.randf()*TAU,rng.randf()*2)).scaled(Vector3(size,size*.62,size*.85))
		stones.append(Transform3D(basis,p.pos+p.right*offset+Vector3.UP*(y+.009)-node.position))
	_instances(stone,stones,node,materials.stone,"LooseGranite",75)
	stats.stones += stones.size()
	if materials.has("buffer_stop"):
		var BufferStop := preload("res://game/buffer_stop.gd")
		var stops: Array = BufferStop.transforms(graph,eid,start,end,node.position)
		BufferStop.place(node,materials.buffer_stop,stops)
		stats["buffer_stops"] = stats.get("buffer_stops",0)+stops.size()
	stats.chunks += 1

## Indian Railways ballast section, in metres over the track reference (rail
## top is RAIL_TOP; the graded formation/terrain lies at -.15). The crib is
## filled to the sleeper top, the shoulder is heaped ~.5 m beyond the sleeper
## end and falls at 1.5:1 to a toe buried below the cess. About 300 mm of
## cushion lies under the sleeper soffit (.12). The rails, sleepers and every
## position along the track are unchanged: the bed grows downward and outward.
const CRIB := .282
const HEAP := .300
const EDGE := .285
const TOE := -.21
const CESS := -.11
const FILL_MAX := 10.5  # beds of tracks closer than this are filled between
const FILL_FULL := 9.0  # ... and fully joined within this

## Height at which the ballast of two neighbouring tracks meets, half way
## between them: just under sleeper level at 5.3 m track centres, lower in yards.
static func fill_height(spacing: float) -> float:
	return clampf(.265-(spacing-4.6)*.028,.10,.265)

## Plain-line cross-section (no neighbour, no turnout) at a lateral offset.
static func bed_height(offset: float) -> float:
	var x := absf(offset)
	var xs := [0.0,1.30,1.62,1.90,2.48,2.66]
	var ys := [CRIB,CRIB,HEAP,EDGE,-.10,TOE]
	for k in xs.size()-1:
		if x<=xs[k+1]:return lerpf(ys[k],ys[k+1],(x-xs[k])/(xs[k+1]-xs[k]))
	return TOE

## One side of the bed from the crib edge outward: heap, shoulder, slope, toe.
## A neighbouring track `fill` metres beyond the bed edge joins it with
## continuous ballast; both tracks meet at the same point and height.
static func _bed_side(edge: float, side: float, fill: float) -> Array:
	var plain := [Vector2(edge+side*1.62,HEAP),Vector2(edge+side*1.90,EDGE),
		Vector2(edge+side*2.48,-.10),Vector2(edge+side*2.66,TOE)]
	if fill<=0.0 or fill>=FILL_MAX:return plain
	var half := maxf(fill*.5,2.0)
	var h := fill_height(fill)
	var joined := [Vector2(edge+side*1.62,HEAP),Vector2(edge+side*half,h),
		Vector2(edge+side*(half+.35),h-.25),Vector2(edge+side*(half+.55),TOE)]
	var w := smoothstep(FILL_MAX,FILL_FULL,fill)
	var result := []
	for k in 4: result.append((plain[k] as Vector2).lerp(joined[k],w))
	return result

static func bed_profile(gap: float, fill_left: float, fill_right: float, soil: bool) -> Array:
	var left := minf(0,gap)
	var right := maxf(0,gap)
	if soil:
		# Laterite cess path beside the ballast toe, closing into the terrain.
		# A single floating plane exposed a slit below the ballast on grades.
		return [Vector2(left-4.45,-.70),Vector2(left-3.55,CESS),Vector2(left-2.30,CESS-.005),
			Vector2(right+2.30,CESS-.005),Vector2(right+3.55,CESS),Vector2(right+4.45,-.70)]
	var c0 := left-1.30
	var c4 := right+1.30
	# Diverging roads with their own sleepers keep ballast between them.
	var middle := lerpf(CRIB,minf(CRIB,fill_height(absf(gap))),smoothstep(2.6,3.6,absf(gap)))
	var profile := _bed_side(left,-1.0,fill_left)
	profile.reverse()
	profile.append_array([Vector2(c0,CRIB),Vector2(lerpf(c0,c4,.25),CRIB),Vector2((c0+c4)*.5,middle),
		Vector2(lerpf(c0,c4,.75),CRIB),Vector2(c4,CRIB)])
	profile.append_array(_bed_side(right,1.0,fill_right))
	return profile

func _bed_segment(st: SurfaceTool, a: Dictionary, b: Dictionary, origin: Vector3, soil: bool, worn_eid: String = "") -> void:
	var rows := []
	# Track wear (game/track_wear.gd): each row's colour and its chainage in UV2.
	var tints := []
	var seconds := []
	if worn_eid!="" and not soil:
		var road: Dictionary = graph.edges[worn_eid]
		for p in [a,b]:
			tints.append(Wear.bed_color(worn_eid,road,p))
			seconds.append(Vector2(Wear.chainage(road,p.s),Wear.road_seed(worn_eid)))
	for p in [a,b]:
		var gap: float = p.gap if p.shared and p.primary and absf(p.gap)<4.95 else 0.0
		var fills: Vector2 = p.get("fill",Vector2.ZERO)
		var profile := bed_profile(gap,fills.x,fills.y,soil)
		var row := []
		for k in profile.size():
			var v: Vector2 = profile[k]
			var u := v.x
			var shared_side := false
			if soil:
				u = (minf(0,gap)-v.x) if k<3 else (v.x-maxf(0,gap)) # metres outward of the bed
			else:
				# Hand-laid irregularity, except where two beds must meet exactly.
				var joined := (k<4 and fills.x>0.0) or (k>8 and fills.y>0.0)
				shared_side = joined
				if not joined:
					var outer := k<2 or k>10
					v.x += (sin(p.s*1.7)+sin(p.s*.31)*.7)*(.04 if outer else .012)*signf(v.x-gap*.5)
					v.y += sin(p.s*2.15+k*1.8)*(.003 if outer else .004)
			row.append([p.pos+p.right*v.x+Vector3.UP*v.y-origin,Vector2(u,p.s),shared_side])
		rows.append(row)
	for k in rows[0].size()-1:
		var q := [rows[0][k][0],rows[1][k][0],rows[0][k+1][0],rows[1][k+1][0]]
		var uv := [rows[0][k][1],rows[1][k][1],rows[0][k+1][1],rows[1][k+1][1]]
		if tints.is_empty():
			_quad(st,q,uv)
			continue
		for n in [0,1,2,2,1,3]:
			var row: int = n&1 # corners 0, 2 are row a; 1, 3 row b
			var tint: Color = tints[row]
			# Alpha 0 where the bed runs on into a neighbour's: no toe, no cess there.
			if rows[row][k+(n>>1)][2]: tint.a = 0.0
			st.set_uv(uv[n])
			st.set_uv2(seconds[row])
			st.set_color(tint)
			st.add_vertex(q[n])

## Neighbouring running roads, found by chainage. Shared per source graph and
## safe for the worker threads that build geographic chunks.
const FILL_BIN := 100.0
static var _neighbour_lock := Mutex.new()
static var _neighbour_index := {}

static func _neighbour_bins(full: TrackGraph) -> Dictionary:
	var key := full.get_instance_id()
	_neighbour_lock.lock()
	if _neighbour_index.get("graph",0)!=key:
		var bins := {}
		for eid in full.edges:
			var e: Dictionary = full.edges[eid]
			if not e.has("chainage_start") or not e.has("chainage_end"):continue
			var lo := minf(e.chainage_start,e.chainage_end)
			var hi := maxf(e.chainage_start,e.chainage_end)
			# Only roads running along the chainage axis (not depot fans or cross links).
			if hi-lo<1.0 or e.length>(hi-lo)*1.25+5.0:continue
			for bin in range(floori(lo/FILL_BIN),floori(hi/FILL_BIN)+1):
				if not bins.has(bin):bins[bin]=[]
				bins[bin].append(eid)
		_neighbour_index = {graph=key,bins=bins}
	var result: Dictionary = _neighbour_index.bins
	_neighbour_lock.unlock()
	return result

## Distance beyond each side of this bed (left, right) to the nearest other
## track centre, or 0 when none lies within FILL_MAX.
func _fill_at(eid: String, p: Dictionary) -> Vector2:
	var e: Dictionary = graph.edges[eid]
	if not e.has("chainage_start") or e.length<=0.0:return Vector2.ZERO
	var full = graph.get("source")
	if full==null:full = graph
	var c: float = lerpf(e.chainage_start,e.chainage_end,p.s/e.length)
	var gap: float = p.gap if p.shared and p.primary and absf(p.gap)<4.95 else 0.0
	var left := minf(0,gap)
	var right := maxf(0,gap)
	var best := Vector2(INF,INF)
	for other in _neighbour_bins(full).get(floori(c/FILL_BIN),[]):
		if other==eid:continue
		var f: Dictionary = full.edges[other]
		var t: float = (c-f.chainage_start)/(f.chainage_end-f.chainage_start)
		if t<0.0 or t>1.0:continue
		var rel: Vector3 = graph.position(other,t*f.length)-p.pos
		if absf(rel.y)>1.2 or absf(rel.dot(p.fwd))>2.5:continue
		var o := rel.dot(p.right)
		if o<left-1.5:best.x = minf(best.x,left-o)
		elif o>right+1.5:best.y = minf(best.y,o-right)
	return Vector2(best.x if best.x<FILL_MAX else 0.0,best.y if best.y<FILL_MAX else 0.0)

func _build_check_rails() -> void:
	for eid in junctions:
		for j in junctions[eid]:
			if j.frog<0: continue
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in 24:
				var d0: float = j.frog-3+i*.25
				var d1 := d0+.25
				var a := _from_node(eid,j.node,d0)
				var b := _from_node(eid,j.node,d1)
				var other := _from_node(j.other,j.node,d0)
				var side := -signf((other.pos-a.pos).dot(a.right))
				var off0 := side*(RAIL_CENTRE-.12-.045*clampf((absf(d0-j.frog)-2)/1,0,1))
				var off1 := side*(RAIL_CENTRE-.12-.045*clampf((absf(d1-j.frog)-2)/1,0,1))
				var profile := [Vector2(-.025,.34),Vector2(-.025,.475),Vector2(.025,.475),Vector2(.025,.34)]
				for k in 3:
					var v: Vector2 = profile[k]
					var u: Vector2 = profile[k+1]
					_quad(st,[a.pos+a.right*(off0+v.x)+Vector3.UP*v.y,b.pos+b.right*(off1+v.x)+Vector3.UP*v.y,
						a.pos+a.right*(off0+u.x)+Vector3.UP*u.y,b.pos+b.right*(off1+u.x)+Vector3.UP*u.y],
						[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO],Color(.4,.4,.4))
			_finish(st,root,materials.rail,"CrossingCheckRail")
			_fade(root.get_child(-1),450.0,40.0)
			stats.crossings += 1
			if j.primary: _crossing_hardware(eid,j)

## Cast manganese crossing (IR 1 in 12 / 1 in 8.5): a V nose at rail height whose two
## legs carry polished running tops, wing rails flanking it at flangeway distance and
## flaring away past the nose, and a dark cast body in between: the flangeways and the
## V well are cast floors 45-50 mm below the rail top, not a bright flat plate.
## One mesh per crossing (rail material; COLOR.r is the polish of each face).
func _crossing_hardware(eid: String, j: Dictionary) -> void:
	var cast := SurfaceTool.new()
	cast.begin(Mesh.PRIMITIVE_TRIANGLES)
	cast.set_smooth_group(-1)
	# The cast body (floors, skirts, nose flanks): dark oily cast steel, fittings material.
	var body := SurfaceTool.new()
	body.begin(Mesh.PRIMITIVE_TRIANGLES)
	body.set_smooth_group(-1)
	var casting := Color("3b3632")
	var top := Color(.86,.86,.86)
	var wing_top := Color(.55,.55,.55)
	var dull := Color(.04,.04,.04)
	var floor_y := .452
	# Each route builds its own half: wing, flangeway floor and half of the V well.
	for route in [eid,j.other]:
		var other_route: String = j.other if route==eid else eid
		var rows := []
		var steps := 30
		for k in steps+1:
			var d: float = j.frog-1.4+k*(3.3/steps)
			var a := _from_node(route,j.node,d)
			var b := _from_node(other_route,j.node,d)
			var side := signf((b.pos-a.pos).dot(a.right))
			var gap: float = (b.pos-a.pos).dot(a.right)*side # this route's centre to the other's
			var flare := .06*smoothstep(j.frog+1.3,j.frog+1.9,d)
			var wing := RAIL_CENTRE-.117-flare        # wing rail centre, from this route's centre
			var middle := maxf(gap*.5,RAIL_CENTRE-.08) # V midline (the throat before the frog)
			rows.append({p=a.pos,r=a.right*side,wing=wing,middle=middle,d=d})
		for k in steps:
			var r0: Dictionary = rows[k]
			var r1: Dictionary = rows[k+1]
			var at := func(r: Dictionary, x: float, y: float) -> Vector3: return r.p+r.r*x+Vector3.UP*y
			# Wing rail: outer flank sloping into the cast skirt, worn top, inner face.
			var w0: float = r0.wing
			var w1: float = r1.wing
			var faces := [[-.09,.345,-.03,.44,dull],[-.03,.44,-.03,.497,dull],[-.03,.497,.03,.497,wing_top],[.03,.497,.03,floor_y,dull]]
			var out: Vector3 = r0.r
			var facings := [Vector3.UP-out,-out,Vector3.UP,out]
			for n in faces.size():
				var f: Array = faces[n]
				_face(body if n==0 else cast,[at.call(r0,w0+f[0],f[1]),at.call(r1,w1+f[0],f[1]),at.call(r0,w0+f[2],f[3]),at.call(r1,w1+f[2],f[3])],
					[Vector2(w0,r0.d),Vector2(w1,r1.d),Vector2(w0+.05,r0.d),Vector2(w1+.05,r1.d)],casting if n==0 else f[4],facings[n])
			# Flangeway floor and V well, out to the midline the other route meets.
			_face(body,[at.call(r0,w0+.03,floor_y),at.call(r1,w1+.03,floor_y),at.call(r0,r0.middle,floor_y),at.call(r1,r1.middle,floor_y)],
				[Vector2(w0,r0.d),Vector2(w1,r1.d),Vector2(r0.middle,r0.d),Vector2(r1.middle,r1.d)],casting,Vector3.UP)
	# The nose: both legs merged into one head from the blunt tip until the running
	# rails take over; its tip is planed a little below the rail top.
	var nose_rows := []
	for k in 9:
		var d: float = j.frog+.18+k*(.87/8)
		var a := _from_node(eid,j.node,d)
		var b := _from_node(j.other,j.node,d)
		var side := signf((b.pos-a.pos).dot(a.right))
		var inner_a: Vector3 = a.pos+a.right*side*RAIL_CENTRE
		var inner_b: Vector3 = b.pos-b.right*side*RAIL_CENTRE
		var across: Vector3 = a.right*side
		var t := clampf((d-j.frog-.18)/.3,0,1)
		var half := lerpf(.012,.036,sqrt(t))
		var y := lerpf(.488,.497,t)
		nose_rows.append([inner_a-across*half,inner_b+across*half,y,d])
	for k in 8:
		var n0: Array = nose_rows[k]
		var n1: Array = nose_rows[k+1]
		var up0 := Vector3.UP*float(n0[2])
		var up1 := Vector3.UP*float(n1[2])
		_face(cast,[n0[0]+up0,n1[0]+up1,n0[1]+up0,n1[1]+up1],[Vector2(0,n0[3]),Vector2(0,n1[3]),Vector2(.07,n0[3]),Vector2(.07,n1[3])],top,Vector3.UP)
		var across: Vector3 = (n0[1]-n0[0]).normalized()
		var low := Vector3.UP*(floor_y-.01)
		for e in [0,1]:
			_face(body,[n0[e]+low,n1[e]+low,n0[e]+up0,n1[e]+up1],[Vector2(0,n0[3]),Vector2(0,n1[3]),Vector2(.05,n0[3]),Vector2(.05,n1[3])],
				casting,across if e==1 else -across)
	# Nose tip face, towards the throat.
	var tip: Array = nose_rows[0]
	var tip_up := Vector3.UP*float(tip[2])
	var tip_low := Vector3.UP*(floor_y-.01)
	var throat: Vector3 = (tip[0]+tip[1])*.5-(nose_rows[1][0]+nose_rows[1][1])*.5
	_face(body,[tip[1]+tip_up,tip[1]+tip_low,tip[0]+tip_up,tip[0]+tip_low],[Vector2.ZERO,Vector2.UP,Vector2.RIGHT,Vector2.ONE],casting,throat)
	# One node, two surfaces: polished/rusted rail steel and the dark cast body.
	var mesh: ArrayMesh
	for pair in [[cast,materials.rail],[body,materials.fittings]]:
		var st: SurfaceTool = pair[0]
		st.generate_normals()
		st.generate_tangents()
		st.index()
		mesh = st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count()-1,pair[1])
	var mi := MeshInstance3D.new()
	mi.name = "CastCrossing"
	mi.mesh = mesh
	root.add_child(mi)
	_fade(mi,450.0,40.0)

func _cap_rail(st: SurfaceTool, p: Dictionary, side: float, origin: Vector3, facing: float) -> void:
	var indices := Geometry2D.triangulate_polygon(PackedVector2Array(PROFILE))
	for i in range(0,indices.size(),3):
		var q := []
		for n in 3:
			var v: Vector2 = PROFILE[indices[i+n]]
			q.append(p.pos+p.right*(side*RAIL_CENTRE+v.x)+Vector3.UP*v.y-origin)
		if (q[1]-q[0]).cross(q[2]-q[0]).dot(p.fwd*facing)>0: q.reverse()
		for v in q:
			st.set_color(Color(.35,.35,.35))
			st.set_uv(Vector2(v.x,v.y))
			st.add_vertex(v)

func _quad(st: SurfaceTool, q: Array, uv: Array, color: Color = Color.WHITE) -> void:
	for k in [0,1,2,2,1,3]:
		st.set_uv(uv[k])
		st.set_color(color)
		st.add_vertex(q[k])

## A quad whose front face looks along `facing` (whatever order its corners arrive in).
func _face(st: SurfaceTool, q: Array, uv: Array, color: Color, facing: Vector3) -> void:
	if (q[1]-q[0]).cross(q[2]-q[0]).dot(facing)>0:
		q = [q[0],q[2],q[1],q[3]]
		uv = [uv[0],uv[2],uv[1],uv[3]]
	_quad(st,q,uv,color)

func _build_points() -> void:
	var worn := Wear.on()
	for nid in graph.switches:
		var sw: Dictionary = graph.switches[nid]
		var blades := []
		for eid in [sw.normal,sw.reverse]:
			var j: Dictionary = junctions[eid].filter(func(v): return v.node==nid)[0]
			var toe := _from_node(eid,nid,j.toe)
			var heel := _from_node(eid,nid,j.heel)
			var other := _from_node(j.other,nid,j.toe)
			var side := signf((other.pos-toe.pos).dot(toe.right))
			var pivot := Node3D.new()
			pivot.name = "Blade_"+nid+"_"+eid
			pivot.transform = Transform3D(Basis.looking_at(heel.fwd,Vector3.UP),heel.pos+heel.right*side*RAIL_CENTRE)
			root.add_child(pivot)
			# Permanent-way assemblies are authored relative to their local root.
			# This also allows a geographic chunk to be built outside the scene tree.
			var inverse := pivot.transform.affine_inverse()
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var ds := []
			for k in 37: ds.append(lerpf(j.toe,j.heel,k/36.0))
			# Visible gaps stay centred on the scheduler even on a moving tongue.
			for contact in contact_layout.gaps(eid,0,graph.edges[eid].length):
				if contact.side!=0 and contact.side!=side*heel.direction: continue
				var s: float = contact.s
				var d: float = s if graph.edges[eid].a==nid else graph.edges[eid].length-s
				for v in [d-JointLayout.GAP*.5,d+JointLayout.GAP*.5]:
					if v>j.toe and v<j.heel: ds.append(v)
			ds.sort()
			for k in ds.size()-1:
				var mid := _from_node(eid,nid,(ds[k]+ds[k+1])*.5)
				if contact_layout.at_gap(eid,mid.s,side*mid.direction): continue
				var rows := []
				for d in [ds[k],ds[k+1]]:
					var p := _from_node(eid,nid,d)
					var t := clampf((d-j.toe)/(j.heel-j.toe),0,1)
					var taper := lerpf(.08,1,t)
					# Feathered nose nearly meets the stock rail's inside gauge face.
					var nose := side*.028*pow(1-t,2)
					var row := []
					for v in PROFILE:
						row.append(inverse*(p.pos+p.right*(side*RAIL_CENTRE+nose+v.x*taper)+Vector3.UP*v.y))
					rows.append(row)
				for v in PROFILE.size()-1:
					var tongue := Color.WHITE if v>=7 and v<=10 else Color.BLACK
					if worn: tongue = Wear.rail_color(tongue.r,Wear.use_of(eid,graph.edges[eid]),0.0)
					_quad(st,[rows[0][v],rows[1][v],rows[0][v+1],rows[1][v+1]],
						[Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO],tongue)
			_finish(st,pivot,materials.rail,"MachinedTongue")
			blades.append({node=pivot, closed=pivot.transform.basis, angle=-side*.12/(j.heel-j.toe), normal=eid==sw.normal})
		point_blades[nid] = blades
		# The machine stands on the far side from the diverging road, in the cess.
		var machine_side := 1.0
		for j in junctions[sw.reverse]:
			if j.node!=nid: continue
			var r := _from_node(sw.reverse,nid,j.toe)
			var n := _from_node(sw.normal,nid,j.toe)
			machine_side = signf((n.pos-r.pos).dot(n.right))
		if machine_side==0.0: machine_side = -1.0
		var first: Dictionary = junctions[sw.normal].filter(func(v): return v.node==nid)[0]
		var p := _from_node(sw.normal,nid,first.toe+1.2)
		# Centre the assembly on a crib, so the rods lie between two turnout bearers.
		var crib_s := roundf(p.s/SLEEPER_PITCH)*SLEEPER_PITCH
		var crib_pos := graph.position(sw.normal,crib_s)
		var crib_fwd := graph.tangent(sw.normal,crib_s,p.direction)
		var assembly := Node3D.new()
		assembly.name = "SwitchMechanism_"+nid
		assembly.transform = Transform3D(Basis.looking_at(crib_fwd,Vector3.UP),crib_pos)
		root.add_child(assembly)
		var kit := SurfaceTool.new()
		kit.begin(Mesh.PRIMITIVE_TRIANGLES)
		kit.set_smooth_group(-1)
		_point_machine(kit,machine_side)
		if worn: _fouling_mark(kit,nid,sw,assembly.transform)
		_finish(kit,assembly,materials.fittings,"PointMachine")
		_fade(assembly.get_child(-1),320.0,30.0)
		var rods := Node3D.new()
		rods.name = "StretcherRods"
		assembly.add_child(rods)
		var rod := MeshInstance3D.new()
		rod.name = "DriveAndDetectionRods"
		rod.mesh = rods_mesh(machine_side)
		rod.material_override = materials.hardware
		rods.add_child(rod)
		_fade(rod,160.0,20.0)
		point_rods[nid] = rods

## The rods of points whose machine stands on `side` (+1 or -1): one mesh for every such
## points, both made behind the loading screen (_materials). They were made afresh for each
## points, and each of their seven boxes was read back from the graphics card, every frame
## under way finished first: a fifth of a second of late frames as the builders reached a
## station throat (26 December 2026, docs/smooth-steps.md).
static var _rods := {}
static var _rods_lock := Mutex.new()
static func rods_mesh(side: float) -> ArrayMesh:
	var m := -1.0 if side<0.0 else 1.0
	_rods_lock.lock()
	if not _rods.has(m):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# Drive rod from the machine's gland to the stretcher bar across both tongues.
		_box(st,Vector3(2.32,.035,.045),Vector3(m*(1.47-1.16),.298,0))
		# Detection rods, one to each tongue, either side of the drive rod.
		_box(st,Vector3(.70,.024,.03),Vector3(m*(1.47-.35),.292,.11))
		_box(st,Vector3(2.28,.024,.03),Vector3(m*(1.47-1.14),.292,-.11))
		for x in [-.79,.79]: _box(st,Vector3(.06,.055,.075),Vector3(x,.312,0))
		for x in [.79,-.79]: _box(st,Vector3(.05,.045,.05),Vector3(m*x,.305,.11 if x>0 else -.11))
		st.generate_normals()
		st.generate_tangents()
		st.index()
		_rods[m] = st.commit()
	var made: ArrayMesh = _rods[m]
	_rods_lock.unlock()
	return made

## Indian Railways electric point machine on two extended turnout bearers, on the
## `side` (+1 right, -1 left) of the track: grey-green cast housing with its lid,
## motor end, drive gland towards the track, a steel mounting plate and the cable
## duct and earth strap going down into the ground. Slide chairs on the bearers.
func _point_machine(st: SurfaceTool, side: float) -> void:
	var concrete := Color("8a877f")
	var steel := Color("34373a")
	var body := Color("5f6b5a")
	var lid := Color("72806c")
	var copper := Color("6d4b2f")
	var half := SLEEPER_PITCH*.5
	for z in [-half,half]:
		# Bearer ends carried out under the machine, bedded deep in the shoulder.
		_part(st,Vector3(1.50,.45,.25),Vector3(side*2.08,.096,z),concrete)
		for x in [-.874,.874]: _part(st,Vector3(.34,.02,.22),Vector3(x,.331,z),Color("403a32"))
	_part(st,Vector3(1.22,.024,.80),Vector3(side*2.06,.333,0),steel)       # mounting plate
	_part(st,Vector3(.98,.235,.40),Vector3(side*2.08,.463,0),body)         # housing
	_part(st,Vector3(1.03,.045,.45),Vector3(side*2.08,.602,0),lid)         # lid
	_part(st,Vector3(.70,.022,.12),Vector3(side*2.10,.635,0),lid)          # lid stiffener
	_part(st,Vector3(.24,.19,.30),Vector3(side*2.66,.44,0),body.darkened(.12)) # motor end
	_part(st,Vector3(.03,.07,.05),Vector3(side*2.795,.47,.07),steel)        # padlock hasp
	_part(st,Vector3(.12,.11,.13),Vector3(side*1.54,.40,0),steel)          # drive gland
	for z in [-.11,.11]: _part(st,Vector3(.08,.06,.06),Vector3(side*1.56,.33,z),steel)
	# Cable duct out of the motor end and down into the ground.
	_part(st,Vector3(.14,.06,.06),Vector3(side*2.84,.44,-.08),steel)
	_part(st,Vector3(.06,.62,.06),Vector3(side*2.90,.16,-.08),steel)
	# Earth strap from the mounting plate into the ground.
	_part(st,Vector3(.035,.40,.008),Vector3(side*2.30,.15,.405),copper)

## Track centres at a turnout's fouling mark: a vehicle on one road clears one on the
## other beyond it (Indian Railways broad gauge, 4265 mm).
const FOULING_CENTRES := 4.265

## Where the two roads of switch `nid` are FOULING_CENTRES apart, in absolute track
## coordinates: {position, forward} midway between their centres, or {} when they never
## part that far within 160 m (a crossover into a road at 4.2 m, a diamond).
func fouling_point(nid: String, sw: Dictionary) -> Dictionary:
	var limit := minf(160.0,minf(graph.edges[sw.normal].length,graph.edges[sw.reverse].length))
	var d := 6.0
	while d<limit:
		var n := _from_node(sw.normal,nid,d)
		var r := _from_node(sw.reverse,nid,d)
		if absf((r.pos-n.pos).dot(n.right))>=FOULING_CENTRES:
			return {position=(n.pos+r.pos)*.5,forward=n.fwd}
		d += .5
	return {}

## The fouling mark (game/track_wear.gd's turnout dressing): a small white-painted
## concrete block with a black cap, bedded in the ballast midway between the roads,
## its top 100 mm under the rail top. Added to the point machine's own batch, so it
## costs no draw call; nothing in the simulation reads it.
func _fouling_mark(st: SurfaceTool, nid: String, sw: Dictionary, frame: Transform3D) -> void:
	var mark := fouling_point(nid,sw)
	if mark.is_empty(): return
	var at: Vector3 = frame.affine_inverse()*(mark.position as Vector3)
	_part(st,Vector3(.22,.30,.22),at+Vector3.UP*.24,Color("d9d6cb"))
	_part(st,Vector3(.23,.04,.23),at+Vector3.UP*.40,Color("1c1b19"))

## A box into a vertex-coloured batch (colours are sRGB, see materials.fittings).
func _part(st: SurfaceTool, size: Vector3, pos: Vector3, colour: Color) -> void:
	var arrays := preload("res://game/primitive_arrays.gd").box(size)
	var verts: PackedVector3Array = arrays.vertices
	var uvs: PackedVector2Array = arrays.uvs
	var indices: PackedInt32Array = arrays.indices
	for i in indices:
		st.set_color(colour)
		st.set_uv(uvs[i])
		st.add_vertex(verts[i]+pos)

static func _fade(node: GeometryInstance3D, distance: float, margin: float) -> void:
	node.visibility_range_end = distance
	node.visibility_range_end_margin = margin
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

## Whether blades were still on their way at the last update_points().
var points_moving := false
func update_points(immediate: bool = false) -> void:
	var now := Time.get_ticks_msec()
	var since := minf((now-_point_tick)*.001,.1) if points_moving else .016 # (at rest it is not asked in every frame)
	var blend := 1.0 if immediate else 1.0-exp(-12.0*since)
	_point_tick = now
	points_moving = false
	for nid in point_blades:
		var reverse: bool = graph.switches[nid].reversed
		for blade in point_blades[nid]:
			var open: bool = reverse if blade.normal else not reverse
			var target: Basis = blade.closed*Basis(Vector3.UP,blade.angle if open else 0.0)
			if blade.node.basis!=target:
				points_moving = true
				blade.node.basis = target if immediate or blade.node.basis.is_equal_approx(target) else blade.node.basis.slerp(target,blend)
		var target_x:=.12 if reverse else 0.0
		if absf(point_rods[nid].position.x-target_x)>1e-6: # (a place is held in single precision: .12 never was .12)
			points_moving = true
			point_rods[nid].position.x=target_x if immediate or is_equal_approx(point_rods[nid].position.x,target_x) else lerpf(point_rods[nid].position.x,target_x,blend)

func _finish(st: SurfaceTool, parent: Node3D, material: Material, label: String) -> void:
	st.generate_normals()
	st.generate_tangents()
	st.index()
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = st.commit()
	mi.material_override = material
	parent.add_child(mi)

static func _tone(i: int) -> float:
	return .84+.16*fposmod(i*0.618034,1)

## Sleepers, clips and fishplates lie a few centimetres proud of the ballast: the sun draws their shadows, a headlight
## does not (train_night_lights.gd; they were a third of what a train standing at a platform by night cost).
const UNDERFOOT := 1 << 11

func _instances(mesh: Mesh, transforms: Array, parent: Node3D, material: Material, label: String, distance: float, colors: Array = []) -> void:
	if transforms.is_empty(): return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i,transforms[i])
		var tone := _tone(i)
		# Worn sleepers carry (tone, use, seed, standing) (game/track_wear.gd).
		mm.set_instance_color(i,colors[i] if i<colors.size() else Color(tone,tone,tone))
	preload("res://game/draw_pace.gd").mesh(mm.mesh)
	var mi := MultiMeshInstance3D.new()
	mi.name = label
	mi.multimesh = mm
	mi.material_override = material
	mi.visibility_range_end = distance
	mi.visibility_range_end_margin = 18
	mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if label=="LooseGranite": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else: mi.layers = UNDERFOOT
	parent.add_child(mi)
	preload("res://game/track_detail.gd").attach(mi,label,distance,transforms,colors)

func _sleeper_mesh(flat_bearer: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1) # crisp cast faces with explicit narrow chamfers
	var rings := []
	for x in [-1.375,-1.29,-1.08,-.67,-.42,0,.42,.67,1.08,1.29,1.375]:
		var top := .321 if absf(x)>=.67 and absf(x)<=1.08 else (.289 if absf(x)<.67 else .297)
		if flat_bearer: top = .321
		var width := .12 if absf(x)<1.29 else .105
		rings.append([Vector3(x,.12,-.145),Vector3(x,top-.012,-width),Vector3(x,top,-width+.012),
			Vector3(x,top,width-.012),Vector3(x,top-.012,width),Vector3(x,.12,.145)])
	for i in rings.size()-1:
		for j in 5:
			var q := [rings[i][j],rings[i+1][j],rings[i][j+1],rings[i+1][j+1]]
			_quad(st,q,[Vector2(q[0].x,q[0].z),Vector2(q[1].x,q[1].z),Vector2(q[2].x,q[2].z),Vector2(q[3].x,q[3].z)])
	# Close the two end faces; their base is embedded in the ballast.
	for end in [0,rings.size()-1]:
		var ring: Array = rings[end]
		for j in range(1,ring.size()-1):
			for k in ([0,j,j+1] if end==0 else [0,j+1,j]):
				# End faces lie at one x: UV (x, z) collapsed to a line, giving
				# zero tangents and NaN normal-mapped shading that bloomed white
				# over neighbouring tracks at night (R63 playtest). Map across
				# the face instead.
				st.set_uv(Vector2(ring[k].z,ring[k].y))
				st.add_vertex(ring[k])
	st.generate_normals()
	st.generate_tangents()
	st.index()
	return st.commit()

## Reads the box back from the renderer: only for what is made behind the loading screen
## (_part, or primitive_arrays.gd, for the rest).
static func _box(st: SurfaceTool, size: Vector3, pos: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = size
	st.append_from(box,0,Transform3D(Basis.IDENTITY,pos))

func _fastening_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in [-1.0,1.0]:
		var x: float = side*RAIL_CENTRE
		_box(st,Vector3(.18,.007,.205),Vector3(x,.3245,0)) # resilient rail pad
		for outer in [-1.0,1.0]:
			_box(st,Vector3(.045,.052,.065),Vector3(x+outer*.11,.343,0)) # cast-in shoulder
			# Bent spring clip, with the toe seated against the foot of the rail.
			var points := [Vector3(x+outer*.055,.351,-.054),Vector3(x+outer*.12,.385,-.054),
				Vector3(x+outer*.15,.38,0),Vector3(x+outer*.12,.362,.054),Vector3(x+outer*.095,.35,.02)]
			for i in points.size()-1:
				var cyl := CylinderMesh.new()
				cyl.top_radius = .009
				cyl.bottom_radius = .009
				cyl.height = points[i].distance_to(points[i+1])
				cyl.radial_segments = 6
				cyl.rings = 0
				var axis: Vector3 = (points[i+1]-points[i]).normalized()
				var basis := Basis(Quaternion(Vector3.UP,axis))
				st.append_from(cyl,0,Transform3D(basis,(points[i]+points[i+1])*.5))
	return st.commit()

func _stone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := [Vector3(-.52,0,-.3),Vector3(.15,-.16,-.51),Vector3(.55,0,.02),Vector3(.18,.04,.51),Vector3(-.46,.05,.32)]
	for i in 5:
		for tip in [Vector3(.12,.44,.03),Vector3(-.1,-.33,-.02)]:
			var q := [tip,ring[i],ring[(i+1)%5]] if tip.y>0 else [tip,ring[(i+1)%5],ring[i]]
			for p in q: st.add_vertex(p)
	st.generate_normals()
	return st.commit()

func _fishplate_mesh(single: bool = false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in ([0.0] if single else [-1.0,1.0]):
		var x: float = side*RAIL_CENTRE
		for face in [-1.0,1.0]:
			_box(st,Vector3(.023,.070,.64),Vector3(x+face*.026,.403,0))
			for z in [-.245,-.145,-.055,.055,.145,.245]:
				var bolt := CylinderMesh.new()
				bolt.top_radius = .014
				bolt.bottom_radius = .014
				bolt.height = .012
				bolt.radial_segments = 6
				bolt.rings = 0
				st.append_from(bolt,0,Transform3D(Basis(Vector3.FORWARD,PI*.5),Vector3(x+face*.044,.403,z)))
	return st.commit()
