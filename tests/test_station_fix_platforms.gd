extends RefCounted
## Station fixes, 1 December 2026: island platforms, the station footbridge,
## platform backs and the generic building's entrance (station audit causes 2, 3).
const Bands:=preload("res://game/station_platform_bands.gd")
const Civil:=preload("res://game/station_platform_civil.gd")
const Boundary:=preload("res://game/station_platform_boundary.gd")
const Crowd:=preload("res://game/platform_crowd_plan.gd")
const Nav:=preload("res://game/platform_navigation.gd")
static var _world

func world():
	if _world==null:_world=preload("res://sim/layouts/kerala_coast.gd").build()
	return _world

func _station(code: String) -> Dictionary:
	return world().stations.filter(func(s):return s.code==code)[0]

func _face(station: Dictionary,road: String) -> Dictionary:
	return Bands.face(station,station.code+"_"+road)

func test_back_to_back_faces_closer_than_a_track_are_one_island():
	# The audit's trenches: 1.6 m (and Kollam's 0.22 m slot, Thiruvananthapuram North's 1.5 m).
	for pair in [["ERS","P4","P5"],["KTYM","P1","P4"],["KTYM","P2","P3"],["CLT","P1","P4"],["SRR","P2","P3"],["TCR","P1","P4"],["AWY","P2","P3"],["QLN","P1","P3"],["TVCN","P1","P4"]]:
		var st:=_station(pair[0])
		var a:=_face(st,pair[1]);var b:=_face(st,pair[2])
		if not a.island or not b.island or a.partner!=b.edge or a.primary==b.primary:return "Not one island: "+str(pair)
		# Both halves end on the midline between the two tracks.
		var distance: float=absf(float(a.offset)-float(b.offset))
		if absf(2.02+a.platform_width-distance*.5)>.001 or absf(2.02+b.platform_width-distance*.5)>.001:return "Halves miss the midline: "+str(pair)
	# A space a track could use (2 x 2.02 m) is not an island: Kollam P4/P6 (12.4 m).
	if _face(_station("QLN"),"P4").island:return "Kollam P4 joined across open ground"
	return true

func test_island_halves_meet_along_the_whole_platform():
	var w=world()
	for code in ["QLN","KTYM","ERS","TVCN"]:
		var st:=_station(code)
		for f in Bands.faces(st):
			if not f.island:continue
			var other:=Bands.face(st,f.partner,-f.platform_side)
			var span: Vector2=preload("res://sim/berth_clearance.gd").platform_span(w,f.edge)
			for s in range(ceili(span.x+10),floori(span.y-10),40):
				var a: Vector3=w.graph.position(f.edge,s)+w.graph.tangent(f.edge,s,1).cross(Vector3.UP)*f.platform_side*(2.02+f.platform_width)
				var t:=Bands.closest_s(w.graph,f.partner,a)
				var b: Vector3=w.graph.position(f.partner,t)+w.graph.tangent(f.partner,t,1).cross(Vector3.UP)*other.platform_side*(2.02+other.platform_width)
				if Vector2(a.x-b.x,a.z-b.z).length()>.05:return "%s: trench between %s and %s at s %d" % [code,f.edge,f.partner,s]
	return true

func test_no_platform_slab_is_drawn_over_a_neighbouring_track_anywhere():
	var checked:=0
	for st in world().stations:
		for f in Bands.faces(st):
			checked+=1
			var lo: float=float(f.get("offset",0))+f.platform_side*2.02
			var hi: float=float(f.get("offset",0))+f.platform_side*(2.02+f.platform_width)
			for r in st.get("operating_roads",[]):
				if int(r.road)==int(f.road):continue
				var o: float=r.offset
				var d:=0.0
				if o<minf(lo,hi):d=minf(lo,hi)-o
				elif o>maxf(lo,hi):d=o-maxf(lo,hi)
				if d<2.01:return "%s: %s slab %.2f m from road %d" % [st.code,f.edge,d,r.road]
	# Shoranur road 7 moved out to 30.3 m (R89): P5 and P7 now share a real island.
	var srr:=_station("SRR")
	if not Bands.usable(_face(srr,"P5")) or not Bands.usable(_face(srr,"P7")):return "Shoranur P5/P7 island not usable"
	return true if checked>250 else "Too few faces: %d" % checked

func test_station_footbridge_crosses_square_and_every_stair_meets_it():
	var w=world()
	for code in ["QLN","KTYM","ERS","TVCN","CLT"]:
		var st:=_station(code)
		var plan:=Civil.bridge_plan(w.graph,st)
		if plan.is_empty() or plan.landings.size()<2:return "No footbridge at "+code
		for landing in plan.landings.values():
			var at: Vector3=w.graph.position(landing.edge,landing.s)
			# On the one crossing line, square to the first platform road.
			if absf((at-plan.p).dot(plan.f))>.2:return "%s: stair on %s %.2f m off the deck" % [code,landing.edge,(at-plan.p).dot(plan.f)]
			var span: Vector2=preload("res://sim/berth_clearance.gd").platform_span(w,landing.edge)
			for along in [-.3,12.9]:
				var s: float=landing.s+landing.dir*along
				if s<span.x or s>span.y:return "%s: stair on %s off the platform end" % [code,landing.edge]
			var f:=Bands.face(st,landing.edge,landing.side)
			var room: float=f.platform_width*(2.0 if f.island else 1.0)
			if landing.lateral-1.15<2.02-.01 or landing.lateral+1.15>2.02+room+.01:return "%s: stair wider than %s" % [code,landing.edge]
	return true

func test_open_platform_backs_are_fenced_and_island_halves_are_not():
	var qln:=_station("QLN")
	if not Bands.fenced(_face(qln,"P2")) or not Bands.fenced(_face(qln,"P4")):return "Kollam P2/P4 backs open"
	if Bands.fenced(_face(qln,"P1")) or Bands.fenced(_face(_station("KTYM"),"P2")):return "Fence down an island"
	return true

func test_generic_station_building_has_a_way_onto_its_platform():
	var w=world()
	var awy:=_station("AWY")
	var e:=Boundary.building_entrance(w,awy)
	if e.is_empty() or e.edge!="AWY_P1":return "Aluva shed has no entrance onto P1"
	if e.gap<5 or e.gap>40:return "Implausible path length %.1f" % e.gap
	# Authored buildings lay out their own entrances.
	return Boundary.building_entrance(w,_station("ERS")).is_empty()

func test_waiting_crowd_and_walker_stay_on_the_drawn_slab():
	var w=world()
	for code in ["QLN","KTYM","SRR","VAK","ERS","TVCN","AWY"]:
		var st:=_station(code)
		var plan:=Crowd.plan(w.graph,st)
		for road in plan:
			var f:=Bands.face(st,road)
			for item in plan[road]:
				var lateral: float=2.02+f.platform_width*.5+item.across
				if lateral<2.3 or lateral>2.02+f.platform_width-.2:return "%s %s: person off the slab at %.2f" % [code,road,lateral]
		for f in Bands.faces(st):
			var nav=Nav.new(w,f.edge,int(f.platform_side))
			if not nav.edge.is_empty() and absf(nav.width-f.platform_width)>.001:return "Walker surface differs from the slab on "+f.edge
	return true
