extends RefCounted
## Lineside life for a geographic scenery tile: grazing cattle with attendant
## egrets, goats by houses, egrets in paddy and villagers at houses and places
## of worship. Deterministic per tile, independent of the tree generator's RNG.
## Placement only on dry, unoccupied ground away from the formation.
const Kerala := preload("res://game/kerala_scenery.gd")
const Site := preload("res://game/geographic_planting_site.gd")
const CATTLE := ["cow_white","cow_brown_grazing","cow_grey_grazing","cow_brown_grazing","cow_white"]
const EGRETS := ["egret_standing","egret_foraging","egret_foraging"]
const GOATS := ["goat_black","goat_brown"]
const VILLAGERS := ["villager_mundu","villager_umbrella","villager_checked","passenger_sari","passenger_sari_blue","villager_mundu","passenger_man"]
const KINDS := CATTLE+EGRETS+GOATS+VILLAGERS

static func populate(c) -> Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash(Vector2i(roundi(c.origin.x),roundi(c.origin.z)))^0x5eed11fe
	var counts:={cattle=0,egrets=0,goats=0,people=0}
	_herds(c,rng,counts)
	_paddy_birds(c,rng,counts)
	_households(c,rng,counts)
	return counts

static func _ground(c,p: Vector2,radius: float) -> float:
	if not Kerala.dry_clear(c,p,radius):return NAN
	var y: float=Site.height(c,p,radius*.5)
	return y if is_finite(y) else NAN

static func _place(c,kind: String,p: Vector2,y: float,angle: float,scale:=1.0) -> void:
	c.library.place(kind,Vector3(p.x,y,p.y),angle,Vector3.ONE*scale)
	# Reserve the spot so later life does not stand inside an animal.
	c.occupancy.add_polygon(PackedVector2Array([p+Vector2(-.6,-.6),p+Vector2(.6,-.6),p+Vector2(.6,.6),p+Vector2(-.6,.6)]))

static func _herds(c,rng: RandomNumberGenerator,counts: Dictionary) -> void:
	var herds:=0
	for attempt in 40:
		if herds>=2:return
		var p:=Vector2(rng.randf_range(12,500),rng.randf_range(12,500))
		if c._class_at(p.x,p.y) not in [0,1,2]:continue
		var rail: Dictionary=c.geo.nearest_rail(p.x+c.origin.x,p.y+c.origin.z)
		if rail.distance<30 or rail.distance>320:continue
		if not is_finite(_ground(c,p,4.0)):continue
		herds+=1
		var heading:=rng.randf()*TAU
		for i in rng.randi_range(1,4):
			var q:=p+Vector2(rng.randf_range(-7,7),rng.randf_range(-7,7))
			var y:=_ground(c,q,1.4)
			if not is_finite(y):continue
			_place(c,CATTLE[rng.randi_range(0,CATTLE.size()-1)],q,y,heading+rng.randf_range(-.9,.9),rng.randf_range(.88,1.05))
			counts.cattle+=1
		for i in rng.randi_range(0,3):
			var q:=p+Vector2(rng.randf_range(-6,6),rng.randf_range(-6,6))
			var y:=_ground(c,q,.4)
			if not is_finite(y):continue
			_place(c,EGRETS[rng.randi_range(0,EGRETS.size()-1)],q,y,rng.randf()*TAU,rng.randf_range(.6,.75))
			counts.egrets+=1

static func _paddy_birds(c,rng: RandomNumberGenerator,counts: Dictionary) -> void:
	var flocks:=0
	for attempt in 30:
		if flocks>=3:return
		var p:=Vector2(rng.randf_range(8,504),rng.randf_range(8,504))
		if c._class_at(p.x,p.y)!=2:continue
		var rail: Dictionary=c.geo.nearest_rail(p.x+c.origin.x,p.y+c.origin.z)
		if rail.distance<28 or rail.distance>260:continue
		flocks+=1
		for i in rng.randi_range(2,6):
			var q:=p+Vector2(rng.randf_range(-9,9),rng.randf_range(-9,9))
			var y:=_ground(c,q,.4)
			if not is_finite(y):continue
			_place(c,EGRETS[rng.randi_range(0,EGRETS.size()-1)],q,y,rng.randf()*TAU,rng.randf_range(.85,1.05))
			counts.egrets+=1

static func _households(c,rng: RandomNumberGenerator,counts: Dictionary) -> void:
	var goats:=0
	for residence in c.rendered_buildings:
		if residence.detail.is_empty():continue
		var centre: Vector2=residence.centre
		var rail: Dictionary=c.geo.nearest_rail(centre.x+c.origin.x,centre.y+c.origin.z)
		if rail.distance>220:continue
		var landmark: bool=residence.detail.get("landmark",false)
		var front: Vector2=residence.detail.get("front",Vector2.ZERO)
		if front.is_zero_approx():front=Kerala.frontage(c,centre,c.tile_features).normalized()
		if front.is_zero_approx():front=Vector2.from_angle(rng.randf()*TAU)
		var reach:=0.0
		for p in residence.ring:reach=maxf(reach,(p-centre).dot(front))
		var door:=centre+front*(reach+2.2)
		var people:=rng.randi_range(2,4) if landmark else (1 if rng.randf()<.22 else 0)
		for i in people:
			var q:=door+front.orthogonal()*rng.randf_range(-3.5,3.5)+front*rng.randf_range(0,2.5)
			var y:=_ground(c,q,.6)
			if not is_finite(y):continue
			# Face the house or the street, as people at a gate do.
			var look:=front if rng.randf()<.5 else -front
			_place(c,VILLAGERS[rng.randi_range(0,VILLAGERS.size()-1)],q,y,atan2(look.x,look.y)+PI+rng.randf_range(-.6,.6))
			counts.people+=1
		if not landmark and goats<3 and rng.randf()<.12:
			var g:=door+front.orthogonal()*rng.randf_range(4,8)*(1 if rng.randf()<.5 else -1)
			var y:=_ground(c,g,.8)
			if is_finite(y):
				_place(c,GOATS[rng.randi_range(0,GOATS.size()-1)],g,y,rng.randf()*TAU)
				goats+=1;counts.goats+=1
