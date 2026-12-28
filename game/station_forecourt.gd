extends RefCounted
## The ground round a station and what stands on it (agent forecourt, 10 Dec 2026;
## docs/station-forecourt.md). The verge growth, the village items and the planting all
## keep out of station sites, so the land round a station was left as bare lawn. This
## dresses it as Kerala stations are:
## - the ground (a thin draped skin with its own shader, station_forecourt_ground.gdshader):
##   tar on the approach and along the road edge in front of the compound, crumbling at its
##   edges, patched and potholed; packed red earth and gravel where vehicles stand; a
##   concrete apron before a halt's building; weeds and rank grass along the back fences,
##   in the unused corners and in a band behind the platforms (with the verge's own clumps,
##   verge_growth.gd mesh(), on it);
## - the things: the prepaid auto stand's board with 3-6 autos in a line, a tin
##   two-wheeler shed with its rows of scooters and motorcycles, taxis, tea and snack
##   stalls facing the entrance, a big tree on a laterite platform, flex banners, a hand
##   cart with parcels by the building, the quarters' water tank beyond, scaled by the
##   station's class (halt, town, major).
## Every place is a function of the station's site (absolute map metres, from
## station_precinct_plan.gd through geo.station_sites) and a hash of its code: streaming and
## origin shifts never move anything. A footprint lies wholly in the tile its centre is in,
## clear of tracks and platforms (vegetation_clearance), the station building and the paved
## precinct, the access road, mapped roads and houses (the tile's occupancy, into which each
## footprint then goes) and water. Called from kerala_scenery.gd dress() on the tile
## builders; everything read is shared read-only data, everything written is the tile's own.
## TRAIN_GAME_NO_FORECOURT=1: none of it (before/after pictures, GPU comparisons).
const StationSites := preload("res://game/coastal_station_sites.gd")
const Details := preload("res://game/trackside_details.gd")
const Verge := preload("res://game/verge_growth.gd")
const Support := preload("res://game/geographic_road_support.gd")
const Signs := preload("res://game/village_signs.gd")
const MeshBuilder := preload("res://game/geographic_mesh.gd")
const Cells := preload("res://game/spatial_batches.gd")
const GroundShader := preload("res://game/shaders/station_forecourt_ground.gdshader")
const PH := "res://assets/polyhaven/%s/%s_%s_2k.jpg"

## Every model this module places: visibility range (m), whether it casts a shadow, and its
## footprint in its own frame (centre x, centre z, half x, half z; front is -Z).
const KINDS := {
	"forecourt_bike_shed":[300.0,true,Vector4(0,-.05,5.4,2.75)],
	"forecourt_bikes_loose":[170.0,false,Vector4(0,.08,2.3,1.1)],
	"forecourt_tea_stall":[280.0,false,Vector4(.06,-.97,2.15,2.2)],
	"forecourt_cart_stall":[200.0,false,Vector4(0,.25,1.35,1.4)],
	"forecourt_auto_stand":[260.0,false,Vector4(0,.78,4.05,1.35)],
	"forecourt_tree_platform":[300.0,false,Vector4(0,0,2.7,2.7)],
	"forecourt_parcels":[170.0,false,Vector4(-.5,.25,2.15,.8)],
	"forecourt_banner":[220.0,false,Vector4(0,0,2.05,.35)],
	"forecourt_water_tank":[800.0,true,Vector4(0,0,2.5,2.5)]}
## Library kinds placed with them (already preloaded for the precincts and villages).
const VEHICLES := {"auto_rickshaw":Vector4(0,-.06,.8,1.4),"hatchback":Vector4(0,0,1.05,2.05),"motorcycle":Vector4(0,0,.45,1.05)}
const CELL := 2.0              # m, the ground skin's lattice
const GROUND_RANGE := 450.0
const SIGN_RANGE := 260.0
const CLUMP_RANGE := 115.0
const BAND_REACH := 45.0       # how far out the platforms' envelope is looked for
const BAND_ALONG := {halt=110.0,town=230.0,major=330.0} # m either side of the building
static var DISABLED := OS.get_environment("TRAIN_GAME_NO_FORECOURT")=="1"
static var DEBUG := OS.get_environment("TRAIN_GAME_FORECOURT_DEBUG")=="1"
## Tests: keep the plan in the tile root's meta "forecourt_plan".
static var record := false
## The skin's material, made once when the script loads (preloaded by kerala_scenery.gd on
## the main thread before the tile builders start): builders only read it.
static var GROUND: ShaderMaterial = _ground_material()

static func _ground_material() -> ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=GroundShader
	for pair in [["soil_albedo","red_laterite_soil_stones","diff"],["soil_normal","red_laterite_soil_stones","nor_gl"],["grass_albedo","leafy_grass","diff"],["asphalt_albedo","aerial_asphalt_01","diff"],["asphalt_normal","aerial_asphalt_01","nor_gl"]]:
		var path:=PH % [pair[1],pair[1],pair[2]]
		if ResourceLoader.exists(path):m.set_shader_parameter(pair[0],load(path))
	return m

## The rendered ground at a tile-local point (tests: the land's own height, as verge_growth.gd).
static func _height(c,local: Vector2) -> float:
	if record:return c.geo.ground_at(local.x+c.origin.x,local.y+c.origin.z)
	return Support.surface_height(c,local)

static func enabled() -> bool:
	return not DISABLED

static func _h(a: float,b: float,salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(a*4.0),roundi(b*4.0),salt)),100000))/100000.0

static func _hs(code: String,salt: int) -> float:
	return float(posmod(hash(code+":"+str(salt)),100000))/100000.0

## The station's class: a halt (no forecourt of its own), a town station or a major one.
static func station_class(zone: Dictionary) -> String:
	if zone.get("halt",false):return "halt"
	return "major" if zone.get("major",false) else "town"

## Sites (not access links, not junction cabins) whose surroundings reach this tile.
static func zones(geo,key: Vector2i) -> Array:
	var out:=[]
	for x in range(key.x-1,key.x+2):
		for z in range(key.y-1,key.y+2):
			for zone in geo.station_sites.get(Vector2i(x,z),[]):
				if zone.get("access_zone",false) or zone.get("cabin",false) or out.has(zone):continue
				out.append(zone)
	return out

static func _all_zones(geo,key: Vector2i) -> Array:
	var out:=[]
	for x in range(key.x-1,key.x+2):
		for z in range(key.y-1,key.y+2):
			for zone in geo.station_sites.get(Vector2i(x,z),[]):
				if not out.has(zone):out.append(zone)
	return out

## Absolute map position of local (x along the line, z across: negative away from the tracks,
## where the entrance faces) in a site's frame.
static func to_abs(zone: Dictionary,x: float,z: float) -> Vector2:
	var b: Basis=zone.basis
	var p: Vector3=zone.building+b.x*x+b.z*z
	return Vector2(p.x,p.z)

static func to_local(zone: Dictionary,p: Vector2) -> Vector2:
	var b: Basis=zone.basis
	var d:=Vector3(p.x-zone.building.x,0,p.y-zone.building.z)
	return Vector2(d.dot(b.x),d.dot(b.z))

## The edge of the station's ground on the entrance side: the precinct's compound line, the
## stand-in apron's edge, or a halt building's front.
static func outer_edge(zone: Dictionary) -> float:
	return float(zone.get("outer",zone.front))

static func _in_rect(zone: Dictionary,p: Vector2,solid: bool,margin: float) -> bool:
	var c: Vector3=zone.solid_centre if solid else zone.centre
	var size: Vector2=zone.solid_extent if solid else zone.extent
	var b: Basis=zone.basis
	var d:=Vector3(p.x-c.x,0,p.y-c.z)
	return absf(d.dot(b.x))<=size.x*.5+margin and absf(d.dot(b.z))<=size.y*.5+margin

## Station ground the skin and the things keep off: every building (solid), the paved
## precinct and stand-in aprons (not a halt's: a halt has none), and the access roads.
## `inside_ok`: the precinct itself may be stood on (the hand cart by the building).
static func site_blocked(all_zones: Array,p: Vector2,margin: float,inside_ok: bool=false) -> bool:
	for zone in all_zones:
		if zone.get("access_zone",false):
			if _in_rect(zone,p,false,margin):return true
			continue
		if zone.get("solid_extent",Vector2.ZERO)!=Vector2.ZERO and _in_rect(zone,p,true,margin):return true
		if not inside_ok and not zone.get("halt",false):
			# The paved part: from the precinct's (or apron's) outer edge to the building's front.
			var q:=to_local(zone,p)
			if absf(q.x)<=float(zone.half)+margin and q.y>=outer_edge(zone)-margin and q.y<=-float(zone.footprint.y)*.5+margin:return true
	return false

# --- everything for one tile ------------------------------------------------------------

## Hook (kerala_scenery.gd dress()). Returns counts (also the root's meta "forecourt").
static func add(c) -> Dictionary:
	var counts:={stations=0,cells=0,items=0,clumps=0}
	if DISABLED or c.geo==null or not ("station_sites" in c.geo):return counts
	var key:=Vector2i(roundi(c.origin.x/512.0),roundi(c.origin.z/512.0))
	var near:=zones(c.geo,key)
	if DEBUG:print("FORECOURT tile %s zones %d" % [key,near.size()])
	if near.is_empty():return counts
	var began:=Time.get_ticks_usec()
	var laid:=plan(c)
	counts.stations=near.size()
	counts.cells=laid.cells.size();counts.items=laid.items.size();counts.clumps=laid.clumps.size()
	if record and c.root!=null:c.root.set_meta("forecourt_plan",laid)
	if c.root!=null:
		_draw_ground(c,laid.cells)
		_draw_items(c,laid.items)
		_draw_clumps(c,laid.clumps)
		counts.ms=(Time.get_ticks_usec()-began)/1000.0
		c.root.set_meta("forecourt",counts)
	if DEBUG:print("FORECOURT tile %s %s" % [key,counts])
	return counts

## What goes on this tile: {cells (tile-local 2 m cell -> weights, or null for an obstacle the
## skin runs up to), items (kind, at tile-local, yaw, ring absolute, facing), clumps}.
static func plan(c) -> Dictionary:
	var out:={cells={},items=[],clumps=[],limits={},verge={}}
	var key:=Vector2i(roundi(c.origin.x/512.0),roundi(c.origin.z/512.0))
	var near:=zones(c.geo,key)
	if near.is_empty():return out
	var all:=_all_zones(c.geo,key)
	# How far the station's ground reaches before the first road or house on the entrance
	# side, read before anything of this module is in the occupancy.
	for zone in near:zone_limit(c,zone,out)
	for zone in near:_front_cells(c,zone,all,out.cells,out.limits[zone.id])
	_band_cells(c,near,all,out.cells,out.verge)
	for zone in near:_items(c,zone,all,out.items,out.limits[zone.id])
	_clumps(c,out)
	return out

## The local z (entrance side, negative) where the first mapped road or house stands before
## the site, looked for along three lines out from the entrance side; the region's own
## depth when there is none. Vehicles, sheds and the skin keep on the station's side of it;
## stalls and banners may stand across the road, facing the way in.
static func zone_limit(c,zone: Dictionary,out: Dictionary) -> float:
	var z_o:=outer_edge(zone)
	var cls:=station_class(zone)
	var depth: float={halt=14.0,town=16.0,major=22.0}[cls]
	var limit:=z_o-depth
	var o:=Vector2(c.origin.x,c.origin.z)
	var half: float=maxf(float(zone.half),float(zone.footprint.x)*.5)
	# The middle of three lines: a road or house across all the front ends it, one that
	# only clips a corner does not.
	var hits:=[]
	for x in [-half*.6,0.0,half*.6]:
		var hit:=limit
		var z:=z_o-.5
		while z>z_o-depth:
			var l:=to_abs(zone,x,z)-o
			if l.x>=0 and l.y>=0 and l.x<512 and l.y<512 and not c.occupancy.clear(l,0.0):
				hit=z+.5;break
			z-=1.0
		hits.append(hit)
	hits.sort()
	limit=hits[1]
	out.limits[zone.id]=limit
	return limit

# --- the ground ---------------------------------------------------------------------------

## A cell of the skin: weights Color(tar, earth, weeds, concrete), drawn or solid (an obstacle
## the skin runs up to: track, platform, building, house, road, water).
static func _cell_at(c,all: Array,key: Vector2i,cells: Dictionary) -> int:
	# 1 drawable, 0 solid (run up to it), -1 outside the tile
	if key.x<0 or key.y<0 or key.x>=int(512/CELL) or key.y>=int(512/CELL):return -1
	var local:=Vector2((key.x+.5)*CELL,(key.y+.5)*CELL)
	var p:=local+Vector2(c.origin.x,c.origin.z)
	if c._class_at(local.x,local.y)==4:return 0
	if c.geo.vegetation_clearance!=null and not c.geo.vegetation_clearance.clear(p,.6):return 0
	if site_blocked(all,p,.2):return 0
	if not c.occupancy.clear(local,.3):return 0
	return 1

static func _merge(cells: Dictionary,key: Vector2i,w: Color) -> void:
	if cells.has(key):
		var o: Color=cells[key]
		cells[key]=Color(maxf(o.r,w.r),maxf(o.g,w.g),maxf(o.b,w.b),maxf(o.a,w.a))
	else:cells[key]=w

## The entrance side and the ends of the site: a region round the building, beyond the
## precinct, scaled by class.
static func _front_cells(c,zone: Dictionary,all: Array,cells: Dictionary,limit: float) -> void:
	var cls:=station_class(zone)
	var half: float=zone.half
	var side: float={halt=14.0,town=22.0,major=30.0}[cls]
	var depth: float={halt=14.0,town=16.0,major=22.0}[cls]
	var z_o:=outer_edge(zone)
	var front_b: float=-float(zone.footprint.y)*.5
	var w_half: float=maxf(half,float(zone.footprint.x)*.5+2.0)+side
	var z0: float=maxf(z_o-depth,limit)
	var z1: float=float(zone.back)+2.0
	var o:=Vector2(c.origin.x,c.origin.z)
	var seen:={}
	var x:=-w_half
	while x<=w_half:
		var z:=z0
		while z<=z1:
			var local:=to_abs(zone,x,z)-o
			var key:=Vector2i(floori(local.x/CELL),floori(local.y/CELL))
			z+=1.0
			if seen.has(key):continue
			seen[key]=true
			var state:=_cell_at(c,all,key,cells)
			if state<0:continue
			if state==0:
				if not cells.has(key):cells[key]=null
				continue
			var centre:=Vector2((key.x+.5)*CELL,(key.y+.5)*CELL)+o
			var q:=to_local(zone,centre)
			# A ragged outline: the region's outer edges wander in by up to 7 m.
			if minf(w_half-absf(q.x),q.y-z0)<7.0*_hn(centre,9.0,17):continue
			_merge(cells,key,front_weights(zone,cls,q,w_half,z0,front_b,z_o,centre))
		x+=1.0

## Weights of the entrance side at local q (see _front_cells).
static func front_weights(zone: Dictionary,cls: String,q: Vector2,w_half: float,z0: float,front_b: float,z_o: float,p: Vector2) -> Color:
	var half: float=zone.half
	var dx:=absf(q.x)
	var inside:=minf(w_half-dx,q.y-z0) # metres in from the outer edges (not the track side)
	var weeds:=1.0-smoothstep(1.0,5.5,inside)
	# Rank corners and drifts at the ends, toward the tracks beside the building.
	if dx>half+2.0 and q.y>front_b:weeds=maxf(weeds,.55+.4*_hn(p,9.0,3))
	if dx>half+4.0 and _hn(p,11.0,5)>.62:weeds=maxf(weeds,.85)
	# Weedy drifts across the earth wherever nothing is driven or walked.
	weeds=maxf(weeds,smoothstep(.48,.66,_hn(p,13.0,21))*.9)
	var tar:=0.0;var concrete:=0.0;var earth:=.35
	# The approach: tar from the gate to the road, and along the road edge before the compound.
	var lane:=4.2+1.6*_hn(p,7.0,7)
	if dx<lane and q.y<z_o+.5:tar=1.0
	if cls!="halt" and q.y<z_o and q.y>z_o-6.5 and dx<half-1.0:tar=maxf(tar,.85)
	# A halt (and a stand-in) building: a concrete apron before the way in.
	if cls=="halt" and q.y>front_b-2.6 and q.y<front_b+.4 and dx<float(zone.footprint.x)*.5+1.2:concrete=1.0
	# Where vehicles stand: the ends of the site and the road edge.
	if dx>half-2.0 or q.y<z_o-4.0:earth=1.0
	return Color(tar,earth,weeds*(1.0-tar*.8),concrete)

## Smooth noise 0..1 at absolute p, `scale` metres, from the verge's own (same lattice hash).
static func _hn(p: Vector2,scale: float,salt: int) -> float:
	return Verge.noise(p.x,p.y,scale,900+salt)

## Behind the platforms, both sides, where the verge's growth does not reach (it keeps off
## the stations and stops 9.5 m out): a red-earth path by the platform wall, then weeds and
## rank grass to 6-13 m.
static func _band_cells(c,near: Array,all: Array,cells: Dictionary,verge: Dictionary) -> void:
	var geo=c.geo
	if not ("segments" in geo) or not ("rail_bins" in geo):return
	var o:=Vector2(c.origin.x,c.origin.z)
	var seen:={}
	for piece in _pieces(c):
		var along: Vector3=piece.b-piece.a;along.y=0;along=along.normalized()
		var s:=ceilf(piece.s/6.0)*6.0
		while s<piece.e:
			var f:=Details._frame(piece,s)
			var p0: Vector3=f.p
			s+=6.0
			if p0.x<o.x-60 or p0.z<o.y-60 or p0.x>o.x+572 or p0.z>o.y+572:continue
			var zone=_station_for(near,Vector2(p0.x,p0.z))
			if zone==null:continue
			if Details._on_bridge(geo,s-3.0,4.0):continue
			var verge_off: bool=Details._near_station(geo,p0,6.0)
			for side in [-1.0,1.0]:
				var d0:=Details._outer(geo,f,side,.3,9.5)
				# Where the verge's growth stands (not off a station, inside 9.5 m, not in a town's
				# cells, which it leaves) the skin still goes down, but no clumps of ours.
				var verge_here:=d0!=INF and not verge_off
				if d0==INF:
					d0=9.5
					while d0<=BAND_REACH and not Details._track_clear(geo,f.p+f.right*side*d0,.3):d0+=.5
					if d0>BAND_REACH:continue
				var width:=6.0+7.0*_h(s,side,31)
				var t:=0.0
				while t<6.0:
					var d:=d0+.2
					while d<d0+width:
						var q: Vector3=f.p+f.along*t+f.right*side*d
						var local:=Vector2(q.x,q.z)-o
						d+=1.0
						var key:=Vector2i(floori(local.x/CELL),floori(local.y/CELL))
						var off:=d-1.0-d0
						if seen.has(key) and off>2.0:continue
						seen[key]=true
						var state:=_cell_at(c,all,key,cells)
						if state<0:continue
						if state==0:
							if not cells.has(key):cells[key]=null
							continue
						var pa:=Vector2(q.x,q.z)
						if off>width-5.0*_hn(pa,8.0,19):continue
						var weeds:=smoothstep(1.2,3.0,off)*(.75+.25*_hn(pa,9.0,11))
						if _hn(pa,13.0,13)>.7:weeds*=.35 # trodden patches
						_merge(cells,key,Color(0.0,.45 if off<2.0 else .2,weeds,0.0))
						if verge_here and not c._class_at(local.x,local.y) in [4,5,6,7,8]:verge[key]=true
					t+=1.0

## The site whose platforms this point of the line runs past (along the building's axis
## within the class's reach), or null.
static func _station_for(near: Array,p: Vector2):
	for zone in near:
		var q:=to_local(zone,p)
		if absf(q.x)<=float(BAND_ALONG[station_class(zone)]) and absf(q.y)<120.0:return zone
	return null

## Running-line alignment pieces crossing this tile (as verge_growth.gd reads them).
static func _pieces(c) -> Array:
	var out:=[]
	var seen:={}
	var geo=c.geo
	var o:=Vector2(c.origin.x,c.origin.z)
	for x in range(floori(o.x/256.0)-1,floori((o.x+512)/256.0)+1):
		for z in range(floori(o.y/256.0)-1,floori((o.y+512)/256.0)+1):
			for index in geo.rail_bins.get(Vector2i(x,z),[]):
				if seen.has(index):continue
				seen[index]=true
				var seg: Dictionary=geo.segments[index]
				if seg.has("yard") or seg.get("depot",false):continue
				var a: Vector3=seg.a;var b: Vector3=seg.b
				var e: float=float(seg.get("end_s",seg.s+a.distance_to(b)))
				if e<=float(seg.s):continue
				out.append({a=a,b=b,s=float(seg.s),e=e})
	out.sort_custom(func(p,q):return p.s<q.s)
	return out

# --- the things ----------------------------------------------------------------------------

## Footprint ring (absolute) of a model of `kind` at absolute `at`, its front toward `facing`.
static func footprint(kind: String,at: Vector2,facing: Vector2,margin: float=0.0) -> PackedVector2Array:
	var f: Vector4=KINDS[kind][2] if KINDS.has(kind) else VEHICLES[kind]
	# Model -Z is the front. Basis(UP,yaw) sends model x to (cos, -sin) and z to (sin, cos)
	# in map (x, z): with yaw() below, model +z is -facing and model +x is (-facing.y, facing.x).
	var fz:=-facing
	var fx:=Vector2(-facing.y,facing.x)
	var centre:=at+fx*f.x+fz*f.y
	var hx:=f.z+margin;var hz:=f.w+margin
	return PackedVector2Array([centre-fx*hx-fz*hz,centre+fx*hx-fz*hz,centre+fx*hx+fz*hz,centre-fx*hx+fz*hz])

static func yaw(facing: Vector2) -> float:
	return atan2(-facing.x,-facing.y)

## Can `ring` (absolute) stand in this tile? Wholly inside it, on dry level ground, clear of
## tracks, platforms, the station's buildings and precinct, roads, houses and what is placed.
static func ring_clear(c,all: Array,ring: PackedVector2Array,inside_ok: bool=false,max_fall: float=1.0) -> bool:
	return ring_reason(c,all,ring,inside_ok,max_fall)==""

## Why `ring` cannot stand here ("" when it can).
static func ring_reason(c,all: Array,ring: PackedVector2Array,inside_ok: bool=false,max_fall: float=1.0) -> String:
	var o:=Vector2(c.origin.x,c.origin.z)
	var local:=PackedVector2Array()
	var low:=INF;var high:=-INF
	for p in ring:
		var l:=p-o
		if l.x<1.0 or l.y<1.0 or l.x>511.0 or l.y>511.0:return "tile"
		if c._class_at(l.x,l.y)==4:return "water"
		if site_blocked(all,p,.4,inside_ok):return "site"
		var g: float=_height(c,l)
		if not is_finite(g):return "water"
		low=minf(low,g);high=maxf(high,g)
		local.append(l)
	var mid:=(ring[0]+ring[2])*.5
	if site_blocked(all,mid,.4,inside_ok):return "site"
	if high-low>max_fall:return "slope"
	if c.geo.vegetation_clearance!=null and not c.geo.vegetation_clearance.clear_polygon(ring,.8):return "track"
	if not c.occupancy.clear_polygon(local,.3):return "occupied"
	return ""

## The candidates of one slot, in order; the first whose centre is in another tile ends the
## search (that tile decides), so a slot is placed once or not at all whichever tile builds.
static func _try(c,all: Array,out: Array,kind: String,candidates: Array,facing: Vector2,extra: Dictionary={},inside_ok: bool=false) -> bool:
	var o:=Vector2(c.origin.x,c.origin.z)
	for at: Vector2 in candidates:
		var l:=at-o
		if l.x<0 or l.y<0 or l.x>=512 or l.y>=512:return false
		var ring:=footprint(kind,at,facing)
		if not ring_clear(c,all,ring,inside_ok):continue
		var local:=PackedVector2Array()
		for p in ring:local.append(p-o)
		c.occupancy.add_polygon(local,.2,"forecourt")
		var item:={kind=kind,at=Vector3(l.x,_height(c,l),l.y),yaw=yaw(facing),ring=ring,facing=facing}
		item.merge(extra)
		out.append(item)
		return true
	return false

## Candidates along local x from x0 stepping `step` (outward), at local z, as absolute points.
static func _row(zone: Dictionary,x0: float,z: float,step: float,count: int=4,dz: float=0.0) -> Array:
	var out:=[]
	for i in count:out.append(to_abs(zone,x0+step*i,z+dz*i))
	return out

static func _dir(zone: Dictionary,x: float,z: float) -> Vector2:
	var b: Basis=zone.basis
	var d: Vector3=b.x*x+b.z*z
	return Vector2(d.x,d.z).normalized()

## Spots for one thing round a site, in order of preference, as [local position, local
## facing]: rows before the entrance side (facing `front_face`), then the ground at the two
## ends of the building between the road side and the platforms (facing the building, or
## `end_face` turned to that end), the preferred end first.
static func _spots(zone: Dictionary,x0: float,z0: float,rows: int,step: float,front_face: Vector2,end_first: float,depth: float,end_face: Vector2=Vector2.ZERO,ends_only:=false) -> Array:
	var out:=[]
	var half: float=maxf(float(zone.half),float(zone.footprint.x)*.5+1.0)
	var front_b: float=-float(zone.footprint.y)*.5
	if not ends_only:
		for r in rows:
			for i in 4:out.append([Vector2(x0+step*i,z0-r*4.0),front_face])
	for e in [end_first,-end_first]:
		var face:=Vector2(-e,0) if end_face==Vector2.ZERO else Vector2(end_face.x*e,end_face.y)
		for j in 4:
			for i in 5:
				out.append([Vector2(e*(half+1.0+depth+i*3.5),float(zone.back)-depth-2.0-j*4.5),face])
	return out

## Try spots in order (see _try): local spots of `zone` turned into absolute positions.
static func _place(c,all: Array,out: Array,zone: Dictionary,kind: String,spots: Array,extra: Dictionary={},inside_ok: bool=false,limit: float=-INF) -> Dictionary:
	var o:=Vector2(c.origin.x,c.origin.z)
	for spot in spots:
		if spot[0].y<limit and not kind in ACROSS_ROAD:continue
		var at:=to_abs(zone,spot[0].x,spot[0].y)
		var l:=at-o
		if l.x<0 or l.y<0 or l.x>=512 or l.y>=512:return {}
		var facing:=_dir(zone,spot[1].x,spot[1].y)
		var ring:=footprint(kind,at,facing)
		var why:=ring_reason(c,all,ring,inside_ok)
		if why!="":
			if DEBUG:print("FORECOURT %s %s spot %s: %s" % [zone.id,kind,spot[0],why])
			continue
		var local:=PackedVector2Array()
		for p in ring:local.append(p-o)
		c.occupancy.add_polygon(local,.2,"forecourt")
		var y:=_height(c,l)
		for p in local:y+=_height(c,p)
		var item:={kind=kind,at=Vector3(l.x,y/5.0,l.y),yaw=yaw(facing),ring=ring,facing=facing,abs=at}
		item.merge(extra)
		out.append(item)
		return item
	return {}

const ACROSS_ROAD := ["forecourt_tea_stall","forecourt_cart_stall","forecourt_banner"]
static func _items(c,zone: Dictionary,all: Array,out: Array,limit: float=-INF) -> void:
	var cls:=station_class(zone)
	var code: String=str(zone.get("id",zone.code))
	var half: float=zone.half
	var bw: float=float(zone.footprint.x)*.5
	var front_b: float=-float(zone.footprint.y)*.5
	var z_o:=outer_edge(zone)
	var sx:=1.0 if _hs(code,1)<.5 else -1.0   # the auto stand's side of the gate
	var road:=Vector2(0,-1);var station:=Vector2(0,1)
	if cls=="halt":
		# A bike or two by the building and a stall or a push cart facing the way in.
		for i in (1 if _hs(code,2)<.5 else 2):
			_place(c,all,out,zone,"motorcycle",_spots(zone,sx*(bw+2.0+i*1.1),front_b-2.2,1,sx*1.2,Vector2(.25*sx,1).normalized(),sx,0.0),{},false,limit)
		var kind:="forecourt_cart_stall" if _hs(code,3)<.55 else "forecourt_tea_stall"
		_place(c,all,out,zone,kind,_spots(zone,-sx*(bw+4.5),front_b-6.5,2,-sx*2.5,station,-sx,1.5),{board=1,lit=true},false,limit)
		if _hs(code,4)<.5:_place(c,all,out,zone,"forecourt_banner",_spots(zone,-sx*(bw+1.5),front_b-1.0,1,-sx*2.0,station,-sx,.5,Vector2.ZERO,false),{},false,limit)
		return
	var major:=cls=="major"
	# No train of the day calls (station_calls.gd): one auto on the hope, no taxis, no rows of
	# two-wheelers left for the day; the stalls and boards stand as they are.
	var quiet: bool=zone.get("quiet",false)
	# The prepaid auto stand: the board facing the road (or along the end ground), its autos
	# side by side before it.
	var stand:=_place(c,all,out,zone,"forecourt_auto_stand",_spots(zone,sx*(9.0+4.0*_hs(code,5)),z_o-3.0,2,sx*3.0,road,sx,1.0,Vector2(1,0)),{board=Signs.AUTO_STAND},false,limit)
	if not stand.is_empty():
		var n:=1 if quiet else 3+int(_hs(code,6)*(4.0 if major else 2.0))
		var f: Vector2=stand.facing
		var across:=Vector2(-f.y,f.x)
		for i in n:
			var at: Vector2=stand.abs+f*2.9+across*(float(i)-(n-1)*.5)*2.25
			_try(c,all,out,"auto_rickshaw",[at],f.rotated((_h(at.x,at.y,41)-.5)*.2))
	# Taxis on the other side of the gate (major stations; one in two town stations).
	if not quiet and (major or _hs(code,7)<.5):
		for i in (3 if major else 2):
			_place(c,all,out,zone,"hatchback",_spots(zone,-sx*(10.0+3.0*_hs(code,8)+i*2.7),z_o-5.0,1,-sx*2.7,road,-sx,1.0,Vector2(0,-1)),{},false,limit)
	# The two-wheeler shed at an end of the site, long side along the line, open toward the
	# road side; at a major station one at each end.
	for k in (2 if major else 1):
		var ex:=(-sx if k==0 else sx)
		_place(c,all,out,zone,"forecourt_bike_shed",_spots(zone,ex*(half+6.0),z_o-4.0,1,ex*3.0,road,ex,2.8,Vector2(0,-1)),{},false,limit)
	# Loose rows of two-wheelers.
	for k in (0 if quiet else (2 if major else 1)):
		_place(c,all,out,zone,"forecourt_bikes_loose",_spots(zone,-sx*(half*.55+k*6.0),z_o-2.5,2,-sx*2.0,station,-sx,1.2,Vector2(0,1)),{},false,limit)
	# Stalls facing the way in.
	var stalls:=(2+int(_hs(code,9)*1.99)) if major else (1+int(_hs(code,10)*1.99))
	for i in stalls:
		var kind:="forecourt_tea_stall" if (i+int(_hs(code,11)*2.0))%3!=2 else "forecourt_cart_stall"
		_place(c,all,out,zone,kind,_spots(zone,-sx*(5.5+i*5.2),z_o-10.5,2,-sx*1.6,station,-sx if i%2==0 else sx,2.0),{board=Signs.SHOP_BOARDS[(i+int(_hs(code,12)*4.0))%Signs.SHOP_BOARDS.size()],lit=true},false,limit)
	# Flex banners by the gate, facing the station side.
	for i in (2 if major else 1):
		var e:=(sx if i==0 else -sx)
		_place(c,all,out,zone,"forecourt_banner",_spots(zone,e*(6.0+2.0*_hs(code,13+i)),z_o-.9,1,e*1.5,station,e,.4),{},false,limit)
	# Parcels and the hand cart by the building's end (the parcel office end).
	_place(c,all,out,zone,"forecourt_parcels",_spots(zone,-sx*(bw+2.8),front_b+1.1,1,-sx*.8,Vector2(sx,0),-sx,.3,Vector2(-1,0),true),{},true,limit)
	# A big tree on its platform (major stations, one town in three).
	if major or _hs(code,15)<.34:
		_place(c,all,out,zone,"forecourt_tree_platform",_spots(zone,sx*(half+9.0),z_o-7.0,2,sx*3.0,road,sx,3.0),{tree=true},false,limit)
	# The quarters' water tank beyond (major stations).
	if major:
		_place(c,all,out,zone,"forecourt_water_tank",_spots(zone,-sx*(half+24.0),front_b-14.0,2,-sx*5.0,road,-sx,8.0),{},false,limit)

## The verge's clumps on the weed cells, kept off the things and the tracks.
static func _clumps(c,plan: Dictionary) -> void:
	var o:=Vector2(c.origin.x,c.origin.z)
	for key in plan.cells:
		var w=plan.cells[key]
		if w==null or w.b<.45 or w.r>.3 or w.a>.3:continue
		if plan.verge.has(key):continue
		var base:=Vector2(key.x*CELL,key.y*CELL)
		for k in 3:
			var hk:=Verge.hash_int(key.x*3+k,key.y,977)
			if Verge._byte(hk,0)>w.b*.9:continue
			var local:=base+Vector2(Verge._byte(hk,1),Verge._byte(hk,2))*CELL
			var p:=local+o
			var hv:=Verge._byte(hk,3)
			var variant:=Verge.RANK if hv<.45 else (Verge.SHORT if hv<.7 else (Verge.WEED if hv<.86 else Verge.CREEPER))
			var size: Vector2=Verge.SIZE[variant]
			var hb:=Verge.hash_int(key.x*3+k,key.y,978)
			var width:=lerpf(size.x,size.y,Verge._byte(hb,0))*.9
			var radius:=width*.42
			if not Details._track_clear(c.geo,Vector3(p.x,0,p.y),radius):continue
			if not c.occupancy.clear(local,radius*.95):continue
			var g: float=_height(c,local)
			if not is_finite(g):continue
			var fld:=Verge.fields(p.x,p.y)
			var tall:=lerpf(.7,1.15,Verge._byte(hb,1))
			tall=minf(tall,2.2/(width*.5))
			var basis:=Basis(Vector3.UP,Verge._byte(hb,2)*TAU).scaled(Vector3(width,width*tall,width))
			plan.clumps.append([Transform3D(basis,Vector3(local.x,g-.12,local.y)),Color(variant.x,Verge._byte(hb,3),Verge.kind_at(p.x,p.y,fld,0.0),variant.y)])

# --- drawing --------------------------------------------------------------------------------

static func _draw_ground(c,cells: Dictionary) -> void:
	var drawn:=[]
	for key in cells:
		if cells[key]!=null:drawn.append(key)
	if drawn.is_empty():return
	var o:=Vector2(c.origin.x,c.origin.z)
	var uv_base:=Vector2(fposmod(o.x,4096.0),fposmod(o.y,4096.0))
	var index:={}
	var verts:=PackedVector3Array();var normals:=PackedVector3Array();var colours:=PackedColorArray()
	var uvs:=PackedVector2Array();var uv2s:=PackedVector2Array();var tangents:=PackedFloat32Array()
	var indices:=PackedInt32Array()
	for key: Vector2i in drawn:
		var corner:=[]
		for d in [Vector2i(0,0),Vector2i(1,0),Vector2i(1,1),Vector2i(0,1)]:
			var v: Vector2i=key+d
			if not index.has(v):
				index[v]=verts.size()
				var local:=Vector2(v.x*CELL,v.y*CELL)
				var g: float=_height(c,local)
				if not is_finite(g):g=c._ground(local.x,local.y)
				verts.append(Vector3(local.x,g+.03,local.y))
				# The four cells round the vertex: drawn ones give the weights; drawn and solid
				# count as covered (tar and concrete run up to walls and kerbs), lawn as not.
				var sum:=Color(0,0,0,0);var drawn_n:=0;var covered:=0
				for e in [Vector2i(-1,-1),Vector2i(0,-1),Vector2i(-1,0),Vector2i(0,0)]:
					var k: Vector2i=v+e
					if cells.has(k):
						covered+=1
						if cells[k]!=null:sum+=cells[k];drawn_n+=1
				var weight:=sum/float(maxi(drawn_n,1))
				var cover:=float(covered)/4.0
				# Earth frays out before a solid cell: many hold only a tree, a pole or a track's margin,
				# and the ground showed beside them in squares with ruled edges.
				if covered>drawn_n and maxf(weight.r,weight.a)<.5:cover=drawn_n*.15
				colours.append(weight)
				uvs.append(uv_base+local)
				uv2s.append(Vector2(cover,fposmod(float(hash(key))*.0001,1.0)))
				normals.append(Vector3.UP)
				tangents.append_array([1.0,0.0,0.0,1.0])
			corner.append(index[v])
		indices.append_array([corner[0],corner[1],corner[2],corner[0],corner[2],corner[3]])
	# Normals from the heights of the neighbours.
	for v: Vector2i in index:
		var i: int=index[v]
		var hx0: float=verts[index[v+Vector2i(-1,0)]].y if index.has(v+Vector2i(-1,0)) else verts[i].y
		var hx1: float=verts[index[v+Vector2i(1,0)]].y if index.has(v+Vector2i(1,0)) else verts[i].y
		var hz0: float=verts[index[v+Vector2i(0,-1)]].y if index.has(v+Vector2i(0,-1)) else verts[i].y
		var hz1: float=verts[index[v+Vector2i(0,1)]].y if index.has(v+Vector2i(0,1)) else verts[i].y
		normals[i]=Vector3(hx0-hx1,2.0*CELL,hz0-hz1).normalized()
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts;arrays[Mesh.ARRAY_NORMAL]=normals;arrays[Mesh.ARRAY_TANGENT]=tangents
	arrays[Mesh.ARRAY_COLOR]=colours;arrays[Mesh.ARRAY_TEX_UV]=uvs;arrays[Mesh.ARRAY_TEX_UV2]=uv2s
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,GROUND)
	var node:=MeshInstance3D.new()
	node.name="StationForecourtGround"
	node.mesh=mesh
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end=GROUND_RANGE
	node.set_meta("scenery_kind","forecourt_ground")
	c.root.add_child(node)

static func _draw_items(c,items: Array) -> void:
	if items.is_empty() or c.library==null:return
	var by_kind:={}
	var signs:=MeshBuilder.new()
	var plain:=MeshBuilder.new()
	for item in items:
		var kind: String=item.kind
		var at: Vector3=item.at
		if not by_kind.has(kind):by_kind[kind]=[]
		var basis:=Basis(Vector3.UP,item.yaw)
		by_kind[kind].append(Transform3D(basis,at))
		var pt=func(x: float,y: float,z: float) -> Vector3:return at+basis*Vector3(x,y,z)
		var normal:=basis*Vector3(0,0,-1)
		match kind:
			"forecourt_auto_stand":
				Signs.face(signs,pt.call(1.2,2.15,-.04),pt.call(-1.2,2.15,-.04),pt.call(-1.2,2.75,-.04),pt.call(1.2,2.75,-.04),normal,Signs.board(Signs.AUTO_STAND),true)
			"forecourt_tea_stall":
				Signs.face(signs,pt.call(1.15,2.30,-1.03),pt.call(-1.15,2.30,-1.03),pt.call(-1.15,2.78,-1.03),pt.call(1.15,2.78,-1.03),normal,Signs.board(int(item.get("board",1))),true)
				# The lit inside: a warm tube over the shelves (a window at night).
				plain.quad("architecture",pt.call(1.25,1.25,.85),pt.call(-1.25,1.25,.85),pt.call(-1.25,2.25,.85),pt.call(1.25,2.25,.85),normal,Color(.02,.17,.18,4.0/15.0))
			"forecourt_cart_stall":
				plain.quad("architecture",pt.call(.25,.83,-.36),pt.call(-.85,.83,-.36),pt.call(-.85,1.27,-.36),pt.call(.25,1.27,-.36),normal,Color(.03,.17,.18,4.0/15.0))
		if item.get("tree",false):c.library.place("rain_tree",at+Vector3.UP*.55,float(posmod(roundi(at.x*7+at.z*13),628))*.01,Vector3.ONE*.85)
	for kind in by_kind:_batch(c,kind,by_kind[kind])
	var material=c.library.finishes.get("village_sign")
	if material!=null and not signs.surfaces.is_empty():_finish(c,signs,{"village_sign":material},"ForecourtSigns")
	if not plain.surfaces.is_empty() and c.materials.has("architecture"):_finish(c,plain,{"architecture":c.materials.architecture},"ForecourtLit")

static func _finish(c,builder,materials: Dictionary,label: String) -> void:
	var holder:=Node3D.new();holder.name=label
	builder.finish(holder,materials,label)
	for node in holder.get_children():
		if node is GeometryInstance3D:
			node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visibility_range_end=SIGN_RANGE
			node.visibility_range_end_margin=25
	c.root.add_child(holder)

static func _batch(c,kind: String,transforms: Array) -> void:
	if not c.library.catalog.has(kind) or not c.library.meshes.has(kind):return
	# Vehicles here cast no shadow and end sooner than the library's own (650 m).
	var spec: Array=KINDS[kind] if KINDS.has(kind) else [300.0,false]
	for part in c.library.meshes[kind]:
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
			node.name="Forecourt_"+kind
			node.set_meta("scenery_kind",kind)
			node.position=group.origin
			node.multimesh=mm
			node.visibility_range_end=spec[0]
			node.visibility_range_end_margin=30
			node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			if not spec[1]:node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.root.add_child(node)

static func _draw_clumps(c,clumps: Array) -> void:
	if clumps.is_empty():return
	var by_cell:={}
	for item in clumps:
		var t: Transform3D=item[0]
		var cell:=Vector2i(floori(t.origin.x/40.0),floori(t.origin.z/40.0))
		if not by_cell.has(cell):by_cell[cell]=[]
		by_cell[cell].append(item)
	var m:=Verge.mesh()
	for cell: Vector2i in by_cell:
		var items: Array=by_cell[cell]
		var origin:=Vector3(cell.x*40.0+20.0,0,cell.y*40.0+20.0)
		var y:=0.0
		for item in items:y+=item[0].origin.y
		origin.y=y/items.size()
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D
		mm.use_custom_data=true
		mm.mesh=m
		mm.instance_count=items.size()
		for i in items.size():
			var t: Transform3D=items[i][0]
			t.origin-=origin
			mm.set_instance_transform(i,t)
			mm.set_instance_custom_data(i,items[i][1])
		var node:=MultiMeshInstance3D.new()
		node.name="ForecourtWeeds_%d_%d" % [cell.x,cell.y]
		node.set_meta("scenery_kind","verge_growth")
		node.multimesh=mm
		node.position=origin
		node.visibility_range_end=CLUMP_RANGE
		node.visibility_range_end_margin=30.0
		node.visibility_range_fade_mode=GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.root.add_child(node)
