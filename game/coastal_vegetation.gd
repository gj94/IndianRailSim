extends RefCounted
## Dense nearby cover with finite distance/cell culling, generated once per tile.
static func groundcover(chunk) -> void:
	# The closed verge first (game/verge_growth.gd, docs/ground-as-it-is.md): it covers the
	# railway's land, and the tufts beyond it, the same plants, keep out of the 4 m cells it
	# holds (after drawing their random numbers, so the sequence is unchanged).
	# The houses' swept yards and the paths to them: nothing grows there (game/yard_ground.gd).
	var yards=preload("res://game/yard_ground.gd").plan(chunk)
	if yards!=null:
		yards.dress(chunk);chunk.root.set_meta("yard_ground",yards)
	var verge: Dictionary=preload("res://game/verge_growth.gd").add(chunk)
	var off: bool=not preload("res://game/verge_growth.gd").enabled()
	var spacing:=2.8
	var count:=floori(512/spacing)
	var rail_cells:={}
	var tufts:=[]
	for z in count:
		for x in count:
			var p:=Vector3((x+.5)*spacing+chunk.rng.randf_range(-.7,.7),0,(z+.5)*spacing+chunk.rng.randf_range(-.7,.7))
			var land: int=chunk._class_at(p.x,p.z)
			if land in [4,5,6,7,8]:continue
			var absolute: Vector3=p+chunk.origin
			var key:=Vector2i(floori(p.x/16),floori(p.z/16))
			if not rail_cells.has(key):rail_cells[key]=chunk.geo.nearest_rail(chunk.origin.x+key.x*16+8,chunk.origin.z+key.y*16+8)
			var rail: Dictionary=rail_cells[key]
			if rail.distance>95:continue
			if land==2 and rail.distance>18:continue # Preserve cropped fields.
			if preload("res://game/coastal_station_sites.gd").contains(chunk.geo.station_sites,absolute.x,absolute.z,2.0):continue
			if chunk.geo.vegetation_clearance!=null and not chunk.geo.vegetation_clearance.clear(Vector2(absolute.x,absolute.z),2.0):continue
			if chunk._near_mapped_rail(Vector2(p.x,p.z),5):continue
			if not chunk.occupancy.clear(Vector2(p.x,p.z),1.8):continue
			p.y=preload("res://game/geographic_planting_site.gd").height(chunk,Vector2(p.x,p.z),.15)
			if not is_finite(p.y):continue
			var scale:=Vector3(chunk.rng.randf_range(.85,1.15),chunk.rng.randf_range(.6,1.4),chunk.rng.randf_range(.85,1.15))
			var grass:="coastal_grass"
			if not chunk.flora.is_empty():
				# The new lines (docs/regional-scenery.md): dry, paler and thinner grass in the
				# dry country; in the ghat forest's lineside clearance the grass is kept short.
				var w: Dictionary=preload("res://game/regional_flora.gd").at(chunk.flora,p.x,p.z)
				var dry:=maxf(float(w.dry),float(w.tn))
				if chunk.rng.randf()<.35*float(w.tn):continue
				if chunk.rng.randf()<dry*.9:grass="dry_grass"
				if float(w.forest)>.3 and rail.distance<float(w.clearance)+2.0:scale.y*=.4
			var turn: float=chunk.rng.randf()*TAU
			if verge.has(Vector2i(floori(p.x/4.0),floori(p.z/4.0))):continue
			if yards!=null and yards.inside(Vector2(p.x,p.z))>-.3:continue
			if off:chunk.library.place(grass,p,turn,scale)
			else:tufts.append([p,turn,scale.y])
	preload("res://game/verge_growth.gd").scatter(chunk,tufts)
	preload("res://game/verge_growth.gd").basins(chunk)
	if yards!=null:chunk.root.remove_meta("yard_ground")
