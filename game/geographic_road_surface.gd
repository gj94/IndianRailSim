extends RefCounted
## Joined ribbons with connected grades, protected station envelopes and
## actual bridge decks. Presentation reconstruction, not drivable road physics.
## Carriageway widths by road class (Kerala, 4 December 2026): national highways
## two lanes with paved edges, state highways and major district roads 6-7.5 m,
## other district roads about 5 m, and village lanes 3-3.6 m of tar between
## red laterite edges. OSM India: trunk = NH, primary = SH, secondary = MDR.
const WIDTHS:={"motorway":10.0,"trunk":9.0,"primary":7.5,"secondary":6.5,"tertiary":5.0,
	"unclassified":3.6,"residential":3.6,"living_street":3.2,"service":3.0,"footway":1.5,"path":1.0,"track":2.6,
	"trunk_link":6.5,"primary_link":6.0,"secondary_link":5.5,"tertiary_link":4.5}
const DEFAULT_WIDTH:=3.6
## A dashed centre line only on national and state highways and major district
## roads; white edge lines on the national and state highways.
const CENTRE_LINE:=["motorway","trunk","primary","secondary"]
const EDGE_LINES:=["motorway","trunk","primary"]
## Lanes with soft red laterite edges instead of a gravel shoulder.
const EARTH_EDGES:=["tertiary","unclassified","residential","living_street","service","track"]

static func width_of(tags: Dictionary) -> float:
	return WIDTHS.get(tags.get("highway",""),DEFAULT_WIDTH)
const Support:=preload("res://game/geographic_road_support.gd")
const Finishes:=preload("res://game/geographic_road_finishes.gd")

## A piece of path within 13 m of a track (a platform, or its cross pieces).
static func _along_the_track(c,p: Vector3,q: Vector3) -> bool:
	var a: float=c.geo.nearest_rail(p.x+c.origin.x,p.z+c.origin.z).distance
	var b: float=c.geo.nearest_rail(q.x+c.origin.x,q.z+c.origin.z).distance
	return maxf(a,b)<13.0

static func draw(c,feature: Dictionary) -> void:
	var tags: Dictionary=feature.tags
	# Mapped steps up to a raised footway deck become stair flights (raised: station fix).
	if tags.get("highway","")=="steps" and tags.get("tunnel","no")=="no":
		preload("res://game/geographic_road_steps.gd").draw(c,feature);return
	if tags.get("highway","") in ["proposed","construction","steps"] or tags.get("tunnel","no")!="no" or tags.get("railway","")=="platform" or float(tags.get("layer","0"))<0:return
	var highway: String=tags.get("highway","")
	var width: float=width_of(tags)
	var profiles=c.geo.road_profiles
	var finish: String=Finishes.classify(tags) if profiles==null else profiles.finishes.material(feature.id,tags)
	# Existing station civil geometry supplies connected footbridges/stairs.
	# Rendering the same OSM walkway as a raised road leaves duplicate decks.
	if profiles!=null and profiles.station_walkways.has(feature.id):return
	if c.road_water==null:c.road_water=preload("res://game/geographic_road_water.gd").new(c.tile_features)
	# A platform mapped as a footpath: along the Dindigul and Pollachi lines the station's own
	# platforms stand there, and the path lay as brick paving on the ballast between the tracks.
	var platform_path: bool=highway in ["footway","path","pedestrian"] and c.has_method("_near_mapped_rail") and preload("res://game/scenery_regions.gd").on_extension(c.origin.x+256.0,c.origin.z+256.0)
	var smooth: bool=profiles==null or not profiles.profile_ways.has(feature.id)
	for source_line in c._lines(feature.geometry):
		var line: Array=_rounded(c,feature,source_line) if smooth else source_line
		var points: Array[Vector3]=[]
		for i in range(1,line.size()):
			var a:=Vector3(line[i-1][0],0,line[i-1][1]);var b:=Vector3(line[i][0],0,line[i][1])
			var steps:=maxi(1,ceili(a.distance_to(b)/4.0))
			var fractions: Array[float]=[]
			for j in steps:
				fractions.append(j/float(steps))
			if profiles!=null:
				fractions.append_array(profiles.split_fractions(feature.id,Vector2(a.x+c.origin.x,a.z+c.origin.z),Vector2(b.x+c.origin.x,b.z+c.origin.z)))
			fractions.sort()
			for fraction in fractions:
				var p:=a.lerp(b,fraction)
				if points.is_empty() or points[-1].distance_squared_to(p)>.000001:points.append(p)
		if line.size()>1:points.append(Vector3(line[-1][0],0,line[-1][1]))
		if points.size()<2:continue
		# Test cheap corridor eligibility before DEM/profile work. A tile's
		# mapped streets can extend far outside the visible railway strip.
		# Retain endpoint neighbours for the same joined miter geometry.
		var active: Array[bool]=[]
		for i in range(1,points.size()):
			var mid:=points[i-1].lerp(points[i],.5)
			active.append(c._corridor(mid.x,mid.z))
		if not active.has(true):continue
		var ground: Array[float]=[]
		var profiled: Array[bool]=[]
		for i in points.size():
			if (i==0 or not active[i-1]) and (i>=active.size() or not active[i]):
				ground.append(0.0);profiled.append(false);continue
			var p:=points[i];var y: float=c._ground(p.x,p.z)+.07
			ground.append(y)
			var sample: Dictionary={} if profiles==null else profiles.sample(feature.id,Vector2(p.x+c.origin.x,p.z+c.origin.z))
			points[i].y=sample.get("height",y)
			profiled.append(not sample.is_empty())
		# Roads crossing a deep cutting stay at land level on an overbridge.
		var decks:=cut_decks(c,points,profiled)
		for i in decks:points[i].y=decks[i];profiled[i]=true
		var along:=0.0
		for i in range(1,points.size()):
			var p:=points[i-1];var q:=points[i]
			var horizontal:=Vector3(q.x-p.x,0,q.z-p.z)
			var length:=horizontal.length()
			if length<.001:continue
			var mid:=p.lerp(q,.5)
			var phase:=along;along+=length
			if not active[i-1]:continue
			var sample: Dictionary={} if profiles==null else profiles.sample(feature.id,Vector2(mid.x+c.origin.x,mid.z+c.origin.z))
			# Keep the engineered deck continuous. Ground support is decided
			# separately against the whole footprint, including roads underneath.
			var engineered: bool=not sample.is_empty() or (decks.has(i-1) and decks.has(i))
			var bridge: bool=sample.get("bridge",false) or (engineered and maxf(p.y-ground[i-1],q.y-ground[i])>1.2)
			if platform_path and not bridge and _along_the_track(c,p,q):continue
			if not bridge and c.road_water.wet(Vector2(mid.x,mid.z)):continue
			if tags.get("bridge","no")!="no" and sample.is_empty():continue
			var left:=_miter(points,i-1)*width*.5
			var right:=_miter(points,i)*width*.5
			var corners: Array[Vector3]=[p-left,q-right,q+right,p+left]
			var drape: bool=not bridge and not profiled[i-1] and not profiled[i]
			# A ground-following road never runs down a cliff. Where an earthwork leaves
			# a sheer face (a cutting's side, an underpass cut) the ribbon used to follow
			# it straight down; it ends at the edge instead (2 December 2026).
			var steep: bool=drape and absf(ground[i]-ground[i-1])>length*MAX_DRAPE_GRADE
			# Nor lies sideways on a bank: where the ground across its width is steeper
			# than this, an earthwork (a cutting's side, mostly) has taken the road's
			# ground, and the ribbon draped over it read as a road climbing the slope.
			if drape and not steep:steep=_cross_slope(c,p,_miter(points,i-1)*width*.5)>MAX_CROSS_SLOPE or _cross_slope(c,q,_miter(points,i)*width*.5)>MAX_CROSS_SLOPE
			# Except on the way down to a level crossing: the road does go through the
			# railway's cutting or over its bank there, and a gap left it stopping short
			# of the gates (3 December 2026).
			# (The approach may bend: within 60° of the crossing's line and 8 m of it.)
			if steep and not Level.site_on_road(Vector2(mid.x+c.origin.x,mid.z+c.origin.z),Vector2(horizontal.x,horizontal.z),CROSSING_APPROACH,8.0,null,.5):continue
			# Fade the cross-slope into an engineered approach over its last ground
			# segment, so the terrain-following edge meets the planar deck exactly.
			var conform:=Vector2(0 if profiled[maxi(0,i-2)] else 1,0 if profiled[mini(profiled.size()-1,i+1)] else 1)
			var area:=_surface(c,finish,corners,p,q,Color.WHITE,bridge,drape,conform,feature.id)
			var full:=area>=length*width*.98
			if bridge:
				if full:_bridge(c,feature,p,q,left,right,phase,length,sample.get("bridge",false) or tags.get("bridge","no")!="no")
			else:
				var earth: bool=highway in EARTH_EDGES
				var verge: float=.55 if earth else .65
				for side in [-1,1]:
					var outer_a:=left+left.normalized()*verge;var outer_b:=right+right.normalized()*verge
					_surface(c,"road_earth" if earth else "road_shoulder",[p+left*side-Vector3.UP*.02,q+right*side-Vector3.UP*.02,q+outer_b*side-Vector3.UP*.03,p+outer_a*side-Vector3.UP*.03],p-Vector3.UP*.025,q-Vector3.UP*.025,Color.WHITE,false,drape,conform,feature.id,earth)
					# Retained approaches reach the ground, rather than hanging
					# over a 5.8 m vertical step at the end of a bridge.
					if full and maxf(p.y-ground[i-1],q.y-ground[i])>.2:
						var a: Vector3=p+outer_a*side;var b: Vector3=q+outer_b*side
						var ga:=a;var gb:=b
						ga.y=minf(a.y,c._ground(a.x,a.z));gb.y=minf(b.y,c._ground(b.x,b.z))
						c.batch.quad("concrete",ga,gb,b,a,outer_a.normalized()*side)
			if highway in EDGE_LINES and Finishes.marked(finish):
				var edge_a:=Vector3.UP*.015;var span:=horizontal.normalized().cross(Vector3.UP)
				for side in [-1,1]:
					var off: Vector3=span*side*(width*.5-.30)
					var half_line: Vector3=span*.06
					_surface(c,"paint",[p+off-half_line+edge_a,q+off-half_line+edge_a,q+off+half_line+edge_a,p+off+half_line+edge_a],p+edge_a,q+edge_a,Color(.74,.72,.62),bridge,drape,conform,feature.id)
			if highway in CENTRE_LINE and Finishes.marked(finish):
				# Continuous dash phase along the mapped line, not one dash
				# per arbitrary source segment or streaming subdivision.
				var cursor:=phase
				while cursor<along-.001:
					var stop:=minf(along,(floorf(cursor/3)+1)*3)
					if posmod(floori(cursor/3),2)==0:
						var a:=p.lerp(q,(cursor-phase)/length)+Vector3.UP*.015
						var b:=p.lerp(q,(stop-phase)/length)+Vector3.UP*.015
						var side:=horizontal.normalized().cross(Vector3.UP)*.065
						var marking_conform:=Vector2(lerpf(conform.x,conform.y,(cursor-phase)/length),lerpf(conform.x,conform.y,(stop-phase)/length))
						_surface(c,"paint",[a-side,b-side,b+side,a+side],a,b,Color(.70,.67,.54),bridge,drape,marking_conform,feature.id)
					cursor=stop
	if c.get("road_supports")!=null:c.road_supports.flush(c)

## Mapped lanes bend at their survey nodes; the real road rounds each corner.
## Corners are cut by a quadratic curve that keeps within 1.2 m of both mapped
## legs (inside the road's reserved strip), never at a node another road shares
## (junction), on an elevation-profiled way (bridges/approaches) or near the
## railway (level crossings keep their surveyed approach).
const ROUND_MAX_CUT:=9.0
const ROUND_DEVIATION:=1.2
static func _rounded(c,feature: Dictionary,line: Array) -> Array:
	if line.size()<3:return line
	if not c.has_meta("road_nodes"):
		var nodes:={}
		for other in c.tile_features:
			if other.kind!="road":continue
			for other_line in c._lines(other.geometry):
				for k in other_line.size():
					var key:=Vector2i(roundi(other_line[k][0]*10),roundi(other_line[k][1]*10))
					nodes[key]=nodes.get(key,0)+(2 if k==0 or k==other_line.size()-1 else 1)
		c.set_meta("road_nodes",nodes)
	var shared: Dictionary=c.get_meta("road_nodes")
	var result:=[line[0]]
	for i in range(1,line.size()-1):
		var p:=Vector2(line[i][0],line[i][1])
		var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i+1][0],line[i+1][1])
		var into:=p-a;var out:=b-p
		var turn:=absf(into.angle_to(out))
		var key:=Vector2i(roundi(p.x*10),roundi(p.y*10))
		if turn<.18 or turn>2.4 or shared.get(key,0)>1 or into.length()<2 or out.length()<2:
			result.append(line[i]);continue
		if c.geo!=null and c.geo.has_method("nearest_rail") and c.geo.nearest_rail(p.x+c.origin.x,p.y+c.origin.z).distance<35:
			result.append(line[i]);continue
		var cut:=minf(minf(into.length()*.3,out.length()*.3),minf(ROUND_MAX_CUT,4.0*ROUND_DEVIATION/maxf(.05,sin(turn))))
		var start:=p-into.normalized()*cut;var finish:=p+out.normalized()*cut
		var steps:=clampi(ceili(turn*4.0),2,6)
		for k in steps+1:
			var t:=k/float(steps)
			var q:=start.lerp(p,t).lerp(p.lerp(finish,t),t)
			result.append([q.x,q.y])
	result.append(line[-1])
	return result

const MAX_DRAPE_GRADE:=.45  # rise over run beyond which a ground-following road stops
const MAX_CROSS_SLOPE:=.35  # fall across its width beyond which it is not drawn there
const CROSSING_APPROACH:=45.0 # along its road from a level crossing, a steep road is still drawn
const Level:=preload("res://game/geographic_level_crossings.gd")
static func _cross_slope(c,p: Vector3,half: Vector3) -> float:
	var a:=p-half;var b:=p+half
	return absf(c._ground(a.x,a.z)-c._ground(b.x,b.z))/maxf(.5,half.length()*2.0)
const CUT_BRIDGE_DEPTH:=5.5 # shallower cuts keep a level crossing
const OHE_CLEARANCE:=6.5
const APPROACH:=25.0
## Point index -> deck/approach height where this road crosses a deep cutting.
static func cut_decks(c,points: Array[Vector3],profiled: Array[bool]) -> Dictionary:
	var result:={}
	var geo=c.geo
	if geo==null or geo.get("formation_bins")==null:return result
	const Earthworks:=preload("res://game/geographic_earthworks.gd")
	for k in points.size():
		if profiled[k]:continue
		var p: Vector3=points[k]
		var rail: Dictionary=geo.nearest_rail(p.x+c.origin.x,p.z+c.origin.z)
		if rail.distance>2.5 or rail.get("bridge",false) or rail.get("depot",false) or rail.get("yard",false):continue
		# Over a bore the hill itself carries the road.
		if not preload("res://game/geographic_tunnels.gd").at(rail.s,40.0).is_empty():continue
		var natural: float=geo.height_at(p.x+c.origin.x,p.z+c.origin.z)
		var formation: float=rail.height-.15
		if natural-formation<CUT_BRIDGE_DEPTH:continue
		var deck:=maxf(natural,formation+OHE_CLEARANCE)+.07
		var span: float=Earthworks.half_width(geo.formation_bins,rail.s)+Earthworks.reach(natural,formation)+3.0
		for j in points.size():
			if profiled[j]:continue
			var d:=Vector2(points[j].x-p.x,points[j].z-p.z).length()
			if d<=span:result[j]=deck
			elif d<=span+APPROACH and not result.has(j):result[j]=lerpf(deck,points[j].y,(d-span)/APPROACH)
	return result

static func _miter(points: Array[Vector3],i: int) -> Vector3:
	var before:=points[i]-points[maxi(0,i-1)]
	var after:=points[mini(points.size()-1,i+1)]-points[i]
	before.y=0;after.y=0
	if before.length_squared()<.000001:before=after
	if after.length_squared()<.000001:after=before
	var normal:=after.normalized().cross(Vector3.UP)
	var bisector: Vector3=(before.normalized().cross(Vector3.UP)+normal).normalized()
	if bisector.length_squared()<.1:return normal
	return bisector/maxf(.5,bisector.dot(normal))

static func _surface(c,kind: String,corners: Array[Vector3],a: Vector3,b: Vector3,color: Color,over_water: bool=false,drape: bool=false,conform: Vector2=Vector2.ONE,way: String="",verge: bool=false) -> float:
	var ring:=PackedVector2Array()
	for p in corners:ring.append(Vector2(p.x,p.z))
	if Geometry2D.is_polygon_clockwise(ring):ring.reverse()
	var pieces: Array=[ring]
	var junctions=null;var crossings:=[];var level=null
	var parallel_check: bool=c.geo.road_reservations!=null and c.geo.road_reservations.near_parallel(ring,c.origin,Vector2(b.x-a.x,b.z-a.z))
	if not way.is_empty():
		junctions=c.get_meta("road_junctions") if c.has_meta("road_junctions") else null
		if junctions==null:
			junctions=preload("res://game/geographic_road_junctions.gd").new(c.geo,c.origin,c.tile_features)
			c.set_meta("road_junctions",junctions)
		if parallel_check:crossings=junctions.crossing_aprons(c,way,ring,a,b)
		# Level crossings the map records; anything else at rail level ends
		# at the railway boundary.
		level=c.get_meta("level_crossings") if c.has_meta("level_crossings") else null
		if level==null:
			level=preload("res://game/geographic_level_crossings.gd").new(c.geo,Vector2i(floori(c.origin.x/512),floori(c.origin.z/512)),c.tile_features)
			c.set_meta("level_crossings",level)
	if c.geo.road_reservations!=null:pieces=c.geo.road_reservations.clip(ring,c.origin,minf(a.y,b.y)-.45,maxf(a.y,b.y)+.02,Vector2(b.x-a.x,b.z-a.z),crossings,level,way)
	if not over_water and c.road_water!=null:pieces=c.road_water.clip(pieces)
	if not pieces.is_empty() and not way.is_empty() and (verge or kind in ["road_shoulder","paint"]):
		pieces=junctions.clip(c,way,pieces,a,b)
	var axis:=Vector2(b.x-a.x,b.z-a.z);var squared:=maxf(.000001,axis.length_squared())
	var across:=Vector2(-axis.y,axis.x).normalized()
	var width:=maxf(.001,absf(Vector2(corners[3].x-corners[0].x,corners[3].z-corners[0].z).dot(across)))
	var area:=0.0
	var offset:=Vector2(c.origin.x,c.origin.z)
	var is_road:=kind in Finishes.KINDS
	for part in pieces:
		var projected:=[]
		if drape:
			var lift:=.045 if (verge or kind=="road_shoulder") else (.085 if kind=="paint" else .07)
			projected=preload("res://game/geographic_ground_ribbon.gd").project(c,part,lift)
			if conform!=Vector2.ONE:
				for index in projected.size():
					var triangle: PackedVector3Array=projected[index]
					for k in 3:
						var v:=Vector2(triangle[k].x,triangle[k].z)
						var t:=clampf((v-Vector2(a.x,a.z)).dot(axis)/squared,0,1)
						var point:=triangle[k]
						point.y=lerpf(lerpf(a.y,b.y,t),point.y,smoothstep(0,1,lerpf(conform.x,conform.y,t)))
						triangle[k]=point
					projected[index]=triangle
		else:
			var triangles:=Geometry2D.triangulate_polygon(part)
			for j in range(0,triangles.size(),3):
				var positions:=PackedVector3Array()
				for k in 3:
					var v: Vector2=part[triangles[j+k]]
					var t: float=(v-Vector2(a.x,a.z)).dot(axis)/squared
					positions.append(Vector3(v.x,lerpf(a.y,b.y,t),v.y))
				projected.append(positions)
		if drape and parallel_check:
			projected=clip_projected(projected,c.geo.road_reservations,c.origin,axis,crossings,level,way)
		for positions: PackedVector3Array in projected:
			var first:=Vector2(positions[0].x,positions[0].z)
			var second:=Vector2(positions[1].x,positions[1].z)
			var third:=Vector2(positions[2].x,positions[2].z)
			var triangle_area:=absf((second-first).cross(third-first))*.5
			if triangle_area<.000001:continue
			area+=triangle_area
			var normal: Vector3=(positions[2]-positions[0]).cross(positions[1]-positions[0]).normalized()
			if normal.y<0:normal=-normal
			# UV carries absolute metre coordinates so rebasing cannot jump
			# the asphalt texture. UV2 carries the independent across-road
			# coordinate for dust; world X is not a road-edge mask.
			var uvs:=[];var edge_uvs:=[]
			for v in [first,second,third]:
				uvs.append((v+offset)/(1.0 if is_road else 3.5))
				if is_road:edge_uvs.append(Vector2(clampf((v-Vector2(a.x,a.z)).dot(across)/width+.5,0,1),0))
			c.batch.triangle(kind,positions[0],positions[1],positions[2],normal,color,uvs,edge_uvs)
	return area

static func clip_projected(triangles: Array,reservations,origin: Vector3,axis: Vector2,crossings: Array=[],level=null,way: String="") -> Array:
	# Ground-following road edges can be higher than their centreline. Check
	# the emitted triangle, and interpolate cuts on its original plane.
	var result:=[]
	for triangle: PackedVector3Array in triangles:
		var ring:=PackedVector2Array();var low:=INF;var high:=-INF
		for p in triangle:ring.append(Vector2(p.x,p.z));low=minf(low,p.y);high=maxf(high,p.y)
		var normal: Vector3=(triangle[1]-triangle[0]).cross(triangle[2]-triangle[0])
		if absf(normal.y)<.000001:continue
		for part in reservations.clip(ring,origin,low-.02,high+.02,axis,crossings,level,way):
			var indices:=Geometry2D.triangulate_polygon(part)
			for j in range(0,indices.size(),3):
				var points:=PackedVector3Array()
				for k in 3:
					var p: Vector2=part[indices[j+k]]
					var y:=triangle[0].y-(normal.x*(p.x-triangle[0].x)+normal.z*(p.y-triangle[0].z))/normal.y
					points.append(Vector3(p.x,y,p.y))
				result.append(points)
	return result

const GIRDER_DEPTH:=1.15
const PIER_CAP_DEPTH:=.85

## Girder depth for a deck piece: full depth with 6 m of air below, thinning to
## the 0.4 m slab over low culverts so it never drops onto a road beneath.
static func girder_depth_at(c,p: Vector3,q: Vector3) -> float:
	var air:=minf(p.y-c._ground(p.x,p.z),q.y-c._ground(q.x,q.z))
	return clampf(air-4.85,.4,GIRDER_DEPTH)

static func _bridge(c,feature: Dictionary,p: Vector3,q: Vector3,left: Vector3,right: Vector3,phase: float,length: float,open_span: bool=true) -> void:
	# Closed deck, coping and connected guardrails. There is no lateral soil
	# ribbon on a span over a canal or the running railway. Open spans read as
	# a real girder deck (slab plus beams, GIRDER_DEPTH deep), not a 40 cm plank.
	var down:=Vector3.DOWN*.4
	var girder_depth:=girder_depth_at(c,p,q) if open_span else .4
	var girder:=Vector3.DOWN*girder_depth
	c.batch.quad("concrete",p-left+girder,q-right+girder,q+right+girder,p+left+girder,Vector3.DOWN)
	for side in [-1,1]:
		var a: Vector3=p+left*side;var b: Vector3=q+right*side
		c.batch.quad("concrete",a+girder,b+girder,b,a,left.normalized()*side)
		if not _bridge_edge_joins_road(c,feature.id,a,b):
			c.batch.beam("concrete",a+Vector3.UP*.12,b+Vector3.UP*.12,.20,Color.WHITE,.24)
			for y in [.55,1.05]:c.batch.beam("metal",a+Vector3.UP*y,b+Vector3.UP*y,.055)
			if floori(phase/2)!=floori((phase+length)/2):c.batch.beam("metal",a+Vector3.UP*.2,a+Vector3.UP*1.05,.055)
	if open_span:preload("res://game/crossing_dressing_over.gd").rob(c,feature,p,q,left,right,girder_depth) # over the railway: screens, plates, stains (docs/crossings-and-bridges.md)
	if not open_span:
		if c.road_supports==null:c.road_supports=Support.new(c.tile_features,WIDTHS)
		var top: Array[Vector3]=[p-left+down,q-right+down,q+right+down,p+left+down]
		var plan: Dictionary=c.road_supports.plan(c,feature.id,top,p,q)
		if not plan.is_empty():c.road_supports.pending.append(plan);return
	if floori(phase/24)==floori((phase+length)/24):return
	var mid:=p.lerp(q,.5)
	var absolute: Vector3=mid+c.origin
	if c.geo.vegetation_clearance!=null and not c.geo.vegetation_clearance.clear(Vector2(absolute.x,absolute.z),2):return
	# Never place a bridge pier on a different mapped road beneath the deck.
	for other in c.tile_features:
		if other.kind!="road" or other.id==feature.id:continue
		for line in c._lines(other.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				if Vector2(mid.x,mid.z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(mid.x,mid.z),a,b))<6:return
	var bottom: float=minf(c._ground(mid.x,mid.z)-.4,mid.y-girder_depth-.2)
	var cap_top: float=mid.y-girder_depth
	var height:=cap_top-PIER_CAP_DEPTH-bottom
	if height<=.4:return
	# Hammerhead pier: a broad column under the deck centre and a crosshead
	# carrying the girders across the full deck width.
	var along:=(q-p);along.y=0
	if along.length_squared()<.0001:return
	var basis:=Basis.looking_at(along.normalized())
	var deck_width: float=(left.length()+right.length())
	c.batch.box("concrete",Vector3(mid.x,bottom+height*.5,mid.z),Vector3(clampf(deck_width*.32,1.4,3.6),height,1.5),Color.WHITE,basis)
	c.batch.box("concrete",Vector3(mid.x,cap_top-PIER_CAP_DEPTH*.5,mid.z),Vector3(maxf(2.4,deck_width-.6),PIER_CAP_DEPTH,1.8),Color.WHITE,basis)

static func _bridge_edge_joins_road(c,way: String,a: Vector3,b: Vector3) -> bool:
	# Open raised junctions/slip roads instead of putting a coping/guardrail
	# through their carriageway. Use the existing profile grid, not a scan of
	# every road segment per beam. Different levels remain grade-separated.
	var profiles=c.geo.road_profiles
	if profiles==null:return false
	if c.road_barrier_widths.is_empty():
		for feature in c.tile_features:
			if feature.kind!="road" or profiles.station_walkways.has(feature.id):continue
			var width: float=width_of(feature.tags)
			if width>=3:c.road_barrier_widths[feature.id]=width*.5
	var offset:=Vector2(c.origin.x,c.origin.z)
	var pa:=Vector2(a.x,a.z)+offset;var pb:=Vector2(b.x,b.z)+offset
	var bounds:=Rect2(pa,Vector2.ZERO).expand(pb).grow(5.3)
	for x in range(floori(bounds.position.x/profiles.CELL),floori(bounds.end.x/profiles.CELL)+1):
		for z in range(floori(bounds.position.y/profiles.CELL),floori(bounds.end.y/profiles.CELL)+1):
			for item in profiles.cells.get(Vector2i(x,z),[]):
				if item.way==way or not c.road_barrier_widths.has(item.way):continue
				var radius: float=c.road_barrier_widths[item.way]+.2
				for fraction in [0.0,.5,1.0]:
					var point:=pa.lerp(pb,fraction)
					var t:=clampf((point-item.a).dot(item.b-item.a)/maxf(.000001,item.a.distance_squared_to(item.b)),0,1)
					if point.distance_squared_to(item.a.lerp(item.b,t))>radius*radius:continue
					if absf(lerpf(a.y,b.y,fraction)-lerpf(item.ya,item.yb,t))<.6:return true
	return false
