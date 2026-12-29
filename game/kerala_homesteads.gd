extends RefCounted
## Reconstructed Kerala homesteads where OpenStreetMap has no building outlines.
## Lineside Kerala is near-continuous: houses every few tens of metres along
## every lane, each in its own coconut/banana/mango home garden. This is an
## artistic infill, not surveyed property. Houses are emitted as ordinary
## synthetic building features so they share the mapped-building pipeline
## (foundations, fitted detailed models, impostors, night windows, clearances).
## Everything is seeded from absolute route metres: tile streaming and
## floating-origin shifts never move a house.
const Budget := preload("res://game/railway_render_budget.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const Towns := preload("res://game/kerala_towns.gd")
const Tamil := preload("res://game/tamil_towns.gd")
# Lanes that houses front onto, with their reserved half-width (m).
const LANES := {"residential":2.25,"unclassified":2.25,"tertiary":2.75,"secondary":3.25,"primary":4.0,"service":1.8,"track":1.4,"living_street":2.0,"trunk":4.5}
const SINGLE := ["kerala_veranda","laterite_cottage","tiled_house","tiled_cottage","kerala_bungalow","tf3_BLD_Home_Concrete_01"]
const DOUBLE := ["balcony_villa","townhouse"]
const SPACING := 27.0   # mean frontage per plot along a lane
const BILLBOARD_RAIL := 70.0 # = geographic_scenery_chunk.gd IMPOSTOR_RAIL
const MIN_RAIL := 30.0  # keep the railway boundary and cess open
const BLOCKED := [2,4,5,8] # farmland/meadow, water, beach, platform (roads and buildings use exact occupancy)

static func _hash01(a: float, b: float, salt: int) -> float:
	return float(posmod(hash(Vector3i(roundi(a*4.0),roundi(b*4.0),salt)),100000))/100000.0

## Synthetic building features for one detailed tile (tile-local coordinates).
static func infill(c, features: Array) -> Array:
	var out:=[]
	var catalog: Dictionary=c.assets.catalog
	var origin:=Vector2(c.origin.x,c.origin.z)
	for feature in features:
		if feature.kind!="road":continue
		var tags: Dictionary=feature.tags
		var half: float=LANES.get(tags.get("highway",""),-1.0)
		if half<0 or tags.get("bridge","no")!="no" or tags.get("tunnel","no")!="no":continue
		for line in c._lines(feature.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				var length:=a.distance_to(b)
				if length<8:continue
				var along:=(b-a)/length
				var normal:=Vector2(-along.y,along.x)
				# Plots sit on an absolute lattice along the segment so both
				# neighbouring tiles agree which side of the seam owns a house.
				var first:=ceilf(_project(a+origin,along)/SPACING)*SPACING
				var t:=first-_project(a+origin,along)
				while t<length:
					var at:=a+along*t
					var abs_at:=at+origin
					# Town cores: the shop row (game/kerala_towns.gd) owns this frontage.
					if Towns.claims(c,abs_at,tags.get("highway","")):
						t+=SPACING;continue
					for side in [-1,1]:
						var roll:=_hash01(abs_at.x,abs_at.y,side)
						if roll<.22:continue # an empty plot, garden or lane
						var house:=_plot(c,catalog,abs_at,at,along,normal*side,half,roll)
						if not house.is_empty():out.append(house)
					# Coimbatore and Podanur: houses wall to wall, a second plot between.
					if t+SPACING*.5<length and Tamil.urban(abs_at)>.5 and Tamil.tn(c,abs_at)>.5:
						var mid:=at+along*SPACING*.5
						for side in [-1,1]:
							var roll:=_hash01(abs_at.x+11.0,abs_at.y,side)
							if roll<.15:continue
							var house:=_plot(c,catalog,mid+origin,mid,along,normal*side,half,roll)
							if not house.is_empty():out.append(house)
					t+=SPACING
	_off_lane(c,catalog,out)
	return out

## Homesteads on unmapped footpaths: an absolute 40 m lattice, about half the
## cells built, each house turned to the nearest mapped lane when one is close.
const LATTICE := 40.0
static func _off_lane(c, catalog: Dictionary, out: Array) -> void:
	var origin:=Vector2(c.origin.x,c.origin.z)
	var lo:=Vector2i(floori(origin.x/LATTICE),floori(origin.y/LATTICE))
	var hi:=Vector2i(floori((origin.x+512)/LATTICE),floori((origin.y+512)/LATTICE))
	for gz in range(lo.y,hi.y+1):
		for gx in range(lo.x,hi.x+1):
			var cell:=Vector2(gx,gz)*LATTICE
			var roll:=_hash01(cell.x,cell.y,53)
			if roll<.48:continue
			var abs_at:=cell+Vector2(_hash01(cell.x,cell.y,59),_hash01(cell.y,cell.x,61))*LATTICE*.7+Vector2.ONE*LATTICE*.15
			var at:=abs_at-origin
			if at.x<4 or at.y<4 or at.x>508 or at.y>508:continue
			var rail: Dictionary=c.geo.nearest_rail(abs_at.x,abs_at.y)
			if rail.distance<MIN_RAIL+6 or rail.distance>Budget.CORRIDOR_WIDTH-10:continue
			var front:=preload("res://game/kerala_scenery.gd").frontage(c,at,c.tile_features)
			var out_dir:=-front.normalized() if front.length()>1 else Vector2.from_angle(roundf(_hash01(cell.x,cell.y,67)*4)*PI*.5)
			var along:=Vector2(-out_dir.y,out_dir.x)
			var house:=_plot(c,catalog,abs_at,at,along,out_dir,-4.0,(roll-.48)/.52)
			if not house.is_empty():out.append(house)

static func _project(p: Vector2, axis: Vector2) -> float:
	return p.dot(axis)

static func _plot(c, catalog: Dictionary, abs_at: Vector2, at: Vector2, along: Vector2, out_dir: Vector2, half: float, roll: float) -> Dictionary:
	# No homesteads inside the Walayar reserve forest (game/scenery_regions.gd).
	if Tamil.reserve(c,abs_at):return {}
	# Tamil Nadu: flat-roofed RCC houses and village houses, drawn by tamil_towns.gd.
	# The weight rises gradually from Kanjikode to the border (scenery_regions.tamil_country).
	var tamil: bool=Tamil.country(c,abs_at)>_hash01(abs_at.x,abs_at.y,97)*.9+.05
	var village: bool=tamil and Tamil.village(c,abs_at)
	var two_storey:=roll>.86
	if tamil and not village:two_storey=roll>(.5 if Tamil.urban(abs_at)>.5 else .7)
	var kinds: Array=DOUBLE if two_storey else SINGLE
	var kind: String=kinds[posmod(int(roll*9973.0),kinds.size())]
	if not catalog.has(kind):
		kind=SINGLE[0]
		if not catalog.has(kind):return {}
	var size: Array=catalog[kind].godot_size
	var width: float=float(size[0])+.4
	var depth: float=float(size[2])+.4
	if tamil:
		var tn_size:=Tamil.house_size(roll,village)
		width=tn_size.x;depth=tn_size.y
	elif _hash01(abs_at.y,abs_at.x,7)<.5:var swap:=width;width=depth;depth=swap
	var setback:=lerpf(3.5,9.0,_hash01(abs_at.x,abs_at.y,11))
	var jitter:=(_hash01(abs_at.x,abs_at.y,13)-.5)*6.0
	var centre:=at+along*jitter+out_dir*(half+setback+depth*.5)
	var ring:=PackedVector2Array()
	for corner in [Vector2(-.5,-.5),Vector2(.5,-.5),Vector2(.5,.5),Vector2(-.5,.5)]:
		ring.append(centre+along*corner.x*width+out_dir*corner.y*depth)
	for p in ring:
		# The whole footprint must belong to this tile (no half-houses at seams).
		if p.x<2 or p.y<2 or p.x>510 or p.y>510:return {}
		if c._class_at(p.x,p.y) in BLOCKED:return {}
	if c._class_at(centre.x,centre.y)==3 and _hash01(abs_at.x,abs_at.y,17)>.35:return {}
	for water in c.water_levels:
		if c._inside(centre,water.geometry):return {}
	var absolute:=centre+Vector2(c.origin.x,c.origin.z)
	var rail: Dictionary=c.geo.nearest_rail(absolute.x,absolute.y)
	if rail.distance<MIN_RAIL+depth*.5 or rail.distance>Budget.CORRIDOR_WIDTH-6:return {}
	if StationSites.contains(c.geo.station_sites,absolute.x,absolute.y,maxf(width,depth)+10):return {}
	if not c.mapped_rail_clearance.clear_polygon(ring,8.0):return {}
	if not c.occupancy.clear_polygon(ring,2.0):return {}
	if c.geo.vegetation_clearance!=null:
		var envelope:=PackedVector2Array()
		for p in ring:envelope.append(p+Vector2(c.origin.x,c.origin.z))
		if not preload("res://game/platform_back.gd").leaves(c.geo.vegetation_clearance,envelope,2.0):return {}
	# Steep ground would need a retaining plinth taller than a homestead has.
	var heights:=[]
	for p in ring:heights.append(c._ground(p.x,p.y))
	if not heights.all(func(h):return is_finite(h)) or heights.max()-heights.min()>1.6:return {}
	var closed:=[]
	for p in ring:closed.append([p.x,p.y])
	closed.append([ring[0].x,ring[0].y])
	var id:="infill_%d_%d" % [roundi(absolute.x),roundi(absolute.y)]
	# Register now so the next plot along the lane respects this one.
	c.occupancy.add_polygon(ring,.6,id)
	if tamil:
		var low: float=heights.min();var high: float=heights.max()
		var seed:=_hash01(absolute.x,absolute.y,101)
		if village:
			Tamil.village_house(c,centre,along,out_dir,width,depth,seed,low,high)
			# A cattle shed and a haystack beside about one village house in three.
			var yard:=centre+along*(width*.5+3.2)
			if seed>.62 and c.occupancy.clear(yard,3.5) and yard.x>6 and yard.y>6 and yard.x<506 and yard.y<506:
				Tamil.cattle_yard(c,yard,along,out_dir,seed,c._ground(yard.x,yard.y))
				c.occupancy.add_road(yard,yard,3.5)
		else:
			var storeys:=1
			if two_storey:storeys=2
			var towns: Array=Towns._towns(c)
			if two_storey and Towns.intensity(towns,absolute)>.45 and seed>.6:storeys=3
			Tamil.flat_house(c,centre,along,out_dir,width,depth,storeys,seed,low,high)
		c.rendered_buildings.append({id=id,tags={"building":"house","source":"tamil_infill"},ring=ring,centre=centre,floor_y=high,detail={kind="tamil_house"},tamil=true})
		return {}
	return {kind="building",id=id,geometry={type="Polygon",coordinates=[closed]},
		tags={"building":"house","building:levels":"2" if two_storey else "1","source":"reconstructed_infill"}}

## Home gardens: a few palms, a banana stand and sometimes a mango tree around
## every low house near the line (mapped or infill). Call after buildings.
static func gardens(c) -> int:
	var placed:=0
	for residence in c.rendered_buildings:
		if residence.detail.is_empty():continue
		var centre: Vector2=residence.centre
		var absolute:=centre+Vector2(c.origin.x,c.origin.z)
		var rail: Dictionary=c.geo.nearest_rail(absolute.x,absolute.y)
		if rail.distance>Budget.CORRIDOR_WIDTH:continue
		var radius:=0.0
		for p in residence.ring:radius=maxf(radius,p.distance_to(centre))
		# Full-mesh gardens beside the line keep 3-6 trees; billboard gardens 4-8.
		var count:=(3+posmod(hash(residence.id),4)) if rail.distance<BILLBOARD_RAIL+10.0 else (4+posmod(hash(residence.id),5))
		# Tamil Nadu: a swept earth yard with a neem or a palmyra, not a coconut garden.
		var tamil_yard: bool=residence.get("tamil",false) or Tamil.country(c,absolute)>.5
		if tamil_yard:count=posmod(hash(residence.id),3)
		for k in count:
			var angle:=_hash01(absolute.x+k,absolute.y,31)*TAU
			var reach:=radius+lerpf(3.0,10.0,_hash01(absolute.x,absolute.y+k,37))
			var p:=centre+Vector2(cos(angle),sin(angle))*reach
			if p.x<4 or p.y<4 or p.x>508 or p.y>508:continue
			if c._class_at(p.x,p.y) in [4,5,6,7,8]:continue
			if not c.occupancy.clear(p,2.2):continue
			var abs_p:=p+Vector2(c.origin.x,c.origin.z)
			var r: Dictionary=c.geo.nearest_rail(abs_p.x,abs_p.y)
			if r.distance<16 or c._near_mapped_rail(p,9):continue
			var near_line: bool=r.distance<22.0 # no tall crowns at the railway boundary
			if c.geo.vegetation_clearance!=null and not c.geo.vegetation_clearance.clear(abs_p,4.0):continue
			var y: float=preload("res://game/geographic_planting_site.gd").height(c,p,.6)
			if not is_finite(y):continue
			var pick:=_hash01(abs_p.x,abs_p.y,41)
			var kind:="coconut_palm"
			if pick>.82:kind="mango_tree"
			elif pick>.62:kind="banana_clump"
			elif pick>.52:kind="young_palm"
			elif pick<.18:kind="tf3_KL_LS_Coconut_Leaning_B"
			if near_line and kind not in ["banana_clump","young_palm"]:kind="banana_clump" if pick>.5 else "young_palm"
			var size:=lerpf(.8,1.2,_hash01(abs_p.y,abs_p.x,43))
			if tamil_yard:
				# Neem in most yards, a palmyra now and then; none tall at the boundary.
				if near_line:continue
				kind="palmyra_palm" if pick>.72 else "neem_tree"
				if not c.library.catalog.has(kind):continue
				var tn_scale:=Vector3.ONE*lerpf(.7,1.0,_hash01(abs_p.y,abs_p.x,43))
				if r.distance>=BILLBOARD_RAIL:c.library.place_far(kind,Vector3(p.x,y,p.y),pick*TAU*7.0,tn_scale)
				else:c.library.place(kind,Vector3(p.x,y,p.y),pick*TAU*7.0,tn_scale)
				c.occupancy.add_road(p,p,1.4)
				placed+=1
				continue
			var scale:=Vector3.ONE*size
			# Garden coconuts stand well above the roofs (18-25 m).
			# Gardens beside the line (under 45 m) are lifted little: see the
			# GPU note in geographic_scenery_chunk.gd _planting.
			if kind in ["coconut_palm","tf3_KL_LS_Coconut_Leaning_B"]:scale=Vector3(size,lerpf(1.0,1.15,_hash01(abs_p.x+3,abs_p.y,47)) if r.distance<45.0 else lerpf(1.2,1.55,_hash01(abs_p.x+3,abs_p.y,47)),size)
			# Beyond the full-mesh band the garden is drawn by billboards only.
			if r.distance>=BILLBOARD_RAIL:c.library.place_far(kind,Vector3(p.x,y,p.y),pick*TAU*7.0,scale)
			else:c.library.place(kind,Vector3(p.x,y,p.y),pick*TAU*7.0,scale)
			c.occupancy.add_road(p,p,1.4)
			placed+=1
	return placed
