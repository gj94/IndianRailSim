extends RefCounted
## Station dressing (game/station_dressing.gd, docs/station-dressing.md): the Kerala look
## changes how platforms look and adds small things, never where things stand. These
## tests hold the placement rules: deterministic choices, bands that leave the floor,
## column fittings inside the column's own obstacle on the walker's map, furniture in its
## old footprint, the halt fence off the walking area, and nothing in the structure gauge.
const Dressing := preload("res://game/station_dressing.gd")
const Civil := preload("res://game/station_platform_civil.gd")

## Records every vertex a dressing function draws.
class Recorder:
	var points: Array[Vector3] = []
	var kinds := {}
	var _tool := SurfaceTool.new()
	func surface(_kind: String) -> SurfaceTool:
		return _tool
	func box(kind: String,p: Vector3,size: Vector3,_c: Color=Color.WHITE,basis: Basis=Basis.IDENTITY) -> void:
		kinds[kind]=true
		for s in [Vector3(-1,-1,-1),Vector3(1,-1,-1),Vector3(1,1,-1),Vector3(-1,1,-1),Vector3(-1,-1,1),Vector3(1,-1,1),Vector3(1,1,1),Vector3(-1,1,1)]:
			points.append(p+basis*(s*size*.5))
	func beam(kind: String,a: Vector3,b: Vector3,width: float,_c: Color=Color.WHITE,_d: float=-1) -> void:
		kinds[kind]=true
		points.append(a);points.append(b)
		points.append(a+Vector3(width,0,width)*.5);points.append(b-Vector3(width,0,width)*.5)
	func quad(kind: String,a: Vector3,b: Vector3,c: Vector3,d: Vector3,_n: Vector3,_c: Color=Color.WHITE,_uv: Array=[]) -> void:
		kinds[kind]=true
		points.append_array([a,b,c,d])
	func triangle(kind: String,a: Vector3,b: Vector3,c: Vector3,_n: Vector3,_c: Color=Color.WHITE,_uv: Array=[],_uv2: Array=[]) -> void:
		kinds[kind]=true
		points.append_array([a,b,c])

static func _stations() -> Array:
	var out:=[]
	for st: Dictionary in [{code="ERS",major=true},{code="KYJ"},{code="CNGR"},{code="EZP",halt=true},{code="TUVR",halt=true},{code="VAY",halt=true}]:
		st.merge({platform_tracks=[],platform_details={},operating_roads=[]})
		out.append(st)
	return out

func test_choices_are_deterministic_per_station():
	for st: Dictionary in _stations():
		if str(Dressing.bands(st,6.0))!=str(Dressing.bands(st,6.0)):return "bands differ between calls at "+st.code
		if Dressing.face_paint(st)!=Dressing.face_paint(st):return "face paint differs at "+st.code
		if Dressing.roof_colour(st)!=Dressing.roof_colour(st):return "roof differs at "+st.code
	return true

func test_bands_leave_a_metre_of_floor():
	for st: Dictionary in _stations():
		for usable in [.5,1.2,2.0,3.0,4.5,8.0]:
			var total:=0.0
			for band: Dictionary in Dressing.bands(st,usable):total+=float(band.width)
			if total>0.0 and usable-total<1.0-.001:return "%s: bands %.2f m on %.2f m" % [st.code,total,usable]
	# A major station shows its tile band and the tactile line on a wide platform.
	var big:=Dressing.bands(_stations()[0],8.0)
	if big.size()!=2 or int(big[1].style.id)!=7:return "major bands "+str(big)
	return true

func test_column_fittings_stay_inside_the_column_obstacle():
	# The walker's map blocks a column as a .16 m square grown by the walker's .2 m
	# (platform_navigation.gd): fittings below head height keep inside it.
	var f:=Vector3(0,0,1);var r:=f.cross(Vector3.UP)
	for s in range(0,144,12):
		for tier in ["major","town","small","halt"]:
			var rec:=Recorder.new()
			Dressing.column_fittings(rec,Vector3.ZERO,f,r,float(s),60.0,tier)
			for p: Vector3 in rec.points:
				if p.y>1.26+1.9:continue
				if absf(p.z)>.08+.20+.02 or absf(p.x)>.08+.20+.02:return "fitting at s %d (%s) reaches %s" % [s,tier,p]
	return true

func test_furniture_keeps_its_old_footprint():
	var at:={p=Vector3.ZERO,f=Vector3(0,0,1),right=Vector3(1,0,0),basis=Basis.looking_at(Vector3(0,0,1))}
	for st: Dictionary in _stations():
		var rec:=Recorder.new()
		Dressing.bench(rec,at,st)
		for p: Vector3 in rec.points:
			if absf(p.x)>.24 or absf(p.z)>.91:return "bench at %s outside 1.8 x .46 m: %s" % [st.code,p]
	for st: Dictionary in _stations():
		var seat:=Recorder.new()
		Dressing.column_seat(seat,Vector3.ZERO,Vector3(1,0,0),st)
		for p: Vector3 in seat.points:
			if absf(p.x)>1.05 or absf(p.z)>.24:return "column seat at %s outside the old seat's 2.1 x .48 m: %s" % [st.code,p]
			if absf(p.x)<.12 and p.y>1.26:return "column seat at %s runs into the column: %s" % [st.code,p]
	var rec:=Recorder.new()
	Dressing.water(rec,at)
	for p: Vector3 in rec.points:
		if p.y<1.75 and (absf(p.x)>.36 or absf(p.z)>.80):return "water stand outside its booth: %s" % p
	rec=Recorder.new()
	Dressing.tea_stall(rec,at)
	for p: Vector3 in rec.points:
		if p.y<2.0 and (absf(p.x)>.82 or absf(p.z)>1.37):return "stall outside its footprint: %s" % p
	rec=Recorder.new()
	Dressing.bins(rec,at)
	for p: Vector3 in rec.points:
		if absf(p.x)>.22 or absf(p.z)>.45:return "bins outside their pair's footprint: %s" % p
	return true

func test_picket_fence_stays_off_the_walking_area():
	# Called on the parapet's inner line + .16 m (station_platform_boundary.gd): the inner
	# line is .21 m inside the platform's rear edge, and the rear .20 m is not walkable.
	var rear:=5.0
	var inner:=rear+.02-.23
	var out:=Vector3(0,0,1)
	var rec:=Recorder.new()
	Dressing.picket_fence(rec,Vector3(0,1.26,inner)+out*.16,Vector3(9,1.26,inner)+out*.16,out)
	if rec.points.is_empty():return "no fence drawn"
	for p: Vector3 in rec.points:
		if p.z<rear-.20-.001:return "fence reaches the walking area: %s" % p
		if p.z>rear+.3:return "fence stands off the platform: %s" % p
	return true

func test_dressed_floor_strips_tile_the_floor_exactly():
	# deck() lays the bands and the floor edge to edge from the coping to the rear.
	for st: Dictionary in _stations():
		for usable in [1.0,2.4,5.0]:
			var from:=Civil.EDGE+Civil.COPING
			for band: Dictionary in Dressing.bands(st,usable):from+=float(band.width)
			if from>Civil.EDGE+Civil.COPING+usable-.99:return "%s: floor left %.2f" % [st.code,Civil.EDGE+Civil.COPING+usable-from]
	return true

func test_nothing_in_the_structure_gauge():
	# Everything a column carries stands over the platform, at least SEAT_CLEAR from a
	# track centre: a column at the platform's middle on the narrowest shed (2.6 m wide).
	var lateral:=Civil.EDGE+1.3
	var f:=Vector3(0,0,1);var r:=Vector3(1,0,0)
	for s in range(0,144,12):
		var rec:=Recorder.new()
		Dressing.column_fittings(rec,Vector3(lateral,0,0),f,r,float(s),60.0,"major")
		Dressing.column(rec,Vector3(lateral,0,0),6.5,Basis.looking_at(f))
		for p: Vector3 in rec.points:
			if p.x<Civil.EDGE+.5:return "column fitting at %s, inside 2.52 m of the track" % p
	return true

func test_walker_footprints_leave_the_waiting_crowd_clear():
	# platform_navigation.gd blocks the furniture's footprints (station_furniture.footprints);
	# nobody of the planned waiting crowd (platform_crowd_plan.gd) stands inside one.
	var Kerala := preload("res://sim/layouts/kerala_coast.gd")
	var Bands := preload("res://game/station_platform_bands.gd")
	var Furniture := preload("res://game/station_furniture.gd")
	Kerala.todays_railway(false)
	var w := Kerala.build(true)
	Kerala.todays_railway()
	var checked:=0;var bad:=[]
	for station: Dictionary in w.stations:
		if station.get("platform_tracks",[]).is_empty():continue
		var crowd: Dictionary=preload("res://game/platform_crowd_plan.gd").plan(w.graph,station)
		for road: String in crowd:
			var face: Dictionary=Bands.face(station,road)
			if face.is_empty() or not Bands.usable(face):continue
			var rects:=Furniture.footprints(w.graph,station,face,not face.get("island",false))
			checked+=rects.size()
			for item in crowd[road]:
				if item.get("seated",false):continue
				var at:=Vector2(item.s,2.02+float(face.platform_width)*.5+float(item.across))
				for r: Rect2 in rects:
					if r.grow(.1).has_point(at):bad.append("%s %s s %.1f across %.2f" % [station.code,road,item.s,item.across]);break
	if checked<100:return "only %d footprints checked" % checked
	return true if bad.is_empty() else "%d waiting people inside furniture, e.g. %s" % [bad.size(),", ".join(bad.slice(0,6))]

func test_footbridge_stair_dressing_stays_in_the_stair_footprint():
	# platform_navigation.gd blocks a stair as lateral +-1.15 m, from .3 m behind the landing
	# to 12.9 m along it (grown by the walker's .2 m): the dressing's roof posts, stringers,
	# handrails and roof keep to that, and the yellow boards are above head height.
	var f:=Vector3(0,0,1);var r:=Vector3(1,0,0)
	var rec:=Recorder.new()
	Dressing.footbridge_stair(rec,Vector3.ZERO,f,r,8.2,39)
	for p: Vector3 in rec.points:
		if absf(p.x)>1.15+.2:return "stair dressing %.2f m out from the stair's middle: %s" % [p.x,p]
		if p.z<-.3-.2 or p.z>12.9+.2+.05:return "stair dressing past the stair's run: %s" % p
	return true

func test_stop_marker_formula_matches_the_sim():
	# A train stops centred between its berth limits (sim/berth_clearance.gd marker()):
	# the head of an N-coach LHB rake stands (20.562 + 24 N) / 2 from the middle.
	var Lhb:=preload("res://sim/stock/lhb_consist.gd")
	if not is_equal_approx(Lhb.LOCO_LENGTH,20.562) or not is_equal_approx(Lhb.COACH_LENGTH,24.0):
		return "LHB lengths changed: station_dressing.stop_markers needs updating"
	return true

## The wall to the platform is marked for the daylight thrown in under the roof; roofs and the street side are not.
func test_the_platform_wall_is_marked_as_under_the_roof():
	var Building:=preload("res://game/kerala_station_building.gd")
	for category in 10:
		for covered in [false,true]:
			var a: float=roundi(Building.Drawer.paint(Color.WHITE,category,covered).a*255.0)/255.0
			if floori(a*15.0+.5)!=category or (a*255.0-category*17.0>=3.0)!=covered:return "category %d reads differently with %s"%[category,covered]
	for kind: String in ["large","halt","roadside","heritage","cabin"]:
		var seen:=Faces.new()
		var d:=Building.Drawer.new(seen,Transform3D.IDENTITY)
		var size: Vector2=Vector2(84,Building._depth(kind)) if kind in ["large","heritage"] else Vector2(28,Building._depth(kind) if kind!="cabin" else 5.4)
		var root:=Node3D.new();Building.draw_building(d,root,{code="T",name="T",platform_tracks=["a"]},kind,size,1.0,1);root.free()
		if kind=="cabin":
			if seen.covered.size()>0:return "a cabin has no platform wall"
			continue
		if seen.covered.size()<20:return "%s: only %d faces under the roof"%[kind,seen.covered.size()]
		for face: Array in seen.covered:
			if face[0].z<size.y*.5-2.6 or face[1].z<-.5:return "%s: a face of the street side at %s"%[kind,face[0]]
			if face[1].y>.3 and face[0].y>2.6:return "%s: the top of a roof at %s"%[kind,face[0]]
	return true

class Faces:
	var covered:=[]
	func quad(_k,a,_b,_c,_e,n,colour,_uv) -> void:_note(a,n,colour)
	func triangle(_k,a,_b,_c,n,colour,_uv) -> void:_note(a,n,colour)
	func _note(a: Vector3,n: Vector3,colour: Color) -> void:
		if roundi(colour.a*255.0)%17>2:covered.append([a,n])

## A stair's steps are seen in the platforms' finish, as under a roof (the shade in UV2.y): as bare concrete
## the risers were nearly black. Two triangles for the riser, two for the tread, facing out and up.
func test_a_footbridge_step_knows_the_light_under_its_roof():
	var Civil:=preload("res://game/station_platform_civil.gd")
	var batch:=preload("res://game/geographic_mesh.gd").new()
	Civil._step_faces(batch,Vector3.ZERO,Vector3.FORWARD,Vector3.RIGHT,1.06,5.0,.18)
	var arrays: Array=batch.surface("platform").commit_to_arrays()
	var normals: PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	if normals.size()!=12:return "%d corners, not 12" % normals.size()
	for i in 12:
		if normals[i].distance_to(Vector3.FORWARD if i<6 else Vector3.UP)>.01:return "corner %d faces %s" % [i,normals[i]]
		if arrays[Mesh.ARRAY_TEX_UV2][i].y<.99:return "a step lies in the open"
	return true
