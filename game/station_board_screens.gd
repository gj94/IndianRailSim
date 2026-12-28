extends RefCounted
## Where station information TVs hang and how they are drawn. Each site is a
## double-sided 55" screen hung from the shelter on two rods, perpendicular to
## the track: one face shows departures, the other arrivals. The screen faces
## share two materials whose texture is the live board of the nearest station.
const Faces := preload("res://sim/platform_faces.gd")
const Civil := preload("res://game/station_platform_civil.gd")
const SCREEN := Vector2(1.22,.69)
const HANG := 3.1 # screen centre above the platform surface
const ROOF := 5.04 # underside of the shelter roof above the platform surface

## The platform numbers each platform surface serves: an island is one surface
## with two numbers ([[1],[2,3],[4]]). A screen shows its own surface's numbers
## and marks those trains (station_boards.gd renders one pair of pages per group).
## A road with a face on each side has two numbers; the boards list its trains
## under the first (station_board.platform_number), so that one is added to the
## group's `rows`, the numbers whose rows are marked.
static func groups(station: Dictionary) -> Array:
	var Board:=preload("res://game/station_board.gd")
	var out:=[]
	if station.is_empty() or station.code=="VRLR":return out
	for face in preload("res://game/station_platform_bands.gd").faces(station):
		if not preload("res://game/station_platform_bands.gd").usable(face) or (face.island and not face.primary):continue
		var numbers:=[face_number(station,face.edge,face.platform_side)]
		var rows:=[Board.platform_number(station,face.edge)]
		if face.island and station.platform_tracks.has(face.partner):
			var other: int=face_number(station,face.partner,-face.platform_side)
			if other not in numbers:numbers.append(other)
			rows.append(Board.platform_number(station,face.partner))
		numbers.sort()
		if not out.any(func(g):return g.numbers==numbers):out.append({numbers=numbers,rows=rows})
	return out

## The number of one face of a road (its own of the two, when it has a face each side).
static func face_number(station: Dictionary, road: String, side: float) -> int:
	var detail: Dictionary=station.get("platform_details",{}).get(road,{})
	var numbers: Array=detail.get("platform_numbers",[])
	var at: int=detail.get("platform_sides",[]).find(side)
	if at<0:at=detail.get("platform_sides",[]).find(int(side))
	if at>=0 and at<numbers.size():return int(numbers[at])
	return preload("res://game/station_board.gd").platform_number(station,road)

## Screen sites for a station, relative to origin: [{p, basis, road, group}]
## (group = index into groups()).
## Island platforms (two faces, one surface) get one set.
static func sites(graph, station: Dictionary, origin: Vector3) -> Array:
	var result:=[]
	if station.code=="VRLR":return result
	var halt: bool=station.get("through_halt",false)
	var seen:={}
	var all:=groups(station)
	var Board:=preload("res://game/station_board.gd")
	for face in preload("res://game/station_platform_bands.gd").faces(station):
		# One set per island, on its midline under the one canopy; none on a
		# strip cut short by a neighbouring track.
		if not preload("res://game/station_platform_bands.gd").usable(face) or (face.island and not face.primary):continue
		var road: String=face.edge
		var group:=0
		for g in all.size():
			if face_number(station,road,face.platform_side) in all[g].numbers:group=g
		var side: float=face.platform_side
		var width: float=face.platform_width*2.0 if face.island else face.platform_width
		var mid: float=preload("res://game/station_furniture.gd").middle_of(graph.edges[road])
		# Hang midway between shelter columns (every 12 m from the shelter start).
		var first:=ceilf(mid-(48.0 if halt else 180.0))
		var spots:=[mid+14.0] if halt else [mid-96.0,mid+14.0,mid+110.0]
		for spot in spots:
			var s: float=first+12.0*roundf((spot-first-6.0)/12.0)+6.0
			if Civil.near_bridge(graph,station,road,s,-20,32):continue
			var f: Vector3=graph.tangent(road,s,1)
			var right:=f.cross(Vector3.UP)
			var p: Vector3=graph.position_relative(road,s,origin)+right*side*(2.02+width*.5)+Vector3.UP*(1.26+HANG)
			var key:=Vector3i(roundi(p.x/4.0),0,roundi(p.z/4.0))
			if seen.has(key):continue
			seen[key]=true
			# Across the platform where it is wide enough to keep the screen Civil.SEAT_CLEAR
			# from the tracks either side; along it on a narrow strip (Varkala's and
			# Mayyanad's, docs/lineside-clearance.md); none where even that does not fit.
			var room: float=2.02+width*.5-Civil.SEAT_CLEAR
			if room>=(SCREEN.x+.1)*.5:result.append({p=p,basis=Basis.looking_at(f),road=road,s=s,group=group})
			elif room>=.1:result.append({p=p,basis=Basis.looking_at(right),road=road,s=s,group=group})
	return result

## Housing, hanging rods and the two screen faces for every site.
static func draw(batch, root: Node3D, graph, station: Dictionary, origin: Vector3, materials: Dictionary) -> void:
	if not materials.has("board_departures"):return
	var dark:=Color(.03,.032,.036)
	for site in sites(graph,station,origin):
		var b: Basis=site.basis
		var c: Vector3=site.p
		batch.box("furniture",c,Vector3(SCREEN.x+.1,SCREEN.y+.1,.09),dark,b)
		var rod:=ROOF-HANG-SCREEN.y*.5-.05
		for x in [-.42,.42]:
			batch.box("furniture",c+b.x*x+Vector3.UP*(SCREEN.y*.5+.05+rod*.5),Vector3(.03,rod,.03),dark,b)
		for z in [1,-1]:
			var screen:=MeshInstance3D.new()
			var quad:=QuadMesh.new();quad.size=SCREEN
			screen.mesh=quad
			screen.material_override=materials.board_departures if z>0 else materials.board_arrivals
			screen.position=c+b.z*z*.047
			screen.basis=b*Basis(Vector3.UP,0.0 if z>0 else PI)
			screen.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			screen.visibility_range_end=700
			screen.name="StationBoard"
			screen.set_instance_shader_parameter("board_group",float(site.group))
			root.add_child(screen)

## The two shared screen materials (departures face, arrivals face).
static func make_materials() -> Dictionary:
	var shader:=load("res://game/shaders/station_board_screen.gdshader")
	var out:={}
	for pair in [["board_departures",0.0],["board_arrivals",.5]]:
		var m:=ShaderMaterial.new()
		m.shader=shader
		m.set_shader_parameter("page_offset",pair[1])
		out[pair[0]]=m
	return out
