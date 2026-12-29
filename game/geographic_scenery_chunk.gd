extends RefCounted
const Tunnels:=preload("res://game/geographic_tunnels.gd")
## One detached 512 m geographic tile. Mapped footprints/roads/water are geometry;
## facade details and planting are deterministic artistic reconstruction.
const MeshBuilder := preload("res://game/geographic_mesh.gd")
const Foundations := preload("res://game/geographic_foundations.gd")
const StationSites := preload("res://game/coastal_station_sites.gd")
const Data := preload("res://game/geographic_data.gd")
const Library := preload("res://game/scenery_library.gd")
const Context := preload("res://game/world_view.gd")
var geo
var materials: Dictionary
var assets
var origin := Vector3.ZERO
var batch
var mask := PackedByteArray()
var rng := RandomNumberGenerator.new()
var root: Node3D
var water_levels := []
var border_water_levels: Array=[]
var ground_samples := {}
var wet_samples := {}
var ground_ribbon_cells := {}
var shore_bins := {}
var near_tiles: Array = []
var mapped_rails: Array = []
var mapped_rail_clearance:=preload("res://game/geographic_scenery_occupancy.gd").new()
var mapped_road_clearance:=preload("res://game/geographic_scenery_occupancy.gd").new()
var library
var occupancy:=preload("res://game/geographic_scenery_occupancy.gd").new()
const BuildingLayout:=preload("res://game/geographic_building_layout.gd")
const HouseWear:=preload("res://game/house_wear.gd") # mapped buildings' facades (docs/house-weathering.md)
const Kerala:=preload("res://game/kerala_scenery.gd")
const Budget:=preload("res://game/railway_render_budget.gd")
const ShoreCells:=preload("res://game/geographic_shore_cells.gd")
var tile_features: Array=[]
var rendered_buildings: Array=[]
var life: Dictionary={} # counts placed by geographic_life.gd (cattle, egrets, goats, people)
var road_water
var road_barrier_widths: Dictionary={}
var road_supports
var shore_refinement_cache:={}
var water_bank_roads

const Homesteads := preload("res://game/kerala_homesteads.gd")
## The new lines' regions (docs/regional-scenery.md): {} on plain coast, where nothing changes.
const Flora := preload("res://game/regional_flora.gd")
var flora: Dictionary = {}
## Real footprints and canopy where open data covers the tile (docs/open-trackside-data.md);
## {} elsewhere, where nothing changes.
const Open := preload("res://game/open_trackside.gd")
var open: Dictionary = {}
const PLANTING_ATTEMPTS := 3200
const UNDERGROWTH_ATTEMPTS := 4200
const LANDSCAPE_CANOPY_ATTEMPTS := 6800
const CORRIDOR_CANOPY_ATTEMPTS := 5600
func _init(data, shared_materials: Dictionary, shared_assets) -> void:
	geo=data
	materials=shared_materials
	assets=shared_assets

## Milliseconds a detailed tile spent on each part (tools/profile_regional_tiles.gd --stages).
var stage_times:={}
var _stage_began:=0
func _stage(what: String) -> void:
	var now:=Time.get_ticks_usec()
	if _stage_began>0:stage_times[what]=stage_times.get(what,0.0)+(now-_stage_began)*.001
	_stage_began=now

func build(key: Vector2i, far_tile: bool=false, holes: Array=[], detailed: bool=true) -> Dictionary:
	near_tiles=holes
	origin=Vector3(key.x*(2048 if far_tile else 512),0,key.y*(2048 if far_tile else 512))
	root=Node3D.new()
	root.name=("DistantTerrain_" if far_tile else "Geography_")+"%d_%d" % [key.x,key.y]
	batch=MeshBuilder.new()
	if far_tile:
		# Stable 512 m patches replace the old near-hole-dependent 2 km mesh.
		# The main thread masks a patch only once its near tile is resident.
		var base:=origin
		var patches:={}
		near_tiles=[]
		for z in 4:
			for x in 4:
				var tile:=Vector2i(key.x*4+x,key.y*4+z)
				origin=base+Vector3(x*512,0,z*512)
				var patch:=Node3D.new();patch.name="TerrainPatch_%d_%d" % [tile.x,tile.y]
				patch.position=origin-base
				mask=_tile_mask(tile);_relief=PackedFloat32Array()
				flora=Flora.field(origin)
				_terrain(512,4,true);batch.finish(patch,materials,"Terrain")
				_far_canopy(tile,patch)
				preload("res://game/industry_view.gd").add_far(self,patch) # built: ghat.json industry silhouettes
				root.add_child(patch);patches[tile]=patch
		origin=base
		return {node=root,origin=origin,terrain_patches=patches}
	_stage("")
	var tile: Dictionary=geo.tile(key)
	tile_features=preload("res://game/bridge_end_banks.gd").clipped(tile.get("features",[]),origin)
	open=Open.read(key)
	if detailed and not open.is_empty():
		if open.full:tile_features=Open.without_replaced(tile_features,open)
		else:open={}
	mask=Marshalls.base64_to_raw(tile.get("mask",""))
	rng.seed=hash(str(key))
	flora=Flora.field(origin)
	for feature in tile.get("features",[]):
		if feature.kind=="water":
			water_levels.append({geometry=feature.geometry,height=feature.get("water_height",0.0)})
	_index_shores();_stage("read")
	# Shared 8 m edge samples keep landscape/detail tile seams watertight.
	_terrain(512,64,false)
	preload("res://game/backfill.gd").draw(self,detailed) # the earth behind the walls at bridge ends and sunk roads
	_stage("terrain")
	preload("res://game/industry_view.gd").add(self) # built: ghat.json industry, before homes take the plots
	if not detailed:
		# Preserve mapped backwaters and land cover without off-route objects.
		for feature in tile_features:
			if feature.kind=="water":_water(feature)
			elif feature.kind=="stream":_stream(feature)
		if not open.is_empty():root.set_meta("open_far",Open.far_houses(self,open))
		batch.finish(root,materials,"Landscape")
		# Kerala's home-garden canopy continues beyond the railway corridor.
		var far_context:=Context.new()
		far_context.root=root
		library=Library.new(far_context)
		library.impostors=assets.impostors
		library.catalog=assets.catalog
		library.single_view_canopy=true
		_register_occupied(tile_features)
		_outer_canopy(LANDSCAPE_CANOPY_ATTEMPTS,0.0)
		if not flora.is_empty() and not _kinds_known():Flora.forest_fill(self,flora)
		library.flush()
		library=null
		return {node=root,origin=origin}
	var context:=Context.new()
	context.root=root
	library=Library.new(context)
	library.meshes=assets.meshes
	library.impostors=assets.impostors
	library.finishes=assets.finishes
	library.catalog=assets.catalog
	_register_occupied(tile_features)
	_register_border_roads(key)
	preload("res://game/road_bridge_works.gd").reserve(self)
	preload("res://game/road_bridge_works.gd").footbridges(self);_stage("occupied")
	# Kerala homestead infill where OSM has no outlines (registers its own plots).
	var infill: Array=Homesteads.infill(self,tile_features) if open.is_empty() else Open.features(self,open)
	_register_occupied(infill);_stage("homesteads")
	for feature in tile_features+infill:
		match feature.kind:
			"water": _water(feature)
			"road": _road(feature)
			"stream": _stream(feature)
			"building": _building(feature)
			"rail": _mapped_rail(feature)
		_stage(feature.kind)
	if not open.is_empty():root.set_meta("open_far",Open.far_houses(self,open));_stage("far houses")
	Kerala.dress(self,tile_features);_stage("dress")
	root.set_meta("roadside",preload("res://game/kerala_roadside.gd").add(self));_stage("roadside")
	preload("res://game/trackside_dressing.gd").add(self);_stage("trackside dressing")
	# Culverts, the railway's boundary walls and fences, material on the cess.
	preload("res://game/trackside_details.gd").add(self);_stage("trackside details")
	preload("res://game/pway_scenery.gd").add(self) # gang huts, ballast stacks, boundary pillars (docs/pway-scenery.md)
	_stage("pway")
	preload("res://game/village_scenery.gd").add(self) # backyards, lanes, hoardings (docs/village-scenery.md)
	_stage("village")
	preload("res://game/line_life.gd").add(self) # people and animals beside the line (docs/line-life.md)
	_stage("line life")
	batch.finish(root,materials,"Geography");_stage("meshes")
	root.set_meta("homesteads",{infill=infill.size(),garden_trees=Homesteads.gardens(self) if open.is_empty() else 0})
	_stage("gardens");_planting();_stage("planting")
	var night_sites: Array=preload("res://game/night_windows.gd").porch_sites(library)
	library.flush();_stage("flush")
	library=null
	return {node=root,origin=origin,night_sites=night_sites}

## Land-cover tint of the 8 m lattice (65 x 65), kept for the 2 m cells.
var land_tints:=PackedColorArray()
## The new lines' regions on the same lattice (none on the wet coast): the 2 m cells are drawn as dry as
## the 8 m ones round them.
var land_regions:=PackedColorArray()
var _land_point_tints:={}
func _land_tint_at(p: Vector2) -> Color:
	if _land_point_tints.has(p):return _land_point_tints[p]
	var u:=clampf(p.x/8.0,0.0,64.0);var v:=clampf(p.y/8.0,0.0,64.0)
	var x0:=mini(floori(u),63);var z0:=mini(floori(v),63)
	var fx:=u-x0;var fz:=v-z0
	var top:=land_tints[z0*65+x0].lerp(land_tints[z0*65+x0+1],fx)
	var bottom:=land_tints[(z0+1)*65+x0].lerp(land_tints[(z0+1)*65+x0+1],fx)
	var tint:=top.lerp(bottom,fz)
	_land_point_tints[p]=tint
	return tint

## Ground tint (alpha = bare soil) of a land-cover class.
static func land_tint(land: int) -> Color:
	if land==1 or land in [6,7,8]: return Color(.38,.46,.30,.21)
	if land==2: return Color(.36,.58,.20,.03)
	if land==3: return Color(.22,.39,.20,.02)
	if land==4: return Color(.36,.39,.29,.9)
	if land==5: return Color(.88,.77,.52,.85)
	return Color(.30,.49,.23,.04)

## Home-garden ground lies in the canopy's shade: a dark green understorey
## and leaf litter rather than lawn (geographic_ground.gdshader reads the
## darker tint as "under canopy"). The railway's own grassed strip (to about 25 m) and open
## land (paddy, water, sand, roads, yards) keep their tint. Same (1,3,3,1)
## tent over the cover cells as the tint, so the shade has no 8 m steps.
const GARDEN_FLOOR := Color(.17,.30,.11,.06)
## Cover classes under canopy: gardens, residential, wood; town cells (roads and
## buildings are drawn over their ground) half shaded.
const GARDEN_WEIGHT := {0:1.0,1:1.0,3:1.0,6:.55,7:.55}
func _shade_garden_floor(tints: PackedColorArray,weights: Array) -> PackedColorArray:
	var rows:=PackedFloat32Array();rows.resize(64*65)
	for cz in 64:
		for vx in 65:
			var sum:=0.0
			for k in 4:
				var cell:=cz*64+clampi(vx-2+k,0,63)
				# Where the canopy is mapped, its own cover shades the ground.
				var shade:=smoothstep(.12,.70,open.share[cell]/255.0) if not open.is_empty() else 1.0
				sum+=GARDEN_WEIGHT.get(mask[cell],0.0)*weights[k]*shade
			rows[cz*65+vx]=sum
	for vz in 65:
		for vx in 65:
			var garden:=0.0
			for k in 4:garden+=rows[clampi(vz-2+k,0,63)*65+vx]*weights[k]
			if garden<=.01:continue
			var rail: float=geo.nearest_rail(origin.x+vx*8.0,origin.z+vz*8.0).distance
			var w:=garden*smoothstep(17.0,40.0,rail)
			if w<=0.0:continue
			# Unmapped open flats (the local floor) read as paddy, not garden.
			if open.is_empty() and mask[clampi(vz,0,63)*64+clampi(vx,0,63)]==0:w*=1.0-.8*open_flat(_relief_at(vx*8.0,vz*8.0))
			var t:=tints[vz*65+vx]
			var shaded:=Color(GARDEN_FLOOR.r,GARDEN_FLOOR.g,GARDEN_FLOOR.b,lerpf(t.a,GARDEN_FLOOR.a,.6))
			tints[vz*65+vx]=t.lerp(shaded,w*.85)
	return tints

## Far patch vertex tint: home-garden land (or land beyond the mapped cover)
## is canopy floor, as on the detailed tiles.
func _far_tint(p: Vector2) -> Color:
	var kind:=_class_at(p.x,p.y)
	var tint:=land_tint(kind)
	if GARDEN_WEIGHT.has(kind) and geo.nearest_rail(origin.x+p.x,origin.z+p.y).distance>55:
		var open:=open_flat(_relief_at(p.x,p.y)) if kind==0 else 0.0
		tint=tint.lerp(GARDEN_FLOOR,.85*GARDEN_WEIGHT[kind]*(1.0-.8*open))
	return tint

func _class_at(x: float,z: float) -> int:
	if mask.size()!=4096: return 0
	return mask[clampi(floori(z/8),0,63)*64+clampi(floori(x/8),0,63)]

func _ground(x: float,z: float) -> float:
	var key:=Vector2(x,z)
	if ground_samples.has(key):return ground_samples[key]
	var height: float=geo.ground_at(origin.x+x,origin.z+z)
	# The precise water polygon overrides the coarser land-cover raster. Otherwise
	# small canals and pond edges can be covered by dry raster cells.
	wet_samples[key]=false
	var shores: Array=shore_bins.get(Vector2i(floori(x/32),floori(z/32)),[])
	var waters: Array=border_water_levels if (x<=10 or z<=10 or x>=502 or z>=502) and not border_water_levels.is_empty() else water_levels
	if (not waters.is_empty() or not shores.is_empty()) and not StationSites.contains(geo.station_sites,origin.x+x,origin.z+z):
		for water in waters:
			if _inside(key-water.get("offset",Vector2.ZERO),water.geometry):
				var wet:=minf(height,water.height-.5)
				var support=geo.get("formation_support")
				height=support.water_ground(geo,key+Vector2(origin.x,origin.z),height,wet) if support!=null else wet
				wet_samples[key]=height<=water.height-.01
		if not wet_samples[key] and not shores.is_empty():
			# SRTM and flat mapped water have different resolutions. Grade the last
			# 10 m of bank to the water datum instead of exposing staircase cliffs.
			var distance:=10.0;var level:=height
			for segment in shores:
				var d: float=preload("res://game/geographic_scenery_occupancy.gd").distance(key,segment.a,segment.b)
				if d<distance:distance=d;level=segment.height+.22
			# Most tile samples have no nearby bank; avoid another formation
			# projection unless grading can actually affect this dry sample.
			if distance<10:
				var rail: Dictionary=geo.nearest_rail(origin.x+x,origin.z+z);var rail_distance: float=rail.distance
				if height>level and rail_distance>32:
					height=lerpf(level,height,smoothstep(0,10,distance))
				elif height<level:
					# Flattened railway ground can be below an adjacent mapped pond.
					# Build its dry bank up, without moving the formation or station.
					# Include the actual running roads, not only route/depot centrelines.
					var support=geo.get("formation_support")
					var track: float=rail.get("height",-INF) if rail_distance<28 else INF
					if support!=null:
						var near: Dictionary=support.nearest(key+Vector2(origin.x,origin.z));rail_distance=minf(rail_distance,near.distance)
						if near.distance<28:track=minf(track,near.get("height",-INF))
					# Beside a track that lies well over the water the bank comes up too: it stays below the track's bed.
					var amount: float=(1.0-smoothstep(0,10,distance))*(1.0 if level<=track-.5 else smoothstep(16,28,rail_distance))
					height=lerpf(height,level,amount)
	ground_samples[key]=height
	return height

func _index_shores() -> void:
	var context=geo.get("shore_context")
	var segments: Array=preload("res://game/geographic_shore_context.gd").segments(water_levels) if context==null else context.around(geo,Vector2i(floori(origin.x/512),floori(origin.z/512)),water_levels)
	if context!=null:border_water_levels=context.border_waters(Vector2i(floori(origin.x/512),floori(origin.z/512)))
	for segment in segments:
		var bounds:=Rect2(segment.a,Vector2.ZERO).expand(segment.b).grow(10)
		for x in range(maxi(-1,floori(bounds.position.x/32)),mini(16,floori(bounds.end.x/32))+1):
			for z in range(maxi(-1,floori(bounds.position.y/32)),mini(16,floori(bounds.end.y/32))+1):
				var key:=Vector2i(x,z)
				if not shore_bins.has(key):shore_bins[key]=[]
				shore_bins[key].append(segment)

func _inside(point: Vector2,geometry: Dictionary) -> bool:
	# Each worker owns these tile dictionaries. Compile polygon rings once,
	# not for every blade/terrain sample; islands retain exact hole semantics.
	if not geometry.has("prepared_rings"):
		var compiled:=[]
		var source: Array=geometry.coordinates if geometry.type=="MultiPolygon" else [geometry.coordinates]
		for poly in source:
			var rings:=[]
			for raw in poly:
				var ring:=PackedVector2Array()
				for p in raw:ring.append(Vector2(p[0],p[1]))
				rings.append(ring)
			compiled.append(rings)
		geometry.prepared_rings=compiled
	for poly in geometry.prepared_rings:
		if poly.is_empty(): continue
		if not Geometry2D.is_point_in_polygon(point,poly[0]): continue
		var hole:=false
		for i in range(1,poly.size()):
			if Geometry2D.is_point_in_polygon(point,poly[i]): hole=true; break
		if not hole: return true
	return false

## The railway's strip for the ground shader (docs/lineside-growth.md), as UV2 of
## every detailed ground vertex: x = signed lateral offset from the middle of the
## railway's formation (its outer track centres either side), y = half the formation's
## width (outer track centre to outer track centre) + STRIP_DATA. The offset is linear
## in position across a straight line, so the 8 m lattice (and the 2 m cells, which
## interpolate it) carries it exactly; the shader takes |x| - (y - STRIP_DATA) as the
## distance beyond the outer track and draws the worn cess path and the rank growth
## of railway land from it. Far tiles carry no UV2 (reads 0: no strip).
const STRIP_DATA := 1000.0
const STRIP_PROBE := 25.0
const STRIP_NEAR := 60.0
var strip_uv2:=PackedVector2Array()
var _strip_edges:={}
func _strip_at(p: Vector2,candidates=null) -> Vector2:
	var at:=p+Vector2(origin.x,origin.z)
	var best:=INF;var lateral:=0.0;var foot:=Vector2.ZERO;var normal:=Vector2.ZERO;var key:=-1
	if candidates==null:candidates=_strip_candidates(geo.rail_bins.get(Vector2i(floori(at.x/geo.CELL),floori(at.y/geo.CELL)),[]))
	var starts: PackedVector2Array=candidates.a;var spans: PackedVector2Array=candidates.ab
	var lengths: PackedFloat32Array=candidates.ls;var indices: PackedInt32Array=candidates.index
	var best_t:=0.0;var best_k:=-1
	for k in starts.size():
		var a:=starts[k];var ab:=spans[k]
		var t:=clampf((at-a).dot(ab)/lengths[k],0,1)
		var d:=at.distance_squared_to(a+ab*t)
		if d<best:best=d;best_k=k;best_t=t
	if best_k>=0:
		var a:=starts[best_k];var ab:=spans[best_k]
		best=sqrt(best);normal=Vector2(-ab.y,ab.x).normalized();lateral=(at-a).dot(normal)
		foot=a+ab*best_t;key=indices[best_k]*1000+roundi(best_t*sqrt(lengths[best_k])/8.0)
	# Beyond the strip: no data (y 0), but the offset keeps its sign, so a triangle
	# between a near and a far vertex never interpolates through the line.
	if key<0:return Vector2(STRIP_DATA,0)
	if best>STRIP_NEAR:return Vector2(lateral,0)
	if not _strip_edges.has(key):
		# Outer track centres either side of the reference alignment, from the
		# actual running roads (geographic_formation_support.gd) probed beside it.
		var support=geo.get("formation_support")
		var right:=0.0;var left:=0.0
		if support!=null:
			right=STRIP_PROBE-minf(STRIP_PROBE,support.nearest(foot+normal*STRIP_PROBE).distance)
			left=STRIP_PROBE-minf(STRIP_PROBE,support.nearest(foot-normal*STRIP_PROBE).distance)
		_strip_edges[key]=Vector2((right-left)*.5,(right+left)*.5)
	var edges: Vector2=_strip_edges[key]
	return Vector2(lateral-edges.x,edges.y+STRIP_DATA)

## Alignment segments as packed arrays for _strip_at's inner loop.
func _strip_candidates(chosen: Array) -> Dictionary:
	var starts:=PackedVector2Array();var spans:=PackedVector2Array();var lengths:=PackedFloat32Array();var indices:=PackedInt32Array()
	var segments: Array=geo.segments
	for index: int in chosen:
		var segment: Dictionary=segments[index]
		var a:=Vector2(segment.a.x,segment.a.z);var ab:=Vector2(segment.b.x,segment.b.z)-a
		if ab.length_squared()<.0001:continue
		starts.append(a);spans.append(ab);lengths.append(ab.length_squared());indices.append(index)
	return {a=starts,ab=spans,ls=lengths,index=indices}

## UV2 of a point inside the tile, bilinear over the lattice (exact for a straight line).
func _strip_uv2_at(p: Vector2) -> Vector2:
	if strip_uv2.size()!=65*65:return Vector2.ZERO
	var u:=clampf(p.x/8.0,0.0,64.0);var v:=clampf(p.y/8.0,0.0,64.0)
	var x0:=mini(floori(u),63);var z0:=mini(floori(v),63)
	var fx:=u-x0;var fz:=v-z0
	var top:=strip_uv2[z0*65+x0].lerp(strip_uv2[z0*65+x0+1],fx)
	var bottom:=strip_uv2[(z0+1)*65+x0].lerp(strip_uv2[(z0+1)*65+x0+1],fx)
	return top.lerp(bottom,fz)

func _terrain(size: float,steps: int,far_tile: bool) -> void:
	if not far_tile and steps==64 and geo!=null and not OS.get_environment("TRAIN_GAME_OLD_LINESIDE") in ["1","ground"]:
		var began:=Time.get_ticks_usec()
		strip_uv2.resize(65*65)
		# Per 64 m block, only the alignment segments that can be nearest to one of
		# its vertices (within the nearest's distance from the block centre plus the
		# block's diagonal): a full bin scan for each vertex took 90 ms a tile.
		var segments: Array=geo.segments
		for bz in 8:
			for bx in 8:
				var centre:=Vector2(bx*64.0+32.0,bz*64.0+32.0)+Vector2(origin.x,origin.z)
				var near:=[];var distances:=[];var least:=INF;var nearest:=-1
				for index: int in geo.rail_bins.get(Vector2i(floori(centre.x/geo.CELL),floori(centre.y/geo.CELL)),[]):
					var segment: Dictionary=segments[index]
					var d:=Geometry2D.get_closest_point_to_segment(centre,Vector2(segment.a.x,segment.a.z),Vector2(segment.b.x,segment.b.z)).distance_to(centre)
					near.append(index);distances.append(d)
					if d<least:least=d;nearest=index
				var chosen:=[]
				# A block wholly beyond the strip only needs the side of its nearest segment.
				if least>STRIP_NEAR+48.0:chosen=[nearest] if nearest>=0 else []
				else:
					for k in near.size():
						if distances[k]<=least+92.0:chosen.append(near[k])
				var candidates:=_strip_candidates(chosen)
				for z in range(bz*8,bz*8+9 if bz==7 else bz*8+8):
					for x in range(bx*8,bx*8+9 if bx==7 else bx*8+8):
						strip_uv2[z*65+x]=_strip_at(Vector2(x*8.0,z*8.0),candidates)
		if OS.get_environment("TRAIN_GAME_STRIP_DEBUG")=="1":print("STRIP tile %s %.1f ms" % [str(origin),(Time.get_ticks_usec()-began)*.001])
	var vertices:=PackedVector3Array()
	var colors:=PackedColorArray()
	var normals:=PackedVector3Array()
	var terrain_normals=preload("res://game/geographic_terrain_normals.gd").new(
		(func(x,z):return geo.height_at(origin.x+x,origin.z+z)-.35) if far_tile else _ground,size/steps)
	# Land-cover tint per lattice vertex, from the 8 m cover cells around it
	# with a (1,3,3,1) tent over 4 x 4 cells. Taking one cell's class drew
	# every cover edge (yard pads, sand) as a staircase of 8 m teeth.
	var vertex_tints:=PackedColorArray()
	if mask.size()==4096 and steps==64:
		var weights:=[.125,.375,.375,.125]
		var rows:=PackedColorArray();rows.resize(64*65) # blurred along x
		for cz in 64:
			for vx in 65:
				var sum:=Color(0,0,0,0)
				for k in 4:sum+=land_tint(mask[cz*64+clampi(vx-2+k,0,63)])*weights[k]
				rows[cz*65+vx]=sum
		vertex_tints.resize(65*65)
		for vz in 65:
			for vx in 65:
				var sum:=Color(0,0,0,0)
				for k in 4:sum+=rows[clampi(vz-2+k,0,63)*65+vx]*weights[k]
				vertex_tints[vz*65+vx]=sum
		vertex_tints=_shade_garden_floor(vertex_tints,weights)
		land_tints=vertex_tints
	for z in steps+1:
		for x in steps+1:
			var p:=Vector2(x*size/steps,z*size/steps)
			var height: float=geo.height_at(origin.x+p.x,origin.z+p.y)-.35 if far_tile else _ground(p.x,p.y)
			vertices.append(Vector3(p.x,height,p.y))
			normals.append(terrain_normals.at(p))
			colors.append(vertex_tints[z*65+x] if not vertex_tints.is_empty() else (_far_tint(p) if far_tile else land_tint(_class_at(p.x,p.y))))
	# The new lines' regions: drier tints and the ground's region channel (CUSTOM0).
	var regions:=PackedColorArray()
	if not flora.is_empty():
		var made: Dictionary=Flora.ground(self,flora,vertices,colors)
		regions=made.regions;colors=made.tints
		if land_tints.size()==colors.size() and steps==64:land_tints=colors;land_regions=regions
	for z in steps:
		for x in steps:
			if far_tile and Vector2i(floori((origin.x+(x+.5)*size/steps)/512),floori((origin.z+(z+.5)*size/steps)/512)) in near_tiles: continue
			var i:=z*(steps+1)+x
			var a:=vertices[i]; var b:=vertices[i+1]; var c:=vertices[i+steps+2]; var d:=vertices[i+steps+1]
			if not far_tile and Tunnels.hole(geo,origin.x+(a.x+c.x)*.5,origin.z+(a.z+c.z)*.5,minf(minf(a.y,b.y),minf(c.y,d.y))):continue
			if not far_tile:
				if ShoreCells.refined(self,Vector2(a.x,a.z)):
					_shore_cell(Vector2(a.x,a.z),size/steps,[a,b,c,d],terrain_normals)
					continue
			var farmland:=not far_tile
			for corner in [a,b,c,d]:
				if _class_at(corner.x,corner.z)!=2:farmland=false;break
			var kind:="paddy" if farmland else "ground"
			if not regions.is_empty():
				# Tamil Nadu's fields are dry crops and fallow on red and black soil, not paddy.
				if farmland and Flora.dry_fields(flora,(a.x+c.x)*.5,(a.z+c.z)*.5):farmland=false
				if not farmland:kind="ground_dry"
				if not batch.surfaces.has(kind):batch.surface(kind).set_custom_format(0,SurfaceTool.CUSTOM_RGBA8_UNORM)
			var surface: SurfaceTool=batch.surface(kind)
			for index in [i,i+1,i+steps+2,i,i+steps+2,i+steps+1]:
				var p: Vector3=vertices[index]
				surface.set_normal(normals[index])
				var tint:=colors[index]
				if farmland:tint.a=Kerala.parcel_stage(Vector2((a.x+c.x)*.5+origin.x,(a.z+c.z)*.5+origin.z))
				if kind=="ground_dry":surface.set_custom(0,regions[index])
				surface.set_color(tint)
				surface.set_uv(Vector2(p.x+origin.x,p.z+origin.z)/3.5)
				if not far_tile:surface.set_uv2(_strip_uv2_at(Vector2(p.x,p.z)))
				surface.add_vertex(p)

var _earth_normals
func _shore_cell(start: Vector2,width: float,corners: Array,terrain_normals=null) -> void:
	assert(is_equal_approx(width,8))
	if terrain_normals==null:terrain_normals=preload("res://game/geographic_terrain_normals.gd").new(_ground)
	var support=geo.get("formation_support") if geo!=null else null
	var cell:=Vector2i(floori((origin.x+start.x)/8),floori((origin.z+start.y)/8))
	var earth: bool=support!=null and (support.earth_cells.has(cell) or ShoreCells.steep_beside_earthwork(self,support,cell,start))
	if earth:
		# Cut faces need 2 m normals; 8 m lattice normals would light them as a gentle slope.
		if _earth_normals==null:_earth_normals=preload("res://game/geographic_terrain_normals.gd").new(_ground,2.0)
		terrain_normals=_earth_normals
	for points: PackedVector3Array in ShoreCells.quads(self,start,PackedVector3Array(corners),true):
		var uvs:=[]
		var normals:=PackedVector3Array()
		for p in points:
			uvs.append(Vector2(p.x+origin.x,p.z+origin.z)/3.5)
			normals.append(terrain_normals.at(Vector2(p.x,p.z)))
		if not earth:
			if land_tints.is_empty():
				_ground_quad(points,normals,PackedColorArray([Color(.32,.44,.23,.18),Color(.32,.44,.23,.18),Color(.32,.44,.23,.18),Color(.32,.44,.23,.18)]),uvs)
			else:
				# The coarse lattice's land cover, not one flat grass tint: a
				# grass-only 2 m band round rails and water drew yard pads
				# and sand with 8 m saw-tooth edges.
				var tints:=PackedColorArray()
				for p in points:tints.append(_land_tint_at(Vector2(p.x,p.z)))
				_ground_quad(points,normals,tints,uvs)
			continue
		# Tint each corner from the slope over 8 m round it: one tint per 2 m
		# quad drew the rock/grass line of every cut and bank as a staircase of
		# squares, and a 4 m slope still left 2 m saw-teeth along a crest that
		# runs across the grid. The wider slope varies slowly enough between
		# corners for the interpolated rock line to run straight.
		var colours:=PackedColorArray()
		for p in points:colours.append(earthwork_tint(_tint_normal(Vector2(p.x,p.z))))
		_ground_quad(points,normals,colours,uvs)

## As batch.quad_colours on the ground, with the railway strip's UV2 (_strip_at).
func _ground_quad(points: PackedVector3Array,normals: PackedVector3Array,colours: PackedColorArray,uv: Array) -> void:
	var regional:=not land_regions.is_empty()
	var kind:="ground_dry" if regional else "ground"
	if regional and not batch.surfaces.has(kind):batch.surface(kind).set_custom_format(0,SurfaceTool.CUSTOM_RGBA8_UNORM)
	var st: SurfaceTool=batch.surface(kind)
	for index in [0,1,2,0,2,3]:
		st.set_normal(normals[index]);st.set_color(colours[index]);st.set_uv(uv[index])
		if regional:st.set_custom(0,_land_region_at(Vector2(points[index].x,points[index].z)))
		st.set_uv2(_strip_uv2_at(Vector2(points[index].x,points[index].z)));st.add_vertex(points[index])

func _land_region_at(p: Vector2) -> Color:
	var x0:=clampi(floori(p.x/8.0),0,63);var z0:=clampi(floori(p.y/8.0),0,63)
	var fx:=clampf(p.x/8.0-x0,0.0,1.0);var i:=z0*65+x0
	return land_regions[i].lerp(land_regions[i+1],fx).lerp(land_regions[i+65].lerp(land_regions[i+66],fx),clampf(p.y/8.0-z0,0.0,1.0))

var _tint_normals:={}
func _tint_normal(p: Vector2) -> Vector3:
	if _tint_normals.has(p):return _tint_normals[p]
	var dx: float=_ground(p.x+4,p.y)-_ground(p.x-4,p.y)
	var dz: float=_ground(p.x,p.y+4)-_ground(p.x,p.y-4)
	var n:=Vector3(-dx,8.0,-dz).normalized()
	_tint_normals[p]=n
	return n

## Steep cut faces expose laterite: alpha in [.975, 1] carries the face weight
## to the ground shader (graded, so faces near the threshold do not flicker
## between rock and grass); gentler banks are grassed with bare patches.
static func earthwork_colour(points: PackedVector3Array) -> Color:
	return earthwork_tint((points[1]-points[0]).cross(points[3]-points[0]).normalized())

## Earthwork corners carry alpha in [EARTH_ALPHA, 1]: the shader reads
## e = (alpha - EARTH_ALPHA) / (1 - EARTH_ALPHA), a weight LINEAR in the slope
## (0 at n.y .93, 1 at n.y .55), and draws grass, bare bank and the laterite
## face from it (geographic_ground.gdshader). Being linear, e interpolates
## across the 2 m triangles without bunching, so the rock line (e .35, about
## n.y .80) runs straight along a crest instead of as saw-teeth hugging the
## vertices, which a near-step alpha did. Land cover never exceeds .90.
## Vertex colours are stored as 8-bit, so the base is an exact level (235/255)
## and the shader tests a little below it.
const EARTH_ALPHA := 235.0/255.0
static func earthwork_tint(n: Vector3) -> Color:
	if n.y<0:n=-n
	var e:=clampf((.93-n.y)/(.93-.55),0.0,1.0)
	var rgb:=Color(.30,.46,.22).lerp(Color(.47,.32,.24),smoothstep(.25,.45,e))
	return Color(rgb.r,rgb.g,rgb.b,EARTH_ALPHA+(1.0-EARTH_ALPHA)*e)

func _water(feature: Dictionary) -> void:
	# The water and its flood margin, with what the water shader needs per vertex.
	preload("res://game/geographic_water_surface.gd").polygon(self,feature)
	preload("res://game/geographic_water_bank.gd").draw(self,feature)

func _lines(geometry: Dictionary) -> Array:
	return geometry.coordinates if geometry.type=="MultiLineString" else ([geometry.coordinates] if geometry.type=="LineString" else [])

func _road(feature: Dictionary) -> void:
	preload("res://game/geographic_road_surface.gd").draw(self,feature)

func _stream(feature: Dictionary) -> void:
	preload("res://game/geographic_stream_surface.gd").draw(self,feature)

func _building(feature: Dictionary) -> void:
	if feature.tags.get("building","") in ["train_station","station"]: return
	if str(feature.get("id","")) in preload("res://game/station_walk_links.gd").BUILDINGS_IN_THE_WAY:return
	var geometry: Dictionary=feature.geometry
	var polygons: Array=geometry.coordinates if geometry.type=="MultiPolygon" else [geometry.coordinates]
	var seed_value:=absi(hash(feature.id))
	var surveyed:=feature.has("open") # a footprint from the open data: its site is tested already
	if surveyed and Open.Houses.build(self,feature,geo.nearest_rail(origin.x+feature.open.x,origin.z+feature.open.y).distance):return
	for poly in polygons:
		if poly.is_empty() or poly[0].size()<4: continue
		var ring:=PackedVector2Array()
		for p in poly[0]: ring.append(Vector2(p[0],p[1]))
		if ring[0].is_equal_approx(ring[-1]): ring.remove_at(ring.size()-1)
		if StationSites.intersect(geo.station_sites,ring,origin):continue
		if not surveyed and not mapped_rail_clearance.clear_polygon(ring,1.2):continue
		# Mapped building heights and reconstructed flyovers are not a surveyed
		# shared volume. Keep their full road corridor clear rather than putting
		# a facade/roof through the carriageway or its piers.
		if not surveyed and not mapped_road_clearance.clear_polygon(ring,1.0):continue
		var centre:=Vector2.ZERO
		for p in ring: centre+=p
		centre/=ring.size()
		var rail: Dictionary=geo.nearest_rail(origin.x+centre.x,origin.z+centre.y)
		# Keep a whole footprint if any of its envelope reaches the corridor.
		if not surveyed and rail.distance>Budget.CORRIDOR_WIDTH and not Array(ring).any(func(p):return _corridor(p.x,p.y)):continue
		if not surveyed and rail.distance<(60 if rail.get("depot",false) else 22): continue # reconstructed track/workshop clearance
		# Use the complete footprint against every actual running road, depot lead,
		# platform and signal. The route centre misses outer yards and large roofs.
		if geo.vegetation_clearance!=null and not surveyed:
			var envelope:=PackedVector2Array()
			for p in ring:envelope.append(centre+(p-centre)*1.06+Vector2(origin.x,origin.z))
			if not preload("res://game/platform_back.gd").leaves(geo.vegetation_clearance,envelope,.8):continue
		var levels:=clampi(int(feature.tags.get("building:levels","2" if seed_value%4==0 else "1")),1,18)
		var height:=maxf(2.8,float(feature.tags.get("height",str(levels*3.1)).trim_suffix(" m")))
		var footing:=Foundations.outline(ring,_ground)
		if _over_earthwork(footing):continue
		var y: float=maxf(Foundations.surface_height(_ground,centre.x,centre.y),footing.map(func(p):return p.y).max())
		Foundations.skirt(batch,Foundations.let_down(self,footing),y)
		var front:=Kerala.frontage(self,centre,tile_features)
		var detail_tags: Dictionary=feature.tags
		# Sparse roadside commerce only for otherwise unclassified OSM buildings.
		# Explicit houses and surveyed storeys retain their known use/envelope.
		if levels==1 and feature.tags.get("building","")=="yes" and front.length()>3 and front.length()<19 and seed_value%7==0:
			detail_tags=feature.tags.duplicate();detail_tags.shop="reconstructed"
		var detail:=preload("res://game/geographic_landmarks.gd").fit(ring,feature.tags,assets.catalog,front)
		if detail.is_empty():detail=BuildingLayout.fit(ring,levels,detail_tags,seed_value,assets.catalog,front)
		var residence:={id=str(feature.id),tags=feature.tags,ring=ring,centre=centre,floor_y=y,detail=detail}
		rendered_buildings.append(residence)
		if not detail.is_empty():
			# Fill the retaining skirt. Detailed verandas/steps expose the base that
			# a solid extrusion used to hide; grass must not remain inside it.
			var pad:=Geometry2D.triangulate_polygon(ring)
			for j in range(0,pad.size(),3):
				var pa:=ring[pad[j]];var pb:=ring[pad[j+1]];var pc:=ring[pad[j+2]]
				batch.triangle("forecourt",Vector3(pa.x,y,pa.y),Vector3(pb.x,y,pb.y),Vector3(pc.x,y,pc.y),Vector3.UP)
			var position: Vector3=detail.position;position.y=y
			library.place(detail.kind,position,detail.angle,detail.scale)
			continue
		var color: Color=[Color(.68,.68,.56),Color(.60,.69,.66),Color(.72,.59,.51),Color(.60,.64,.73),Color(.74,.71,.62)][seed_value%5]
		color.a=1.0/15.0
		var reversed:=Geometry2D.is_polygon_clockwise(ring)
		for i in ring.size():
			var a:=Vector3(ring[i].x,y,ring[i].y); var b:=Vector3(ring[(i+1)%ring.size()].x,y,ring[(i+1)%ring.size()].y)
			var along: Vector3=(b-a).normalized()
			var normal: Vector3=along.cross(Vector3.UP)*(1.0 if reversed else -1.0)
			HouseWear.wall(batch,a,b,height,normal,color,seed_value)
			var span:=a.distance_to(b)
			if span<2.6: continue
			var columns:=maxi(1,floori(span/3.0))
			for floor_index in mini(levels,8):
				for column in columns:
					var p:=a.lerp(b,(column+.5)/columns)+Vector3.UP*(floor_index*3.1+1.65)+normal*.035
					var right:=along*minf(.68,span/columns*.31)
					if rail.distance<=420 and HouseWear.door_here(seed_value,i,floor_index,column,columns,normal,front):
						HouseWear.door(batch,p,along,normal,seed_value,span/columns,front);continue
					if rail.distance<=420 and HouseWear.balcony_here(seed_value,i,floor_index,column,columns,normal,front):HouseWear.balcony(batch,p,along,normal,span/columns,color)
					var up:=Vector3.UP*.68
					var room_seed:=float(posmod(seed_value+floor_index*37+column*17+i*11,127))/126.0
					var glass:=Color(room_seed,.17,.18,4.0/15.0)
					batch.quad("architecture",p-right-up,p+right-up,p+right+up,p-right+up,normal,glass)
					if rail.distance>420: continue
					var frame:=Color(.24,.24,.20,0) if seed_value%3 else Color(.51,.50,.43,0)
					batch.beam("architecture_detail",p-right-up,p-right+up,.075,frame)
					batch.beam("architecture_detail",p+right-up,p+right+up,.075,frame)
					batch.beam("architecture_detail",p-right+up,p+right+up,.075,frame)
					batch.beam("architecture_detail",p-right-up,p+right-up,.10,frame)
					batch.beam("architecture_detail",p-up,p+up,.035,frame)
					batch.beam("architecture_detail",p-right,p+right,.032,frame)
					if floor_index==0 or seed_value%3==0:
						var shade:=p+up+Vector3.UP*.14+normal*.28
						batch.box("architecture_detail",shade,Vector3(right.length()*2+.35,.10,.65),Color(.50,.51,.45,1.0/15.0),Basis.looking_at(-normal))
		var indices:=Geometry2D.triangulate_polygon(ring)
		var roof_color:=Color(.55,.51,.42,1.0/15.0)
		for i in range(0,indices.size(),3):
			var a: Vector2=ring[indices[i]]; var b: Vector2=ring[indices[i+1]]; var c: Vector2=ring[indices[i+2]]
			batch.triangle("architecture",Vector3(a.x,y+height,a.y),Vector3(b.x,y+height,b.y),Vector3(c.x,y+height,c.y),Vector3.UP,roof_color)
		if levels<=2 and ring.size()==4 and seed_value%3!=0:
			preload("res://game/geographic_roof.gd").draw(batch,ring,centre,y+height)
		elif rail.distance<420:
			for i in ring.size():
				var a:=Vector3(ring[i].x,y+height+.30,ring[i].y)
				var b:=Vector3(ring[(i+1)%ring.size()].x,y+height+.30,ring[(i+1)%ring.size()].y)
				batch.beam("architecture",a,b,.14,roof_color,.6)
			HouseWear.roof_top(batch,ring,centre,y+height,levels,seed_value)

func _mapped_rail(feature: Dictionary) -> void:
	if feature.tags.get("railway")!="rail": return
	if geo.operating_ways.has(str(feature.id)):return
	var pieces:=[]
	var conflict:=0.0
	for line in _lines(feature.geometry):
		for i in range(1,line.size()):
			var a:=Vector3(line[i-1][0],0,line[i-1][1])
			var b:=Vector3(line[i][0],0,line[i][1])
			var count:=maxi(1,ceili(a.distance_to(b)/5.0))
			for j in count:
				var p:=a.lerp(b,j/float(count)); var q:=a.lerp(b,(j+1)/float(count))
				var centre:=p.lerp(q,.5)
				var distance: float=geo.nearest_rail(origin.x+centre.x,origin.z+centre.z).distance
				if distance<26 or distance>Budget.CORRIDOR_WIDTH: continue
				if not _mapped_rail_piece_clear(p,q):
					conflict+=p.distance_to(q);continue
				pieces.append([p,q])
	# A way that runs 25 m or more inside a rebuilt track, platform or station
	# site is an old yard road the game has replaced: drop all of it in this
	# tile rather than leave cut stubs. A siding that only touches at its
	# points keeps the rest.
	if conflict>=25.0:return
	for piece in pieces:
		var p: Vector3=piece[0];var q: Vector3=piece[1]
		p.y=_ground(p.x,p.z)+.12; q.y=_ground(q.x,q.z)+.12
		var side: Vector3=(q-p).normalized().cross(Vector3.UP)
		batch.quad("ballast",p-side*2.1,q-side*2.1,q+side*2.1,p+side*2.1,Vector3.UP)
		for signum in [-1,1]:
			batch.beam("siding_steel",p+side*signum*.838+Vector3.UP*.20,q+side*signum*.838+Vector3.UP*.20,.075,Color.WHITE,.14)
		var sleepers:=maxi(1,ceili(p.distance_to(q)/.75))
		for k in sleepers:
			var c:=p.lerp(q,k/float(sleepers))+Vector3.UP*.07
			batch.beam("concrete",c-side*1.35,c+side*1.35,.20,Color.WHITE,.13)

## The main-line distance index leaves out loops within 24 m of the line, so
## a rebuilt yard can lie on the map's old sidings. Keep each drawn piece
## (ballast 2.1 m each side) off every real running road and platform, and
## out of every station site: building, forecourt and the strip to the platforms.
func _mapped_rail_piece_clear(p: Vector3,q: Vector3) -> bool:
	var a:=Vector2(p.x+origin.x,p.z+origin.z);var b:=Vector2(q.x+origin.x,q.z+origin.z)
	var mid:=(a+b)*.5
	if StationSites.contains(geo.station_sites,mid.x,mid.y,2.1):return false
	var clearance=geo.get("vegetation_clearance")
	if clearance==null or a.is_equal_approx(b):return true
	var side:=(b-a).normalized().orthogonal()*2.1
	return clearance.clear_polygon(PackedVector2Array([a-side,b-side,b+side,a+side]))

## A footprint whose drawn ground falls more than 3 m, at least 2 m of it made
## by the railway's cuttings and banks (the drawn ground against the natural
## surface), stood on land the earthwork has removed or buried: its foundation
## would hang into the cutting. Natural hillside plinths are kept.
func _over_earthwork(footing: Array) -> bool:
	if footing.is_empty() or geo==null or not geo.has_method("height_at"):return false
	var low:=INF;var high:=-INF;var natural_low:=INF;var natural_high:=-INF
	for p: Vector3 in footing:
		low=minf(low,p.y);high=maxf(high,p.y)
		var natural: float=geo.height_at(p.x+origin.x,p.z+origin.z)
		natural_low=minf(natural_low,natural);natural_high=maxf(natural_high,natural)
	return high-low>3.0 and (high-low)-(natural_high-natural_low)>2.0

const BORDER_REACH:=64.0
const BORDER_CACHE_LIMIT:=48
## Roads are stored per 512 m tile, but a building near a border can stand on
## the neighbour's carriageway. Reserve those roads too. The parsed road lists
## are cached on this worker's own data copy, so a tile is read once per worker.
func _register_border_roads(key: Vector2i) -> void:
	if not (geo is Object):return
	if not geo.has_meta("border_roads"):geo.set_meta("border_roads",{entries={},order=[]})
	var cache: Dictionary=geo.get_meta("border_roads")
	var area:=Rect2(Vector2.ZERO,Vector2(512,512)).grow(BORDER_REACH)
	for x in range(key.x-1,key.x+2):
		for z in range(key.y-1,key.y+2):
			var source:=Vector2i(x,z)
			if source==key:continue
			if not cache.entries.has(source):
				cache.entries[source]=_reserving_roads(geo.tile(source).get("features",[]))
				cache.order.append(source)
				if cache.order.size()>BORDER_CACHE_LIMIT:cache.entries.erase(cache.order.pop_front())
			var offset:=Vector2(source-key)*512.0
			for road: Array in cache.entries[source]:
				var a: Vector2=road[0]+offset;var b: Vector2=road[1]+offset
				if area.intersects(Rect2(a,Vector2.ZERO).expand(b),true):mapped_road_clearance.add_road(a,b,road[2])

## Segments [a, b, reserved half width] of the roads that keep buildings off
## their carriageway (same rule as _register_occupied).
static func _reserving_roads(features: Array) -> Array:
	var result:=[]
	for feature in features:
		if feature.kind!="road":continue
		var tags: Dictionary=feature.tags
		var half_width: float=ROAD_HALF_WIDTHS.get(tags.get("highway",""),2.0)
		if half_width<1.5 or tags.get("highway","") in ["proposed","construction","steps","pedestrian"] or tags.get("tunnel","no")!="no" or float(tags.get("layer","0"))<0:continue
		var lines: Array=feature.geometry.coordinates if feature.geometry.type=="MultiLineString" else ([feature.geometry.coordinates] if feature.geometry.type=="LineString" else [])
		for line in lines:
			for i in range(1,line.size()):
				result.append([Vector2(line[i-1][0],line[i-1][1]),Vector2(line[i][0],line[i][1]),half_width+.65])
	return result

const ROAD_HALF_WIDTHS:={"motorway":5.0,"trunk":4.5,"primary":4.0,"secondary":3.25,"tertiary":2.75,"residential":2.25,"service":1.8,"footway":.75,"path":.5,"track":1.4}

func _near_mapped_rail(p: Vector2,clearance: float) -> bool:
	for segment in mapped_rails:
		var a: Vector2=segment[0]; var b: Vector2=segment[1]
		var weight:=clampf((p-a).dot(b-a)/maxf(.001,(b-a).length_squared()),0,1)
		if p.distance_squared_to(a.lerp(b,weight))<clearance*clearance: return true
	return false

func _register_occupied(features: Array) -> void:
	for feature in features:
		if feature.kind=="rail" and feature.tags.get("railway")=="rail":
			for line in _lines(feature.geometry):
				for i in range(1,line.size()):
					var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
					mapped_rails.append([a,b]);mapped_rail_clearance.add_road(a,b,3.15)
		if feature.kind=="building":
			var geometry: Dictionary=feature.geometry
			var polygons: Array=geometry.coordinates if geometry.type=="MultiPolygon" else [geometry.coordinates]
			for poly in polygons:
				if poly.is_empty():continue
				var ring:=PackedVector2Array()
				for p in poly[0]:ring.append(Vector2(p[0],p[1]))
				occupancy.add_polygon(ring,.6,str(feature.get("id","")))
		elif feature.kind in ["road","stream"]:
			var half_width: float={"motorway":5.0,"trunk":4.5,"primary":4.0,"secondary":3.25,"tertiary":2.75,"residential":2.25,"service":1.8,"footway":.75,"path":.5,"track":1.4}.get(feature.tags.get("highway",""),2.0)
			var tags: Dictionary=feature.tags
			var reserve_buildings: bool=feature.kind=="road" and half_width>=1.5 and tags.get("highway","") not in ["proposed","construction","steps","pedestrian"] and tags.get("tunnel","no")=="no" and float(tags.get("layer","0"))>=0
			for line in _lines(feature.geometry):
				for i in range(1,line.size()):
					var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
					occupancy.add_road(a,b,half_width+1,str(feature.get("id","")))
					if reserve_buildings:mapped_road_clearance.add_road(a,b,half_width+.65)
func _corridor(x: float,z: float) -> bool:
	return geo.nearest_rail(origin.x+x,origin.z+z).distance<=Budget.CORRIDOR_WIDTH

## Impostor-only canopy: Kerala home-garden land is an almost closed canopy
## of coconut, areca, jackfruit/mango and banana over the homesteads, with
## paddy and water as the open ground. Every tree here is a baked billboard
## (one batch per species per tile), so density costs covered pixels, not
## draw calls. `inner` keeps the band beside the line for the full-mesh trees.
## Groves gather round a garden centre; a broad noise thins some land to open
## compounds so the cover is not a uniform carpet. No outer limit: the canopy
## runs to the edge of every detailed tile and the far patches continue it.
const IMPOSTOR_RAIL := 70.0 # trees farther than this from the line are billboards only (was 110 m)
const UNDERSTOREY_RAIL := 70.0 # billboard broadleaf/banana understorey: only beyond the full-mesh groves
func _outer_canopy(attempts: int,inner: float=IMPOSTOR_RAIL) -> void:
	var centre:=Vector2(-1,-1)
	var members:=0
	var taken:={} # one tree per 4.5 m cell: a cheap spacing rule for thousands of trees
	for i in attempts:
		var p:=Vector3(rng.randf_range(0,512),0,rng.randf_range(0,512))
		# Groves: up to seven trees within 4-13 m of a garden centre.
		if members>0:
			var a:=rng.randf()*TAU;var r:=rng.randf_range(4.0,13.0)
			p.x=clampf(centre.x+cos(a)*r,0,511.9);p.z=clampf(centre.y+sin(a)*r,0,511.9)
			members-=1
		else:
			centre=Vector2(p.x,p.z);members=rng.randi_range(2,7)
		var kind:=_class_at(p.x,p.z)
		if kind in [4,5,8]:continue
		# The 8 m cover raster paints whole cells for every road and building, so
		# town land reads as 40 % "built". The exact footprints are in occupancy:
		# trees go between them (a little sparser than in the open gardens).
		if open.is_empty() and kind in [6,7] and i%3==0:continue
		var absolute:=Vector2(p.x+origin.x,p.z+origin.z)
		# Paddy tracts stay open: palms only in lines on the main bunds.
		if open.is_empty() and kind==2 and not _main_bund(absolute,i):continue
		if not open.is_empty():
			# The mapped canopy decides: open where it is open.
			if Open.share_at(open,p.x,p.z)<rng.randf():continue
		else:
			if canopy_openness(absolute)>rng.randf():continue
			if kind==0 and open_flat(_relief_at(p.x,p.z))>rng.randf():continue
		var rail: Dictionary=geo.nearest_rail(absolute.x,absolute.y)
		if rail.distance<inner:continue
		if StationSites.contains(geo.station_sites,absolute.x,absolute.y,12):continue
		if rail.distance<Budget.CORRIDOR_WIDTH+40 and geo.vegetation_clearance!=null and not geo.vegetation_clearance.clear(absolute,5.0):continue
		var cell:=Vector2i(floori(p.x/4.5),floori(p.z/4.5))
		if taken.has(cell) or not occupancy.clear(Vector2(p.x,p.z),2.8):continue
		p.y=_ground(p.x,p.z)
		if wet_samples.get(Vector2(p.x,p.z),false) or not is_finite(p.y):continue
		var pick:=canopy_tree(rng,kind==3 or rail.get("s",0.0)>230000.0,kind==2)
		if _kinds_known():pick=Open.canopy(open,p.x,p.z,absolute)
		elif not open.is_empty():Open.fit_height(pick,Open.tall_at(open,p.x,p.z),rng.randf())
		if rail.distance<IMPOSTOR_RAIL:
			# Inside the full-mesh band only a sparse broadleaf/banana under-
			# storey is billboarded (palms there are meshes; a billboard palm
			# this close would look soft).
			if i%2==0 or pick.kind in ["coconut_palm","young_palm"]:continue
		if not flora.is_empty() and not _kinds_known():
			pick=Flora.swap(flora,rng,p,pick,"canopy",rail.distance,kind,p.y-float(rail.height))
			if pick.is_empty():continue
		library.place_far(pick.kind,p,rng.randf()*TAU,pick.scale)
		taken[cell]=true

## Billboard canopy on a coarse far patch (512 m, the 128 m terrain mesh), so
## the tree line runs on past the detailed tiles to the horizon. Children of
## the patch: hidden with it once the detailed tile is resident. Two species
## (coconut and a broadleaf) keep it to two batches per patch. Land cover comes
## from the tile's own mask where one exists (about 2 km either side of the
## line); farther out, low-lying ground (paddy, backwater) stays open.
const FAR_PATCH_ATTEMPTS := 2600
func _far_canopy(tile: Vector2i,patch: Node3D) -> void:
	rng.seed=hash(str(tile))+7741
	var corners:=PackedFloat32Array()
	for z in 5:
		for x in 5:corners.append(geo.height_at(origin.x+x*128,origin.z+z*128)-.35)
	var context:=Context.new()
	context.root=patch
	library=Library.new(context)
	library.impostors=assets.impostors
	library.catalog=assets.catalog
	library.single_view_canopy=true
	var taken:={}
	var centre:=Vector2.ZERO
	var members:=0
	var patch_flora:=flora
	for i in FAR_PATCH_ATTEMPTS:
		var p:=Vector3(rng.randf_range(0,512),0,rng.randf_range(0,512))
		if members>0:
			var a:=rng.randf()*TAU;var r:=rng.randf_range(5.0,15.0)
			p.x=clampf(centre.x+cos(a)*r,0,511.9);p.z=clampf(centre.y+sin(a)*r,0,511.9)
			members-=1
		else:
			centre=Vector2(p.x,p.z);members=rng.randi_range(3,8)
		var cell:=Vector2i(floori(p.x/6.0),floori(p.z/6.0))
		if taken.has(cell):continue
		var kind:=_class_at(p.x,p.z)
		if kind in [4,5,8]:continue
		# No footprints here: town cells get a thinner canopy (see _outer_canopy).
		if kind in [6,7] and i%3!=0:continue
		# Keep the crowns' feet out of lakes and backwaters (8 m cover cells).
		if _class_at(p.x+8,p.z)==4 or _class_at(p.x-8,p.z)==4 or _class_at(p.x,p.z+8)==4 or _class_at(p.x,p.z-8)==4:continue
		var absolute:=Vector2(p.x+origin.x,p.z+origin.z)
		if kind==2 and not _main_bund(absolute,i):continue
		var openness:=canopy_openness(absolute)
		p.y=_far_height(corners,p.x,p.z)
		if mask.size()!=4096:
			# No land cover: the coastal flats below 1.5 m are paddy and water.
			if p.y<1.2:continue
			openness+=.15
		if openness>rng.randf():continue
		if kind==0 and open_flat(_relief_at(p.x,p.z))>rng.randf():continue
		if StationSites.contains(geo.station_sites,absolute.x,absolute.y,20):continue
		if geo.nearest_rail(absolute.x,absolute.y).distance<IMPOSTOR_RAIL:continue
		var pick:=canopy_tree(rng,kind==3,kind==2)
		if pick.kind=="banana_clump":continue
		if pick.kind=="young_palm":pick.kind="coconut_palm"
		if pick.kind=="mango_tree":pick.scale*=1.15
		if not patch_flora.is_empty():
			pick=Flora.swap(patch_flora,rng,p,pick,"far",INF,kind,p.y-geo.nearest_rail(absolute.x,absolute.y).height)
			if pick.is_empty() or pick.kind=="banana_clump":continue
		library.place_far(pick.kind,p,rng.randf()*TAU,pick.scale)
		taken[cell]=true
	library.flush()
	library=null
	mask=PackedByteArray()

## Height of the far patch's own 128 m mesh (same triangle split as _terrain).
static func _far_height(corners: PackedFloat32Array,x: float,z: float) -> float:
	var u:=clampf(x/128.0,0,3.999);var v:=clampf(z/128.0,0,3.999)
	var cx:=floori(u);var cz:=floori(v);u-=cx;v-=cz
	var a:=corners[cz*5+cx];var b:=corners[cz*5+cx+1];var c:=corners[(cz+1)*5+cx+1];var d:=corners[(cz+1)*5+cx]
	if u>=v:return a+(b-a)*u+(c-b)*v
	return a+(d-a)*v+(c-d)*u

## A tile's 8 m land-cover mask without parsing its feature list.
func _tile_mask(key: Vector2i) -> PackedByteArray:
	if not geo.tile_keys.has(key):return PackedByteArray()
	var file: String=str(geo.inland_keys.get(key,Data.ROOT))+"tiles/%d_%d.json" % [key.x,key.y]
	var text:=FileAccess.get_file_as_string(file)
	var at:=text.find("\"mask\"")
	if at<0:return PackedByteArray()
	var start:=text.find("\"",text.find(":",at)+1)
	var end:=text.find("\"",start+1)
	if start<0 or end<0:return PackedByteArray()
	return Marshalls.base64_to_raw(text.substr(start+1,end-start-1))

## Open flats: SRTM is a surface model, so groves and gardens stand a few metres
## above the paddy tracts and backwater flats around them. Relief of the raw
## ground over the lowest land within about 100 m, on a 32 m grid over this
## tile; unmapped land (class 0) that is the local floor stays open.
var _relief:=PackedFloat32Array()
func _relief_at(x: float,z: float) -> float:
	const N:=23 # 17 samples over the tile plus 3 each side
	if _relief.is_empty():
		var raw:=PackedFloat32Array();raw.resize(N*N)
		for j in N:
			for i in N:raw[j*N+i]=geo.height_at(origin.x+(i-3)*32.0,origin.z+(j-3)*32.0)
		_relief.resize(17*17)
		for j in 17:
			for i in 17:
				var floor_h:=INF
				for dj in 7:
					for di in 7:floor_h=minf(floor_h,raw[(j+dj)*N+i+di])
				_relief[j*17+i]=raw[(j+3)*N+i+3]-floor_h
	return _relief[clampi(roundi(z/32.0),0,16)*17+clampi(roundi(x/32.0),0,16)]
static func open_flat(relief: float) -> float:
	return 1.0-smoothstep(.6,2.5,relief)

static func _main_bund(p: Vector2,i: int) -> bool:
	if i%2!=0:return false
	var plot: Dictionary=Kerala.parcel(p)
	return plot.main and plot.edge<2.0

## 0 where gardens are thick, towards 1 where land opens into compounds and
## scrub. Absolute route metres, so tiles and far patches agree.
static func canopy_openness(p: Vector2) -> float:
	var n:=sin(p.x*.0061+1.3)*sin(p.y*.0057+.4)+sin(p.x*.0137-p.y*.0119)*.5+sin(p.x*.031+p.y*.027)*.25
	return clampf(.18+n*.22,0.0,.7)

## One canopy tree: species and scale. Palms are 18-25 m (the coconut atlas
## is 15 m: y 1.2-1.65); areca are slender coconuts (narrow x/z).
static func canopy_tree(r: RandomNumberGenerator,mixed: bool,bund: bool) -> Dictionary:
	var roll:=r.randf()
	if bund:roll*=.5
	elif mixed:roll=.25+roll*.75
	if roll<.34:
		var w:=r.randf_range(.95,1.15)
		return {kind="coconut_palm",scale=Vector3(w,r.randf_range(1.2,1.65),w)}
	if roll<.44:
		var w:=r.randf_range(.48,.6)
		return {kind="coconut_palm",scale=Vector3(w,r.randf_range(1.0,1.25),w)}
	if roll<.50:
		var s:=r.randf_range(1.15,1.5)
		return {kind="young_palm",scale=Vector3(s,s*1.1,s)}
	if roll<.90:
		var s:=r.randf_range(1.15,1.9)
		return {kind="mango_tree",scale=Vector3(s,s*r.randf_range(.85,1.1),s)}
	var b:=r.randf_range(.9,1.25)
	return {kind="banana_clump",scale=Vector3.ONE*b}

## Homestead groves up to the railway boundary. On Kerala lines the gardens
## come to about 15-25 m from the track: clusters of coconut palms at several
## heights (many leaning), areca, banana and broadleaf trees behind, so from
## the cab the corridor is a near-continuous green wall broken by houses,
## roads and paddy. Full meshes on the cheaper models (palms, banana, rain
## tree; not the 345k-triangle jackfruit) from NEAR_CROWNS to IMPOSTOR_RAIL;
## only low plants nearer than NEAR_CROWNS.
const NEAR_CROWNS := 22.0
const GROVE_ATTEMPTS := 2800
const GROVE_PALMS_FROM := 40.0 # tall palms and broadleaf crowns from here (22 m: +1-5 ms cab GPU)
const GROVE_BROADLEAF := true
func _corridor_groves() -> void:
	var taken:={}
	var centre:=Vector2.ZERO
	var members:=0
	for i in GROVE_ATTEMPTS:
		var p:=Vector3(rng.randf_range(0,512),0,rng.randf_range(0,512))
		if members>0:
			var a:=rng.randf()*TAU;var r:=rng.randf_range(3.0,9.0)
			p.x=clampf(centre.x+cos(a)*r,0,511.9);p.z=clampf(centre.y+sin(a)*r,0,511.9)
			members-=1
		else:
			centre=Vector2(p.x,p.z);members=rng.randi_range(3,7)
		var cell:=Vector2i(floori(p.x/3.5),floori(p.z/3.5))
		if taken.has(cell):continue
		var kind:=_class_at(p.x,p.z)
		if kind in [4,5,6,7,8]:continue
		var absolute:=Vector2(p.x+origin.x,p.z+origin.z)
		if kind==2 and not _main_bund(absolute,i):continue
		var rail: Dictionary=geo.nearest_rail(absolute.x,absolute.y)
		if rail.distance<17.0 or rail.distance>=IMPOSTOR_RAIL:continue
		if canopy_openness(absolute)*.8>rng.randf():continue
		if kind==0 and open_flat(_relief_at(p.x,p.z))>rng.randf():continue
		if StationSites.contains(geo.station_sites,absolute.x,absolute.y,12):continue
		if _near_mapped_rail(Vector2(p.x,p.z),9):continue
		if geo.vegetation_clearance!=null and not geo.vegetation_clearance.clear(absolute,4.5):continue
		if not occupancy.clear(Vector2(p.x,p.z),2.6):continue
		p.y=preload("res://game/geographic_planting_site.gd").height(self,Vector2(p.x,p.z),.6)
		if not is_finite(p.y):continue
		var roll:=rng.randf()
		var choice:="banana_clump"
		var scale:=Vector3.ONE*rng.randf_range(.8,1.2)
		if rail.distance<GROVE_PALMS_FROM:
			if roll<.45:choice="young_palm"
			elif roll>.8:choice="shrub";scale=Vector3(rng.randf_range(1.4,2.2),rng.randf_range(1.0,1.5),rng.randf_range(1.4,2.2))
		elif kind==2 or roll<.18:
			choice="coconut_palm"
			var w:=rng.randf_range(.88,1.06)
			scale=Vector3(w,rng.randf_range(.95,1.12) if rail.distance<45.0 else rng.randf_range(1.15,1.5),w)
		elif roll<.28:
			choice="tf3_KL_LS_Coconut_Leaning_B"
			var w:=rng.randf_range(.88,1.06);scale=Vector3(w,rng.randf_range(.95,1.2),w)
		elif roll<.52:choice="young_palm";scale=Vector3.ONE*rng.randf_range(.9,1.35)
		elif roll<.74:pass # banana
		elif roll<.92:
			if GROVE_BROADLEAF:choice="rain_tree";scale=Vector3.ONE*rng.randf_range(.7,1.0)
		else:choice="tree_small_02";scale=Vector3.ONE*rng.randf_range(.9,1.3)
		if not flora.is_empty():
			var alt:=Flora.swap(flora,rng,p,{kind=choice,scale=scale},"grove",rail.distance,kind,p.y-float(rail.height))
			if alt.is_empty():continue
			choice=alt.kind;scale=alt.scale
			if rail.distance<GROVE_PALMS_FROM and choice in Flora.TALL:continue
		library.place(choice,p,rng.randf()*TAU,scale)
		taken[cell]=true
		occupancy.add_road(Vector2(p.x,p.z),Vector2(p.x,p.z),.8)

## Compound hedges along the railway boundary (hibiscus, crotons, screw pine):
## low shrubs in a 15-21 m strip in front of the gardens, broken where the
## land opens (canopy_openness, paddy, roads, yards).
const HEDGE_ATTEMPTS := 2600
func _boundary_hedges() -> void:
	for i in HEDGE_ATTEMPTS:
		var p:=Vector3(rng.randf_range(0,512),0,rng.randf_range(0,512))
		var kind:=_class_at(p.x,p.z)
		if kind not in [0,1,3]:continue
		var absolute:=Vector2(p.x+origin.x,p.z+origin.z)
		var rail: Dictionary=geo.nearest_rail(absolute.x,absolute.y)
		if rail.distance<15.0 or rail.distance>21.0:continue
		if not open.is_empty():
			if Open.cover_near(open,p.x,p.z)<.25:continue
		elif canopy_openness(absolute)>.3 or (kind==0 and open_flat(_relief_at(p.x,p.z))>.5):continue
		if StationSites.contains(geo.station_sites,absolute.x,absolute.y,8):continue
		if _near_mapped_rail(Vector2(p.x,p.z),7):continue
		if geo.vegetation_clearance!=null and not geo.vegetation_clearance.clear(absolute,2.5):continue
		if not occupancy.clear(Vector2(p.x,p.z),1.6):continue
		p.y=preload("res://game/geographic_planting_site.gd").height(self,Vector2(p.x,p.z),.4)
		if not is_finite(p.y):continue
		var screwpine:=i%4==0 and (Damp.OFF or Damp.hedge(self,p)) # (by water and in the low country)
		if not flora.is_empty():
			var pick:={kind="tf3_KL_LS_Pandanus_Clump",scale=Vector3.ONE*rng.randf_range(.9,1.4)} if screwpine else {kind="shrub",scale=Vector3(rng.randf_range(1.5,2.4),rng.randf_range(.9,1.5),rng.randf_range(1.5,2.4))}
			pick=Flora.swap(flora,rng,p,pick,"hedge",rail.distance,kind)
			if not pick.is_empty():library.place(pick.kind,p,rng.randf()*TAU,_bush(pick))
			continue
		if screwpine:library.place("tf3_KL_LS_Pandanus_Clump",p,rng.randf()*TAU,Vector3.ONE*rng.randf_range(.9,1.4))
		else:library.place("shrub",p,rng.randf()*TAU,_bush({kind="shrub",scale=Vector3(rng.randf_range(1.5,2.4),rng.randf_range(.9,1.5),rng.randf_range(1.5,2.4))}))

const Damp := preload("res://game/damp_plants.gd")

## The bush model is 1.8 m; pulled much wider its leaves are the size of a door (seen from a coach window, 27 Dec 2026).
static func _bush(pick: Dictionary) -> Vector3:
	return pick.scale.min(Vector3(1.55,1.5,1.55)) if pick.kind=="shrub" else pick.scale

## The tile's trees carry their kinds (game/open_trackside.gd): nothing is swapped or filled in for a region.
func _kinds_known() -> bool:return not open.is_empty() and open.kinds

func _planting() -> void:
	# Full-mesh trees keep their measured density (clumping tripled the count:
	# 52M vs 22M primitives at Neyyattinkara); the billboard canopy clumps.
	# Home-garden density: the first 1800 attempts keep the measured near-line
	# density; the rest plant only beyond 75 m, where trees are billboards
	# (switch at 95 m, was 175 m).
	if not open.is_empty():Open.plant(self,open)
	for i in (PLANTING_ATTEMPTS if open.is_empty() else 0):
		var p:=Vector3(rng.randf_range(0,512),0,rng.randf_range(0,512))
		var kind:=_class_at(p.x,p.z)
		if kind in [4,5,6,7,8]: continue
		if StationSites.contains(geo.station_sites,p.x+origin.x,p.z+origin.z,12):continue
		var rail: Dictionary=geo.nearest_rail(p.x+origin.x,p.z+origin.z)
		# Full-mesh trees only in the band beside the line; beyond IMPOSTOR_RAIL
		# the denser billboard canopy (_outer_canopy) takes over, so no tree
		# farther out pays for mesh LODs it would only show to a free camera.
		if rail.distance<14 or rail.distance>=IMPOSTOR_RAIL or _near_mapped_rail(Vector2(p.x,p.z),9):continue
		# Extra garden canopy only beyond 75 m. Extra full-mesh palms beside the
		# line measured +6.7 ms at TUVR.
		if i>=1800 and rail.distance<75:continue
		if geo.vegetation_clearance!=null and not geo.vegetation_clearance.clear(Vector2(p.x+origin.x,p.z+origin.z),5.5):continue
		# Cultivated land stays open; palms belong on the planted bunds.
		if kind==2 and (Kerala.parcel_edge(Vector2(p.x+origin.x,p.z+origin.z))>3.5 or i%3!=0):continue
		if not occupancy.clear(Vector2(p.x,p.z),3.5):continue
		p.y=preload("res://game/geographic_planting_site.gd").height(self,Vector2(p.x,p.z),.7)
		if not is_finite(p.y):continue
		# Light meshes (rain tree, scanned small tree) share the band with the
		# jackfruit: its LOD0 is 345k triangles, so it cannot be every broadleaf.
		var choice: String=["coconut_palm","coconut_palm","young_palm","tree_small_02","tree_small_02","mango_tree","rain_tree","rain_tree","rain_tree"][rng.randi_range(0,8)]
		if kind==3 and rng.randf()<.55: choice="rain_tree"
		# Coconut-rich lowlands give way to the more mixed, cultivated southern
		# approach. Existing DEM and mapped forests still control the terrain.
		if kind!=3 and rail.get("s",0.0)<165000 and p.y<12 and i%4==0:choice="coconut_palm"
		var banana_interval:=3 if rail.get("s",0.0)>230000 else 5
		if kind in [0,1,2] and rail.distance<350 and i%banana_interval==0 and Kerala.dry_clear(self,Vector2(p.x,p.z),3.3):choice="banana_clump"
		elif kind==2:choice="coconut_palm" if i%2==0 else "young_palm"
		if choice=="coconut_palm" and i%3==0:choice="tf3_KL_LS_Coconut_Leaning_B"
		# No tall crowns in the first 22 m: they fill the cab view (and cost).
		if rail.distance<NEAR_CROWNS and choice not in ["banana_clump","young_palm"]:choice="young_palm" if i%2==0 else "banana_clump"
		var scale:=Vector3.ONE*rng.randf_range(.72,1.28)
		# Kerala coconut palms are 18-25 m and stand above the roofs; the
		# model is 15 m. Lift the trunk (y) more than the crown spread (x/z).
		# Beside the line (LOD0, under 45 m) the lift is small: tall LOD0
		# crowns filling the cab view cost about 2.4 ms GPU (measured).
		if choice in ["coconut_palm","tf3_KL_LS_Coconut_Leaning_B"]:
			var w:=rng.randf_range(.9,1.08)
			scale=Vector3(w,rng.randf_range(1.0,1.15) if rail.distance<45.0 else rng.randf_range(1.2,1.55),w)
		elif choice=="mango_tree":scale*=1.1
		if not flora.is_empty():
			var alt:=Flora.swap(flora,rng,p,{kind=choice,scale=scale},"near",rail.distance,kind,p.y-float(rail.height))
			if alt.is_empty():continue
			choice=alt.kind;scale=alt.scale
			# As above: no tall crowns in the first 22 m.
			if rail.distance<NEAR_CROWNS and choice in Flora.TALL:continue
		library.place(choice,p,rng.randf()*TAU,scale)
	if open.is_empty():_corridor_groves()
	_boundary_hedges()
	Damp.banks(self);Damp.side_drains(self) # taro, screwpine and ferns along ditches and ponds and in wet ground by the line
	if open.is_empty():_outer_canopy(CORRIDOR_CANOPY_ATTEMPTS,UNDERSTOREY_RAIL)
	# (Woods, plantations and avenues stand in the data as single trees with their kinds.)
	if not flora.is_empty() and not _kinds_known():Flora.forest_fill(self,flora);Flora.avenues(self,flora)
	# Undergrowth: the extra attempts (past 2200) fill only the 12-65 m strip
	# beside the line, which otherwise reads as mown lawn from the cab.
	for i in UNDERGROWTH_ATTEMPTS:
		var p:=Vector3(rng.randf_range(0,512),0,rng.randf_range(0,512))
		var kind:=_class_at(p.x,p.z)
		if kind in [5,6,7,8,4]: continue
		if kind==2 and Kerala.parcel_edge(Vector2(p.x+origin.x,p.z+origin.z))>2:continue
		if StationSites.contains(geo.station_sites,p.x+origin.x,p.z+origin.z,2):continue
		var rail: Dictionary=geo.nearest_rail(p.x+origin.x,p.z+origin.z)
		if rail.distance<8 or rail.distance>130:continue
		if i>=2200 and (rail.distance<12 or rail.distance>65):continue
		if not open.is_empty() and Open.cover_near(open,p.x,p.z)*1.4+(.15 if rail.distance>14 else .3)<rng.randf():continue
		if geo.vegetation_clearance!=null and not geo.vegetation_clearance.clear(Vector2(p.x+origin.x,p.z+origin.z),2.5):continue
		if not occupancy.clear(Vector2(p.x,p.z),2.5) or _near_mapped_rail(Vector2(p.x,p.z),5):continue
		p.y=preload("res://game/geographic_planting_site.gd").height(self,Vector2(p.x,p.z),.35)
		if not is_finite(p.y):continue
		var choice: String=["shrub","tf3_KL_LS_Fern_Clump","tf3_KL_LS_Colocasia_Clump","reeds","tf3_KL_LS_Pandanus_Clump"][i%5]
		if choice in Damp.KINDS and not Damp.OFF:
			Damp.undergrowth(self,p,choice,rail) # (where none of them likes the ground, the ground growth alone)
			continue
		if not flora.is_empty():
			var pick:=Flora.swap(flora,rng,p,{kind=choice,scale=Vector3.ONE*rng.randf_range(.7,1.25)},"under",rail.distance,kind)
			if not pick.is_empty():library.place(pick.kind,p,rng.randf()*TAU,pick.scale)
			continue
		library.place(choice,p,rng.randf()*TAU,Vector3.ONE*rng.randf_range(.7,1.25))
	preload("res://game/coastal_vegetation.gd").groundcover(self)
	Kerala.crops(self)
	life=preload("res://game/geographic_life.gd").populate(self)
