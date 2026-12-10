extends RefCounted
## Continuous deck, abutments and piers across mapped/inferred water crossings.
## Every parallel road shares the same deck; guard rails stay outside all tracks.
static func intervals(edge: Dictionary,start: float,end: float,spans: Array) -> Array:
	var result:=[]
	for span in spans:
		var lo: float=maxf(start,(span.start-edge.chainage_start)/(edge.chainage_end-edge.chainage_start)*edge.length)
		var hi: float=minf(end,(span.end-edge.chainage_start)/(edge.chainage_end-edge.chainage_start)*edge.length)
		if hi>lo:result.append({start=lo,end=hi,span=span})
	return result

static func draw(batch,graph: TrackGraph,geo,layout,eid: String,start: float,end: float,origin: Vector3) -> void:
	var edge: Dictionary=graph.edges[eid]
	for approach in approaches(edge,start,end,geo.bridges):
		var mid: float=(approach.x+approach.y)*.5
		var chain: float=lerpf(edge.chainage_start,edge.chainage_end,mid/edge.length)
		var section: Dictionary=layout.section(eid,chain,origin)
		if section.is_empty():continue
		var p:=graph.position_relative(eid,mid,origin)
		var a:=graph.position_relative(eid,approach.x,origin);var b:=graph.position_relative(eid,approach.y,origin)
		var left: float=(section.points[0]-p).dot(section.right)-4.2
		var right: float=(section.points[-1]-p).dot(section.right)+4.2
		var bottom: float=minf(geo.height_at(p.x+origin.x,p.z+origin.z)-1.0,p.y-3.0)
		var top: float=minf(a.y,b.y)-.18
		var centre: float=(left+right)*.5
		var ring:=PackedVector2Array()
		for q in [a+section.right*left,b+section.right*left,b+section.right*right,a+section.right*right]:ring.append(Vector2(q.x+origin.x,q.z+origin.z))
		if not preload("res://game/geographic_bridge_clearance.gd").clear(geo,ring,top,bottom):continue
		var Dress:=preload("res://game/crossing_dressing_bridges.gd")
		if Dress.enabled():
			# The abutment's river face, wing walls and weep holes, and the bridge board
			# beside the line for the trains coming on to the bridge from this bank.
			var face:=Dress.face(edge,approach,geo.bridges)
			if face.landward!=0:
				var at_face: Vector3=b if face.landward<0 else a
				var along:=(b-a);along.y=0;along=along.normalized()
				var kind:="bridge_masonry" if str(face.span.get("style",{}).get("tracks",{}).get("default",{}).get("pier",""))=="masonry" else "concrete"
				var steps: bool=Dress.WATERS.has(Dress.span_key(face.span)) and float(face.span.end)-float(face.span.start)>=Dress.STEPS_MIN
				Dress.abutment(batch,geo,at_face,along,section.right,left+.6,right-.6,top,bottom,face.landward,origin,kind,face.span.get("water_height"),steps)
				if float(face.span.end)-float(face.span.start)>=15.0:
					var board_at: Vector3=at_face-along*float(face.landward)*-7.0+section.right*(left+.3 if face.landward<0 else right-.3)
					board_at.y=at_face.y
					Dress.board(batch,geo,layout,board_at,along*-float(face.landward),section.right,face.span,origin)
		# A short, grounded landward abutment closes the terrain interpolation
		# wedge immediately beyond the deck. It never extends into the opening.
		a+=section.right*centre;b+=section.right*centre
		a.y=(top+bottom)*.5;b.y=a.y
		batch.beam("concrete",a,b,right-left,Color.WHITE,top-bottom)
	for interval in intervals(edge,start,end,geo.bridges):
		preload("res://game/geographic_bridge_deck.gd").draw(batch,graph,geo,layout,eid,interval,origin)
		_underpass(batch,graph,geo,layout,eid,interval,origin)

## Height-gauge portals on a road passing under this span (game/crossing_dressing_over.gd),
## drawn once: by the chunk holding the span's middle, for the group's first road.
static func _underpass(batch,graph: TrackGraph,geo,layout,eid: String,interval: Dictionary,origin: Vector3) -> void:
	var Over:=preload("res://game/crossing_dressing_over.gd")
	if not Over.enabled():return
	var edge: Dictionary=graph.edges[eid]
	var span: Dictionary=interval.span
	# Subways and road underbridges are short spans; a road along a river bank under a long
	# bridge has no gauge.
	if float(span.end)-float(span.start)>60.0:return
	var mid_chain: float=(float(span.start)+float(span.end))*.5
	var mid_s: float=(mid_chain-edge.chainage_start)/(edge.chainage_end-edge.chainage_start)*edge.length
	if mid_s<interval.start or mid_s>=interval.end:return
	var section: Dictionary=layout.section(eid,mid_chain,origin)
	if section.is_empty():return
	var ends: Vector2=preload("res://game/crossing_dressing_bridges.gd").ends(graph,eid,span)
	var a:=graph.position_relative(eid,clampf(ends.x,0,edge.length),origin);var b:=graph.position_relative(eid,clampf(ends.y,0,edge.length),origin)
	var p:=graph.position_relative(eid,mid_s,origin)
	var left: float=(section.points[0]-p).dot(section.right)-2.5
	var right: float=(section.points[-1]-p).dot(section.right)+2.5
	var ring:=PackedVector2Array()
	for q in [a+section.right*left,b+section.right*left,b+section.right*right,a+section.right*right]:ring.append(Vector2(q.x+origin.x,q.z+origin.z))
	var Styles:=preload("res://game/geographic_bridge_styles.gd")
	var spec: Dictionary=Styles.spec(span,eid,layout)
	var under: float=Styles.underside(spec) if not spec.is_empty() else preload("res://game/geographic_bridge_deck.gd").DEPTH
	Over.rub(batch,geo,layout,ring,p.y-under,origin,span.get("water_height"))

static func approaches(edge: Dictionary,start: float,end: float,spans: Array) -> Array:
	var result:=[]
	var scale: float=edge.length/(edge.chainage_end-edge.chainage_start)
	for span in spans:
		for side in [-1,1]:
			var boundary: float=((span.start if side<0 else span.end)-edge.chainage_start)*scale
			var lo: float=maxf(start,boundary-3 if side<0 else boundary)
			var hi: float=minf(end,boundary if side<0 else boundary+3)
			if hi<=lo:continue
			var pieces:=[Vector2(lo,hi)]
			# Very close bridge openings must not be blocked by a neighbouring
			# abutment. Clip against every true deck interval on this edge.
			for opening in intervals(edge,lo,hi,spans):
				var next:=[]
				for piece in pieces:
					if opening.end<=piece.x or opening.start>=piece.y:next.append(piece);continue
					if opening.start>piece.x:next.append(Vector2(piece.x,opening.start))
					if opening.end<piece.y:next.append(Vector2(opening.end,piece.y))
				pieces=next
			for piece in pieces:
				# Float32 edge coordinates can leave a sub-millimetre clipping
				# sliver at another span boundary. Never turn it into a wall.
				if piece.y-piece.x>.05:result.append(piece)
	return result
