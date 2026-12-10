extends RefCounted
## Bridge dressing (crossings agent, 10 Dec 2026, docs/crossings-and-bridges.md): what the
## user's video shows on Kerala's railway bridges and the researched types
## (geographic_bridge_styles.gd) lacked.
## - painted tubular railings in the three liveries of the footage: white (Ashtamudi Lake,
##   frame 13), green posts with a yellow top rail (frame 53), all yellow (frame 55), with
##   black-and-yellow chevron end posts (frame 53) and trolley refuges: the walkway and its
##   railing step out over every second pier, alternately each side (frame 13);
## - guard rails inside the running rails along the bridge, splayed together beyond each end;
## - the bridge board at each end (frame 14): number, and the water's name in Malayalam
##   and English where it is known, on a black-and-white striped pair of posts;
## - abutments with a coping, splayed wing walls, weep holes and the stains under them;
## - piers stained dark at the water's level; a pair of cable pipes along one side.
## Deterministic (bridge chainage and OSM source); render only.
## TRAIN_GAME_NO_CROSSING_DRESSING=1 turns it off (as game/crossing_dressing.gd).
const Deck := preload("res://game/geographic_bridge_deck.gd")
const Dressing := preload("res://game/crossing_dressing.gd")

## Guard rails: centre 0.55 m from the track centre (gauge face 250 mm inside the running
## rail's), head 25 mm under the running rail top (graph height + 0.5), splayed to meet
## SPLAY metres beyond each end of the bridge.
const GUARD_OFFSET := .55
const GUARD_TOP := .47
const SPLAY := 7.0
const REFUGE_OUT := 1.0      # how far a refuge steps the walkway out
const REFUGE_HALF := 1.25    # half its length along the bridge

## The water bodies of the researched bridges (bridge_types.json sources).
const WATERS := {
	"96075200":["വേമ്പനാട് കായൽ","VEMBANAD KAYAL"],
	"45099757":["കടലുണ്ടിപ്പുഴ","KADALUNDI RIVER"],
	"377611176":["കടലുണ്ടിപ്പുഴ","KADALUNDI RIVER"],
	"45099762":["ഭാരതപ്പുഴ","BHARATHAPUZHA"],
	"101821165":["ഭാരതപ്പുഴ","BHARATHAPUZHA"],
	"381188570":["പെരിയാർ","PERIYAR"],
	"584946121":["ചാലിയാർ","CHALIYAR"],
	"378516711":["കാപ്പിൽ കായൽ","KAPPIL KAYAL"],
	"101048983":["പരവൂർ കായൽ","PARAVUR KAYAL"],
	"243544524":["അഷ്ടമുടി കായൽ","ASHTAMUDI LAKE"],
	"786938816":["മൂവാറ്റുപുഴയാർ","MUVATTUPUZHA RIVER"],
	"961831849":["വാളയാർ പുഴ","WALAYAR RIVER"],
}
## Boards painted cream rather than yellow (frame 14, the Ashtamudi Lake board).
const CREAM_BOARDS := ["243544524"]
## Bridges with steps down the bank beside an abutment (frame 14): the long named ones.
const STEPS_MIN := 100.0
## Railing liveries by bridge (source); others by a roll on the bridge's chainage.
const LIVERIES := {"243544524":"white","96075200":"yellow","602468917":"green","96075219":"green","1093471957":"green"}

static func enabled() -> bool:
	return Dressing.enabled()

## The materials this module draws in, merged into the railway's (game/geographic_world.gd).
static func materials() -> Dictionary:
	var paint:=StandardMaterial3D.new()
	paint.albedo_color=Color.WHITE;paint.vertex_color_use_as_albedo=true;paint.vertex_color_is_srgb=true
	paint.roughness=.5;paint.metallic=.25
	var grime:=StandardMaterial3D.new()
	grime.albedo_texture=load("res://assets/polyhaven/brushed_concrete/brushed_concrete_diff_2k.jpg")
	grime.albedo_color=Color(.70,.70,.62);grime.vertex_color_use_as_albedo=true;grime.vertex_color_is_srgb=true
	grime.roughness=.9;grime.uv1_triplanar=true;grime.uv1_world_triplanar=true;grime.uv1_scale=Vector3.ONE/2.0
	# The OHE protection screens' steel mesh on road overbridges (crossing_dressing_over.gd).
	var mesh:=StandardMaterial3D.new()
	mesh.albedo_color=Color(.14,.16,.15,.62);mesh.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.cull_mode=BaseMaterial3D.CULL_DISABLED;mesh.roughness=.6;mesh.metallic=.3
	return {span_paint=paint,span_grime=grime,span_mesh=mesh}

static func span_key(span: Dictionary) -> String:
	return str(span.get("style",{}).get("source","%d" % roundi(float(span.start))))

## "white", "green" (green posts, yellow top rail) or "yellow".
static func livery(span: Dictionary) -> String:
	var key:=span_key(span)
	if LIVERIES.has(key):return LIVERIES[key]
	var r:=Dressing.roll("%d" % roundi(float(span.start)),71)
	return "white" if r<.4 else ("green" if r<.7 else "yellow")

static func colours(name: String) -> Dictionary:
	match name:
		"green":return {post=Color(.20,.42,.17),top=Color(.93,.74,.08),mid=Color(.20,.42,.17)}
		"yellow":return {post=Color(.93,.74,.08),top=Color(.93,.74,.08),mid=Color(.93,.74,.08)}
	return {post=Color(.76,.77,.74),top=Color(.78,.79,.76),mid=Color(.76,.77,.74)}

## Point on the road at s, offset sideways and vertically (local coordinates).
static func at(graph: TrackGraph, eid: String, s: float, origin: Vector3, lateral: float, up: float) -> Vector3:
	return graph.position_relative(eid, s, origin) + Deck.side(graph, eid, s) * lateral + Vector3.UP * up

## The span's ends on this road (edge s), INF where the edge does not reach them.
static func ends(graph: TrackGraph, eid: String, span: Dictionary) -> Vector2:
	var e: Dictionary=graph.edges[eid]
	var scale: float=e.length/(e.chainage_end-e.chainage_start)
	var a: float=(float(span.start)-e.chainage_start)*scale
	var b: float=(float(span.end)-e.chainage_start)*scale
	return Vector2(minf(a,b),maxf(a,b))

## Railings on both sides at `half` from the centre, `base` over the track point, with
## refuges over every second joint (alternate sides) and chevron end posts at the bridge's
## real ends. `floor_kind`: the walkway's material for the refuge floors.
static func railings(batch, graph: TrackGraph, layout, eid: String, interval: Dictionary, origin: Vector3, half: float, base: float, joints: Array, floor_kind: String, step: float = 24.4) -> void:
	var span: Dictionary=interval.span
	var paint:=colours(livery(span))
	var real:=ends(graph,eid,span)
	var e: Dictionary=graph.edges[eid]
	var grid0: float=(float(span.start)-e.chainage_start)*e.length/(e.chainage_end-e.chainage_start)   # the piers' grid starts here
	for sign_value: float in [-1.0,1.0]:
		# Points of the railing's line: (s, lateral) pairs.
		var refuges:=[]
		for j: float in joints:
			# A refuge over every pier, on alternate sides (the joint's number on the bridge's
			# own grid, so every chunk agrees), each side's every second pier.
			var number:=roundi(absf(j-grid0)/maxf(1.0,step))
			if number%2!=(0 if sign_value<0 else 1):continue
			if j-REFUGE_HALF>interval.start+1.0 and j+REFUGE_HALF<interval.end-1.0:refuges.append(j)
		var line:=[]
		var count:=maxi(1,ceili((interval.end-interval.start)/6.0))
		for i in count+1:line.append(Vector2(lerpf(interval.start,interval.end,float(i)/count),half))
		for j: float in refuges:
			var ok:=true
			for t in [-REFUGE_HALF,0.0,REFUGE_HALF]:
				if not layout.clearance.clear_point(at(graph,eid,j+t,origin,(half+REFUGE_OUT)*sign_value,base)+origin,3.0):ok=false
			if not ok:continue
			var kept:=line.filter(func(q):return q.x<j-REFUGE_HALF-.3 or q.x>j+REFUGE_HALF+.3)
			kept.append_array([Vector2(j-REFUGE_HALF,half),Vector2(j-REFUGE_HALF+.01,half+REFUGE_OUT),Vector2(j+REFUGE_HALF-.01,half+REFUGE_OUT),Vector2(j+REFUGE_HALF,half)])
			kept.sort_custom(func(p,q):return p.x<q.x)
			line=kept
			# The refuge's floor on its brackets.
			var f0:=at(graph,eid,j,origin,(half+REFUGE_OUT*.5)*sign_value,base-.04)
			var basis:=Basis.looking_at((at(graph,eid,j+1.0,origin,0,0)-at(graph,eid,j-1.0,origin,0,0)).normalized(),Vector3.UP)
			batch.box(floor_kind,f0,Vector3(REFUGE_OUT+.2,.07,REFUGE_HALF*2.0),Color.WHITE,basis)
			for t in [-REFUGE_HALF+.2,REFUGE_HALF-.2]:
				batch.beam("bridge_steel_dark",at(graph,eid,j+t,origin,(half-.6)*sign_value,base-.7),at(graph,eid,j+t,origin,(half+REFUGE_OUT)*sign_value,base-.08),.09)
		for i in range(1,line.size()):
			var qa: Vector2=line[i-1];var qb: Vector2=line[i]
			var a:=at(graph,eid,qa.x,origin,qa.y*sign_value,base);var b:=at(graph,eid,qb.x,origin,qb.y*sign_value,base)
			if a.distance_to(b)<.05:continue
			if not Deck.railing_clear(layout,a,b,origin):continue
			batch.beam("span_paint",a+Vector3.UP*1.05,b+Vector3.UP*1.05,.06,paint.top)
			batch.beam("span_paint",a+Vector3.UP*.55,b+Vector3.UP*.55,.045,paint.mid)
			var posts:=maxi(1,ceili(a.distance_to(b)/2.0))
			for k in posts+1:
				if k==posts and i<line.size()-1:continue
				var post:=a.lerp(b,float(k)/posts)
				batch.beam("span_paint",post,post+Vector3.UP*1.05,.055,paint.post)
		# Chevron end posts at the bridge's own ends (frame 53): a short block, black and yellow.
		for end_s in [real.x,real.y]:
			if end_s<interval.start-.01 or end_s>interval.end+.01:continue
			var p:=at(graph,eid,end_s,origin,(half+.05)*sign_value,base)
			if not layout.clearance.clear_point(p+origin,3.0):continue
			var basis:=Basis.looking_at((at(graph,eid,end_s+1.0,origin,0,0)-at(graph,eid,end_s-1.0,origin,0,0)).normalized(),Vector3.UP)
			for k in 4:
				var colour:=Color(.93,.74,.08) if k%2==0 else Color(.05,.05,.05)
				batch.box("span_paint",p+Vector3.UP*(.15+k*.25),Vector3(.32,.25,.5),colour,basis)

## Guard rails inside both running rails along the deck interval, splayed together beyond
## each real end of the bridge (drawn by the interval that holds that end).
static func guard_rails(batch, graph: TrackGraph, eid: String, interval: Dictionary, origin: Vector3) -> void:
	var real:=ends(graph,eid,interval.span)
	var length: float=graph.edges[eid].length
	var pieces:=[[interval.start,interval.end,GUARD_OFFSET,GUARD_OFFSET]]
	if absf(interval.start-real.x)<.01 and real.x-SPLAY>0.0:pieces.append([real.x-SPLAY,real.x,.04,GUARD_OFFSET])
	if absf(interval.end-real.y)<.01 and real.y+SPLAY<length:pieces.append([real.y,real.y+SPLAY,GUARD_OFFSET,.04])
	for piece in pieces:
		var count:=maxi(1,ceili((float(piece[1])-float(piece[0]))/4.0))
		for i in count:
			var sa:=lerpf(piece[0],piece[1],float(i)/count);var sb:=lerpf(piece[0],piece[1],float(i+1)/count)
			var la:=lerpf(piece[2],piece[3],float(i)/count);var lb:=lerpf(piece[2],piece[3],float(i+1)/count)
			for sign_value in [-1.0,1.0]:
				var a:=at(graph,eid,sa,origin,la*sign_value,GUARD_TOP-.065);var b:=at(graph,eid,sb,origin,lb*sign_value,GUARD_TOP-.065)
				batch.beam("metal",a,b,.07,Color.WHITE,.13)

## A pair of cable pipes on brackets under one side's walkway (the line's S&T cables).
static func cable_pipes(batch, graph: TrackGraph, layout, eid: String, interval: Dictionary, origin: Vector3, half: float, base: float) -> void:
	var sign_value:=1.0 if Dressing.roll(span_key(interval.span),83)<.5 else -1.0
	var count:=maxi(1,ceili((interval.end-interval.start)/6.0))
	for i in count:
		var sa:=lerpf(interval.start,interval.end,float(i)/count);var sb:=lerpf(interval.start,interval.end,float(i+1)/count)
		# Not where another line's bridge stands close alongside.
		if not layout.clearance.clear_point(at(graph,eid,sa,origin,half*sign_value,0)+origin,2.6) or not layout.clearance.clear_point(at(graph,eid,sb,origin,half*sign_value,0)+origin,2.6):continue
		for k in 2:
			var lat:=(half-.25-k*.18)*sign_value
			batch.beam("span_paint",at(graph,eid,sa,origin,lat,base-.32),at(graph,eid,sb,origin,lat,base-.32),.1,Color(.55,.56,.55))
		var bracket:=at(graph,eid,sa,origin,(half-.33)*sign_value,base-.25)
		batch.box("bridge_steel_dark",bracket,Vector3(.5,.04,.06),Color.WHITE,Basis.looking_at(Deck.side(graph,eid,sa),Vector3.UP))

## A dark band round a pier shaft at the water's level: `size` across x along (z) in `basis`.
static func stain(batch, centre: Vector3, size: Vector2, basis: Basis, water: float, round_shaft: bool=false) -> void:
	var y:=water+.25
	var box:=Vector3(size.x+.05,1.1,size.y+.05)
	batch.box("span_grime",Vector3(centre.x,y,centre.z),box,Color(.6,.6,.6),basis)
	if round_shaft:batch.box("span_grime",Vector3(centre.x,y,centre.z),box,Color(.6,.6,.6),basis*Basis(Vector3.UP,PI*.25))
	# A paler tide band above it.
	batch.box("span_grime",Vector3(centre.x,y+.75,centre.z),Vector3(size.x+.03,.4,size.y+.03),Color(.98,.95,.88),basis)

## The bridge board at one end (frame 14): a yellow board with black lettering on a pair of
## black-and-white striped posts, landward of the abutment beside the outermost track,
## facing the trains coming on to the bridge. Its words go to the batch's "labels" meta, which
## attach_labels() adds to the chunk (game/geographic_railway_chunk.gd).
static func board(batch, geo, layout, p: Vector3, forward: Vector3, outward: Vector3, span: Dictionary, origin: Vector3) -> void:
	var foot: float=minf(p.y-.3,float(geo.height_at(p.x+origin.x,p.z+origin.z)))
	if not layout.clearance.clear_point(p+origin,3.0):return
	var face:=Basis.looking_at(forward,Vector3.UP)    # +Z towards the oncoming driver
	var across:=face.x
	for x: float in [-.95,.95]:
		if not layout.clearance.clear_point(p+across*x+origin,2.6):return
	for x: float in [-.75,.75]:
		var post:=p+across*x
		var y:=foot
		var k:=0
		while y<p.y+2.2:
			batch.box("span_paint",Vector3(post.x,y+.2,post.z),Vector3(.08,.4,.08),Color(.92,.92,.9) if k%2==0 else Color(.04,.04,.04),face)
			y+=.4;k+=1
	var top:=p.y+2.75
	var key:=span_key(span)
	var water: Array=WATERS.get(key,[])
	var height:=.95 if not water.is_empty() else .5
	var centre:=Vector3(p.x,top-height*.5,p.z)-forward*.06
	batch.box("span_paint",centre,Vector3(1.9,height+.08,.04),Color(.04,.04,.04),face)
	# Yellow, as the bridge plates; the Ashtamudi Lake board in the footage is cream (frame 14).
	var plate:=Color(.92,.89,.78) if key in CREAM_BOARDS else Color(.95,.78,.12)
	batch.box("span_paint",centre+face.z*.022,Vector3(1.82,height,.01),plate,face)
	var number:=100+absi(roundi(float(span.start)/97.0))%900
	var lines:=[["BR. No. %d" % number,-height*.5+.17,44]]
	if not water.is_empty():
		lines.append([water[0],.25,46]);lines.append([water[1],.01,40])
	var labels: Array=batch.get_meta("labels",[])
	for line in lines:
		labels.append({text=line[0],position=centre+face.z*.035+Vector3(0,float(line[1]),0),basis=face,size=line[2]})
	batch.set_meta("labels",labels)

## Adds the boards' words (board()) under the chunk's root: one Label3D each, short range.
static func attach_labels(batch, root: Node3D) -> void:
	if not batch.has_meta("labels"):return
	var font=preload("res://game/geographic_railway_chunk.gd").label_font()
	for row: Dictionary in batch.get_meta("labels"):
		var label:=Label3D.new()
		label.font=font;label.text=row.text;label.font_size=row.size;label.pixel_size=float(row.get("pixel",.0036))
		label.modulate=Color("111111");label.outline_size=0;label.shaded=true;label.double_sided=false
		label.position=row.position;label.basis=row.basis
		label.visibility_range_end=160
		root.add_child(label)
	batch.remove_meta("labels")

## Which bridge end an approach piece (geographic_bridges.gd approaches(), edge s) closes:
## {landward: -1 (the bank at lower s, the face at piece.y), +1 (face at piece.x) or 0, span}.
static func face(edge: Dictionary, piece: Vector2, spans: Array) -> Dictionary:
	var scale: float=edge.length/(edge.chainage_end-edge.chainage_start)
	for span: Dictionary in spans:
		var sa: float=(float(span.start)-edge.chainage_start)*scale
		var sb: float=(float(span.end)-edge.chainage_start)*scale
		if absf(piece.y-minf(sa,sb))<.05:return {landward=-1,span=span}
		if absf(piece.x-maxf(sa,sb))<.05:return {landward=1,span=span}
	return {landward=0,span={}}

## An abutment's river face at s_face (edge s) across [left, right] of the section frame
## (p, right) from `bottom` to `top`: coping, wing walls splayed back into the bank, weep
## holes with stains under them. `landward`: -1 when the bank lies at lower s.
static func abutment(batch, geo, p: Vector3, along: Vector3, right: Vector3, left_x: float, right_x: float, top: float, bottom: float, landward: float, origin: Vector3, kind: String, water = null, steps: bool = false) -> void:
	var face_out:=-along*landward     # towards the water
	# Coping along the top of the face.
	var mid:=p+right*(left_x+right_x)*.5
	var basis:=Basis(right,Vector3.UP,along)
	batch.box("concrete",Vector3(mid.x,top-.15,mid.z)+face_out*.1,Vector3(right_x-left_x+.3,.3,.5),Color.WHITE,basis)
	# Wing walls: from each corner of the face, back into the bank and outwards, the top
	# falling to 1.2 m over the ground at the far end.
	for end in [[left_x,-1.0],[right_x,1.0]]:
		var corner:=p+right*float(end[0])
		var far:=corner-face_out*4.5+right*float(end[1])*3.2
		var far_ground: float=geo.height_at(far.x+origin.x,far.z+origin.z)
		var far_top:=maxf(far_ground+1.2,bottom+1.0)
		if far_top>top:far_top=top
		var dir:=(far-corner);dir.y=0
		var n:=dir.normalized().cross(Vector3.UP)
		var pieces:=4
		for i in pieces:
			var t0:=float(i)/pieces;var t1:=float(i+1)/pieces
			var a:=corner.lerp(far,t0);var b:=corner.lerp(far,t1)
			var h0:=lerpf(top,far_top,t0);var h1:=lerpf(top,far_top,t1)
			var hb:=(h0+h1)*.5
			batch.beam(kind,Vector3(a.x,0,a.z)+Vector3.UP*((hb+bottom)*.5),Vector3(b.x,0,b.z)+Vector3.UP*((hb+bottom)*.5),.55,Color.WHITE,hb-bottom)
			batch.beam("concrete",Vector3(a.x,hb+.1,a.z),Vector3(b.x,hb+.1,b.z),.65,Color.WHITE,.2)
		var _unused:=n
	# Bank protection: rough stone pitching heaped at the face's foot and along the wings,
	# down into the water where there is water.
	var seed:=int(absf(p.x)*7.0+absf(p.z)*3.0)
	var k0:=0
	var x0:=left_x-1.5
	while x0<right_x+1.5:
		for row in 3:
			k0+=1
			var r1:=Dressing.roll("%d" % k0,seed);var r2:=Dressing.roll("%d" % k0,seed+1);var r3:=Dressing.roll("%d" % k0,seed+2)
			var q:=p+right*(x0+r1*.6)+face_out*(.5+row*.85+r2*.4)
			var g: float=geo.height_at(q.x+origin.x,q.z+origin.z)
			if water!=null:g=maxf(g,float(water)-.35)
			if g>top-.5:continue
			var size:=Vector3(.55+.4*r3,.35+.25*r1,.5+.35*r2)
			batch.box("bridge_masonry",Vector3(q.x,g+size.y*.3,q.z),size,Color.WHITE,Basis(Vector3.UP,r3*TAU)*Basis(Vector3.RIGHT,(r1-.5)*.4))
		x0+=.9
	if steps:_steps(batch,geo,p+right*(right_x+3.4),along,right,top,face_out,origin)
	# Weep holes in a row a metre over the ground or water, a stain run down from each.
	var ground: float=geo.height_at(mid.x+origin.x,mid.z+origin.z)
	var row_y:=maxf(ground,bottom)+1.0
	if row_y>top-.8:return
	var x:=left_x+.7
	var k:=0
	while x<right_x-.6:
		var q:=p+right*x+face_out*.02
		batch.box("bridge_steel_dark",Vector3(q.x,row_y,q.z),Vector3(.11,.11,.04),Color.WHITE,basis)
		var run:=.6+.6*Dressing.roll("%d" % k,int(absf(p.x)+absf(p.z)))
		batch.box("span_grime",Vector3(q.x,row_y-run*.5-.05,q.z),Vector3(.16,run,.02),Color(.55,.55,.55),basis)
		x+=1.5;k+=1

## Concrete steps down the bank beside the abutment (frame 14), from the cess at the top
## of the wing wall to the ground, running back from the face.
static func _steps(batch, geo, start: Vector3, along: Vector3, right: Vector3, top: float, face_out: Vector3, origin: Vector3) -> void:
	var basis:=Basis(right,Vector3.UP,along)
	var q:=start+right*.4
	var y:=top-.1
	for i in 24:
		q-=face_out*.32
		var g: float=geo.height_at(q.x+origin.x,q.z+origin.z)
		if y<=g+.1:break
		y-=.18
		batch.box("concrete",Vector3(q.x,(y+maxf(g-.3,y-1.5))*.5,q.z),Vector3(1.2,y-maxf(g-.3,y-1.5),.34),Color(.92,.9,.86),basis)
		# A low side wall on the open side.
		batch.box("concrete",Vector3(q.x,y+.25,q.z)+right*.65,Vector3(.15,.5,.34),Color(.85,.84,.8),basis)

## Inspection ladders on the plate girders' outer faces by each pier (frame 13), on
## alternate sides, from the top flange to the bottom one.
static func ladders(batch, graph: TrackGraph, eid: String, interval: Dictionary, origin: Vector3, joints: Array, top: float, depth: float, kind: String) -> void:
	for j: float in joints:
		var number:=roundi(j*7.0)
		var sign_value:=1.0 if number%2==0 else -1.0
		var sj:=j+1.4
		if sj>interval.end-.5:continue
		var lateral:=1.34*sign_value
		for k in [-.2,.2]:
			batch.beam(kind,at(graph,eid,sj+k,origin,lateral,top-.05),at(graph,eid,sj+k,origin,lateral,top-depth+.1),.04)
		var y:=top-.3
		while y>top-depth+.15:
			batch.beam(kind,at(graph,eid,sj-.2,origin,lateral,y),at(graph,eid,sj+.2,origin,lateral,y),.025)
			y-=.3
