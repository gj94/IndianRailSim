extends RefCounted
## Contextual reconstruction, NOT surveyed property/boat positions. Uses mapped
## land/water/roads and the same railway/station exclusions as the base renderer.
const ASSETS:=["banana_clump","country_canoe","fishing_skiff","courtyard_well","fishing_net_rack","rice_green","rice_ripe",
	# The new lines' plants (game/regional_flora.gd), read at start-up with the rest.
	"palmyra_palm","neem_tree","thorn_scrub","teak_tree","bamboo_clump",
	"land_rubber_tree","land_areca_palm","land_areca_pepper_palm","land_hay_kuna","land_pump_shed","land_scarecrow","land_duck_flock","land_cheena_vala","land_kettuvallam","land_hyacinth_mat","land_laterite_stack","land_rubber_smokehouse", # game/land_scenery.gd KINDS (agent land)
	"forecourt_bike_shed","forecourt_bikes_loose","forecourt_tea_stall","forecourt_cart_stall","forecourt_auto_stand","forecourt_tree_platform","forecourt_parcels","forecourt_banner","forecourt_water_tank", # game/station_forecourt.gd KINDS (agent forecourt)
	"pway_gang_hut","pway_rest_shelter"] # game/pway_scenery.gd KINDS (agent pway)
const Sites:=preload("res://game/coastal_station_sites.gd")
const Occupancy:=preload("res://game/geographic_scenery_occupancy.gd")

## Paddy plots and bunds, an exact port of game/shaders/kerala_paddy.gdshader
## (hash, noise, parcel), so 3D rice and bund palms agree with the drawn plots.
const PLOT:=Vector2(44.0,92.0)
const M32:=0xFFFFFFFF
static func _hash(x: float,y: float) -> float:
	var qx:=(int(floorf(x+.5))+(1<<20))&M32
	var qy:=(int(floorf(y+.5))+(1<<20))&M32
	var h:=((qx*1597334677)&M32)^((qy*3812015801)&M32)
	h^=h>>16;h=(h*0x7feb352d)&M32;h^=h>>15;h=(h*0x846ca68b)&M32;h^=h>>16
	return float(h)*(1.0/4294967295.0)
static func _noise(p: Vector2) -> float:
	var i:=p.floor();var f:=p-i;f=f*f*(Vector2(3,3)-2.0*f)
	return lerpf(lerpf(_hash(i.x,i.y),_hash(i.x+1,i.y),f.x),lerpf(_hash(i.x,i.y+1),_hash(i.x+1,i.y+1),f.x),f.y)
## {edge: metres to the nearest bund, stage: crop stage 0..1, main: on a main bund}.
static func parcel(p: Vector2) -> Dictionary:
	var w:=p+Vector2(_noise(p*.0109)-.5,_noise(p*.0127+Vector2(31,17))-.5)*11.0
	var cell:=(w/PLOT).floor();var q:=w-cell*PLOT
	var split:=lerpf(.3,.7,_hash(cell.x+5,cell.y+9))
	var sub:=1.0 if q.y>=split*PLOT.y else 0.0
	var edge:=minf(minf(q.x,PLOT.x-q.x),minf(q.y,PLOT.y-q.y))
	if _hash(cell.x+11,cell.y+3)>.35:edge=minf(edge,absf(q.y-split*PLOT.y))
	else:sub=0.0
	var column:=fposmod(cell.x,3.0)
	var main:=(column>=2.5 and PLOT.x-q.x<=4.0) or (column<=.5 and q.x<=4.0)
	var seed:=_hash(cell.x*2.0+sub,cell.y)
	var centre:=(cell+Vector2(.5,.5))*PLOT*.0021
	return {edge=edge,stage=fposmod(_noise(centre)*1.6+seed*.22,1.0),main=main}

static func parcel_edge(p: Vector2) -> float:
	return parcel(p).edge

static func parcel_stage(p: Vector2) -> float:
	return parcel(p).stage

static func crops(c) -> void:
	# Restrained 3D rice near the observer; the continuous parcel shader carries
	# the field to the horizon. No randomness shared with the tree generator.
	for z in range(3,512,2):
		for x in range(3,512,2):
			if c._class_at(x,z)!=2:continue
			# Tamil Nadu's fields are dry crops and fallow, not rice (the ground draws them).
			if not c.flora.is_empty() and float(preload("res://game/regional_flora.gd").at(c.flora,x,z).tn)>.5:continue
			var p:=Vector2(x,z);var absolute:=p+Vector2(c.origin.x,c.origin.z)
			var plot:=parcel(absolute)
			if plot.edge<(2.4 if plot.main else 1.3):continue
			var stage: float=plot.stage
			if stage<.07 or stage>.90:continue
			var rail: Dictionary=c.geo.nearest_rail(absolute.x,absolute.y)
			if rail.distance>preload("res://game/railway_render_budget.gd").CORRIDOR_WIDTH or not dry_clear(c,p,1.4):continue
			var jitter:=Vector2(posmod(x*17+z*13,11)-5,posmod(x*7+z*19,11)-5)*.035
			var planted:=p+jitter
			var height: float=preload("res://game/geographic_planting_site.gd").height(c,planted,.2)
			if is_finite(height):c.library.place("rice_ripe" if stage>.7 else "rice_green",Vector3(planted.x,height,planted.y),float(posmod(x*17+z*13,628))*.01,Vector3(1.85,.9,1.85))

static func dry_clear(c,p: Vector2,radius: float=2.5) -> bool:
	# Complete object envelope must belong to this tile; adjacent workers never
	# invent the other half of a prop or need mutable shared placement state.
	if p.x<radius+1 or p.y<radius+1 or p.x>=511-radius or p.y>=511-radius:return false
	for d in [Vector2.ZERO,Vector2(radius,0),Vector2(-radius,0),Vector2(0,radius),Vector2(0,-radius)]:
		var q: Vector2=p+d
		if c._class_at(q.x,q.y) in [4,5,6,7,8]:return false
		for water in c.water_levels:
			if c._inside(q,water.geometry):return false
	var absolute:=p+Vector2(c.origin.x,c.origin.z)
	if Sites.contains(c.geo.station_sites,absolute.x,absolute.y,radius+3):return false
	var distance: float=c.geo.nearest_rail(absolute.x,absolute.y).distance
	if distance<22+radius or distance>preload("res://game/railway_render_budget.gd").CORRIDOR_WIDTH:return false
	if c._near_mapped_rail(p,10+radius) or not c.occupancy.clear(p,radius):return false
	if c.geo.vegetation_clearance!=null and not c.geo.vegetation_clearance.clear(absolute,radius):return false
	return true

static func frontage(c,p: Vector2,features: Array) -> Vector2:
	var nearest:=Vector2.ZERO;var distance:=55.0
	for feature in features:
		if feature.kind!="road" or feature.tags.get("bridge","no")!="no":continue
		for line in c._lines(feature.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				var q:=Geometry2D.get_closest_point_to_segment(p,a,b)
				if p.distance_to(q)<distance:distance=p.distance_to(q);nearest=q-p
	return nearest

static func dress(c,features: Array) -> void:
	var counts:={boats=0,shore_groups=0,wells=0,boundaries=0,paths=0,steps=0}
	preload("res://game/village_access.gd").add(c,counts)
	_shores(c,counts)
	_yards(c,features,counts)
	preload("res://game/land_scenery.gd").add(c) # plantations, paddy and backwater work (agent land, docs/land-scenery.md)
	preload("res://game/station_forecourt.gd").add(c) # the ground and things round a station (agent forecourt, docs/station-forecourt.md)
	preload("res://game/sky_water_life.gd").add(c) # birds and life on the water (agent skywater, docs/sky-water-life.md)
	c.root.set_meta("kerala_details",counts)

static func _shores(c,counts: Dictionary) -> void:
	var rng:=RandomNumberGenerator.new();rng.seed=hash(str(c.origin)+"shore")
	for water in c.water_levels:
		var polys: Array=water.geometry.coordinates if water.geometry.type=="MultiPolygon" else [water.geometry.coordinates]
		for poly in polys:
			if poly.is_empty():continue
			var ring: Array=poly[0]
			for i in range(1,ring.size()):
				var a:=Vector2(ring[i-1][0],ring[i-1][1]);var b:=Vector2(ring[i][0],ring[i][1])
				var tangent: Vector2=(b-a).normalized();var normal:=Vector2(-tangent.y,tangent.x)
				var steps:=floori(a.distance_to(b)/34.0)
				for j in steps:
					var p:=a.lerp(b,(j+.5)/steps)
					var rail: Dictionary=c.geo.nearest_rail(p.x+c.origin.x,p.y+c.origin.z)
					if rail.distance<42 or rail.distance>360:continue
					if c._inside(p+normal*4,water.geometry):normal=-normal
					var bank:=p+normal*4.5
					if not dry_clear(c,bank,3.3):continue
					var ground: float=c._ground(bank.x,bank.y)
					if absf(ground-water.height)>2.8:continue
					if counts.shore_groups<18:
						c.library.place("banana_clump",Vector3(bank.x,ground,bank.y),rng.randf()*TAU,Vector3.ONE*rng.randf_range(.85,1.15))
						c.occupancy.add_road(bank,bank,3.2)
						counts.shore_groups+=1
					if counts.boats>=3 or rng.randf()>.38:continue
					var boat:=p-normal*3.6
					if not water_envelope(c,boat,tangent,water.geometry):continue
					var kind: String="country_canoe" if rng.randf()<.72 else "fishing_skiff"
					var ported: bool=kind=="country_canoe" and c.library.catalog.has("tf3_KL_LS_Country_Canoe")
					# Source canoe runs along X; its marked waterline is 20 cm above the keel.
					c.library.place(kind,Vector3(boat.x,water.height+(-.20 if ported else .06),boat.y),atan2(tangent.x,tangent.y)-(PI*.5 if ported else 0.0))
					counts.boats+=1
					# A grounded bamboo net rack belongs on dry bank, away from boat.
					var rack:=bank+tangent*7
					if dry_clear(c,rack,2.3):
						c.library.place("fishing_net_rack",Vector3(rack.x,c._ground(rack.x,rack.y),rack.y),atan2(-tangent.y,tangent.x))
						c.occupancy.add_road(rack-tangent*2,rack+tangent*2,.7)

static func water_envelope(c,p: Vector2,tangent: Vector2,geometry: Dictionary) -> bool:
	var side:=Vector2(-tangent.y,tangent.x)
	var envelope:=PackedVector2Array([p-tangent*3.6-side*1.1,p+tangent*3.6-side*1.1,p+tangent*3.6+side*1.1,p-tangent*3.6+side*1.1])
	var contained:=false
	var polygons: Array=geometry.coordinates if geometry.type=="MultiPolygon" else [geometry.coordinates]
	for poly in polygons:
		if poly.is_empty():continue
		var outer:=PackedVector2Array()
		for v in poly[0]:outer.append(Vector2(v[0],v[1]))
		if not Geometry2D.clip_polygons(envelope,outer).is_empty():continue
		var hole_hit:=false
		for index in range(1,poly.size()):
			var hole:=PackedVector2Array()
			for v in poly[index]:hole.append(Vector2(v[0],v[1]))
			if not Geometry2D.intersect_polygons(envelope,hole).is_empty():hole_hit=true;break
		if not hole_hit:contained=true;break
	if not contained:return false
	for along in [-3.6,0.0,3.6]:
		for across in [-1.1,0.0,1.1]:
			var q: Vector2=p+tangent*along+side*across
			if q.x<2 or q.y<2 or q.x>=510 or q.y>=510:return false
			if not c._inside(q,geometry) or not c.occupancy.clear(q,1.2):return false
			if c._near_mapped_rail(q,30):return false
	return true

static func _yards(c,features: Array,counts: Dictionary) -> void:
	for feature in c.rendered_buildings:
		if feature.tags.get("building","") in ["train_station","station","industrial","warehouse"]:continue
		var seed_value:=absi(hash(feature.id))
		var ring: PackedVector2Array=feature.ring
		var centre: Vector2=feature.centre
		var rail: Dictionary=c.geo.nearest_rail(centre.x+c.origin.x,centre.y+c.origin.z)
		if rail.distance>300:continue
		var front:=frontage(c,centre,features)
		if front.length()<12:continue
		var forward:=front.normalized();var side:=Vector2(-forward.y,forward.x)
		var p:=centre+front-forward*6.5
		if feature.has("path"):
			forward=(feature.path.b-feature.path.a).normalized();side=Vector2(-forward.y,forward.x)
			p=feature.path.a.lerp(feature.path.b,.65)
		# Side/back walls follow the property's building axes with a small garden
		# setback. Each complete wall is independently validated, so tight urban
		# plots keep their true gaps instead of acquiring intersecting compounds.
		if counts.boundaries<36 and seed_value%3!=1 and ring.size() in [4,5]:
			var edge:=Vector2(ring[1][0]-ring[0][0],ring[1][1]-ring[0][1]).normalized()
			var other:=Vector2(-edge.y,edge.x)
			if absf(edge.dot(forward))>absf(other.dot(forward)):
				other=edge;edge=Vector2(-other.y,other.x)
			if other.dot(forward)<0:other=-other
			var lo:=Vector2(INF,INF);var hi:=Vector2(-INF,-INF)
			for v in ring:
				var delta:=Vector2(v[0],v[1])-centre
				var local:=Vector2(delta.dot(edge),delta.dot(other));lo=lo.min(local);hi=hi.max(local)
			lo-=Vector2(2.4,2.4);hi+=Vector2(2.4,2.4)
			if hi.x-lo.x<28 and hi.y-lo.y<30:
				var back_left:=centre+edge*lo.x+other*lo.y;var back_right:=centre+edge*hi.x+other*lo.y
				var front_left:=centre+edge*lo.x+other*hi.y;var front_right:=centre+edge*hi.x+other*hi.y
				var segments:=[[back_left,back_right],[back_left,front_left],[back_right,front_right]]
				var accepted:=[]
				for segment in segments:
					var a: Vector2=segment[0];var b: Vector2=segment[1]
					var low:=INF;var high:=-INF;var valid:=true
					var steps:=maxi(1,ceili(a.distance_to(b)/2))
					for k in steps+1:
						var q:=a.lerp(b,k/float(steps))
						if not dry_clear(c,q,.75):valid=false;break
						var h: float=c._ground(q.x,q.y);low=minf(low,h);high=maxf(high,h)
					if valid and high-low<.55:
						preload("res://game/village_walls.gd").draw(c,a,b,.86,.17,Color(.51,.47,.36,1.0/15))
						accepted.append(segment);counts.boundaries+=1
				for segment in accepted:c.occupancy.add_road(segment[0],segment[1],.65)
		# Low walls and a deliberate opening form a roadside compound, only where
		# the whole span is clear of mapped houses, roads, water and railway sites.
		if counts.boundaries<18 and seed_value%2==0:
			var valid:=true;var low:=INF;var high:=-INF
			for direction in [-1,1]:
				for k in 5:
					var q: Vector2=p+side*direction*lerpf(1.6,7.5,k/4.0)
					if not dry_clear(c,q,.8):valid=false;break
					var h: float=c._ground(q.x,q.y);low=minf(low,h);high=maxf(high,h)
			if valid and high-low<.65:
				for direction in [-1,1]:
					var a: Vector2=p+side*direction*1.6;var b: Vector2=p+side*direction*7.5
					preload("res://game/village_walls.gd").draw(c,a,b,1.05,.19,Color(.55,.49,.36,1.0/15))
					c.occupancy.add_road(a,b,.7)
				counts.boundaries+=1
		var well:=centre+front*.5+side*4
		if counts.wells<5 and seed_value%7==0 and dry_clear(c,well,1.8):
			var y: float=c._ground(well.x,well.y)
			c.library.place("courtyard_well",Vector3(well.x,y,well.y),atan2(-side.y,side.x))
			c.occupancy.add_road(well,well,1.8);counts.wells+=1
