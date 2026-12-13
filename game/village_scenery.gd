extends RefCounted
## Kerala village and roadside life seen from the train (docs/village-scenery.md):
## - backyards: washing lines with clothes, a washing stone and tap, firewood under a
##   tin sheet with husks drying, a tank on its stand and a tarpaulin heap, a lean-to
##   shed, laterite and sand for an extension: beside and behind the houses, on the
##   side they turn to the railway, never in front of the gate;
## - empty plots along the lanes: now and then a concrete house going up;
## - the lanes near the line: petty shops with their boards, bus waiting sheds, an
##   auto stand, a kurishupalli or a wayside shrine, a lottery seller's umbrella, the
##   panchayat tap, a pole transformer, festoons of plain flags across a junction;
## - hoardings facing the line near the towns.
## Reconstruction, not survey. Every place is decided from absolute map metres (a
## hash of absolute positions, never the chunk's random sequence), on dry clear ground
## wholly inside the tile, outside the railway's boundary (16 m and more from the line),
## clear of roads, buildings, walls, poles, water and station sites. Models are drawn as
## MultiMesh batches with short ranges, signs and flags in two small merged meshes
## without shadows. Called from geographic_scenery_chunk.gd before the tile's merged
## geometry is finished; the chunk's planting and life then keep clear of these.
const Budget := preload("res://game/railway_render_budget.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const Homesteads := preload("res://game/kerala_homesteads.gd")
const Towns := preload("res://game/kerala_towns.gd")
const Tamil := preload("res://game/tamil_towns.gd")
const Kerala := preload("res://game/kerala_scenery.gd")
const Signs := preload("res://game/village_signs.gd")
const MeshBuilder := preload("res://game/geographic_mesh.gd")
const Cells := preload("res://game/spatial_batches.gd")
const Details := preload("res://game/trackside_details.gd")

## Every model this module places: visibility range (m) and whether it casts a shadow.
const KINDS := {
	"village_yard_wash":[240.0,false],"village_yard_line":[240.0,false],"village_yard_fuel":[240.0,false],
	"village_yard_tank":[300.0,false],"village_shed":[320.0,true],"village_materials":[240.0,false],
	"village_halfbuilt":[600.0,true],"village_hoarding":[750.0,true],"village_kurishupalli":[420.0,true],
	"village_shrine":[320.0,false],"village_petty_shop":[400.0,true],"village_bus_shed":[420.0,true],
	"village_lottery":[220.0,false],"village_public_tap":[200.0,false],"village_transformer":[500.0,false],
	"village_dump":[220.0,false],"village_litter":[130.0,false]}
const YARD_KINDS := ["village_yard_wash","village_yard_line","village_yard_fuel","village_yard_tank","village_shed","village_materials"]
const YARD_WEIGHTS := [.22,.17,.22,.15,.14,.10]
const MIN_RAIL := 16.5      # the homesteads' and the railway's boundary stands 12-13.6 m out
const YARD_REACH := 140.0   # backyards further from the line are not dressed
const ROAD_REACH := 160.0
const MAX_YARDS := 140
const MAX_ROADSIDE := 60
const MAX_HOARDINGS := 4
const SIGN_RANGE := 300.0
static var DISABLED := OS.get_environment("TRAIN_GAME_NO_VILLAGE")=="1" # before/after pictures
static var PROFILE := OS.get_environment("TRAIN_GAME_VILLAGE_PROFILE")=="1"

static func _h(a: float, b: float, salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(a*4.0),roundi(b*4.0),salt)),100000))/100000.0

## Main thread, before the tile builders start (scenery_library.prepare_impostors):
## read the models and make the sign material, so builders only read shared data.
static func prepare(library) -> void:
	for kind in KINDS:
		if library.catalog.has(kind):library.asset(kind)
	var signs:=Signs.material()
	if signs!=null:library.finishes["village_sign"]=signs
	preload("res://game/world_motion.gd").dress_village(library) # agent motion: washing swings, pennants flutter (docs/world-motion.md)

## Everything for one detailed tile. Returns counts (also kept as root meta "village").
static func add(c) -> Dictionary:
	var counts:={yards=0,building=0,roadside=0,hoardings=0,festoons=0,wall_ads=0,wall_paint=0,litter=0,dumps=0}
	if DISABLED:return counts
	var began:=Time.get_ticks_usec()
	var plan:=plan(c,counts)
	counts.plan_ms=(Time.get_ticks_usec()-began)/1000.0
	_draw(c,plan)
	preload("res://game/world_motion.gd").tile(c,plan) # agent motion: lamps, kitchen smoke, dawn mist (docs/world-motion.md)
	counts.ms=(Time.get_ticks_usec()-began)/1000.0
	if c.root!=null:
		c.root.set_meta("village",counts)
		# One place of each kind (absolute x, z), for tools/village_probe.gd and look pictures.
		var sample:={}
		for item in plan:
			if item.has("at") and not sample.has(item.kind):sample[item.kind]=Vector2(item.at.x+c.origin.x,item.at.z+c.origin.z)
			elif item.has("a") and item.a is Vector3 and not sample.has(item.kind):sample[item.kind]=Vector2(item.a.x+c.origin.x,item.a.z+c.origin.z)
			elif item.has("a") and item.a is Vector2 and not sample.has(item.kind):sample[item.kind]=item.a+Vector2(c.origin.x,c.origin.z)
		c.root.set_meta("village_sample",sample)
	return counts

## The placements for one tile, without drawing anything:
## [{kind, at: Vector3 (tile-local), angle, ring: PackedVector2Array, signs: [...], ...}].
## Registers each footprint in the tile's occupancy as it goes.
static func plan(c, counts: Dictionary={}) -> Array:
	for key in ["yards","building","roadside","hoardings","festoons","wall_ads","wall_paint","litter","dumps"]:if not counts.has(key):counts[key]=0
	var out:=[]
	# First, while the occupancy is as trackside_details.gd saw it: its walls' paint.
	var t:=Time.get_ticks_usec()
	_wall_paint(c,out,counts)
	var t1:=Time.get_ticks_usec()
	_building_plots(c,out,counts)
	var t2:=Time.get_ticks_usec()
	_yards(c,out,counts)
	var t3:=Time.get_ticks_usec()
	_roadside(c,out,counts)
	var t4:=Time.get_ticks_usec()
	_hoardings(c,out,counts)
	var t5:=Time.get_ticks_usec()
	_verge(c,out,counts)
	if PROFILE:print("VILLAGE_MS walls %.1f plots %.1f yards %.1f roads %.1f hoardings %.1f verge %.1f" % [(t1-t)/1000.0,(t2-t1)/1000.0,(t3-t2)/1000.0,(t4-t3)/1000.0,(t5-t4)/1000.0,(Time.get_ticks_usec()-t5)/1000.0])
	return out

# --- the ground test ---------------------------------------------------------------

## Footprint of `kind` at local `p`, model front (-Z) facing `facing`; margin added.
static func _ring(c, kind: String, p: Vector2, facing: Vector2, margin: float=.3) -> PackedVector2Array:
	var e: Dictionary=c.assets.catalog.get(kind,{})
	var lo: Array=e.get("godot_min",[-1,0,-1]);var hi: Array=e.get("godot_max",[1,1,1])
	var z_axis:=-facing.normalized() # model +Z in the plane
	var x_axis:=Vector2(z_axis.y,-z_axis.x)
	var ring:=PackedVector2Array()
	for corner in [Vector2(lo[0]-margin,lo[2]-margin),Vector2(hi[0]+margin,lo[2]-margin),Vector2(hi[0]+margin,hi[2]+margin),Vector2(lo[0]-margin,hi[2]+margin)]:
		ring.append(p+x_axis*corner.x+z_axis*corner.y)
	return ring

## Model rotation about Y for its front (-Z) to face `facing` (a local direction).
static func angle_for(facing: Vector2) -> float:
	return atan2(-facing.x,-facing.y)

## Ground height for a footprint if it may stand there, else NAN.
static func _ground(c, ring: PackedVector2Array, min_rail: float=MIN_RAIL, max_fall: float=.5, classes: Array=[2,4,5,8]) -> float:
	var origin:=Vector2(c.origin.x,c.origin.z)
	var centre:=Vector2.ZERO
	for p in ring:
		if p.x<2 or p.y<2 or p.x>510 or p.y>510:return NAN
		if c._class_at(p.x,p.y) in classes:return NAN
		centre+=p/ring.size()
	if c._class_at(centre.x,centre.y) in classes:return NAN
	if not c.occupancy.clear_polygon(ring,.1):return NAN
	if not c.mapped_road_clearance.clear_polygon(ring,.25):return NAN
	if not c.mapped_rail_clearance.clear_polygon(ring,8.0):return NAN
	var absolute:=centre+origin
	var radius:=0.0
	for p in ring:radius=maxf(radius,p.distance_to(centre))
	# One look at the centre settles most footprints; the corners only near the line.
	if c.geo.nearest_rail(absolute.x,absolute.y).distance-radius<min_rail+1.0:
		for p in ring:
			var a:=p+origin
			if c.geo.nearest_rail(a.x,a.y).distance<min_rail:return NAN
	if StationSites.contains(c.geo.station_sites,absolute.x,absolute.y,radius+4):return NAN
	if c.get("road_water")!=null:
		if c.road_water.wet(centre):return NAN
	else:
		for water in c.water_levels:
			for p in [centre]+Array(ring):
				if c._inside(p,water.geometry):return NAN
	if c.geo.vegetation_clearance!=null:
		var envelope:=PackedVector2Array()
		for p in ring:envelope.append(p+origin)
		if not c.geo.vegetation_clearance.clear_polygon(envelope,.3):return NAN
	var low:=INF;var high:=-INF
	# geo.ground_at, not the chunk's _ground: that one tests every water polygon of the
	# tile (milliseconds a call in the backwaters); water is ruled out above.
	# The centre and two opposite corners (each sample grades the railway's earthworks).
	for p in [centre,ring[0],ring[2]]:
		var y: float=c.geo.ground_at(p.x+origin.x,p.y+origin.y)
		if not is_finite(y):return NAN
		low=minf(low,y);high=maxf(high,y)
	if high-low>max_fall:return NAN
	return low+(high-low)*.35

static func _take(c, out: Array, kind: String, p: Vector2, facing: Vector2, y: float, ring: PackedVector2Array, extra: Dictionary={}) -> Dictionary:
	var item:={kind=kind,at=Vector3(p.x,y,p.y),angle=angle_for(facing),facing=facing,ring=ring}
	item.merge(extra)
	out.append(item)
	c.occupancy.add_polygon(ring,.2,"village_%s_%d_%d" % [kind,roundi(p.x+c.origin.x),roundi(p.y+c.origin.z)])
	return item

## Unit vector from local p toward the nearest running line (by the distance's gradient).
static func _to_rail(c, p: Vector2) -> Vector2:
	var a:=p+Vector2(c.origin.x,c.origin.z)
	var dx: float=c.geo.nearest_rail(a.x+1,a.y).distance-c.geo.nearest_rail(a.x-1,a.y).distance
	var dz: float=c.geo.nearest_rail(a.x,a.y+1).distance-c.geo.nearest_rail(a.x,a.y-1).distance
	var g:=-Vector2(dx,dz)
	return g.normalized() if g.length()>.01 else Vector2.ZERO

static func _tamil(c, absolute: Vector2) -> bool:
	return Tamil.country(c,absolute)>.5 or Tamil.tn(c,absolute)>.5

# --- backyards ---------------------------------------------------------------------

static func _yards(c, out: Array, counts: Dictionary) -> void:
	var origin:=Vector2(c.origin.x,c.origin.z)
	for residence in c.rendered_buildings:
		if counts.yards>=MAX_YARDS:return
		if residence.detail.is_empty() or residence.detail.get("landmark",false):continue
		if str(residence.get("tags",{}).get("source",""))=="village":continue
		var centre: Vector2=residence.centre
		var absolute:=centre+origin
		var rail: float=c.geo.nearest_rail(absolute.x,absolute.y).distance
		if rail>YARD_REACH or rail<MIN_RAIL+4:continue
		var tamil:=_tamil(c,absolute)
		# House axes from its footprint; the front is the side towards its lane.
		var ring: PackedVector2Array=residence.ring
		if ring.size()<3:continue
		var edge:=(ring[1]-ring[0]).normalized()
		var front: Vector2=residence.detail.get("front",Vector2.ZERO)
		# The fitted model faces its road (geographic_building_layout.gd: -Z = -cross axis).
		if front.is_zero_approx() and residence.detail.has("angle"):
			var a: float=residence.detail.angle;front=Vector2(-sin(a),-cos(a))
		if front.is_zero_approx():front=Kerala.frontage(c,centre,c.tile_features)
		var toward:=_to_rail(c,centre)
		var axes:=[edge,-edge,edge.orthogonal(),-edge.orthogonal()]
		# Turned to the line first; never the front (the gate and the lane).
		axes.sort_custom(func(a,b):return a.dot(toward)>b.dot(toward))
		var seed:=_h(absolute.x,absolute.y,701)
		var wanted:=1 if seed<.55 else (2 if seed<.93 else 0)
		if rail<60:wanted=maxi(wanted,1)
		var placed:=0
		for k in axes.size():
			if placed>=wanted:break
			var dir: Vector2=axes[k]
			if not front.is_zero_approx() and dir.dot(front.normalized())>.6:continue
			var reach:=0.0
			for v in ring:reach=maxf(reach,(v-centre).dot(dir))
			var side_extent:=0.0
			for v in ring:side_extent=maxf(side_extent,absf((v-centre).dot(dir.orthogonal())))
			var kind:=_yard_kind(_h(absolute.x+k,absolute.y,709),tamil)
			var e: Dictionary=c.assets.catalog.get(kind,{})
			if e.is_empty():continue
			var depth: float=float(e.godot_max[2]) # its back edge, towards the house
			# Along the wall, a little to one side; a few metres out from it.
			var slide:=(_h(absolute.x,absolute.y+k,719)-.5)*side_extent*1.2
			var gap:=lerpf(1.6,4.5,_h(absolute.y,absolute.x+k,727))
			var p:=centre+dir*(reach+gap+depth)+dir.orthogonal()*slide
			# Front of the vignette away from the house (towards the line).
			var r:=_ring(c,kind,p,dir)
			var y:=_ground(c,r)
			if not is_finite(y):
				p=centre+dir*(reach+gap+depth)
				r=_ring(c,kind,p,dir);y=_ground(c,r)
				if not is_finite(y):continue
			_take(c,out,kind,p,dir,y,r)
			placed+=1;counts.yards+=1

static func _yard_kind(roll: float, tamil: bool) -> String:
	var weights:=YARD_WEIGHTS.duplicate()
	if tamil:weights[2]=0.0 # no husk heaps in the dry country
	var total:=0.0
	for w in weights:total+=w
	var t:=roll*total
	for i in weights.size():
		t-=weights[i]
		if t<=0:return YARD_KINDS[i]
	return YARD_KINDS[0]

# --- empty plots: a house going up ------------------------------------------------

static func _building_plots(c, out: Array, counts: Dictionary) -> void:
	var origin:=Vector2(c.origin.x,c.origin.z)
	for feature in c.tile_features:
		if feature.kind!="road":continue
		var tags: Dictionary=feature.tags
		var half: float=Homesteads.LANES.get(tags.get("highway",""),-1.0)
		if half<0 or tags.get("bridge","no")!="no" or tags.get("tunnel","no")!="no":continue
		for line in c._lines(feature.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				var length:=a.distance_to(b)
				if length<12:continue
				var along:=(b-a)/length;var normal:=Vector2(-along.y,along.x)
				# The homesteads' own plot lattice: the empty plots are theirs to leave.
				var first:=ceilf((a+origin).dot(along)/Homesteads.SPACING)*Homesteads.SPACING
				var t:=first-(a+origin).dot(along)
				while t<length:
					var at:=a+along*t;var abs_at:=at+origin
					t+=Homesteads.SPACING
					if c.geo.nearest_rail(abs_at.x,abs_at.y).distance>ROAD_REACH:continue
					for side in [-1,1]:
						if Homesteads._hash01(abs_at.x,abs_at.y,side)>=.22:continue # a house stands there
						var roll:=_h(abs_at.x,abs_at.y,side*733)
						if roll>.34 or _tamil(c,abs_at):continue
						var out_dir: Vector2=normal*side
						var kind:="village_halfbuilt" if roll<.2 else "village_materials"
						var e: Dictionary=c.assets.catalog.get(kind,{})
						if e.is_empty():continue
						var depth: float=-float(e.godot_min[2]) # its front edge, towards the lane
						var p:=at+out_dir*(half+lerpf(3.5,6.5,_h(abs_at.y,abs_at.x,side*739))+depth)
						var r:=_ring(c,kind,p,-out_dir,.6)
						var y:=_ground(c,r,30.0 if kind=="village_halfbuilt" else MIN_RAIL,.9)
						if not is_finite(y):continue
						_take(c,out,kind,p,-out_dir,y,r)
						counts.building+=1

# --- lanes near the line --------------------------------------------------------------

const ROAD_SLOT := 38.0
static func _roadside(c, out: Array, counts: Dictionary) -> void:
	var origin:=Vector2(c.origin.x,c.origin.z)
	var towns: Array=Towns._towns(c)
	var junctions:=_junctions(c)
	for feature in c.tile_features:
		if counts.roadside>=MAX_ROADSIDE:return
		if feature.kind!="road":continue
		var tags: Dictionary=feature.tags
		var highway: String=tags.get("highway","")
		var half: float=Homesteads.LANES.get(highway,-1.0)
		if half<0 or highway in ["track","service"] or tags.get("bridge","no")!="no" or tags.get("tunnel","no")!="no":continue
		var big: bool=highway in ["tertiary","secondary","primary","trunk","unclassified"]
		for line in c._lines(feature.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				var length:=a.distance_to(b)
				if length<8:continue
				var along:=(b-a)/length;var normal:=Vector2(-along.y,along.x)
				var first:=ceilf((a+origin).dot(along)/ROAD_SLOT)*ROAD_SLOT
				var t:=first-(a+origin).dot(along)
				while t<length:
					var at:=a+along*t;var abs_at:=at+origin
					t+=ROAD_SLOT
					var rail: float=c.geo.nearest_rail(abs_at.x,abs_at.y).distance
					if rail>ROAD_REACH or rail<MIN_RAIL:continue
					if _tamil(c,abs_at) or Towns.claims(c,abs_at,highway):continue
					var near_junction:=false
					for j: Vector2 in junctions:
						if j.distance_squared_to(at)<28.0*28.0:near_junction=true;break
					var town:=Towns.intensity(towns,abs_at)
					# Plain flags strung across the road near a junction (a festival, a wedding): two
					# bamboo poles just off the shoulders, a few metres along from the slot's own pitch.
					if near_junction and _h(abs_at.y,abs_at.x,773)<.45:
						var fat:=at+along*5.0
						var fa:=fat+normal*(half+1.35);var fb:=fat-normal*(half+1.35)
						var fits:=true
						for q: Vector2 in [fa,fb]:
							if q.x<1 or q.y<1 or q.x>511 or q.y>511 or not c.occupancy.clear(q,.25) or c.geo.nearest_rail(q.x+origin.x,q.y+origin.y).distance<MIN_RAIL:fits=false
						if fits:
							out.append({kind="festoon",a=fa,b=fb,seed=_h(abs_at.x,abs_at.y,777)})
							c.occupancy.add_road(fa,fa,.3);c.occupancy.add_road(fb,fb,.3)
							counts.festoons+=1
					var chance:=(.55 if near_junction else .16)+town*.3
					var roll:=_h(abs_at.x,abs_at.y,743)
					if roll>chance:continue
					var side:=1 if _h(abs_at.y,abs_at.x,751)<.5 else -1
					var kind:=_road_kind(_h(abs_at.x,abs_at.y,757),big,near_junction)
					if kind.is_empty():continue
					var e: Dictionary=c.assets.catalog.get(kind,{})
					if e.is_empty():continue
					var depth: float=-float(e.godot_min[2]) # its front edge, towards the road
					# Built up to the road edge (shops, sheds) or a step back (shrines).
					var setback:=1.5 if kind in ["village_petty_shop","village_bus_shed","village_lottery","village_public_tap"] else 2.4
					# The side the hash picks, else the other (a house may stand there).
					var out_dir:=Vector2.ZERO;var p:=Vector2.ZERO;var r:=PackedVector2Array();var y:=NAN
					for s in [side,-side]:
						out_dir=normal*float(s)
						p=at+out_dir*(half+setback+depth)
						r=_ring(c,kind,p,-out_dir,.25)
						y=_ground(c,r,MIN_RAIL+2.0,.6)
						if is_finite(y):break
					if not is_finite(y):continue
					var extra:={}
					if kind=="village_petty_shop":extra.board=Signs.SHOP_BOARDS[int(_h(abs_at.x,abs_at.y,761)*97.0)%Signs.SHOP_BOARDS.size()]
					elif kind=="village_bus_shed":extra.board=Signs.BUS_SHED
					_take(c,out,kind,p,-out_dir,y,r,extra)
					counts.roadside+=1
					# Autos waiting by a shop or shed near a junction, under their board.
					if near_junction and big and kind in ["village_petty_shop","village_bus_shed"] and _h(abs_at.x,abs_at.y,769)<.45:
						_auto_stand(c,out,at,along,out_dir,half,abs_at,counts)

static func _road_kind(roll: float, big: bool, junction: bool) -> String:
	var table:=[["village_petty_shop",.34],["village_shrine",.12],["village_kurishupalli",.11],["village_public_tap",.10],["village_lottery",.08],["village_transformer",.10],["village_bus_shed",.15 if big else .03]]
	if not junction:table[4][1]=.03
	var total:=0.0
	for row in table:total+=row[1]
	var t:=roll*total
	for row in table:
		t-=row[1]
		if t<=0:return row[0]
	return ""

static func _auto_stand(c, out: Array, at: Vector2, along: Vector2, out_dir: Vector2, half: float, abs_at: Vector2, counts: Dictionary) -> void:
	var n:=2+int(_h(abs_at.x,abs_at.y,781)*3.0)
	var start:=at+along*7.0+out_dir*(half+2.7)
	var placed:=0
	for k in n:
		var p:=start+along*(k*1.9)
		var ring:=PackedVector2Array([p+along*-.8+out_dir*-1.4,p+along*.8+out_dir*-1.4,p+along*.8+out_dir*1.4,p+along*-.8+out_dir*1.4])
		var y:=_ground(c,ring,MIN_RAIL+2.0,.4)
		if not is_finite(y):break
		# Nose to the road, as autos park at a stand.
		_take(c,out,"auto_rickshaw",p,-out_dir,y,ring)
		placed+=1
	if placed>=2:
		var post:=start-along*1.4
		var y: float=c._ground(post.x,post.y)
		out.append({kind="auto_board",at=Vector3(post.x,y,post.y),facing=-out_dir,along=along})

## Road vertices shared by two or more ways, or met by three or more segments (local).
static func _junctions(c) -> Array:
	var seen:={}
	for feature in c.tile_features:
		if feature.kind!="road":continue
		for line in c._lines(feature.geometry):
			for i in line.size():
				var key:=Vector2i(roundi(line[i][0]*2.0),roundi(line[i][1]*2.0))
				var ends:=1 if (i==0 or i==line.size()-1) else 2
				seen[key]=seen.get(key,0)+ends
	var out:=[]
	for key in seen:
		if seen[key]>=3:out.append(Vector2(key)*.5)
	return out

# --- hoardings ----------------------------------------------------------------------

const HOARDING_CELL := 110.0
static func _hoardings(c, out: Array, counts: Dictionary) -> void:
	var origin:=Vector2(c.origin.x,c.origin.z)
	var towns: Array=Towns._towns(c)
	if towns.is_empty():return
	var lo:=Vector2i(floori(origin.x/HOARDING_CELL),floori(origin.y/HOARDING_CELL))
	var hi:=Vector2i(floori((origin.x+512)/HOARDING_CELL),floori((origin.y+512)/HOARDING_CELL))
	for gz in range(lo.y,hi.y+1):
		for gx in range(lo.x,hi.x+1):
			var cell:=Vector2(gx,gz)*HOARDING_CELL
			var abs_at:=cell+Vector2(_h(cell.x,cell.y,801),_h(cell.y,cell.x,803))*HOARDING_CELL
			var town:=Towns.intensity(towns,abs_at)
			if town<.08 or _h(cell.x,cell.y,807)>.06+town*.5 or counts.hoardings>=MAX_HOARDINGS:continue
			if _tamil(c,abs_at):continue
			var at:=abs_at-origin
			if at.x<8 or at.y<8 or at.x>504 or at.y>504:continue
			var rail: Dictionary=c.geo.nearest_rail(abs_at.x,abs_at.y)
			# Pull the spot to 22-48 m from the line, facing it.
			var toward:=_to_rail(c,at)
			if toward.is_zero_approx():continue
			var want:=lerpf(22.0,48.0,_h(cell.x,cell.y,809))
			at+=toward*(rail.distance-want)
			if c.geo.nearest_rail(at.x+origin.x,at.y+origin.y).distance<20:continue
			# Squarely to the line, or angled towards trains from one side.
			var facing:=toward.rotated((_h(cell.y,cell.x,811)-.5)*.7)
			var r:=_ring(c,"village_hoarding",at,facing,.4)
			var y:=_ground(c,r,20.0,1.2,[4,5,8])
			if not is_finite(y):continue
			_take(c,out,"village_hoarding",at,facing,y,r,{art=int(_h(cell.x,cell.y,813)*97.0)%Signs.HOARDINGS.size()})
			counts.hoardings+=1

# --- drawing --------------------------------------------------------------------------

static func _draw(c, plan: Array) -> void:
	if plan.is_empty():return
	var by_kind:={}
	var signs:=MeshBuilder.new()
	var plain:=MeshBuilder.new()
	for item in plan:
		var kind: String=item.kind
		if kind=="festoon":
			_festoon(c,plain,item);continue
		if kind=="auto_board":
			_auto_board(plain,signs,item);continue
		if kind=="wall_ad":
			Signs.face(signs,item.a,item.b,item.b+Vector3.UP*item.h,item.a+Vector3.UP*item.h,item.n,Signs.wall_ad(item.ad),false);continue
		if kind=="wall_block":
			plain.quad("architecture",item.a,item.b,item.b+Vector3.UP*item.h,item.a+Vector3.UP*item.h,item.n,item.colour);continue
		if kind=="auto_rickshaw":
			c.library.place(kind,item.at,item.angle)
			continue
		if not by_kind.has(kind):by_kind[kind]=[]
		by_kind[kind].append(Transform3D(Basis(Vector3.UP,item.angle),item.at))
		var basis:=Basis(Vector3.UP,item.angle)
		var at=func(x: float,y: float,z: float) -> Vector3:return item.at+basis*Vector3(x,y,z)
		var normal:=basis*Vector3(0,0,-1)
		match kind:
			"village_hoarding":
				Signs.face(signs,at.call(3.3,2.6,-.17),at.call(-3.3,2.6,-.17),at.call(-3.3,5.1,-.17),at.call(3.3,5.1,-.17),normal,Signs.hoarding(item.art),true)
			"village_petty_shop":
				Signs.face(signs,at.call(1.12,2.36,-.94),at.call(-1.12,2.36,-.94),at.call(-1.12,2.84,-.94),at.call(1.12,2.84,-.94),normal,Signs.board(item.board),true)
			"village_bus_shed":
				Signs.face(signs,at.call(1.0,2.62,-1.34),at.call(-1.0,2.62,-1.34),at.call(-1.0,3.02,-1.34),at.call(1.0,3.02,-1.34),normal,Signs.board(item.board),false)
	var drawn:=0
	for kind in by_kind:
		_batch(c,kind,by_kind[kind]);drawn+=by_kind[kind].size()
	if c.root!=null:c.root.set_meta("village_drawn",drawn)
	var material=c.library.finishes.get("village_sign") if c.library!=null else null
	if material!=null and not signs.surfaces.is_empty():_finish(c,signs,{"village_sign":material},"VillageSigns")
	if not plain.surfaces.is_empty() and c.materials.has("architecture"):_finish(c,plain,{"village_sign":material,"architecture":c.materials.architecture,"world_motion_bunting":c.library.finishes.get("world_motion_bunting") if c.library!=null else null},"VillageDetail")

static func _finish(c, builder, materials: Dictionary, label: String) -> void:
	var holder:=Node3D.new();holder.name=label
	builder.finish(holder,materials,label)
	for node in holder.get_children():
		if node is GeometryInstance3D:
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end=SIGN_RANGE
			node.visibility_range_end_margin=25
	c.root.add_child(holder)

static func _batch(c, kind: String, transforms: Array) -> void:
	if not c.library.catalog.has(kind):return
	var spec: Array=KINDS[kind]
	for part in c.library.asset(kind):
		var placed:=[]
		for t: Transform3D in transforms:placed.append(t*part.transform)
		for group in Cells.split(placed,128.0).values():
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.use_custom_data=true
			mm.mesh=part.mesh
			mm.instance_count=group.transforms.size()
			for index in group.transforms.size():
				var t: Transform3D=group.transforms[index]
				mm.set_instance_transform(index,t)
				var p: Vector3=group.origin+t.origin+c.origin
				mm.set_instance_custom_data(index,Color(float(posmod(roundi(p.x*17+p.z*31),127))/126.0,.5,.5,1))
			var node:=MultiMeshInstance3D.new()
			node.name="Village_"+kind
			node.set_meta("scenery_kind",kind)
			node.position=group.origin
			node.multimesh=mm
			node.visibility_range_end=spec[0]
			node.visibility_range_end_margin=30
			node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			if not spec[1]:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.root.add_child(node)

const FLAG_COLOURS := [Color(.85,.12,.10),Color(.98,.80,.12),Color(.12,.35,.75),Color(.95,.95,.92),Color(.10,.55,.25),Color(.92,.45,.08)]
## A line of small triangular flags across a road between two bamboo poles. Plain
## colours in a repeating run: festival bunting, no symbols.
static func _festoon(c, plain, item: Dictionary) -> void:
	var a2: Vector2=item.a;var b2: Vector2=item.b
	var ya: float=c._ground(a2.x,a2.y);var yb: float=c._ground(b2.x,b2.y)
	if not is_finite(ya) or not is_finite(yb):return
	var ta:=Vector3(a2.x,ya+5.2,a2.y);var tb:=Vector3(b2.x,yb+5.2,b2.y)
	var bamboo:=Color(.52,.44,.27,9.0/15.0)
	plain.beam("architecture",Vector3(a2.x,ya,a2.y),ta+Vector3.UP*.3,.07,bamboo)
	plain.beam("architecture",Vector3(b2.x,yb,b2.y),tb+Vector3.UP*.3,.07,bamboo)
	var length:=ta.distance_to(tb)
	var n:=maxi(4,int(length/.42))
	var dir:=(tb-ta).normalized()
	var across:=dir.cross(Vector3.UP).normalized()
	var offset:=int(float(item.seed)*FLAG_COLOURS.size())
	var prev:=ta
	for k in n+1:
		var t:=float(k)/n
		var p:=ta.lerp(tb,t)-Vector3.UP*(.9*4.0*t*(1.0-t))
		if k>0:plain.beam("architecture",prev,p,.012,Color(.85,.85,.82,0))
		prev=p
		if k<n:
			var colour: Color=FLAG_COLOURS[(k+offset)%FLAG_COLOURS.size()];colour.a=0
			var q:=p+dir*.36
			var tip:=(p+q)*.5-Vector3.UP*.32
			# Pennants that flutter (agent motion, docs/world-motion.md): their own cloth surface, held along the line (UV2.x 0), free at the tip (1).
			var cloth: String="world_motion_bunting" if c.library!=null and c.library.finishes.has("world_motion_bunting") else "architecture"
			var held:=[Vector2(0,t),Vector2(0,t),Vector2(1,t)]
			plain.triangle(cloth,p,q,tip,across,colour,[],held)
			plain.triangle(cloth,p,tip,q,-across,colour,[],[held[0],held[2],held[1]])

static func _auto_board(plain, signs, item: Dictionary) -> void:
	var at: Vector3=item.at;var f: Vector2=item.facing;var along: Vector2=item.along
	var n:=Vector3(f.x,0,f.y);var x:=Vector3(along.x,0,along.y)
	plain.beam("architecture",at,at+Vector3.UP*2.9,.08,Color(.45,.47,.45,3.0/15.0))
	var mid:=at+Vector3.UP*2.55+n*.05
	var right:=Vector3.UP.cross(n) # the viewer's right, facing the board
	if right.dot(x)<0:x=-x
	Signs.face(signs,mid-x*.8-Vector3.UP*.2+n*.01,mid+x*.8-Vector3.UP*.2+n*.01,mid+x*.8+Vector3.UP*.2+n*.01,mid-x*.8+Vector3.UP*.2+n*.01,n,Signs.board(Signs.AUTO_STAND),false)
	plain.box("architecture",mid-n*.02,Vector3(1.7,.44,.04),Color(.2,.2,.2,3.0/15.0),Basis(x,Vector3.UP,x.cross(Vector3.UP)))

# --- the walls along the line: painted adverts -------------------------------------

const WALL_PAINTS := [Color(.10,.25,.62),Color(.72,.08,.07),Color(.08,.42,.22),Color(.42,.14,.52),Color(.95,.72,.10),Color(.90,.42,.55)]
## The plastered compound walls that trackside_details.gd builds where homesteads back
## onto the line, found by its own rule (its run hashes and tests, read-only; the
## occupancy is still as it saw it), painted on the side facing the track: adverts in
## Malayalam and English on a white or coloured field, or plain colour blocks.
static func _wall_paint(c, out: Array, counts: Dictionary) -> void:
	if OS.get_environment("TRAIN_GAME_NO_TRACKSIDE_DETAILS")=="1" or c.get("geo")==null or not ("rail_bins" in c.geo):return
	var pieces: Array=Details._alignment(c)
	if pieces.is_empty():return
	var homes: Array=Details._homes(c)
	var towns: Array=Towns._towns(c)
	for piece in pieces:
		for side in [-1.0,1.0]:
			for run in _plastered_runs(c,piece,side,homes):_paint_run(c,out,run,towns,counts)

## trackside_details.gd _boundary's walk, keeping its wall runs (styles 0 laterite, 1 plastered).
static func _plastered_runs(c, piece: Dictionary, side: float, homes: Array) -> Array:
	var runs:=[]
	var salt:=101 if side>0 else 211
	var points:=[];var run_style:=-1;var run_id:=0
	var s:=ceilf(piece.s/Details.STEP)*Details.STEP
	while s<piece.e:
		var run:=floori(s/Details.RUN)
		var roll:=Details._hash01(run,salt)
		var f:=Details._frame(piece,s)
		var d:=Details.WALL_FROM+1.6*Details._hash01(run,salt+3)
		var point: Vector3=f.p+f.right*side*d
		var local:=Details._local(c,point)
		var style:=-1
		if Details._home_near(homes,local,48.0):style=0 if roll<.62 else (1 if roll<.9 else -1)
		elif roll<.3:style=2
		var inside:=fposmod(s,Details.RUN)
		if inside<3.0+12.0*Details._hash01(run,salt+1) or inside>Details.RUN-3.0-9.0*Details._hash01(run,salt+2):style=-1
		if style>=0 and not Details._boundary_ok(c,point,s):style=-1
		if style!=run_style or run!=run_id:
			if run_style in [0,1] and points.size()>=3:runs.append({points=points,run=run_id,toward=-f.right*side,laterite=run_style==0})
			points=[]
		run_style=style;run_id=run
		if style>=0:points.append(point)
		s+=Details.STEP
	if run_style in [0,1] and points.size()>=3:runs.append({points=points,run=run_id,toward=-Details._frame(piece,piece.e).right*side,laterite=run_style==0})
	return runs

static func _paint_run(c, out: Array, run: Dictionary, towns: Array, counts: Dictionary) -> void:
	var points: Array=Details._split(run.points,6.0)
	var id: int=run.run
	var height:=1.3+.4*Details._hash01(id,311) # = trackside_details.gd _wall
	var first: Vector3=points[0]
	var town:=Towns.intensity(towns,Vector2(first.x,first.z))
	var roll:=_h(first.x,first.z,901)
	# Plastered walls are painted more often than laterite ones (whitewashed first).
	var odds:=.55 if run.get("laterite",false) else 1.0
	var mode:="ads" if roll<(.35+town*.4)*odds else ("block" if roll<(.6+town*.3)*odds else "")
	if mode.is_empty() or _tamil(c,Vector2(first.x,first.z)):return
	var colour: Color=WALL_PAINTS[int(_h(first.z,first.x,907)*97.0)%WALL_PAINTS.size()]
	for i in range(1,points.size()):
		var p: Vector3=points[i-1];var q: Vector3=points[i]
		var gp: float=Details._h(c,p.x-c.origin.x,p.z-c.origin.z);var gq: float=Details._h(c,q.x-c.origin.x,q.z-c.origin.z)
		if not is_finite(gp) or not is_finite(gq):continue
		var top:=maxf(gp,gq)+height
		var base:=maxf(gp,gq)+.32
		if top-base<.8:continue
		var along:=q-p;along.y=0
		var n:=Vector3(run.toward.x,0,run.toward.z).normalized()
		# Which way the wall's face reads: left to right for someone on the line.
		var a:=Vector3(p.x,base,p.z)+n*.158-Vector3(c.origin.x,0,c.origin.z)
		var b:=Vector3(q.x,base,q.z)+n*.158-Vector3(c.origin.x,0,c.origin.z)
		if (b-a).dot(Vector3.UP.cross(n))<0:var t:=a;a=b;b=t
		var h:=minf(top-.06-base,1.5)
		if mode=="ads":
			# Every other panel carries an advert; a run keeps to one or two of them.
			if i%2==0 and points.size()>4:continue
			var ad:=int(_h(p.x,p.z,911)*97.0)%Signs.WALL_ADS.size()
			if i>2 and _h(first.x,first.z,913)<.5:ad=int(_h(first.x,first.z,917)*97.0)%Signs.WALL_ADS.size()
			out.append({kind="wall_ad",a=a,b=b,h=h,n=n,ad=ad})
			counts.wall_ads+=1
		else:
			# A colour block over the lower part, white above, as a painted boundary.
			var band:=h*.55
			colour.a=10.0/15.0
			out.append({kind="wall_block",a=a,b=b,h=band,n=n,colour=colour})
			out.append({kind="wall_block",a=a+Vector3.UP*band,b=b+Vector3.UP*band,h=h-band,n=n,colour=Color(.90,.90,.86,10.0/15.0)})
			counts.wall_paint+=1

# --- litter and dumps on the verge -----------------------------------------------------

const VERGE_STEP := 18.0
## Litter strewn on the verge beyond the cess and drains (5.5-9.5 m from the line), and
## backyard dumps where homesteads back onto it: heavier near houses and in towns.
## Flat things under 0.4 m high, clear of signals' and the lineside furniture's ground.
static func _verge(c, out: Array, counts: Dictionary) -> void:
	if c.get("geo")==null or not ("rail_bins" in c.geo):return
	var pieces: Array=Details._alignment(c)
	if pieces.is_empty():return
	var homes: Array=Details._homes(c)
	var towns: Array=Towns._towns(c)
	for piece in pieces:
		var s:=ceilf(piece.s/VERGE_STEP)*VERGE_STEP
		while s<piece.e:
			var here:=s;s+=VERGE_STEP
			for side in [-1.0,1.0]:
				var salt:=921 if side>0 else 923
				var f:=Details._frame(piece,here)
				var local0:=Details._local(c,f.p)
				var near_home:=Details._home_near(homes,local0,60.0)
				var town:=Towns.intensity(towns,Vector2(f.p.x,f.p.z))
				var roll:=Details._hash01(here,salt)
				# A lane or road within some 20 m of the verge (occupancy asks at most 6 m round a point).
				var near_lane:=false
				for out_m in [8.0,18.0]:
					var q:=Details._local(c,f.p+f.right*side*out_m)
					if not c.mapped_road_clearance.clear(q,6.0):near_lane=true
				# None in open country; patchy by absolute stretch (150 m blocks) elsewhere.
				if not near_home and not near_lane and town<.15:continue
				var patch:=.3+1.4*Details._hash01(floorf(here/150.0),salt+9)
				var dump: bool=near_home and roll<(.06+town*.06)*patch
				if not dump and roll>((.26 if near_home else .14)+town*.2)*patch:continue
				var d:=lerpf(6.0,9.0,Details._hash01(here,salt+2))
				var at: Vector3=f.p+f.right*side*d+f.along*(Details._hash01(here,salt+4)-.5)*8.0
				var local:=Details._local(c,at)
				var kind:="village_dump" if dump else "village_litter"
				var facing:=Vector2(-f.right.x*side,-f.right.z*side)
				var r:=_ring(c,kind,local,facing,.1)
				if not _verge_ok(c,r,here):continue
				var y: float=Details._h(c,local.x,local.y)
				_take(c,out,kind,local,facing,y-.02,r)
				if dump:counts.dumps+=1
				else:counts.litter+=1

static func _verge_ok(c, ring: PackedVector2Array, s: float) -> bool:
	var geo=c.geo
	if Details._on_bridge(geo,s,20):return false
	var low:=INF;var high:=-INF
	for p in ring:
		if p.x<2 or p.y<2 or p.x>510 or p.y>510:return false
		if c._class_at(p.x,p.y) in [4,5,8]:return false
		var a:=p+Vector2(c.origin.x,c.origin.z)
		if geo.nearest_rail(a.x,a.y).distance<4.6:return false
		if StationSites.contains(geo.station_sites,a.x,a.y,20):return false
		if geo.vegetation_clearance!=null and not geo.vegetation_clearance.clear(a,.6):return false
		var y: float=Details._h(c,p.x,p.y)
		low=minf(low,y);high=maxf(high,y)
	if high-low>.6:return false
	return c.occupancy.clear_polygon(ring,.2)
