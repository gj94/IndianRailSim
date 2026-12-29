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
	const Flyover:=preload("res://game/flyover_works.gd")
	Flyover.draw(batch,lerpf(edge.chainage_start,edge.chainage_end,start/edge.length),lerpf(edge.chainage_start,edge.chainage_end,end/edge.length),origin)
	if preload("res://game/rail_bridge_works.gd").on_bank(eid):return   # a depot's roads beside the line lie on the ground (geographic_data.gd nearest_rail)
	const Dress:=preload("res://game/crossing_dressing_bridges.gd")
	const Mass:=preload("res://game/rail_bridge_mass.gd")
	const Styles:=preload("res://game/geographic_bridge_styles.gd")
	const Works:=preload("res://game/rail_bridge_works.gd")
	const Ends:=preload("res://game/bridge_end_banks.gd")
	for approach in approaches(edge,start,end,geo.bridges):
		var mid: float=(approach.x+approach.y)*.5
		var chain: float=lerpf(edge.chainage_start,edge.chainage_end,mid/edge.length)
		var section: Dictionary=layout.section(eid,chain,origin)
		if section.is_empty():continue
		var p:=graph.position_relative(eid,mid,origin)
		var a:=graph.position_relative(eid,approach.x,origin);var b:=graph.position_relative(eid,approach.y,origin)
		var left: float=(section.points[0]-p).dot(section.right)-4.2
		var right: float=(section.points[-1]-p).dot(section.right)+4.2
		var top: float=minf(a.y,b.y)-.18
		var face:=Dress.face(edge,approach,geo.bridges)
		var at_face: Vector3=b if face.landward<0 else a
		var along:=(b-a);along.y=0;along=along.normalized()
		var out:=-along*float(face.landward)     # into the opening
		# As thick as the road through the opening leaves room (rail_bridge_works.gd).
		var row: Dictionary=Works.row(face.span)
		var thick: float=approach.y-approach.x
		if face.landward!=0:thick=minf(thick,float(row.get("wall",[3.0,3.0])[0 if face.landward<0 else 1]))
		var front:=at_face+out*2.5
		var bottom: float=minf(minf(geo.ground_at(front.x+origin.x,front.z+origin.z)-origin.y,geo.height_at(p.x+origin.x,p.z+origin.z)-origin.y)-1.0,p.y-3.0)
		var ring:=PackedVector2Array()
		if row.is_empty():
			for q in [a+section.right*left,b+section.right*left,b+section.right*right,a+section.right*right]:ring.append(Vector2(q.x+origin.x,q.z+origin.z))
			if not preload("res://game/geographic_bridge_clearance.gd").clear(geo,ring,top,bottom):continue
		var spec: Dictionary=Styles.spec(face.span,eid,layout) if face.landward!=0 else {}
		var colour:=Styles.stone(spec)
		var foot: float=geo.ground_at(front.x+origin.x,front.z+origin.z)-origin.y
		var water=Works.water(face.span)
		if Works.afloat(eid)!=null:water=Works.afloat(eid);foot=minf(foot,float(water)-2.0-origin.y);bottom=minf(bottom,foot)
		var wet: bool=water!=null and float(water)-origin.y>foot
		if wet:foot=float(water)-origin.y
		# The wall that holds the bank and the ballast behind the deck's end. It never reaches into the opening.
		var body: Vector3=Vector3(at_face.x,(top+bottom)*.5,at_face.z)-out*thick*.5+section.right*(left+right)*.5
		if face.landward==0:body=Vector3(p.x,(top+bottom)*.5,p.z)+section.right*(left+right)*.5
		Mass.block(batch,body,Vector3(right-left,top-bottom,thick),Basis(section.right,Vector3.UP,(section.right as Vector3).cross(Vector3.UP).normalized()),colour,foot,wet,false)
		if face.landward!=0 and Dress.enabled():
			# The coping and wing walls, and the bridge board
			# beside the line for the trains coming on to the bridge from this bank.
			var bank: Dictionary=Ends.at(Vector2(at_face.x+origin.x,at_face.z+origin.z),chain)
			if not bank.is_empty():Ends.draw(batch,bank,origin,colour)
			var steps: bool=Dress.WATERS.has(Dress.span_key(face.span)) and float(face.span.end)-float(face.span.start)>=Dress.STEPS_MIN
			if Flyover.at(chain).is_empty():Dress.abutment(batch,geo,at_face,along,section.right,left+.6,right-.6,top,bottom,face.landward,origin,colour,water,steps,Ends.walled(bank,section.right),not row.has("box") and (row.is_empty() or row.has("stream")))
			if float(face.span.end)-float(face.span.start)>=15.0:
				var board_at: Vector3=at_face-along*float(face.landward)*-7.0+section.right*(left+.3 if face.landward<0 else right-.3)
				board_at.y=at_face.y
				Dress.board(batch,geo,layout,board_at,along*-float(face.landward),section.right,face.span,origin)
	for interval in intervals(edge,start,end,geo.bridges):
		Styles.draw(batch,graph,geo,layout,eid,interval,origin)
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
	if float(span.end)-float(span.start)>60.0:
		_low_roads(batch,graph,geo,layout,eid,interval,origin)
		return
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
	var under: float=Styles.underside(Styles.fitted(spec,graph,geo,eid,interval))
	Over.rub(batch,geo,layout,ring,p.y-under,origin,preload("res://game/rail_bridge_works.gd").water(span))

## The roads that pass under a long bridge just over the water beside it (Earthworks.underpass_roads `low`): the bar at their
## clear height, and a low wall to the water.
static func _low_roads(batch,graph: TrackGraph,geo,layout,eid: String,interval: Dictionary,origin: Vector3) -> void:
	var Over:=preload("res://game/crossing_dressing_over.gd")
	var Styles:=preload("res://game/geographic_bridge_styles.gd")
	var edge: Dictionary=graph.edges[eid]
	var tiles:={};var ways:={}
	for i in 9:
		var p:=graph.position(eid,lerpf(interval.start,interval.end,i/8.0))
		tiles[Vector2i(floori(p.x/512),floori(p.z/512))]=true
	for key: Vector2i in tiles:
		for road in preload("res://game/geographic_earthworks.gd").underpass_roads(geo,key):
			if not road.low or ways.has(road.way):continue
			var s: float=(road.s-edge.chainage_start)/(edge.chainage_end-edge.chainage_start)*edge.length
			if s<interval.start or s>=interval.end:continue
			ways[road.way]=true
			var section: Dictionary=layout.section(eid,road.s,origin)
			if section.is_empty():continue
			var p:=graph.position_relative(eid,s,origin)
			var a:=graph.position_relative(eid,maxf(0,s-8),origin);var b:=graph.position_relative(eid,minf(edge.length,s+8),origin)
			var left: float=(section.points[0]-p).dot(section.right)-2.5
			var right: float=(section.points[-1]-p).dot(section.right)+2.5
			var ring:=PackedVector2Array()
			for q in [a+section.right*left,b+section.right*left,b+section.right*right,a+section.right*right]:ring.append(Vector2(q.x+origin.x,q.z+origin.z))
			var under: float=Styles.underside(Styles.fitted(Styles.spec(interval.span,eid,layout),graph,geo,eid,interval))
			Over.rub(batch,geo,layout,ring,p.y-under,origin,null,road.way)
			Over.shore_wall(batch,geo,road.way,road.crossing,origin)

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
