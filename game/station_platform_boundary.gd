extends RefCounted
## Rear parapet walls on outer platforms only; islands and entrances stay unobstructed.
static func outer_face(station: Dictionary,face: Dictionary) -> bool:
	var position: float=face.get("offset",0)+face.platform_side*(2.02+face.platform_width)
	for road in station.operating_roads:
		if (road.offset-position)*face.platform_side>0:return false
	return true

## Drawn faces (station_platform_bands) take the wall when they are outer, or
## when open ground at least 2 x 2.02 m wide lies behind them (Kollam P2 and P4).
## Island halves never do. Where a generic stand-in building (no surveyed
## assembly, so no laid-out entrances) stands behind a fenced face, the fence
## opens on a flight of steps and a paved path to the building's front (Aluva
## and the other northern and Kottayam-line stations).
static func draw(batch,geo,world: RailWorld,station: Dictionary,origin: Vector3) -> void:
	var sites=preload("res://game/coastal_station_sites.gd")
	var Bands:=preload("res://game/station_platform_bands.gd")
	var entrance:=building_entrance(world,station,geo)
	for face in Bands.faces(station):
		if not Bands.fenced(face):continue
		var span:=preload("res://sim/berth_clearance.gd").platform_span(world,face.edge)
		var gate:=INF
		if not entrance.is_empty() and entrance.edge==face.edge and is_equal_approx(float(entrance.side),float(face.platform_side)):
			gate=entrance.s
			if not entrance.get("through",false):_steps(batch,geo,world,face,entrance,origin)
		# Wall pieces 3 m long; none across the gate or where a building fronts the platform.
		var Wall:=preload("res://game/station_boundary_mesh.gd")
		var pieces:=[]
		# It stands at the far side of the strip behind the platform, where there is one.
		const Back:=preload("res://game/platform_back.gd")
		var strip:=Back.strip(station,face.edge,face.platform_side)
		for s in range(ceili(span.x+4),floori(span.y-4),3):
			var s_b:=minf(s+3,span.y-4)
			var a:=world.graph.position_relative(face.edge,s,origin)
			var b:=world.graph.position_relative(face.edge,s_b,origin)
			var right_a: Vector3=world.graph.tangent(face.edge,s,1).cross(Vector3.UP)*face.platform_side
			var right_b: Vector3=world.graph.tangent(face.edge,s_b,1).cross(Vector3.UP)*face.platform_side
			# Outer face 2 cm proud of the platform's rear retaining face.
			var inner: float=2.02+face.platform_width+.02-Wall.THICK
			a+=right_a*(inner+Back.deep(strip,s));b+=right_b*(inner+Back.deep(strip,s_b))
			var mid: Vector3=(a+b)*.5+origin
			var open:=absf(s+1.5-gate)<3.0 or preload("res://game/station_walk_front.gd").open_at(world,station,face.edge,face.platform_side,s+1.5) or preload("res://game/station_platform_civil.gd").cut_short(world.graph,face,s+1.5) or sites.contains(geo.station_sites,mid.x,mid.z,3)
			pieces.append({s=s,a=a,b=b,out=(right_a+right_b).normalized(),open=open})
		var picket: bool=preload("res://game/station_dressing.gd").picket_fenced(station)
		for i in pieces.size():
			var piece: Dictionary=pieces[i]
			if piece.open:continue
			var a: Vector3=piece.a;var b: Vector3=piece.b
			var out: Vector3=piece.out
			var ga: float=geo.ground_at(a.x+out.x*Wall.THICK+origin.x,a.z+out.z*Wall.THICK+origin.z)
			var gb: float=geo.ground_at(b.x+out.x*Wall.THICK+origin.x,b.z+out.z*Wall.THICK+origin.z)
			var cap_a: bool=i==0 or pieces[i-1].open
			var cap_b: bool=i==pieces.size()-1 or pieces[i+1].open
			if picket:
				# Halts: a white picket fence with orange posts (station_dressing.gd).
				preload("res://game/station_dressing.gd").picket_fence(batch,a+out*.16+Vector3.UP*1.26,b+out*.16+Vector3.UP*1.26,out)
				continue
			Wall.wall(batch,a+Vector3.UP*1.26,b+Vector3.UP*1.26,out,ga,gb,cap_a,cap_b,posmod(int(piece.s),6)<3)

## The generic station building (geographic_railway_chunk.build_station) and the
## face whose rear looks at it, for stations with no surveyed assembly (whose
## sites carry no entrances). {} for an authored building, or when no fenced
## face lies between the building and the tracks.
## {edge, side, s, front: building front centre (world), building: centre (world)}
static func building_entrance(world: RailWorld,station: Dictionary,geo=null) -> Dictionary:
	if station.get("platform_tracks",[]).is_empty() or preload("res://game/authored_station.gd").available(station.code):return {}
	var graph: TrackGraph=world.graph
	# The building's rear (towards the tracks), from its site plan.
	var plan: Dictionary=preload("res://game/station_building_places.gd").plans(world,station)[0]
	var centre: Vector3=plan.building
	var front: Vector3=centre+plan.basis.z*plan.footprint.y*.5
	var Bands:=preload("res://game/station_platform_bands.gd")
	var best:={}
	for face in Bands.faces(station):
		if not Bands.fenced(face) or not Bands.usable(face):continue
		var s:=Bands.closest_s(graph,face.edge,front)
		var span:=preload("res://sim/berth_clearance.gd").platform_span(world,face.edge)
		if s<span.x+8 or s>span.y-8:continue
		var out:=graph.tangent(face.edge,s,1).cross(Vector3.UP)*float(face.platform_side)
		var back: Vector3=graph.position(face.edge,s)+out*(2.02+face.platform_width)
		# The face's rear must look at the building, and be the nearest such rear.
		var gap: float=(front-back).dot(out)
		# A building on the platform's rear edge (kerala_station_building.gd) is
		# entered straight from the platform: the way runs through its doors and
		# booking hall to the porch, at platform level, with no steps.
		if gap>-1.0 and gap<2.0:
			var porch: Vector3=centre-plan.basis.z*plan.footprint.y*.5
			var through: float=gap+plan.footprint.y
			if best.is_empty() or through<best.gap:best={edge=face.edge,side=face.platform_side,s=s,front=porch,building=centre,gap=through,through=true}
			continue
		if gap<2.0 or gap>60:continue
		if best.is_empty() or gap<best.gap:best={edge=face.edge,side=face.platform_side,s=s,front=front,building=centre,gap=gap}
	return best

## A flight of steps down the rear wall of the face and a paved path to the
## building's front.
static func _steps(batch,geo,world: RailWorld,face: Dictionary,entrance: Dictionary,origin: Vector3) -> void:
	var graph: TrackGraph=world.graph
	var s: float=entrance.s
	var f:=graph.tangent(face.edge,s,1)
	var out:=f.cross(Vector3.UP)*float(face.platform_side)
	var back: Vector3=graph.position_relative(face.edge,s,origin)+out*(2.02+face.platform_width)
	var top: float=back.y+1.26
	var ground:=func(p: Vector3)->float:return geo.ground_at(p.x+origin.x,p.z+origin.z)
	var basis:=Basis(f,Vector3.UP,out)
	var g: float=ground.call(back+out*2.0)
	var count:=clampi(ceili((top-g)/.17),0,12)
	var rise: float=(top-g)/maxi(count,1)
	for i in count:
		var step_top: float=top-(i+1)*rise
		var at: Vector3=back+out*(.15+i*.30)
		var bottom: float=minf(ground.call(at),step_top)-.3
		batch.box("concrete",Vector3(at.x,(step_top+bottom)*.5,at.z),Vector3(3.0,step_top-bottom,.30),Color.WHITE,basis)
	for signum in [-1.0,1.0]:
		# Low cheek walls either side of the flight.
		var a: Vector3=back+f*signum*1.6
		var b: Vector3=back+f*signum*1.6+out*(count*.30)
		batch.quad("concrete",Vector3(a.x,ground.call(a)-.3,a.z),Vector3(b.x,ground.call(b)-.3,b.z),Vector3(b.x,maxf(g,ground.call(b))+.25,b.z),Vector3(a.x,top+.25,a.z),f*signum)
		batch.quad("concrete",Vector3(b.x,ground.call(b)-.3,b.z),Vector3(a.x,ground.call(a)-.3,a.z),Vector3(a.x,top+.25,a.z),Vector3(b.x,maxf(g,ground.call(b))+.25,b.z),-f*signum)
	# Paved path from the foot of the steps to the building's front.
	var foot: Vector3=back+out*(count*.30)
	var front: Vector3=entrance.front-origin
	var length: float=(front-foot).dot(out)
	if length<=.5:return
	var pieces:=maxi(1,ceili(length/1.5))
	var path_style:={id=1.0,tint=Color(.60,.58,.53)}
	for i in pieces:
		var a: Vector3=foot+out*(length*i/pieces)
		var b: Vector3=foot+out*(length*(i+1)/pieces)
		var ya: float=ground.call(a)+.05;var yb: float=ground.call(b)+.05
		var d0: float=length*i/pieces;var d1: float=length*(i+1)/pieces
		preload("res://game/station_platform_civil.gd").floor_quad(batch,Vector3(a.x,ya,a.z)-f*1.5,Vector3(b.x,yb,b.z)-f*1.5,Vector3(b.x,yb,b.z)+f*1.5,Vector3(a.x,ya,a.z)+f*1.5,path_style,[Vector2(-1.5,d0),Vector2(-1.5,d1),Vector2(1.5,d1),Vector2(1.5,d0)])
