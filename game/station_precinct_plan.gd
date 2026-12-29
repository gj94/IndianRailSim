extends RefCounted
## Shared station civil footprint. Absolute coordinates; no rendering dependency.
const Placement:=preload("res://game/coastal_station_placement.gd")
const Building:=preload("res://game/kerala_station_building.gd")
static func plans(world: RailWorld,station: Dictionary) -> Array:
	var road: String=station.platform_tracks[0]
	var mid: float=preload("res://sim/berth_clearance.gd").heart(world.graph.edges[road])
	var p:=world.graph.position(road,mid)
	var f:=world.graph.tangent(road,mid,1);f=Vector3(f.x,0,f.z).normalized()
	var r:=f.cross(Vector3.UP)
	var left:=0.0;var right:=0.0
	for detail in station.operating_roads:
		left=minf(left,detail.offset);right=maxf(right,detail.offset)
	var code: String=station.code
	var source_path: String="res://assets/models/ported/station_"+Placement.asset_code(code).to_lower()+"_detail/provenance.json"
	# A station with no surveyed assembly still has a drawn stand-in building
	# (geographic_railway_chunk.gd); its site must be cleared all the same.
	if not FileAccess.file_exists(source_path):return [_standin(world,station,p,f,r,left)]
	var source: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(source_path))
	var bounds: Array=source.source_bounds
	var assembly: Dictionary
	if Placement.available(code):
		var site:=Placement.site(world,station,Vector3.ZERO)
		assembly=Placement.layout(site.position,site.forward,site.right,bounds,source.placement)
		f=assembly.basis.x;r=assembly.basis.z
	else:
		# Same rigid source transform as AuthoredStation.add_building().
		var anchor: Vector3=p+r*(left-26)
		var source_centre:=Vector3((bounds[0][0]+bounds[1][0])*.5,0,-(bounds[0][1]+bounds[1][1])*.5)
		var basis:=Basis(-f,Vector3.UP,-r)
		assembly={position=anchor+basis*source_centre+Vector3.UP*float(bounds[0][2]),footprint=Vector2(bounds[1][0]-bounds[0][0]+2,bounds[1][1]-bounds[0][1]+2)}
	if Building.replaces(code):assembly=_rebuilt(station,code,assembly.position,r,assembly.footprint)
	var result:=[_plan(code,code,assembly.position,Basis(f,Vector3.UP,r),assembly.footprint,station.major,station.get("through_halt",false))]
	if code=="ERS":
		var east: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/station_ers_east_detail/provenance.json"))
		var b: Array=east.source_bounds
		var annex:={position=p+r*(right+24)+Vector3.UP*float(b[0][2]),footprint=Vector2(b[1][0]-b[0][0]+2,b[1][1]-b[0][1]+2)}
		if Building.replaces("ERS_EAST"):annex=_rebuilt(station,"ERS_EAST",annex.position,-r,annex.footprint)
		result.append(_plan("ERS_EAST",code,annex.position,Basis(-f,Vector3.UP,-r),annex.footprint,true,false))
	return result

## A Kerala station building (kerala_station_building.gd) in place of an imported
## assembly: its own envelope, the back kept where the assembly's back stood (on
## the outer platform's rear edge), so the forecourt follows the new front.
static func _rebuilt(station: Dictionary,id: String,position: Vector3,toward_tracks: Vector3,source: Vector2) -> Dictionary:
	var size:=Building.envelope(station,id,source)
	var back: Vector3=position+toward_tracks*source.y*.5
	return {position=back-toward_tracks*size.y*.5,footprint=size}

static func _plan(id: String,station: String,p: Vector3,basis: Basis,size: Vector2,major: bool,halt: bool) -> Dictionary:
	var forecourt_depth:=0.0 if halt else (31.0 if major else 23.0)
	var half:=size.x*.5 if halt else maxf(27,size.x*.5+7)
	var front: float=-size.y*.5
	var back: float=size.y*.5
	var outer: float=front-forecourt_depth
	var centre: Vector3=p+basis.z*(back+outer)*.5
	var extent:=Vector2(half*2,back-outer)
	return {id=id,code=station,centre=centre,basis=basis,extent=extent,
		solid_centre=p,solid_extent=size,height=p.y-.09,building=p,footprint=size,
		half=half,front=front,outer=outer,back=back,major=major,halt=halt,access=[]}

## The site of the Kerala station building drawn where no surveyed assembly
## exists (kerala_station_building.gd, sized by its envelope). Like the imported
## assemblies it stands on the rear edge of the outer platform on the left of the
## line, its entrance porch facing away from the tracks; a station with no such
## platform keeps it 26 m out from its outermost road. The site runs from a paved
## apron in front of the porch (4 m at a halt, 10 m elsewhere: autos, two-wheelers,
## a tea shop) to the platform. It clears mapped buildings, sidings and roads (the
## road reservation reads it like any site) but is not graded and has no access
## links, so entries() and ground() pass it by.
static func _standin(world: RailWorld,station: Dictionary,p: Vector3,f: Vector3,r: Vector3,left: float) -> Dictionary:
	var size:=Building.envelope(station,station.code,Vector2.ZERO)
	# A junction cabin is a signal box beside the line: no forecourt, no car park.
	var cabin: bool=Building.is_cabin(station)
	var halt: bool=station.get("through_halt",false) or cabin
	var building: Vector3=p+r*(left-(9.0 if cabin else 26.0))
	var basis:=Basis(f,Vector3.UP,r)
	# On the left of the line, or on the right where the outer platform is there (Tirur, Palakkad,
	# Tirunelveli: so it is on the map too).
	var face:=_outer_face(station,-1.0)
	if face.is_empty():face=_outer_face(station,1.0)
	if not face.is_empty() and not cabin:
		var edge: String=face.edge
		var s: float=preload("res://sim/berth_clearance.gd").heart(world.graph.edges[edge])
		var ff:=world.graph.tangent(edge,s,1);ff=Vector3(ff.x,0,ff.z).normalized()
		ff*=-float(face.platform_side)
		var rr:=ff.cross(Vector3.UP) # towards the tracks
		var rear: Vector3=world.graph.position(edge,s)-rr*(2.02+float(face.platform_width))
		building=rear-rr*(size.y*.5+.35)
		basis=Basis(ff,Vector3.UP,rr)
	var back: float=size.y*.5+.35
	var front: float=-size.y*.5-(4.0 if halt else 10.0)
	var half: float=size.x*.5+2
	return {id=station.code+"_STANDIN",code=station.code,centre=building+basis.z*(back+front)*.5,basis=basis,
		extent=Vector2(half*2,back-front),solid_centre=building,solid_extent=size,height=building.y-.09,
		building=building,footprint=size,half=half,front=front,outer=front,back=back,major=station.major,
		halt=halt,access=[],standin=true,apron=-size.y*.5-front,cabin=cabin}

## The lamp posts along the outer edge of a stand-in's paved apron (104 stations, Kozhikode and Madurai among
## them, had no lamp before their building), absolute, at the level of the building's foot, which the apron is never
## below; clear of the palm and the tea shop there (station_precinct_view.gd standin_forecourt()).
static func apron_posts(plan: Dictionary) -> Array[Vector3]:
	var out: Array[Vector3]=[]
	if not plan.get("standin",false) or plan.halt:return out
	var reach: float=float(plan.half)-5.0
	var tea:=minf(15.0,float(plan.half)-1.8)
	var gaps:=maxi(1,roundi(reach*2.0/26.0))
	for i in gaps+1:
		var x:=lerpf(-reach,reach,float(i)/gaps)
		if absf(x-tea)<2.8:x=tea-2.8
		out.append(plan.building+plan.basis*Vector3(x,0,float(plan.outer)+.45))
	return out

## The outer platform face on one side of the line (-1 its left, 1 its right), or {}.
static func _outer_face(station: Dictionary,side: float) -> Dictionary:
	var outermost:=INF
	for road in station.operating_roads:outermost=minf(outermost,-side*road.offset)
	for face in preload("res://sim/platform_faces.gd").entries(station):
		if face.platform_side*side>0 and -side*face.offset<=outermost+.01 and face.platform_width>=2.0:return face
	return {}

static func build(world: RailWorld,data=null) -> Dictionary:
	var bins:={}
	if data==null:
		data=preload("res://game/geographic_data.gd").new(world.scenery.route)
		data.install_railway(world)
	if data.road_profiles==null:data.road_profiles=preload("res://game/geographic_road_profiles.gd").new()
	var tile_cache:={}
	var rail_clearance=preload("res://game/scenery_clearance.gd").of(world.graph)
	var zones:=[]
	for station in world.stations:
		var quiet: bool=preload("res://game/station_calls.gd").quiet(world.graph,station)
		for zone: Dictionary in plans(world,station):
			if quiet:zone.quiet=true # no train of the day calls: an empty forecourt (station_forecourt.gd)
			zones.append(zone)
			var radius: float=zone.extent.length()*.5+24
			var centre: Vector3=zone.centre
			for x in range(floori((centre.x-radius)/512),floori((centre.x+radius)/512)+1):
				for z in range(floori((centre.z-radius)/512),floori((centre.z+radius)/512)+1):
					var key:=Vector2i(x,z)
					if not bins.has(key):bins[key]=[]
					bins[key].append(zone)
	# Resolve road connections only after every station's grading is present.
	# Candidate endpoints must see the exact same terrain as rendered roads.
	data.station_sites=bins
	for zone: Dictionary in zones:
		if not zone.halt and not zone.get("standin",false):zone.access=_access(zone,data,tile_cache,rail_clearance)
		# Access spurs reserve their corridor against procedural clutter too.
		for connection in zone.access:
			var a: Vector3=connection[0];var b: Vector3=connection[1]
			var delta: Vector3=b-a;delta.y=0
			if delta.length()<.1:continue
			var link:={id=zone.id+"_ACCESS",code=zone.code,centre=(a+b)*.5,basis=Basis.looking_at(delta),extent=Vector2(8,delta.length()+4),solid_centre=(a+b)*.5,solid_extent=Vector2.ZERO,height=zone.height,access_zone=true}
			for x in range(floori((minf(a.x,b.x)-12)/512),floori((maxf(a.x,b.x)+12)/512)+1):
				for z in range(floori((minf(a.z,b.z)-12)/512),floori((maxf(a.z,b.z)+12)/512)+1):
					var key:=Vector2i(x,z)
					if not bins.has(key):bins[key]=[]
					bins[key].append(link)
	return bins

static func entries(bins: Dictionary,station: Dictionary) -> Array:
	var found:=[]
	var p: Vector3=station.origin
	for x in range(floori(p.x/512)-1,floori(p.x/512)+2):
		for z in range(floori(p.z/512)-1,floori(p.z/512)+2):
			for zone in bins.get(Vector2i(x,z),[]):
				if zone.code==station.code and not zone.get("access_zone",false) and not zone.get("standin",false) and not found.has(zone):found.append(zone)
	return found

static func ground(bins: Dictionary,x: float,z: float,height: float) -> float:
	var best:=0.0
	var target:=height
	for zone in bins.get(Vector2i(floori(x/512),floori(z/512)),[]):
		if zone.get("access_zone",false) or zone.get("standin",false):continue
		var delta: Vector3=Vector3(x,zone.centre.y,z)-zone.centre
		var along: float=absf(delta.dot(zone.basis.x))-zone.extent.x*.5
		var across: float=delta.dot(zone.basis.z)
		# No earthwork ramp toward the running lines or beneath open shelters.
		if across>zone.extent.y*.5 or zone.get("halt",false):continue
		var outside:=maxf(along,-across-zone.extent.y*.5)
		var weight:=1.0-smoothstep(0,12,outside)
		if weight>best:
			best=weight;target=zone.height
	return lerpf(height,target,best)

static func _access(zone: Dictionary,data,tile_cache: Dictionary,rail_clearance=null) -> Array:
	# Connect front/side gates to nearby mapped roads on the city side.
	# Only accepted paths entirely outside the building and mapped water/houses.
	var gate: Vector3=zone.building+zone.basis.z*zone.outer
	var features:=[]
	var tile_origins:=[]
	for x in range(floori(gate.x/512)-1,floori(gate.x/512)+2):
		for z in range(floori(gate.z/512)-1,floori(gate.z/512)+2):
			var key:=Vector2i(x,z)
			if not tile_cache.has(key):tile_cache[key]=data.tile(key)
			for feature in tile_cache[key].get("features",[]):
				if feature.kind in ["road","building","water","stream"]:
					features.append(feature);tile_origins.append(Vector2(x*512,z*512))
	var candidates:=[]
	for i in features.size():
		var feature: Dictionary=features[i]
		if feature.kind!="road" or feature.tags.get("bridge","no")!="no" or feature.tags.get("tunnel","no")!="no" or float(feature.tags.get("layer","0"))<0:continue
		if feature.tags.get("highway","") not in ["service","residential","unclassified","tertiary","secondary"]:continue
		var lines: Array=feature.geometry.coordinates if feature.geometry.type=="MultiLineString" else [feature.geometry.coordinates]
		for line in lines:
			for j in range(1,line.size()):
				var a: Vector2=Vector2(line[j-1][0],line[j-1][1])+tile_origins[i]
				var b: Vector2=Vector2(line[j][0],line[j][1])+tile_origins[i]
				candidates.append_array(_road_candidates(zone,data,a,b,feature.id))

	return preload("res://game/station_road_access.gd").clear_links(candidates,features,tile_origins,rail_clearance)


static func _road_candidates(zone: Dictionary,data,a: Vector2,b: Vector2,way: String="") -> Array:
	return preload("res://game/station_road_access.gd").candidates(zone,data,a,b,way)
