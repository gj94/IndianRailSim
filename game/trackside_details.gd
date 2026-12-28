extends RefCounted
## Lineside details of a Kerala main line that the cab sees every minute
## (docs/trackside-details.md, reference: docs/trackside-reference.md):
## - culverts: a pair of low parapets (headwalls) at the formation edge over each
##   pipe or box culvert, grey concrete or whitewashed with a painted number,
##   wing walls and a dark mouth where the bank stands high; at every mapped
##   stream that crosses the line off a bridge, and about two a kilometre more;
## - the railway land boundary: laterite or plastered compound walls of the
##   homesteads that back onto the line, and the railway's own concrete post
##   and wire fence, broken at roads, water, paddy, stations and bridges;
## - permanent-way material on the cess: stacks of concrete sleepers and
##   released rails lying beside the track.
## Built on the scenery builder thread into the tile's merged geometry
## (`architecture_detail`: no new draw call where the tile already has one).
## Seeded from route chainage only: the same place shows the same things, and
## nothing here draws from the chunk's own random sequence.
const StationSites := preload("res://game/coastal_station_sites.gd")
const GhatWorks := preload("res://game/ghat_works.gd")
const Tamil := preload("res://game/tamil_towns.gd")
const Towns := preload("res://game/kerala_towns.gd")
const KIND := "architecture_detail"
const PLAIN := 0.0          # vertex colour with the shader's damp and dirt
const DISTEMPER := 10.0/15.0 # plastered and painted (scenery_architecture.gdshader category 10)
const STEP := 6.0           # boundary pieces (m of chainage)
const RUN := 150.0          # boundary runs: one choice per run and side
const CULVERT_BIN := 320.0  # about one synthetic culvert per bin (some 2.5 a km)
const CESS_BIN := 700.0     # sleeper stacks and released rails
const WALL_FROM := 12.0     # boundary distance from the alignment, plus 0-1.6 m per run (planting starts at 14 m)
const CULVERT_CLEAR := 1.05 # parapet face this far beyond the track envelope (3.15 m)

## Called from geographic_scenery_chunk.gd build() for a detailed tile, before the
## tile's merged geometry is finished. It reads the tile's occupancy (roads, buildings)
## but adds nothing to it: planting then draws the same trees as without these details
## (the chunk's planting is one random sequence; any change there reshuffles every tree).
## Walls stand nearer the line than full-size trees are planted (14 m).
static func add(c) -> void:
	# The Walayar ghat's own works (game/ghat_works.gd): nothing at all off the ghat.
	GhatWorks.add(c)
	var counts:={culverts=0,walls=0,fences=0,stacks=0,rails=0,huts=0}
	# Before/after pictures and measurements: TRAIN_GAME_NO_TRACKSIDE_DETAILS=1 leaves them out.
	if OS.get_environment("TRAIN_GAME_NO_TRACKSIDE_DETAILS")=="1":
		c.root.set_meta("trackside_details",counts);return
	var began:=Time.get_ticks_usec()
	var pieces: Array=_alignment(c)
	if pieces.is_empty():
		c.root.set_meta("trackside_details",counts);return
	var streams:=_stream_crossings(c,pieces)
	var homes:=_homes(c)
	var taken:={} # the steps where a wall or fence stands
	var crossings:=_road_crossings(c,pieces)
	# (Kept on the tile: whoever repeats the walls' rule asks _boundary_ok() the same.)
	if not c.open.is_empty():
		c.set_meta("wall_crossings",crossings.map(func(x):return x.s))
		c.set_meta("wall_homes",homes)
	for piece in pieces:
		_culverts(c,piece,streams,counts)
		_cess(c,piece,counts)
		for side in [-1.0,1.0]:_boundary(c,piece,side,homes,counts,taken)
	# Where the real houses are mapped, their walls fill what this rule leaves open.
	if not c.open.is_empty():counts.railway_walls=load("res://game/railway_walls.gd").add(c,pieces,homes,taken,crossings)
	for crossing in crossings:
		if _hut(c,crossing):
			counts.huts+=1
			_where("hut",crossing.s,crossing.piece)
	c.root.set_meta("trackside_details",counts)
	if OS.get_environment("TRAIN_GAME_TRACKSIDE_DEBUG")=="1":
		print("TRACKSIDE tile %s %s refused %s in %.1f ms" % [c.root.name,counts,c.root.get_meta("trackside_refusals",{}),(Time.get_ticks_usec()-began)/1000.0])

## Running-line alignment pieces whose chainage start lies in this tile (so each
## piece belongs to exactly one tile): {a, b (absolute Vector3), s, e}.
static func _alignment(c) -> Array:
	var out:=[]
	var seen:={}
	var geo=c.geo
	var o:=Vector2(c.origin.x,c.origin.z)
	var cell:=256.0 # geographic_data.gd CELL
	for x in range(floori(o.x/cell),floori((o.x+512)/cell)+1):
		for z in range(floori(o.y/cell),floori((o.y+512)/cell)+1):
			for index in geo.rail_bins.get(Vector2i(x,z),[]):
				if seen.has(index):continue
				seen[index]=true
				var seg: Dictionary=geo.segments[index]
				if seg.get("yard",false) or seg.get("depot",false):continue
				var a: Vector3=seg.a
				if a.x<o.x or a.z<o.y or a.x>=o.x+512 or a.z>=o.y+512:continue
				var e: float=float(seg.get("end_s",seg.s+a.distance_to(seg.b)))
				if e<=float(seg.s):continue
				out.append({a=a,b=seg.b,s=float(seg.s),e=e})
	out.sort_custom(func(p,q):return p.s<q.s)
	return out

## A vertex colour given in sRGB (the architecture shader takes COLOR as linear) with
## the shader's material category in alpha.
static func _c(r: float,g: float,b: float,category: float) -> Color:
	var linear:=Color(r,g,b).srgb_to_linear()
	return Color(linear.r,linear.g,linear.b,category)

static func _hash01(s: float,salt: int) -> float:
	return float(posmod(hash(Vector2i(roundi(s),salt)),100003))/100003.0

## Absolute point, tangent and outward normal at chainage s of a piece.
static func _frame(piece: Dictionary,s: float) -> Dictionary:
	var t:=clampf((s-piece.s)/(piece.e-piece.s),0,1)
	var p: Vector3=piece.a.lerp(piece.b,t)
	var along: Vector3=(piece.b-piece.a);along.y=0;along=along.normalized()
	return {p=p,along=along,right=along.cross(Vector3.UP)}

static func _local(c,p: Vector3) -> Vector2:
	return Vector2(p.x-c.origin.x,p.z-c.origin.z)

## Ground height at a tile-local point. The chunk's own _ground also tests every water
## polygon of the tile (milliseconds a call in the backwaters); these details keep off
## water by the land-cover mask, where the two heights are the same.
static func _h(c,x: float,z: float) -> float:
	return c.geo.ground_at(c.origin.x+x,c.origin.z+z)

## Tile-local position of an absolute point (the tile's geometry is local).
static func _lv(c,p: Vector3) -> Vector3:
	return Vector3(p.x-c.origin.x,p.y,p.z-c.origin.z)

static func _on_bridge(geo,s: float,margin: float) -> bool:
	for k in [s-margin,s,s+margin]:
		if not geo.bridge_at(k).is_empty():return true
	return false

static func _near_station(geo,p: Vector3,margin: float) -> bool:
	return StationSites.contains(geo.station_sites,p.x,p.z,margin)

static func _track_clear(geo,p: Vector3,radius: float) -> bool:
	return geo.vegetation_clearance==null or geo.vegetation_clearance.clear(Vector2(p.x,p.z),radius)

## First point outwards from the alignment that keeps `radius` beyond every track's
## envelope (the outer track of a double line, loops, sidings); INF if none within reach.
static func _outer(geo,f: Dictionary,side: float,radius: float,reach: float=12.0) -> float:
	var d:=2.0
	while d<=reach:
		if _track_clear(geo,f.p+f.right*side*d,radius):return d
		d+=.25
	return INF

# --- culverts -------------------------------------------------------------

## Chainages where a mapped stream crosses the alignment of this tile.
static func _stream_crossings(c,pieces: Array) -> Array:
	var out:=[]
	for feature in c.tile_features:
		if feature.kind!="stream":continue
		for line in c._lines(feature.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1])+Vector2(c.origin.x,c.origin.z)
				var b:=Vector2(line[i][0],line[i][1])+Vector2(c.origin.x,c.origin.z)
				for piece in pieces:
					var hit=Geometry2D.segment_intersects_segment(a,b,Vector2(piece.a.x,piece.a.z),Vector2(piece.b.x,piece.b.z))
					if hit==null:continue
					var t:=(hit as Vector2).distance_to(Vector2(piece.a.x,piece.a.z))/maxf(.01,Vector2(piece.a.x,piece.a.z).distance_to(Vector2(piece.b.x,piece.b.z)))
					out.append(lerpf(piece.s,piece.e,t))
	return out

static func _culverts(c,piece: Dictionary,streams: Array,counts: Dictionary) -> void:
	var sites:=[]
	for s in streams:
		if s>=piece.s and s<piece.e:sites.append(s)
	for k in range(floori(piece.s/CULVERT_BIN),floori(piece.e/CULVERT_BIN)+1):
		if _hash01(k,71)>.82:continue
		var s:=(k+.15+.7*_hash01(k,72))*CULVERT_BIN
		if s<piece.s or s>=piece.e:continue
		var near_stream:=false
		for t in streams:near_stream=near_stream or absf(t-s)<60
		if not near_stream:sites.append(s)
	for s in sites:
		if _culvert(c,piece,s):
			counts.culverts+=1
			if OS.get_environment("TRAIN_GAME_TRACKSIDE_DEBUG")=="1":
				var p: Vector3=_frame(piece,s).p
				print("TRACKSIDE culvert s=%.0f xz:%.0f,%.0f" % [s,p.x,p.z])

## One culvert: both headwalls, or none if either side is blocked.
## Debug: where a detail was built (TRAIN_GAME_TRACKSIDE_DEBUG=1), for look.gd's xz: places.
static func _where(kind: String,s: float,piece: Dictionary) -> void:
	if OS.get_environment("TRAIN_GAME_TRACKSIDE_DEBUG")!="1":return
	var p: Vector3=piece.a+(piece.b-piece.a)*((s-piece.s)/(piece.e-piece.s))
	print("TRACKSIDE %s s=%.0f xz:%.0f,%.0f" % [kind,s,p.x,p.z])

## Debug tally of why a culvert site was refused (TRAIN_GAME_TRACKSIDE_DEBUG=1).
static func _no(c,reason: String) -> bool:
	if OS.get_environment("TRAIN_GAME_TRACKSIDE_DEBUG")=="1":
		var tally: Dictionary=c.root.get_meta("trackside_refusals",{})
		tally[reason]=int(tally.get(reason,0))+1
		c.root.set_meta("trackside_refusals",tally)
	return false

static func _culvert(c,piece: Dictionary,s: float) -> bool:
	var geo=c.geo
	if _on_bridge(geo,s,25):return _no(c,"bridge")
	var f:=_frame(piece,s)
	if _near_station(geo,f.p,60):return _no(c,"station")
	var length:=4.5+3.0*_hash01(s,73)
	var sides:=[]
	for side in [-1.0,1.0]:
		var d:=_outer(geo,f,side,CULVERT_CLEAR)
		if d==INF:return _no(c,"outer")
		# The whole wall (both ends) must keep clear of tracks, signals and boards.
		for e in [-length*.5,length*.5]:
			if not _track_clear(geo,f.p+f.right*side*d+f.along*e,CULVERT_CLEAR-.1):return _no(c,"ends")
		var local:=_local(c,f.p+f.right*side*(d+.2))
		if local.x<1 or local.y<1 or local.x>511 or local.y>511:return _no(c,"tile")
		for e in [-length*.5-1.0,0.0,length*.5+1.0]:
			if not c.occupancy.clear(_local(c,f.p+f.right*side*(d+.2)+f.along*e),1.0):return _no(c,"occupied")
		sides.append([side,d])
	var rail_y: float=f.p.y
	# Old rubble masonry or old concrete, both dark with damp.
	var masonry:=_hash01(s,74)<.45
	var tone:=_hash01(s,75)
	var stone:=_c(.44,.44,.40,PLAIN) if masonry else _c(.47,.46,.42,PLAIN)
	var mouths:=[]
	for pair in sides:
		var side: float=pair[0];var d: float=pair[1]
		var basis:=Basis(f.right*side,Vector3.UP,(f.right*side).cross(Vector3.UP))
		var face: Vector3=f.p+f.right*side*(d+.18)
		var local:=_local(c,face)
		var ground: float=_h(c,local.x,local.y)
		var outer_ground: float=_h(c,local.x+f.right.x*side*2.5,local.y+f.right.z*side*2.5)
		mouths.append([face+f.right*side*.2,f.right*side,outer_ground])
		# Between this track and the next one it would stand in the ballast: the water keeps its mouth
		# there, but nothing is drawn (Kovilpatti, 28 December 2026).
		var hidden:=track_behind(c,face)
		if c.root!=null:
			var walls: Array=c.root.get_meta("culvert_walls",[]);walls.append({at=face,drawn=not hidden});c.root.set_meta("culvert_walls",walls)
		if hidden:continue
		var top:=rail_y+.75
		var bottom:=minf(ground,outer_ground)-.35
		if top-bottom>6.0:bottom=top-6.0
		# The headwall (its body runs down the bank to the stream bed) and its coping.
		_headwall(c,face,f.along,f.right*-side,top,ground,bottom,length,masonry,tone,100+posmod(roundi(s)*2+int(side),397))
		# Its number: black on a patch of whitewash long grown grey, on the face towards the
		# track at the end the driver meets first.
		var plate: Vector3=face-f.right*side*.19+f.along*(-length*.5+.75)
		c.batch.box(KIND,_lv(c,Vector3(plate.x,top-.33,plate.z)),Vector3(.02,.30,.66),_c(.70,.69,.62,PLAIN),basis)
		c.batch.box(KIND,_lv(c,Vector3(plate.x-f.right.x*side*.012,top-.33,plate.z-f.right.z*side*.012)),Vector3(.02,.18,.46),_c(.09,.09,.09,PLAIN),basis)
		# A high bank: wing walls splay down it and the culvert mouth shows at the toe.
		# Not towards another line close by: the wings reach 2.6 m out, and between the
		# Walayar ghat's two lines they came 1.86 m from the other line's track at
		# Madukkarai (docs/lineside-clearance.md).
		var open:=true
		for q: Vector3 in [face+f.right*side*2.6,face+f.right*side*2.6-f.along*(length*.5+1.2),face+f.right*side*2.6+f.along*(length*.5+1.2)]:
			if not _track_clear(geo,q,0.0):open=false
		if open and rail_y-outer_ground>1.3:
			if OS.get_environment("TRAIN_GAME_TRACKSIDE_DEBUG")=="1":print("TRACKSIDE high culvert bank %.1f m xz:%.0f,%.0f" % [rail_y-outer_ground,face.x,face.z])
			for end in [-1.0,1.0]:
				var root: Vector3=face+f.along*end*length*.5
				var tip: Vector3=root+(f.right*side*2.2+f.along*end*1.2)
				var tip_local:=_local(c,tip)
				var tip_ground: float=_h(c,tip_local.x,tip_local.y)
				c.batch.beam(KIND,_lv(c,Vector3(root.x,(top-.4+bottom)*.5+.2,root.z)),_lv(c,Vector3(tip.x,tip_ground+.25,tip.z)),.3,stone,maxf(.6,(top-bottom)*.55))
			var mouth: Vector3=face+f.right*side*.2
			var mouth_y:=outer_ground+.35
			c.batch.box(KIND,_lv(c,Vector3(mouth.x,mouth_y,mouth.z)),Vector3(.06,.85,1.1),_c(.03,.03,.03,PLAIN),basis)
			# Damp, dark ground of the outfall channel.
			var channel: Vector3=face+f.right*side*2.4
			var channel_local:=_local(c,channel)
			c.batch.box(KIND,_lv(c,Vector3(channel.x,_h(c,channel_local.x,channel_local.y)+.03,channel.z)),Vector3(4.2,.06,1.0),_c(.12,.13,.10,PLAIN),basis)
			# The water out of it: a trickle in the dry, a brown torrent in spate
			# (game/geographic_water_surface.gd outfall(), the water shader's stream).
			preload("res://game/geographic_water_surface.gd").outfall(c,_local(c,mouth),_local(c,face+f.right*side*7.5))
	# Both mouths to the water (game/weather_water_culverts.gd): the lower is the outlet.
	if mouths.size()==2:preload("res://game/weather_water_culverts.gd").add_pair(mouths,rail_y)
	return true

## The body of a headwall and its coping, weathered as the walls along the line are (streaks under
## the coping, moss, a splashed foot): slots from 100 on in scenery_architecture.gdshader.
static func _headwall(c,face: Vector3,along: Vector3,toward: Vector3,top: float,ground: float,bottom: float,length: float,masonry: bool,tone: float,slot: int) -> void:
	const Pen:=preload("res://game/house_mesh.gd")
	var colour:=Color(.105,.110,.088,6.0/15.0) if masonry else Color(.255,.245,.205,13.0/15.0)
	var k:=lerpf(.70,1.05,tone);colour=Color(colour.r*k,colour.g*k,colour.b*k,colour.a)
	var cap:=Color(.17*k,.165*k,.14*k,13.0/15.0)
	var pen:=Pen.new(c.batch,Vector2.ZERO,Vector2(along.x,along.z),Vector2(-along.z,along.x))
	pen.slot=256.0*slot
	ground=minf(ground,top-.3)
	var at:=_lv(c,Vector3(face.x,ground,face.z))
	var high:=maxf(.3,top-ground);var foot:=maxf(0.0,top-high-bottom)
	var u:=PackedVector2Array([Vector2(pen.slot+high+foot,-foot),Vector2(pen.slot,high),Vector2(pen.slot,high),Vector2(pen.slot+high+foot,-foot)])
	var up:=Vector3.UP*high;var down:=Vector3.DOWN*foot
	for q in [[toward,along,.18,length*.5],[-toward,along,.18,length*.5],[along,toward,length*.5,.18],[-along,toward,length*.5,.18]]:
		var a: Vector3=at+q[0]*q[2]-q[1]*q[3];var b: Vector3=at+q[0]*q[2]+q[1]*q[3]
		pen.quad(a+down,a+up,b+up,b+down,q[0],colour,u,true)
	# The coping: 5 cm over the faces, 10 cm deep.
	var t:=PackedVector2Array([Vector2(pen.slot,high),Vector2(pen.slot,high),Vector2(pen.slot,high),Vector2(pen.slot,high)])
	var lid:=Vector3.UP*(high+.1);var l: Vector3=along*(length*.5+.05);var w:=toward*.23
	pen.quad(at-l+w+lid,at+l+w+lid,at+l-w+lid,at-l-w+lid,Vector3.UP,cap,t,true)
	for q in [[w,l],[-w,l],[l,w],[-l,w]]:
		pen.quad(at+q[0]-q[1]+up,at+q[0]-q[1]+lid,at+q[0]+q[1]+lid,at+q[0]+q[1]+up,(q[0] as Vector3).normalized(),cap,t,true)

# --- railway land boundary --------------------------------------------------

## Houses near the line in this tile (local centres), to back the compound walls onto.
static func _homes(c) -> Array:
	var out:=[]
	for residence in c.rendered_buildings:
		var centre: Vector2=residence.centre
		var absolute:=centre+Vector2(c.origin.x,c.origin.z)
		if c.geo.nearest_rail(absolute.x,absolute.y).distance<70:out.append(centre)
	return out

static func _home_near(homes: Array,local: Vector2,reach: float) -> bool:
	for h: Vector2 in homes:
		if h.distance_squared_to(local)<reach*reach:return true
	return false

## A house within 40 m of the wall at `p`, on the wall's own side of the line and behind it, and
## another within 80 m: one hut in a field has no wall along the line.
static func home_behind(c,p: Vector3) -> bool:
	var local:=_local(c,p)
	var wall: float=c.geo.nearest_rail(p.x,p.z).distance
	var beside:=false;var count:=0
	for h: Vector2 in c.get_meta("wall_homes",[]):
		var off:=h.distance_squared_to(local)
		if off>80.0*80.0 or off>40.0*40.0 and count>=1 and not beside:continue
		var q:=h+Vector2(c.origin.x,c.origin.z)
		if c.geo.nearest_rail(q.x,q.y).distance<wall+1.0:continue
		if _over_tracks(c,Vector2(p.x,p.z),q,wall):continue
		count+=1;beside=beside or off<=40.0*40.0
		if beside and count>=2:return true
	return false

## The way from a wall to a house crosses a track, so the wall would stand on the railway's own ground.
static func _over_tracks(c,from: Vector2,to: Vector2,wall: float) -> bool:
	var m:=(from+to)*.5
	if c.geo.nearest_rail(m.x,m.y).distance<=wall*.9:return true
	# (A track's envelope is 6.3 m wide.)
	var n:=ceili(from.distance_to(to)/5.0)
	for i in range(1,n):
		var q:=from.lerp(to,float(i)/n)
		if not _track_clear(c.geo,Vector3(q.x,0,q.y),0.0):return true
	return false

## Runs of compound wall or post-and-wire fence along one side of a piece.
static func _boundary(c,piece: Dictionary,side: float,homes: Array,counts: Dictionary,taken: Dictionary={}) -> void:
	var salt:=101 if side>0 else 211
	var run_points:=[]
	var run_style:=-1
	var run_id:=0
	var s:=ceilf(piece.s/STEP)*STEP
	while s<piece.e:
		var run:=floori(s/RUN)
		var roll:=_hash01(run,salt)
		var f:=_frame(piece,s)
		var d:=WALL_FROM+1.6*_hash01(run,salt+3)
		var point: Vector3=f.p+f.right*side*d
		var local:=_local(c,point)
		# Compound walls where homesteads back onto the line; the railway's own
		# post-and-wire fence on some open stretches; elsewhere hedges (the chunk's
		# boundary shrubs) or nothing.
		var style:=-1
		if _home_near(homes,local,48.0):style=0 if roll<.62 else (1 if roll<.9 else -1)
		elif roll<.3:style=2
		# Runs break for a gate, a path or a gap at their ends.
		var inside:=fposmod(s,RUN)
		if inside<3.0+12.0*_hash01(run,salt+1) or inside>RUN-3.0-9.0*_hash01(run,salt+2):style=-1
		if style>=0 and not _boundary_ok(c,point,s):style=-1
		if style!=run_style or run!=run_id:
			run_style=_settle(c,run_points,run_style,run_id,side)
			_emit(c,run_points,run_style,counts,run_id)
			_take(taken,run_points,run_style,roundi(s/STEP),side)
			run_points=[]
		run_style=style;run_id=run
		if style>=0:run_points.append(point)
		s+=STEP
	run_style=_settle(c,run_points,run_style,run_id,side)
	_emit(c,run_points,run_style,counts,run_id)
	_take(taken,run_points,run_style,roundi(s/STEP),side)

## What a run becomes where the real houses are mapped: a loose piece goes, and in Tamil Nadu's open
## country most walls are a fence on posts.
static func _settle(c,points: Array,style: int,run: int,side: float) -> int:
	if _loose(c,points,style):return -1
	if c.open.is_empty() or not style in [0,1] or points.is_empty() or _hash01(run,331+int(side))>FENCED or not dry_country(c,points[points.size()/2]):return style
	_drop(c,points);return 2

const FENCED := .85
## Tamil Nadu outside its towns: few houses about.
static func dry_country(c,p: Vector3) -> bool:
	var at:=Vector2(p.x,p.z)
	if not Tamil.tile_in_tn(c) or maxf(Tamil.country(c,at),Tamil.tn(c,at))<.5:return false
	if Towns.intensity(Towns._towns(c),at)>.25:return false
	var local:=_local(c,p);var near:=0
	for h: Vector2 in c.get_meta("wall_homes",[]):
		if h.distance_squared_to(local)<60.0*60.0:near+=1
	return near<9

static func _drop(c,points: Array) -> void:
	var gone: Dictionary=c.get_meta("walls_dropped",{})
	for p: Vector3 in points:gone[_spot(p)]=true
	c.set_meta("walls_dropped",gone)

## A wall of two panels is a loose piece in a field: where the real houses are mapped it goes, unless the
## next tile carries it on. Whoever repeats the rule hears so from _boundary_ok().
static func _loose(c,points: Array,style: int) -> bool:
	if c.open.is_empty() or not style in [0,1] or points.size()>3:return false
	for p: Vector3 in points:
		var local:=_local(c,p)
		if minf(minf(local.x,local.y),minf(512-local.x,512-local.y))<STEP:return false
	_drop(c,points)
	return true

static func _spot(p: Vector3) -> Vector2i:return Vector2i(roundi(p.x*4),roundi(p.z*4))

## Notes the steps of a run that was drawn: it ended one step before `next`.
static func _take(taken: Dictionary,points: Array,style: int,next: int,side: float) -> void:
	if style<0 or points.size()<3:return
	for i in points.size():taken[Vector2i(next-1-i,int(side))]=true

static func _boundary_ok(c,p: Vector3,s: float) -> bool:
	var geo=c.geo
	var local:=_local(c,p)
	if local.x<-STEP or local.y<-STEP or local.x>512+STEP or local.y>512+STEP:return false
	if _on_bridge(geo,s,20) or _near_station(geo,p,25):return false
	# The ghat's rock cuttings stand their faces a few metres out (game/ghat_earthworks.gd).
	if GhatWorks.in_rock_cut(s,6.0):return false
	if not _track_clear(geo,p,3.0):return false
	var lx:=clampf(local.x,0,511.9);var lz:=clampf(local.y,0,511.9)
	# "Road" and "building" are cells of 8 m: where the real houses are mapped, the exact outlines decide (below).
	if c._class_at(lx,lz) in ([2,4,5,8] if not c.open.is_empty() else [2,4,5,6,7,8]):return false
	if c._near_mapped_rail(local,6):return false
	if not c.occupancy.clear(local,1.4):return false
	# Where the real houses are mapped, a wall needs one of them behind it (a fence in open land does not).
	if not c.open.is_empty() and _home_near(c.get_meta("wall_homes",[]),local,48.0) and not home_behind(c,p):return false
	if c.get_meta("walls_dropped",{}).has(_spot(p)):return false
	for at: float in c.get_meta("wall_crossings",[]):
		if absf(at-s)<20.0:return false # who crosses must see the train
	# Not down a steep bank or a cutting face.
	var g: float=_h(c,local.x,local.y)
	if absf(g-p.y)>3.5:return false
	return c.open.is_empty() or not track_behind(c,p)

## Another track or a platform lies within 14 m on the far side: here is the railway's own ground, no boundary.
static func track_behind(c,p: Vector3) -> bool:
	var geo=c.geo
	var away:=Vector2(geo.nearest_rail(p.x+1,p.z).distance-geo.nearest_rail(p.x-1,p.z).distance,geo.nearest_rail(p.x,p.z+1).distance-geo.nearest_rail(p.x,p.z-1).distance)
	if away.length_squared()<.01:return true # half way between two tracks
	away=away.normalized()
	for t in [1.5,4.5,7.5,10.5,14.0]:
		if not _track_clear(geo,Vector3(p.x+away.x*t,0,p.z+away.y*t),0.0):return true
	return false

## Draws one run of points (absolute) as a wall or fence.
static func _emit(c,points: Array,style: int,counts: Dictionary,run: int) -> void:
	if style<0 or points.size()<3:return
	if not c.open.is_empty(): # for the check in tests/test_railway_walls.gd
		var drawn: Array=c.root.get_meta("old_boundary",[]);drawn.append(points);c.root.set_meta("old_boundary",drawn)
	var o:=Vector2(c.origin.x,c.origin.z)
	if style==2:
		_fence(c,points)
		counts.fences+=1
	else:
		_wall(c,points,style,run)
		counts.walls+=1

## A compound wall: level panels between pillars every 3 m, stepping with the ground,
## a coping on top. Laterite blocks (rust brown) or plastered and limewashed.
static func _wall(c,points: Array,style: int,run: int) -> void:
	var laterite:=style==0
	var colour: Color
	if laterite:colour=[_c(.60,.40,.30,PLAIN),_c(.54,.36,.27,PLAIN),_c(.64,.45,.34,PLAIN)][posmod(run,3)]
	# (Where the real houses are mapped it is the blocks game/railway_walls.gd builds with.)
	if laterite and not c.open.is_empty():colour=Color(.175*lerpf(.8,1.2,_hash01(run,317)),.080,.050,6.0/15.0)
	if not laterite:colour=[_c(.82,.76,.62,DISTEMPER),_c(.74,.68,.56,DISTEMPER),_c(.84,.74,.54,DISTEMPER),_c(.68,.64,.56,DISTEMPER)][posmod(run,4)]
	var cap:=Color(colour.r*.92,colour.g*.92,colour.b*.92,colour.a) if laterite else _c(.58,.56,.52,DISTEMPER)
	var plinth:=Color(colour.r*.62,colour.g*.62,colour.b*.55,colour.a)
	var height:=1.3+.4*_hash01(run,311)
	# Level panels 6 m long (the run's own points), a pillar at each end and one between:
	# pillars every 3 m for half the geometry of 3 m panels.
	var path:=_split(points,6.0)
	var ground:=[]
	for p: Vector3 in path:ground.append(_h(c,p.x-c.origin.x,p.z-c.origin.z))
	for i in range(1,path.size()):
		var a: Vector3=_lv(c,path[i-1]);var b: Vector3=_lv(c,path[i])
		var low: float=minf(ground[i-1],ground[i])-.25
		var top: float=maxf(ground[i-1],ground[i])+height
		var along:=(b-a);along.y=0
		var basis:=Basis.looking_at(along.normalized(),Vector3.UP)
		var mid:=(a+b)*.5
		c.batch.box(KIND,Vector3(mid.x,(low+top)*.5,mid.z),Vector3(.2,top-low,along.length()),colour,basis)
		# Damp, moss-dark foot (splashback of the monsoon).
		var foot: float=minf(ground[i-1],ground[i])+.3
		c.batch.box(KIND,Vector3(mid.x,(low+foot)*.5,mid.z),Vector3(.22,foot-low,along.length()),plinth,basis)
		c.batch.box(KIND,Vector3(mid.x,top+.04,mid.z),Vector3(.28,.08,along.length()),cap,basis)
		var post_top:=top+.12
		var post_low: float=ground[i]-.25
		c.batch.box(KIND,Vector3(b.x,(post_low+post_top)*.5,b.z),Vector3(.3,post_top-post_low,.3),cap,basis)
		var mid_low: float=(ground[i-1]+ground[i])*.5-.25
		c.batch.box(KIND,Vector3(mid.x,(mid_low+post_top)*.5,mid.z),Vector3(.3,post_top-mid_low,.3),cap,basis)
	var first: Vector3=_lv(c,path[0])
	var start_top: float=ground[0]+height+.12
	c.batch.box(KIND,Vector3(first.x,(ground[0]-.25+start_top)*.5,first.z),Vector3(.3,start_top-ground[0]+.25,.3),cap)

## Points every `spacing` m along a polyline (its own points kept at the ends).
static func _split(points: Array,spacing: float) -> Array:
	var path:=[]
	for i in range(1,points.size()):
		var a: Vector3=points[i-1];var b: Vector3=points[i]
		var n:=maxi(1,roundi(a.distance_to(b)/spacing))
		for k in n:path.append(a.lerp(b,k/float(n)))
	path.append(points[-1])
	return path

## The railway's boundary fence: precast concrete posts every 3 m with three strands
## of barbed wire (thin ribbons, read as a line beyond some 40 m).
static func _fence(c,points: Array) -> void:
	var post:=_c(.70,.70,.66,PLAIN)
	var wire:=_c(.20,.19,.18,PLAIN)
	var feet:=[]
	for p: Vector3 in _split(points,3.0):
		var local:=Vector3(p.x-c.origin.x,0,p.z-c.origin.z)
		local.y=_h(c,local.x,local.z)
		c.batch.box(KIND,local+Vector3(0,.6,0),Vector3(.12,1.5,.12),post)
		feet.append(local)
	for i in range(1,feet.size()):
		var a: Vector3=feet[i-1];var b: Vector3=feet[i]
		var n:=(b-a).cross(Vector3.UP).normalized()
		for h in [.5,.85,1.2]:
			var lift:=Vector3(0,h,0);var w:=Vector3(0,.025,0)
			c.batch.quad(KIND,a+lift,b+lift,b+lift+w,a+lift+w,n,wire)
			c.batch.quad(KIND,b+lift,a+lift,a+lift+w,b+lift+w,-n,wire)

# --- relay huts at level crossings -------------------------------------------

const ROAD_CLASSES := ["trunk","primary","secondary","tertiary","residential","unclassified","service","living_street"]

## Roads that cross the running line at grade in this tile: {s, piece}.
static func _road_crossings(c,pieces: Array) -> Array:
	var out:=[]
	for feature in c.tile_features:
		if feature.kind!="road":continue
		var tags: Dictionary=feature.tags
		if tags.get("highway","") not in ROAD_CLASSES:continue
		if tags.get("bridge","no")!="no" or tags.get("tunnel","no")!="no" or float(tags.get("layer","0"))!=0:continue
		for line in c._lines(feature.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1])+Vector2(c.origin.x,c.origin.z)
				var b:=Vector2(line[i][0],line[i][1])+Vector2(c.origin.x,c.origin.z)
				for piece in pieces:
					var pa:=Vector2(piece.a.x,piece.a.z);var pb:=Vector2(piece.b.x,piece.b.z)
					var hit=Geometry2D.segment_intersects_segment(a,b,pa,pb)
					if hit==null:continue
					var s: float=lerpf(piece.s,piece.e,(hit as Vector2).distance_to(pa)/maxf(.01,pa.distance_to(pb)))
					# A road through the joint of two pieces hits both: one crossing.
					if out.any(func(o):return absf(o.s-s)<10.0):continue
					out.append({s=s,piece=piece})
	return out

## An interlocked crossing's relay hut: a small flat-roofed brick hut beside the line,
## 22-34 m along from the road, cream with a brown dado, steel door, louvred vent.
static func _hut(c,crossing: Dictionary) -> bool:
	var geo=c.geo
	var s0: float=crossing.s
	if _hash01(s0,501)>.7 or _on_bridge(geo,s0,30) or _near_station(geo,crossing.piece.a,40):return false
	var along:=(1.0 if _hash01(s0,502)<.5 else -1.0)*(22.0+12.0*_hash01(s0,503))
	var s:=s0+along
	var piece: Dictionary=crossing.piece
	var f:=_frame(piece,s)
	# The piece's line, extended past its ends (the hut may stand beyond them).
	f.p=piece.a+(piece.b-piece.a)*((s-piece.s)/(piece.e-piece.s))
	var side:=-1.0 if _hash01(s0,504)<.5 else 1.0
	var d:=_outer(geo,f,side,2.4,16.0)
	if d==INF:return false
	var centre: Vector3=f.p+f.right*side*(d+1.4)
	var local:=_local(c,centre)
	if local.x<4 or local.y<4 or local.x>508 or local.y>508:return false
	for corner in [Vector2(1.6,1.3),Vector2(-1.6,1.3),Vector2(1.6,-1.3),Vector2(-1.6,-1.3)]:
		var q: Vector3=centre+f.along*corner.x+f.right*corner.y
		if not _track_clear(geo,q,2.0) or not c.occupancy.clear(_local(c,q),1.0):return false
	if c._class_at(local.x,local.y) in [4,5,8]:return false
	var g: float=_h(c,local.x,local.y)
	if absf(g-f.p.y)>2.5:return false
	var basis:=Basis(f.right*side,Vector3.UP,(f.right*side).cross(Vector3.UP))
	var o:=_lv(c,Vector3(centre.x,g,centre.z))
	var wall:=_c(.86,.80,.62,DISTEMPER);var dado:=_c(.45,.27,.18,PLAIN)
	c.batch.box(KIND,o+Vector3(0,.15,0),Vector3(2.9,.5,3.5),_c(.55,.55,.52,PLAIN),basis)       # plinth
	c.batch.box(KIND,o+Vector3(0,1.75,0),Vector3(2.6,2.7,3.2),wall,basis)                     # walls
	c.batch.box(KIND,o+Vector3(0,.85,0),Vector3(2.62,.9,3.22),dado,basis)                     # dado
	c.batch.box(KIND,o+Vector3(0,3.18,0),Vector3(3.1,.16,3.7),_c(.62,.61,.58,PLAIN),basis)    # roof slab
	# Door on the side away from the track, a louvred vent towards it.
	c.batch.box(KIND,o+basis*Vector3(1.31,1.2,.4),Vector3(.04,2.0,.95),_c(.30,.33,.33,PLAIN),basis)
	c.batch.box(KIND,o+basis*Vector3(-1.31,2.3,0),Vector3(.04,.45,.8),_c(.18,.18,.17,PLAIN),basis)
	return true

# --- material on the cess ---------------------------------------------------

static func _cess(c,piece: Dictionary,counts: Dictionary) -> void:
	var geo=c.geo
	for k in range(floori(piece.s/CESS_BIN),floori(piece.e/CESS_BIN)+1):
		for item in 2:
			if _hash01(k,401+item)>(.55 if item==0 else .45):continue
			var s:=(k+.1+.8*_hash01(k,411+item))*CESS_BIN
			if s<piece.s or s>=piece.e or _on_bridge(geo,s,20):continue
			var f:=_frame(piece,s)
			var side:=-1.0 if _hash01(k,421+item)<.5 else 1.0
			if item==0:
				if _stack(c,f,side,s):
					counts.stacks+=1
					_where("stack",s,piece)
			elif _rails(c,f,side,s):
				counts.rails+=1
				_where("rails",s,piece)

## A stack of concrete sleepers (2.75 m, laid along the track) on timber packing.
static func _stack(c,f: Dictionary,side: float,s: float) -> bool:
	var geo=c.geo
	var d:=_outer(geo,f,side,2.2,14.0)
	if d==INF:return false
	var centre: Vector3=f.p+f.right*side*(d+.9)
	for e in [-1.6,1.6]:
		if not _track_clear(geo,centre+f.along*e,2.0):return false
	var local:=_local(c,centre)
	if local.x<3 or local.y<3 or local.x>509 or local.y>509 or not c.occupancy.clear(local,2.0):return false
	if c._class_at(local.x,local.y) in [4,5]:return false
	var g: float=minf(_h(c,local.x,local.y),f.p.y+.1)
	var basis:=Basis(f.right,Vector3.UP,f.right.cross(Vector3.UP))
	var layers:=4+int(5*_hash01(s,431))
	var wide:=4+int(4*_hash01(s,432))
	var y:=g
	for layer in layers:
		# Packing pieces across the stack, then a layer of sleepers side by side.
		for e in [-.9,.9]:
			c.batch.box(KIND,Vector3(centre.x,y+.04,centre.z)+f.along*e-Vector3(c.origin.x,0,c.origin.z),Vector3(wide*.3+.1,.08,.1),_c(.30,.22,.14,PLAIN),basis)
		y+=.08
		var shade:=.62+.06*_hash01(s+layer,433)
		c.batch.box(KIND,Vector3(centre.x,y+.11,centre.z)-Vector3(c.origin.x,0,c.origin.z),Vector3(wide*.3,.22,2.75),_c(shade,shade*.99,shade*.94,PLAIN),basis)
		y+=.22
	return true

## Released rails (13 m) lying in the cess beside the track, rusty brown.
static func _rails(c,f: Dictionary,side: float,s: float) -> bool:
	var geo=c.geo
	var d:=_outer(geo,f,side,.7,10.0)
	if d==INF:return false
	var count:=2+int(3*_hash01(s,441))
	for k in count:
		var offset:=d+.25+k*.32
		var a: Vector3=f.p+f.right*side*offset-f.along*6.5
		var b: Vector3=f.p+f.right*side*offset+f.along*6.5
		if not _track_clear(geo,a,.6) or not _track_clear(geo,b,.6):return false
		for q: Vector3 in [a,(a+b)*.5,b]:
			var lq:=_local(c,q)
			if lq.x<0 or lq.y<0 or lq.x>512 or lq.y>512 or not c.occupancy.clear(lq,1.0):return false
	for k in count:
		var offset:=d+.25+k*.32
		var shift:=(_hash01(s+k,442)-.5)*2.0
		var a: Vector3=f.p+f.right*side*offset+f.along*(shift-6.5)
		var b: Vector3=f.p+f.right*side*offset+f.along*(shift+6.5)
		var la:=_local(c,a);var lb:=_local(c,b)
		if la.x<0 or la.y<0 or la.x>512 or la.y>512:return false
		var ya: float=minf(_h(c,la.x,la.y),f.p.y)+.08;var yb: float=minf(_h(c,lb.x,lb.y),f.p.y)+.08
		c.batch.beam(KIND,Vector3(la.x,ya,la.y),Vector3(lb.x,yb,lb.y),.14,_c(.33,.20,.13,PLAIN),.16)
	return true
