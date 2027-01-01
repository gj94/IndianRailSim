extends RefCounted
## Static waiting crowd for a station's platforms, shared by the renderer
## (geographic_railway_chunk) and the walker's platform navigation, so people
## you can see are the people you cannot walk through.
## Coordinates per platform road: s along the road, `across` from the platform
## centre line (negative = towards the track edge), as station_furniture frames.
## Groups of 1-4 stand mostly under the shelter, 1.2-2.4 m back from the edge or
## along the rear band, never on the centre line where columns, benches, stalls
## and booths stand. Some carry luggage; some sit on the open-platform benches.
const Lighting := preload("res://game/station_lighting.gd")
const STANDING := ["passenger_man","passenger_sari","passenger_phone","passenger_sari_blue","villager_mundu","villager_checked","villager_umbrella"]
const SEATED := ["passenger_seated","passenger_seated_sari","passenger_seated_blue","passenger_seated_man","passenger_seated_phone"]
const BAG_COLOURS := [Color(.08,.09,.11),Color(.12,.16,.30),Color(.42,.10,.08),Color(.22,.20,.16),Color(.30,.28,.32)]

## At a station no train of the day calls at (station_calls.gd): who shelters there.
const SHELTERING := 2
static func _sheltering(out: Dictionary) -> Dictionary:
	var left:=SHELTERING
	for road in out:
		var few:=[]
		for item in out[road]:
			if left<=0 or not item.get("seated",false):continue
			few.append(item);left-=1
		out[road]=few
	return out

## Nobody waits inside the footbridge's stair or in the way past it: who would is moved along
## the platform to the stair's foot and beyond, their luggage with them.
static func _clear_of_stairs(items: Array,graph,station: Dictionary,face: Dictionary,span: Vector2) -> void:
	var Civil:=preload("res://game/station_platform_civil.gd")
	var road: String=face.edge
	var plan: Dictionary=Civil.bridge_plan(graph,station)
	for landing in plan.get("landings",{}).values():
		if not Civil.near_bridge(graph,station,road,landing.s if landing.edge==road else preload("res://game/station_platform_bands.gd").closest_s(graph,road,graph.position(landing.edge,landing.s)),-1,1):continue
		var s0: float=landing.s if landing.edge==road else preload("res://game/station_platform_bands.gd").closest_s(graph,road,graph.position(landing.edge,landing.s))
		if landing.edge==road and not is_equal_approx(float(landing.side),float(face.platform_side)):continue
		var dir: float=landing.dir
		var side_of_stair: float=(2.02+face.platform_width if face.island else float(landing.lateral))-float(landing.half)-.3
		for item in items:
			var along: float=(item.s-s0)*dir
			var lateral: float=2.02+face.platform_width*.5+item.across
			if along<-1.0 or along>14.2:continue
			# A body's width free on one side of them at least.
			if maxf(lateral-.4-2.22,side_of_stair-lateral-.4)>.6:continue
			var by:=dir*15.4
			if item.s+by<span.x+2.0 or item.s+by>span.y-2.0:by=-by
			item.s+=by
			for bag in item.bags:bag.s+=by

## {road: [item]}; item = {kind, s, across, angle, bags:[{s,across,size,colour}]}.
static func plan(graph, station: Dictionary) -> Dictionary:
	var out:={}
	if station.get("through_halt",false) or station.code=="VRLR":return out
	var surfaces:=[]
	var rng:=RandomNumberGenerator.new();rng.seed=hash(station.code+"crowd")
	var Bands:=preload("res://game/station_platform_bands.gd")
	for road in station.platform_tracks:
		if station.platform_details[road].platform_width<=0:continue
		# The drawn face (station_platform_bands): an island face reaches the
		# midline; a face cut short by a neighbouring track may hold nobody.
		var detail: Dictionary=Bands.face(station,road)
		# Under 2.6 m there is no room to wait clear of the edge and the columns.
		if detail.is_empty() or detail.platform_width<2.6:continue
		var width: float=detail.platform_width
		# The platform as it lies on its road (station_furniture.gd): mapped ones are off its middle.
		var span: Vector2=preload("res://game/station_furniture.gd")._span_of(graph.edges[road])
		var mid: float=preload("res://game/station_furniture.gd").middle_of(graph.edges[road])
		# Two roads drawn as the very same surface: populate it once. (The two
		# halves of an island are separate surfaces, each with its own people.)
		var f: Vector3=graph.tangent(road,mid,1)
		var centre: Vector3=graph.position(road,mid)+f.cross(Vector3.UP)*detail.platform_side*(2.02+width*.5)
		if surfaces.any(func(c):return c.distance_to(centre)<1.0):continue
		surfaces.append(centre)
		var items:=[]
		var half:=180.0
		var major: bool=station.get("major",false)
		var groups:=(26 if major else 12)+(6 if width>=6 else 0)
		# Between the yellow line and the centre-line columns (0.35 m clear).
		var edge_band:=Vector2(-width*.5+.6,minf(minf(-width*.5+2.4,-.35),width*.5-.45))
		var rear_ok:=width>=4.4
		var rear_band:=Vector2(.9,width*.5-1.5)
		for g in groups:
			# Most people wait in the shade.
			var s:=clampf(mid+rng.randf_range(-half*.92,half*.92)*(1.0 if rng.randf()<.8 else 1.6),span.x+4,maxf(span.x+4,span.y-4))
			var rear: bool=rear_ok and rng.randf()<.3
			var band: Vector2=rear_band if rear else edge_band
			if band.y-band.x<.3:band=edge_band
			var across:=rng.randf_range(band.x,band.y)
			# Columns every 12 m on the centre line only; still keep groups off
			# the exact column rows so nobody stands half inside a post.
			var size:=1+int(rng.randf()*rng.randf()*4.0)
			var facing:=-PI*.5+rng.randf_range(-.5,.5) # towards the track edge
			for m in size:
				var ms:=s+(m-(size-1)*.5)*.62+rng.randf_range(-.12,.12)
				var ma:=clampf(across+rng.randf_range(-.35,.35),band.x,band.y)
				var angle:=facing if m==0 or rng.randf()<.6 else facing+rng.randf_range(-1.6,1.6)
				items.append({kind=STANDING[rng.randi_range(0,STANDING.size()-1)],s=ms,across=ma,angle=angle,bags=[]})
			if rng.randf()<.55:
				var bags:=[]
				for b in 1+int(rng.randf()<.35):
					var size_v:=Vector3(.42,.58,.24) if rng.randf()<.5 else Vector3(.55,.30,.30)
					bags.append({s=s+(size*.5)*.62+.35+b*.5,across=clampf(across+.25,band.x,band.y),size=size_v,colour=BAG_COLOURS[rng.randi_range(0,BAG_COLOURS.size()-1)]})
				items[-1].bags=bags
		# Seated passengers on the open-platform benches (station_furniture rule).
		var posts:=Lighting.post_positions(span,mid,half)
		for k in range(posts.size()-1):
			if k%2==1 or posts[k+1]-posts[k]>40:continue
			var bench: float=(posts[k]+posts[k+1])*.5
			if preload("res://game/station_platform_civil.gd").near_bridge(graph,station,road,bench,-20,32):continue
			if preload("res://game/station_furniture.gd").no_bench(graph,detail,bench):continue
			var island: bool=detail.island
			var seat_across: float=preload("res://game/station_furniture.gd").bench_lateral(detail)-2.02-width*.5-.06
			for seat in [-.5,.45]:
				if rng.randf()<.45:
					var item:={kind=SEATED[rng.randi_range(0,SEATED.size()-1)],s=bench+seat,across=seat_across,angle=-PI*.5,bags=[],seated=true}
					if island:item.facing_track=true
					items.append(item)
		_clear_of_stairs(items,graph,station,detail,span)
		if detail.has("cut"): # (nobody and nothing where another track takes the floor)
			var on:=func(item: Dictionary)->bool:return not preload("res://game/station_platform_civil.gd").off_floor(graph,detail,item.s,item.s,2.02+width*.5+item.across-.4)
			items=items.filter(on)
			for item: Dictionary in items:item.bags=item.bags.filter(on)
		out[road]=items
	return _sheltering(out) if preload("res://game/station_calls.gd").quiet(graph,station) else out
