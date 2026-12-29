extends RefCounted
## Immutable presentation index of the actual running roads. Water carving must
## respect these formations, including terminal/depot extensions, while genuine
## bridge openings remain open. No simulation geometry is modified.
const CELL:=64.0
const SHOULDER:=7.0
const BATTER_END:=27.0
var bins:={}
var roads: Array=[] # every segment of `bins`, once
var fine_cells:={}
var earth_cells:={} # subset of fine_cells holding cut faces or embankment slopes
var earthworks_ms:=0.0
const Earthworks:=preload("res://game/geographic_earthworks.gd")
const Native:=preload("res://sim/native_core.gd")
const GeoData:=preload("res://game/geographic_data.gd")

func build(world,geo) -> void:
	var ends:=[]   # every bridge's two ends, in chainage order
	for span in geo.bridges:ends.append(float(span.start));ends.append(float(span.end))
	ends.sort()
	for eid: String in world.graph.edges:
		var edge: Dictionary=world.graph.edges[eid]
		var count:=maxi(1,ceili(edge.length/25.0))
		for i in count:
			var a: Vector3=world.graph.position(eid,edge.length*i/float(count))
			var b: Vector3=world.graph.position(eid,edge.length*(i+1)/float(count))
			var segment:={a=a,b=b,start=lerpf(edge.chainage_start,edge.chainage_end,i/float(count)),end=lerpf(edge.chainage_start,edge.chainage_end,(i+1)/float(count))}
			roads.append(segment)
			if Native.scenery():continue
			var bounds:=Rect2(Vector2(a.x,a.z),Vector2.ZERO).expand(Vector2(b.x,b.z)).grow(BATTER_END)
			for x in range(floori(bounds.position.x/CELL),floori(bounds.end.x/CELL)+1):
				for z in range(floori(bounds.position.y/CELL),floori(bounds.end.y/CELL)+1):
					var key:=Vector2i(x,z)
					if not bins.has(key):bins[key]=[]
					bins[key].append(segment)
		for at in range(ends.bsearch(edge.chainage_start),ends.size()):
			var chain: float=ends[at]
			if chain>edge.chainage_end:break
			var distance: float=(chain-edge.chainage_start)/(edge.chainage_end-edge.chainage_start)*edge.length
			_refine(world.graph.position(eid,distance))
	_hand_over()
	var began:=Time.get_ticks_usec()
	_earthworks(world,geo)
	for cell: Vector2i in preload("res://game/flyover_works.gd").cells():fine_cells[cell]=true;earth_cells[cell]=true
	for cell: Vector2i in preload("res://game/bridge_end_banks.gd").cells():fine_cells[cell]=true;earth_cells[cell]=true
	for cell: Vector2i in preload("res://game/subway_works.gd").cells():fine_cells[cell]=true;earth_cells[cell]=true
	earthworks_ms=(Time.get_ticks_usec()-began)*.001

## Mark 8 m terrain cells along cuttings and embankments for 2 m geometry, so
## steep laterite faces and 1:2 banks are not smeared over the coarse grid.
## Every edge stands alone and the marks are sets, so the edges are shared among a few
## threads, each with its own route data (the elevation cache is per copy). On one thread
## it was most of the start-up lane: 7.3 s with every line built.
const HANDS:=5
func _earthworks(world,geo) -> void:
	if geo.get("formation_bins")==null:return
	var ids:=[];var metres:=0.0
	for eid: String in world.graph.edges:
		if "_DEPOT_" in eid:continue
		ids.append(eid);metres+=world.graph.edges[eid].length
	if not geo is GeoData or metres<200000.0:
		_mark_earthworks(world,geo,ids,fine_cells,earth_cells);return
	preload("res://game/geographic_horizon.gd").keys_switched_off() # read once here, not by five threads at a time
	var threads:=[];var marks:=[];var share:=[];var run:=0.0
	for eid: String in ids:
		share.append(eid);run+=world.graph.edges[eid].length
		if run>=metres/HANDS and threads.size()<HANDS-1:
			threads.append(_hand(world,geo,share,marks));share=[];run=0.0
	_mark_earthworks(world,geo,share,fine_cells,earth_cells)
	for thread: Thread in threads:thread.wait_to_finish()
	for mark: Dictionary in marks:
		fine_cells.merge(mark.fine);earth_cells.merge(mark.earth)

func _hand(world,geo,ids: Array,marks: Array) -> Thread:
	var mark:={fine={},earth={}}
	marks.append(mark)
	var thread:=Thread.new()
	thread.start(func() -> void:
		var own:=GeoData.new(geo.route,geo)
		own.elevation_roots=geo.elevation_roots
		_mark_earthworks(world,own,ids,mark.fine,mark.earth))
	return thread

func _mark_earthworks(world,geo,ids: Array,fine: Dictionary,earth: Dictionary) -> void:
	var bins=geo.formation_bins
	for eid: String in ids:
		var edge: Dictionary=world.graph.edges[eid]
		var count:=maxi(1,ceili(edge.length/12.0))
		for i in count+1:
			var along:=minf(edge.length,edge.length*i/float(count))
			var chain: float=lerpf(edge.chainage_start,edge.chainage_end,along/maxf(edge.length,.001))
			if not geo.bridge_at(chain).is_empty():continue
			var p: Vector3=world.graph.position(eid,along)
			var q: Vector3=world.graph.position(eid,minf(edge.length,along+1.0)) if along<edge.length else p
			if along>=edge.length:p=world.graph.position(eid,maxf(0,along-1.0))
			var tangent:=Vector2(q.x-p.x,q.z-p.z).normalized()
			if tangent==Vector2.ZERO:continue
			var lateral:=Vector2(-tangent.y,tangent.x)
			# The cut face may stand inside the station envelope (cut_half_width).
			var full: float=Earthworks.half_width(bins,chain)
			var width: float=minf(full,Earthworks.cut_half_width(bins,chain))
			var formation: float=p.y-.15
			for side in [-1.0,1.0]:
				# Cut faces start at the (narrower) cut width; banks at the full width.
				var reach:=0.0;var start:=full;var cut:=false
				for offset in [3.0,8.0,16.0,26.0]:
					var at: Vector2=Vector2(p.x,p.z)+lateral*side*(width+offset)
					var natural: float=geo.height_at(at.x,at.y)
					if Earthworks.shaped(natural,formation):
						reach=maxf(reach,Earthworks.reach(natural,formation))
						if natural>formation:cut=true
				if cut:start=width
				elif width<full:
					reach=0.0
					for offset in [3.0,8.0,16.0,26.0]:
						var at: Vector2=Vector2(p.x,p.z)+lateral*side*(full+offset)
						var natural: float=geo.height_at(at.x,at.y)
						if Earthworks.shaped(natural,formation):reach=maxf(reach,Earthworks.reach(natural,formation))
				if reach<=0:continue
				var lateral_offset:=start-1.0
				while lateral_offset<=start+reach+6.0:
					for step in [-6.0,0.0,6.0]:
						var at: Vector2=Vector2(p.x,p.z)+lateral*side*lateral_offset+tangent*step
						var key:=Vector2i(floori(at.x/8),floori(at.y/8))
						fine[key]=true;earth[key]=true
					lateral_offset+=3.0

func _refine(p: Vector3) -> void:
	# A small detailed patch at abrupt deck/formation transitions. Whole tiles
	# retain their ordinary resolution; adjacent fine cells share their edges.
	for x in range(floori((p.x-24)/8),ceili((p.x+24)/8)):
		for z in range(floori((p.z-24)/8),ceili((p.z+24)/8)):
			if Vector2(x*8+4,z*8+4).distance_to(Vector2(p.x,p.z))<=24:fine_cells[Vector2i(x,z)]=true

## The index in the native library (rail_ground.cpp), handed over once the roads are in.
var _native: RefCounted
func _hand_over() -> void:
	if not Native.scenery():return
	var seen:=PackedVector3Array();var ends:=PackedVector3Array();var from:=PackedFloat64Array();var to:=PackedFloat64Array()
	for segment in roads:seen.append(segment.a);ends.append(segment.b);from.append(segment.start);to.append(segment.end)
	_take([seen,ends,from,to])
var _rows: Array=[]
func _take(rows: Array) -> void:
	_rows=rows
	var made: RefCounted=ClassDB.instantiate(&"RailGround")
	made.set_roads(rows[0],rows[1],rows[2],rows[3],BATTER_END)
	_native=made

## What build() worked out, and one made from it (game/prepared_scenery.gd).
func state() -> Dictionary:return {rows=_rows,fine=fine_cells,earth=earth_cells}
func restore(saved: Dictionary) -> void:
	fine_cells=saved.fine;earth_cells=saved.earth;_take(saved.rows)

func nearest(p: Vector2) -> Dictionary:
	if _native!=null:return _native.nearest_road(p)
	var best:={distance=INF,height=0.0,chain=0.0}
	for segment in bins.get(Vector2i(floori(p.x/CELL),floori(p.y/CELL)),[]):
		var a:=Vector2(segment.a.x,segment.a.z);var b:=Vector2(segment.b.x,segment.b.z)
		var t:=clampf((p-a).dot(b-a)/maxf(.0001,(b-a).length_squared()),0,1)
		var distance:=p.distance_to(a.lerp(b,t))
		if distance<best.distance:best={distance=distance,height=lerpf(segment.a.y,segment.b.y,t),chain=lerpf(segment.start,segment.end,t)}
	return best

func water_ground(geo,p: Vector2,dry: float,wet: float) -> float:
	var rail:=nearest(p)
	if rail.distance>=BATTER_END or not geo.bridge_at(rail.chain).is_empty():return wet
	var formation: float=minf(dry,rail.height-.15)
	return maxf(wet,lerpf(formation,wet,smoothstep(SHOULDER,BATTER_END,rail.distance)))
