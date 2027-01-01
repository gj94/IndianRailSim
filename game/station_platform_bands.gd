extends RefCounted
## Drawn platform bodies, from the platform faces in the station data.
##
## Each face is drawn from its coping (2.02 m from its track centre) back to
## its rear edge, except in two cases, both decided by the nearest station road
## behind the face (in the face's platform_side direction):
##
## - Island: that road has a face of its own pointing back at this one, and the
##   space left between the two rears is narrower than a track would need
##   between two platform edges (2 x 2.02 m). In the data every such space is
##   3.74 m or less (most are 1.6 m, built from the 12.5 m island template), and
##   the next widest is 12.2 m. Both faces then end on the midline between the
##   two tracks: one continuous island surface, one canopy (drawn by the
##   "primary" face), no rear wall or fence in between.
## - Guard: that road lies closer than the face's rear edge plus 2.02 m. The face
##   then stops 2.02 m short of that road's centre, so no platform slab is ever
##   drawn over a neighbouring track (Shoranur P5/P7, and Varkala Sivagiri, Murukkampuzha
##   and Dhanuvachapuram, whose data has the same fault).
##
## `platform_width` of each returned face is the DRAWN width; the data's own is
## kept as `nominal_width`. The data itself is never changed.
const EDGE:=2.02
const ISLAND_GAP:=2.0*EDGE
## The same for the stations of the Dindigul and Pollachi lines: there the space between two
## platforms that turn their backs on each other is up to 6.6 m, with no track in it, and drawn
## apart they left a sunken alley with a fence each side (Aralvaimozhi, Madurai, Dindigul).
const ISLAND_GAP_EXTENSION:=7.0
## Narrower than this, a drawn face is only a strip of slab: no furniture, no
## waiting crowd, no stair landing, no canopy of its own.
const USABLE:=1.5
## Open ground at least this wide behind a face that is not part of an island
## gets the boundary fence, as an outer platform does.
const OPEN_BACK:=2.0*EDGE

const Cuts:=preload("res://game/platform_cut_table_chennai.gd")
static var uncut:=false   # tools/bake_platform_cuts.gd: as if there were no such table
## The rules that the railway into Chennai brought to light (docs/chennai/stations.md) hold only while it is switched on: without
## it every platform is as it was.
static func chennai() -> bool:return preload("res://sim/layouts/kerala_coast.gd").chennai_line

static func faces(station: Dictionary) -> Array:
	var raw: Array=preload("res://sim/platform_faces.gd").entries(station)
	var roads: Array=station.get("operating_roads",[])
	var out:=[]
	var island_gap:=ISLAND_GAP_EXTENSION if preload("res://game/scenery_regions.gd").of_extension(str(station.get("line",""))) else ISLAND_GAP
	for face: Dictionary in raw:
		var f: Dictionary=face.duplicate()
		var nominal: float=face.platform_width
		var own: float=float(face.get("offset",0.0))
		var side: float=face.platform_side
		f.nominal_width=nominal;f.island=false;f.partner="";f.primary=true;f.guarded=false;f.behind=INF
		var nearest:=INF
		var nearest_road={}
		for r: Dictionary in roads:
			if face.has("road") and int(r.get("road",-1))==int(face.road):continue
			var d: float=(float(r.get("offset",0.0))-own)*side
			if d>.01 and d<nearest:
				nearest=d;nearest_road=r
		var far:=EDGE+nominal
		if not nearest_road.is_empty():
			var partner={}
			for other: Dictionary in raw:
				if int(other.get("road",-1))==int(nearest_road.get("road",-2)) and is_equal_approx(float(other.platform_side),-side):partner=other
			if not partner.is_empty() and nearest-2.0*EDGE-nominal-float(partner.platform_width)<island_gap:
				far=nearest*.5
				f.island=true;f.partner=partner.edge;f.primary=String(face.edge)<String(partner.edge)
			elif nearest-EDGE<far:
				far=nearest-EDGE;f.guarded=true
			f.behind=nearest-far
		f.platform_width=maxf(0.0,far-EDGE)
		# And short of a track the station's own roads do not tell of (platform_cut_table_chennai.gd): `cut` is the width along the road.
		if not f.island and not uncut and chennai():
			var cut: Array=Cuts.CUTS.get("%s|%d"%[face.edge,roundi(side)],[])
			if not cut.is_empty():f.platform_width=minf(f.platform_width,cut[0]);f.cut=cut[1];f.guarded=true
		out.append(f)
	return out

## The drawn face of one road and side (side 0 = the road's own platform_side).
static func face(station: Dictionary,road: String,side: float=0.0) -> Dictionary:
	for f: Dictionary in faces(station):
		if f.edge!=road:continue
		if side==0.0 and is_equal_approx(float(f.platform_side),float(station.platform_details[road].platform_side)):return f
		if side!=0.0 and is_equal_approx(float(f.platform_side),side):return f
	return {}

static func usable(face: Dictionary) -> bool:
	return float(face.get("platform_width",0))>=USABLE

## A face whose rear is open ground (or an outer face) takes a boundary fence.
static func fenced(face: Dictionary) -> bool:
	return not face.get("island",false) and float(face.get("behind",INF))>=OPEN_BACK

## Nearest distance along `edge` to a point (same coordinates as graph.position).
static func closest_s(graph,edge: String,point: Vector3) -> float:
	var e: Dictionary=graph.edges[edge]
	var best:=INF;var best_s:=0.0
	var count: int=e.cum.size()
	var pts: PackedVector3Array=e.get("local_points",e.points)
	var local:=point
	if e.has("local_points"):
		var o: Array=e.metric_origin
		local=Vector3(point.x-float(o[0]),point.y-float(o[1]),point.z-float(o[2]))
	for i in count-1:
		var a: Vector3=pts[i];var b: Vector3=pts[i+1]
		var ab:=Vector3(b.x-a.x,0,b.z-a.z);var ap:=Vector3(local.x-a.x,0,local.z-a.z)
		var t:=clampf(ap.dot(ab)/maxf(ab.length_squared(),1e-6),0,1)
		var d:=(ap-ab*t).length_squared()
		if d<best:best=d;best_s=lerpf(e.cum[i],e.cum[i+1],t)
	return best_s
