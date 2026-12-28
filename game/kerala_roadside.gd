extends RefCounted
## Kerala lane life inside the detailed corridor: front compound walls with gate
## pillars, concrete electricity poles carrying sagging lines, and the odd
## motorcycle parked in a front yard. Reconstruction, not survey. Positions are
## seeded from absolute route metres so tiles and origin shifts agree.
const Budget := preload("res://game/railway_render_budget.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const Homesteads := preload("res://game/kerala_homesteads.gd")
const Tamil := preload("res://game/tamil_towns.gd")
const POLE_SPACING := 36.0
const WALL_COLOURS := [Color(.80,.78,.72),Color(.56,.38,.27),Color(.60,.60,.57),Color(.74,.70,.58)]

static func add(c) -> Dictionary:
	var counts:={walls=0,poles=0,bikes=0,shops=0}
	# Town cores first: their shop rows take the road frontage, and poles and
	# compound walls then keep clear of them.
	counts.shops=preload("res://game/kerala_towns.gd").add(c)
	# Tamil Nadu: tea stalls, shrines, a gopuram, godowns and mills, the border boards.
	counts.tamil=Tamil.extras(c)
	_poles(c,counts) # poles stand on the shoulder; walls then keep clear of them
	_walls_and_bikes(c,counts)
	Tamil.finish_signs(c)
	return counts

## Nearest lane to p within reach: {offset: Vector2 (p -> lane), half, along}.
static func _lane(c, p: Vector2, reach: float=22.0) -> Dictionary:
	var best:={};var distance:=reach
	for feature in c.tile_features:
		if feature.kind!="road" or feature.tags.get("bridge","no")!="no":continue
		var half: float=Homesteads.LANES.get(feature.tags.get("highway",""),-1.0)
		if half<0:continue
		for line in c._lines(feature.geometry):
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				var q:=Geometry2D.get_closest_point_to_segment(p,a,b)
				if p.distance_to(q)<distance and a.distance_to(b)>1:
					distance=p.distance_to(q);best={offset=q-p,half=half,along=(b-a).normalized()}
	return best

static func _open(c, q: Vector2, absolute: Vector2) -> bool:
	if q.x<1 or q.y<1 or q.x>511 or q.y>511:return false
	if c._class_at(q.x,q.y) in [4,5,8]:return false
	for water in c.water_levels:
		if c._inside(q,water.geometry):return false
	if StationSites.contains(c.geo.station_sites,absolute.x,absolute.y,6):return false
	if c.geo.nearest_rail(absolute.x,absolute.y).distance<16:return false
	if c._near_mapped_rail(q,8):return false
	# Every real track and platform: the index above leaves out loops within 24 m of the line.
	if c.geo.vegetation_clearance!=null and not c.geo.vegetation_clearance.clear(absolute,1.2):return false
	return c.mapped_road_clearance.clear(q,.35)

static func _walls_and_bikes(c, counts: Dictionary) -> void:
	for residence in c.rendered_buildings:
		if residence.detail.is_empty() or counts.walls>=90:continue
		var centre: Vector2=residence.centre
		var origin:=Vector2(c.origin.x,c.origin.z)
		var absolute:=centre+origin
		if c.geo.nearest_rail(absolute.x,absolute.y).distance>Budget.CORRIDOR_WIDTH:continue
		var lane:=_lane(c,centre)
		if lane.is_empty() or lane.offset.length()<4:continue
		var toward: Vector2=lane.offset.normalized()
		var along: Vector2=lane.along
		# Wall line just inside the plot, parallel to the lane.
		var line_point: Vector2=centre+lane.offset-toward*(lane.half+1.45)
		var lo:=INF;var hi:=-INF
		for v in residence.ring:
			var t: float=(v-line_point).dot(along);lo=minf(lo,t);hi=maxf(hi,t)
		if (line_point-centre).dot(toward)<=0:continue # wall would cut the house
		var nearest_house:=INF
		for v in residence.ring:nearest_house=minf(nearest_house,(line_point-v).dot(toward))
		if nearest_house<1.2:continue
		lo-=1.6;hi+=1.6
		var gate:=clampf((centre-line_point).dot(along),lo+2,hi-2)
		var colour: Color=WALL_COLOURS[posmod(hash(residence.id),WALL_COLOURS.size())]
		colour.a=1.0/15.0
		var drew:=false
		for span in [[lo,gate-1.6],[gate+1.6,hi]]:
			if span[1]-span[0]<1.2:continue
			var a: Vector2=line_point+along*span[0];var b: Vector2=line_point+along*span[1]
			var ok:=true;var low:=INF;var high:=-INF
			var steps:=maxi(1,ceili(a.distance_to(b)/1.5))
			for k in steps+1:
				var q:=a.lerp(b,k/float(steps))
				if not _open(c,q,q+origin) or not c.occupancy.clear(q,.35):ok=false;break
				var h: float=c._ground(q.x,q.y);low=minf(low,h);high=maxf(high,h)
			if not ok or high-low>.6:continue
			preload("res://game/village_walls.gd").draw(c,a,b,1.05,.2,colour)
			preload("res://game/world_motion.gd").drape(c,a,b,1.05,.2) # agent motion: washing spread on some walls, its hems lifting in the wind (docs/world-motion.md)
			c.occupancy.add_road(a,b,.4)
			# Tamil Nadu's compound walls carry painted adverts.
			if a.distance_to(b)>3.5 and posmod(hash(residence.id+"ad"),3)==0 and Tamil.tn(c,(a+b)*.5+origin)>.5:
				var ya: float=c._ground(a.x,a.y)+.12;var yb: float=c._ground(b.x,b.y)+.12
				var n3:=Vector3(toward.x,0,toward.y)
				Tamil.advert(c,Vector3(a.x,ya,a.y)+n3*.11,Vector3(b.x,yb,b.y)+n3*.11,.8,n3,float(posmod(hash(residence.id),1000))/1000.0)
			drew=true;counts.walls+=1
		if drew:
			for edge in [gate-1.6,gate+1.6]:
				var post: Vector2=line_point+along*edge
				var y: float=c._ground(post.x,post.y)
				c.batch.box("architecture_detail",Vector3(post.x,y+.65,post.y),Vector3(.42,1.5,.42),colour.lightened(.1))
		# A two-wheeler on the drive behind the gate, about one house in four.
		if drew and posmod(hash(residence.id+"bike"),4)==0 and counts.bikes<16:
			var spot: Vector2=line_point+along*(gate+.6)-toward*1.7
			if c.occupancy.clear(spot,.9):
				var y: float=c._ground(spot.x,spot.y)
				c.library.place("motorcycle",Vector3(spot.x,y,spot.y),atan2(along.x,along.y)+.35)
				c.occupancy.add_road(spot,spot,1.0);counts.bikes+=1

static func _poles(c, counts: Dictionary) -> void:
	var origin:=Vector2(c.origin.x,c.origin.z)
	for feature in c.tile_features:
		if feature.kind!="road" or feature.tags.get("bridge","no")!="no" or feature.tags.get("tunnel","no")!="no":continue
		var half: float=Homesteads.LANES.get(feature.tags.get("highway",""),-1.0)
		if half<0:continue
		var side:=1 if posmod(hash(str(feature.get("id",""))),2)==0 else -1
		for line in c._lines(feature.geometry):
			var previous: Array=[]
			for i in range(1,line.size()):
				var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
				var length:=a.distance_to(b)
				if length<4:continue
				var along:=(b-a)/length;var normal:=Vector2(-along.y,along.x)*side
				var first:=ceilf((a+origin).dot(along)/POLE_SPACING)*POLE_SPACING
				var t:=first-(a+origin).dot(along)
				while t<length:
					var p:=a+along*t+normal*(half+1.05)
					t+=POLE_SPACING
					var absolute:=p+origin
					var rail: Dictionary=c.geo.nearest_rail(absolute.x,absolute.y)
					if rail.distance>Budget.CORRIDOR_WIDTH or not _open(c,p,absolute) or _in_building(c,p,1.0):
						previous=[];continue
					var y: float=c._ground(p.x,p.y)
					var angle:=atan2(-normal.y,normal.x)
					c.library.place("utility_pole",Vector3(p.x,y,p.y),angle)
					c.occupancy.add_road(p,p,.3);counts.poles+=1
					var n3:=Vector3(normal.x,0,normal.y)
					var tops:=[Vector3(p.x,y+7.25,p.y)-n3*.8,Vector3(p.x,y+7.25,p.y)+n3*.9,Vector3(p.x,y+6.4,p.y)]
					if not previous.is_empty() and previous[0].distance_to(tops[0])<POLE_SPACING*1.4:
						for k in 3:_sag(c,previous[k],tops[k])
					previous=tops

static func _in_building(c, p: Vector2, margin: float) -> bool:
	for residence in c.rendered_buildings:
		if residence.centre.distance_to(p)>30:continue
		if Geometry2D.is_point_in_polygon(p,residence.ring):return true
		for i in residence.ring.size():
			if Geometry2D.get_closest_point_to_segment(p,residence.ring[i],residence.ring[(i+1)%residence.ring.size()]).distance_to(p)<margin:return true
	return false

static func _sag(c, a: Vector3, b: Vector3) -> void:
	var mid:=(a+b)*.5-Vector3.UP*clampf(a.distance_to(b)*.012,.15,.6)
	c.batch.beam("wire",a,mid,.014)
	c.batch.beam("wire",mid,b,.014)
