extends SceneTree
## Level-crossing gate sites for the lineside furniture (render only).
## For every crossing the map records (game/geographic_level_crossings.gd: a road and a
## railway way that meet at grade), it finds where that same road crosses the game's
## own tracks within RADIUS, and writes one gate site per crossing: the road's centre
## line over the railway, its direction and width, and how far the tracks span along it.
## The simulation never reads this file.
##   Godot --headless --path . --script res://tools/maps/build_level_crossings.gd [-- --fit-only | --new-lines]
## Each gate line is then fitted to every track really there (level_crossing_view.gd fit_row:
## barriers and booms clear of all tracks, none left outside the gates). --fit-only refits
## the existing file without re-reading the map, after the railway changes.
const Level := preload("res://game/geographic_level_crossings.gd")
const WIDTHS := preload("res://game/geographic_road_surface.gd").WIDTHS
const OUT := "res://data/terrain/level_crossings.json"
## The same crossings on the roads as they are drawn (tools/maps/road_course.py, docs/road-shifts.md): the file the game
## reads. Made from OUT by --course=<.local/road-course-report.json>, which says how each road was turned.
const DRAWN := "res://assets/models/scenery/level-crossings.json"
## The gates of the map that the game had not (added_gates.py); drawn after the others.
const ADDED := "res://tools/maps/added_gates.json"
const STEP := 4.0
const BIN := 64.0
const Boards := preload("res://game/level_crossing_boards.gd")
var clearance
var index   # Boards: the game's tracks, segment by segment

func _initialize() -> void:call_deferred("run")

## Map roads that pass over the railway within BRIDGE_NEAR of a crossing: the crossing is
## under a road overbridge, where the map's at-grade road is the old road the bridge
## replaced (or a service road beside it), not a level crossing.
const BRIDGE_NEAR := 50.0
var tiles := {}
## Parsed tiles are large: keep only the last few (crossings are visited in route order).
const TILE_CACHE := 24
var tile_order := []
func _tile(geo, key: Vector2i) -> Array:
	if not tiles.has(key):
		if tile_order.size()>=TILE_CACHE:tiles.erase(tile_order.pop_front())
		tiles[key]=geo.tile(key).get("features",[]);tile_order.append(key)
	return tiles[key]

func _under_bridge(geo, row: Dictionary) -> bool:
	var p:=Vector2(row.point[0],row.point[2])
	for x in range(floori((p.x-90)/Level.TILE),floori((p.x+90)/Level.TILE)+1):
		for z in range(floori((p.y-90)/Level.TILE),floori((p.y+90)/Level.TILE)+1):
			var offset:=Vector2(x,z)*Level.TILE
			for f: Dictionary in _tile(geo,Vector2i(x,z)):
				if f.kind!="road" or f.tags.get("highway","") in ["footway","path","steps","pedestrian","cycleway","proposed","construction"]:continue
				if f.tags.get("bridge","no")=="no" and float(f.tags.get("layer","0"))<=0:continue
				for line in Level._lines(f.geometry):
					for i in range(1,line.size()):
						var a:=Vector2(line[i-1][0],line[i-1][1])+offset;var b:=Vector2(line[i][0],line[i][1])+offset
						if Geometry2D.get_closest_point_to_segment(p,a,b).distance_to(p)>BRIDGE_NEAR+40.0:continue
						for h: Dictionary in index.hits(a,b):
							if h.point.distance_to(p)<=BRIDGE_NEAR:return true
	return false

## A road the game raises over the railway from its surveyed profiles (road-surfaces.json,
## game/geographic_road_profiles.gd: road overbridges and their approaches) within
## BRIDGE_NEAR of the crossing.
var profiles
func _profile_bridge(row: Dictionary) -> bool:
	if profiles==null:profiles=preload("res://game/geographic_road_profiles.gd").new()
	var p:=Vector2(row.point[0],row.point[2]);var rail_y: float=row.point[1]
	var seen:={}
	for x in range(floori((p.x-BRIDGE_NEAR)/profiles.CELL),floori((p.x+BRIDGE_NEAR)/profiles.CELL)+1):
		for z in range(floori((p.y-BRIDGE_NEAR)/profiles.CELL),floori((p.y+BRIDGE_NEAR)/profiles.CELL)+1):
			for item: Dictionary in profiles.cells.get(Vector2i(x,z),[]):
				if seen.has(item):continue
				seen[item]=true
				if not item.bridge and minf(float(item.ya),float(item.yb))<rail_y+3.0:continue
				for h: Dictionary in index.hits(item.a,item.b):
					if h.point.distance_to(p)<=BRIDGE_NEAR:return true
	return false

## The railway in a cutting deep enough that the game carries this road over it on a
## bridge (geographic_road_surface.gd cut_decks): no crossing at rail level there.
func _in_deep_cut(geo, row: Dictionary) -> bool:
	var Surface:=preload("res://game/geographic_road_surface.gd")
	var x: float=row.point[0];var z: float=row.point[2]
	var rail: Dictionary=geo.nearest_rail(x,z)
	if rail.is_empty() or rail.distance>6.0 or rail.get("bridge",false) or rail.get("depot",false) or rail.get("yard",false):return false
	if not preload("res://game/geographic_tunnels.gd").at(rail.s,40.0).is_empty():return false
	return geo.height_at(x,z)-(float(rail.height)-.15)>=Surface.CUT_BRIDGE_DEPTH

## The road's centre line each side of the crossing as the map draws it (roads bend, and
## the approach furniture follows them): [-Z side, +Z side], each [[x, z], ...] in the
## crossing's frame every APPROACH_STEP metres outwards to APPROACH_REACH, ending where
## the mapped road does. Across the railway itself (the map's road may stop at a track,
## its far piece start beyond) the line runs straight on for up to APPROACH_BRIDGE metres.
const APPROACH_REACH := 40.0
const APPROACH_STEP := 2.0
const APPROACH_BRIDGE := 14.0
func _approaches(geo, row: Dictionary) -> Array:return _walk(geo,row,APPROACH_REACH)

## Along the road from the crossing's middle, both ways, for `reach` metres; `way`: on this mapped road only.
func _walk(geo, row: Dictionary, reach: float, way: String="") -> Array:
	var p:=Vector2(row.point[0],row.point[2]);var road:=Vector2(row.road[0],row.road[1]).normalized()
	var segments:=[]
	for x in range(floori((p.x-(reach+30))/Level.TILE),floori((p.x+(reach+30))/Level.TILE)+1):
		for z in range(floori((p.y-(reach+30))/Level.TILE),floori((p.y+(reach+30))/Level.TILE)+1):
			var offset:=Vector2(x,z)*Level.TILE
			for f: Dictionary in _tile(geo,Vector2i(x,z)):
				if f.kind!="road" or not Level.road_at_grade(f.tags) or f.tags.get("highway","") in ["footway","path","pedestrian","cycleway"]:continue
				if way!="" and str(f.id)!=way:continue
				for line in Level._lines(f.geometry):
					for i in range(1,line.size()):
						var a:=Vector2(line[i-1][0],line[i-1][1])+offset;var b:=Vector2(line[i][0],line[i][1])+offset
						if Geometry2D.get_closest_point_to_segment(p,a,b).distance_to(p)<=reach+25.0:segments.append([a,b])
	var inverse:=Basis.looking_at(Vector3(road.x,0,road.y),Vector3.UP).inverse()
	var out:=[]
	for side in [-1.0,1.0]:
		# Local +Z is the world's -road.
		var pos: Vector2=p;var dir: Vector2=-side*road;var points:=[];var travelled:=0.0;var mapped:=0
		# Bounded: a step that gets nowhere (a dead end, where the nearest road point is the
		# one already reached) ends the line, and so does the step count.
		for step_index in ceili(reach/APPROACH_STEP)+4:
			if travelled>=reach:break
			var guess: Vector2=pos+dir*APPROACH_STEP
			var best:=3.0;var hit:=Vector2.INF;var heading: Vector2=dir
			for s: Array in segments:
				var along: Vector2=(s[1]-s[0]).normalized()
				if along.dot(dir)<0:along=-along
				if along.dot(dir)<.6:continue
				var q:=Geometry2D.get_closest_point_to_segment(guess,s[0],s[1])
				if q.distance_to(guess)<best:best=q.distance_to(guess);hit=q;heading=along
			var on_road:=hit!=Vector2.INF and pos.distance_to(hit)>=APPROACH_STEP*.5
			if not on_road:
				if travelled>=APPROACH_BRIDGE:break
				hit=guess
			travelled+=pos.distance_to(hit);pos=hit;dir=(dir*.35+heading*.65).normalized()
			var local:=inverse*Vector3(pos.x-p.x,0,pos.y-p.y)
			# With the ground's height there, in the crossing's frame (its origin .2 m under
			# the rail level), for the ramps and furniture (level_crossing_view.gd road_ground).
			points.append([snappedf(local.x,.01),snappedf(local.z,.01),snappedf(float(geo.ground_at(pos.x,pos.y))-(float(row.point[1])-.2),.01)])
			if on_road:mapped=points.size()
		# Points run straight on past the end of the mapped road are not a road.
		points.resize(mapped)
		out.append(points)
	return out

## W/L boards for every crossing (game/level_crossing_boards.gd), never in a station.
func _boards(rows: Array, sites_at) -> void:
	var stations:=preload("res://game/coastal_station_sites.gd")
	var allowed:=func(q: Vector3)->bool:return clearance.clear_point(q,3.0) and not stations.contains(sites_at,q.x,q.z,8.0)
	for row: Dictionary in rows:
		var reach:=8.0
		for g in row.get("gates",[]):reach=maxf(reach,absf(float(g[0])))
		row.boards=index.boards(Vector2(row.point[0],row.point[2]),Vector2(row.road[0],row.road[1]),reach,allowed)

func run() -> void:
	var began:=Time.get_ticks_msec()
	var world:=preload("res://sim/layouts/kerala_coast.gd").build()
	var geo:=preload("res://game/geographic_data.gd").new(world.scenery.route)
	var sites_at:=preload("res://game/coastal_station_sites.gd").build(world)
	clearance=preload("res://game/scenery_clearance.gd").new(world.graph)
	index=Boards.new(world.graph)
	if "--fit-only" in OS.get_cmdline_user_args():
		# Without re-reading the map's crossings: refit the gates, deck and tracks, drop
		# those under a road overbridge, and place the W/L boards again.
		var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OUT))
		# --first=N: only the first N rows, and nothing written (a trial of the tool).
		var first:=-1
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--first="):first=int(arg.trim_prefix("--first="))
		if first>=0:data.crossings=data.crossings.slice(0,first)
		var course:="";var turned:=0
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--course="):course=arg.trim_prefix("--course=")
		if course!="":
			var turns: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(course)).crossings
			# No gate stands on a railway bridge (tools/maps/gates_at_bridges.py).
			var works: Dictionary=preload("res://game/crossing_banks.gd").works();var moved:={};var gone:={}
			for row: Dictionary in works.get("moved",[]):moved[row.id]=row
			for row: Dictionary in works.get("under",[])+works.get("dropped",[]):gone[row.id]=true
			for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(ADDED)).added if FileAccess.file_exists(ADDED) else []:
				data.crossings.append(row)
			for i in data.crossings.size():
				var row: Dictionary=data.crossings[i]
				row.number=i+1
				if moved.has(row.id):
					row.point=moved[row.id].point.duplicate();row.track=moved[row.id].track.duplicate()
				if not turns.has(row.id):continue
				turned+=1
				var before:=absf(Vector2(row.road[0],row.road[1]).cross(Vector2(row.track[0],row.track[1])))
				row.road=turns[row.id][0]
				# The outer tracks lie nearer each other along a squarer road.
				row.span=snappedf(float(row.span)*before/absf(Vector2(row.road[0],row.road[1]).cross(Vector2(row.track[0],row.track[1]))),.01)
			data.crossings=data.crossings.filter(func(row: Dictionary) -> bool:return not gone.has(row.id))
		geo.install_railway(world)
		for row: Dictionary in data.crossings:
			if not row.has("km"):_new_row(geo,row)
		geo.station_sites=preload("res://game/coastal_station_sites.gd").build(world,geo)
		var rows:=_finish(world,geo,sites_at,data.crossings)
		for row: Dictionary in rows:row.tracks=int(row.tracks)
		data.crossings=rows
		if course!="":
			var text:=FileAccess.open(DRAWN,FileAccess.WRITE)
			text.store_string(JSON.stringify(data));text.close()
			print("LEVEL_CROSSINGS drawn: %d, %d of them turned, in %.1f s" % [rows.size(),turned,(Time.get_ticks_msec()-began)*.001])
			quit();return
		print("LEVEL_CROSSINGS peak static memory %.0f MB" % (OS.get_static_memory_peak_usage()/1048576.0))
		if first>=0:
			print("LEVEL_CROSSINGS trial of %d rows, approaches %s; nothing written" % [rows.size(),rows.map(func(r):return [r.approaches[0].size(),r.approaches[1].size()])])
			quit();return
		var out:=FileAccess.open(OUT,FileAccess.WRITE)
		out.store_string(JSON.stringify(data,"	"));out.close()
		print("LEVEL_CROSSINGS refitted %d in %.1f s" % [rows.size(),(Time.get_ticks_msec()-began)*.001])
		quit();return
	geo.install_railway(world)
	if "--new-lines" in OS.get_cmdline_user_args():
		_new_lines(world,geo,sites_at,began);quit();return
	var rows:=_scan(world,geo,sites_at,geo.tile_keys.keys(),false)
	rows=_finish(world,geo,sites_at,rows)
	var file:=FileAccess.open(OUT,FileAccess.WRITE)
	file.store_string(JSON.stringify({source=SOURCE,crossings=rows},"\t"))
	file.close()
	print("LEVEL_CROSSINGS written=%d in %.1f s" % [rows.size(),(Time.get_ticks_msec()-began)*.001])
	quit()

const SOURCE := "Mapped road/railway crossings at grade (OSM tiles, ODbL) matched to the game's tracks by tools/maps/build_level_crossings.gd. Render only."

## Track edges on the further lines (slot 2 and above: the Palakkad line and its ghat legs,
## Nilambur, Guruvayur, both chords): their chainage is 400 000 m x slot and up. The coast
## (with Kozhikode) is below 380 000 m, the Kottayam line (slot 1) 400 000 .. 520 000 m.
const NEW_LINE_S := 780000.0
static func new_line_edge(edge: Dictionary) -> bool:
	return float(edge.get("chainage_start",0.0))>=NEW_LINE_S or float(edge.get("chainage_end",0.0))>=NEW_LINE_S

## --new-lines: the crossings of the further lines, added to the file without touching the
## old lines' rows (same order, same positions, same lc#n numbers before them). An old row
## whose road no longer meets any track (a line re-laid since it was made: Ernakulam's
## old Kottayam alignment) is dropped; one whose tracks changed (a new line laid through
## its gates) is refitted and reported.
func _new_lines(world: RailWorld, geo, sites_at, began: int) -> void:
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OUT))
	var tracks:=preload("res://game/scenery_clearance.gd").new(preload("res://sim/layouts/kerala_coast.gd").build(true).graph)
	var View:=preload("res://game/level_crossing_view.gd")
	var old:=[];var changed:=[]
	for row: Dictionary in data.crossings:
		if float(row.km)*1000.0>=NEW_LINE_S:continue   # a previous --new-lines run: made again below
		var reach:=8.0
		for g in row.get("gates",[]):reach=maxf(reach,absf(float(g[0])))
		var job:={point=Vector3(row.point[0],row.point[1],row.point[2]),forward=Vector3(row.road[0],0,row.road[1])}
		var now:=View.track_crossings(job,tracks,reach)
		if now.is_empty():
			print("LEVEL_CROSSINGS no track at old row %s (km %s): dropped" % [row.id,row.km]);continue
		var same:=now.size()==(row.get("rails",[]) as Array).size()
		if same:
			for r in now:
				if not (row.rails as Array).any(func(q):return absf(float(q[0])-float(r[0]))<.5):same=false;break
		if not same:
			print("LEVEL_CROSSINGS tracks changed at old row %s (km %s): %d -> %d, refitted" % [row.id,row.km,(row.get("rails",[]) as Array).size(),now.size()])
			changed.append(row)
		old.append(row)
	if not changed.is_empty():
		_fit(world,changed);_boards(changed,sites_at)
		for row: Dictionary in changed:row.tracks=int(row.tracks)
	var keys:=[]
	for key: Vector2i in geo.tile_keys:keys.append(key)
	var fresh:=_scan(world,geo,sites_at,keys,true)
	# Not one the old rows already have (a road over an old line and a new one beside it).
	fresh=fresh.filter(func(r):
		var p:=Vector2(r.point[0],r.point[2])
		return not old.any(func(o):return Vector2(o.point[0],o.point[2]).distance_to(p)<20.0))
	fresh=_finish(world,geo,sites_at,fresh)
	for row: Dictionary in fresh:row.line=_line_of(world,row)
	data.crossings=old+fresh
	data.source=SOURCE
	var file:=FileAccess.open(OUT,FileAccess.WRITE)
	file.store_string(JSON.stringify(data,"\t"));file.close()
	print("LEVEL_CROSSINGS old lines %d (of %d), refitted %d; further lines %d; in %.1f s" % [old.size(),(JSON.parse_string(FileAccess.get_file_as_string(OUT)).crossings as Array).size(),changed.size(),fresh.size(),(Time.get_ticks_msec()-began)*.001])

## Which further line (scenery.lines id) a crossing's chainage is on.
static func _line_of(world: RailWorld, row: Dictionary) -> String:
	var s: float=float(row.km)*1000.0
	var slot:=0 if s<380000.0 else floori((s+20000.0)/400000.0)
	for line in world.scenery.get("lines",[]):
		if slot==roundi(float(line.get("base",0.0))/400000.0):return str(line.id)
	return "slot%d" % slot

## --why=x,z: explain what becomes of the mapped crossings within 150 m of that point.
func _why(p: Vector2) -> bool:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--why="):
			for place in arg.trim_prefix("--why=").split(";"):
				var xz:=place.split(",")
				if xz.size()==2 and p.distance_to(Vector2(float(xz[0]),float(xz[1])))<150.0:return true
	return false

## A row of added_gates.py with what only the built railway knows: where along the line, and the gatekeeper's lodge.
func _new_row(geo, row: Dictionary) -> void:
	var at:=Vector2(row.point[0],row.point[2])
	row.km=snappedf(float(geo.nearest_rail(at.x,at.y).get("s",0.0))*.001,.01)
	row.lodge=_lodge(at,Vector2(row.road[0],row.road[1]),float(row.width),float(row.span))
	for key in ["node","was","shift"]:row.erase(key)

## By whichever corner is clear of every track (local frame: -Z runs along the road, +X across it).
func _lodge(point: Vector2, direction: Vector2, width: float, span: float) -> Array:
	var across:=Vector2(-direction.y,direction.x)
	for corner in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
		var local:=Vector2(corner.x*(width*.5+3.3),corner.y*(span*.5+6.6))
		if index.clear(point-direction*local.y+across*local.x,6.0):return [snappedf(local.x,.01),snappedf(local.y,.01)]
	return []

## The gate sites in `keys` tiles: rows (without gates, boards or approaches) sorted by
## chainage. `new_only`: only crossings over a further line's track (new_line_edge).
func _scan(world: RailWorld, geo, sites_at, keys: Array, new_only: bool) -> Array:
	var sites:=[]
	var mapped:=0;var unmatched:=0
	for key: Vector2i in keys:
		var features: Array=geo.tile(key).get("features",[])
		if not features.any(func(f):return f.kind=="rail"):continue
		var offset:=Vector2(key)*Level.TILE
		var roads:={}
		for f in features:
			if f.kind=="road":roads[f.id]=f
		for crossing: Dictionary in Level.scan(features,offset):
			mapped+=1
			var why:=_why(crossing.point)
			var road: Dictionary=roads.get(crossing.way,{})
			if road.is_empty():
				if why:print("WHY %s %s: no road feature" % [crossing.point,crossing.way])
				continue
			# The same road where it meets the game's tracks near the mapped point.
			var hits:=[];var direction:=Vector2.ZERO
			for line in Level._lines(road.geometry):
				for i in range(1,line.size()):
					var a:=Vector2(line[i-1][0],line[i-1][1])+offset;var b:=Vector2(line[i][0],line[i][1])+offset
					if Geometry2D.get_closest_point_to_segment(crossing.point,a,b).distance_to(crossing.point)>Level.RADIUS:continue
					var found: Array=index.hits(a,b)
					if not found.is_empty() and direction==Vector2.ZERO:direction=(b-a).normalized()
					hits.append_array(found)
			if hits.is_empty() or direction==Vector2.ZERO:
				if why:print("WHY %s %s: the road meets none of the game's tracks within %d m" % [crossing.point,crossing.way,Level.RADIUS])
				unmatched+=1;continue
			if why:print("WHY %s %s: hits %s" % [crossing.point,crossing.way,hits.map(func(h):return "%s@%.0f %s" % [h.edge,h.s,h.point])])
			if new_only and not hits.any(func(h):return new_line_edge(world.graph.edges[h.edge])):continue
			# Crossings that meet the track at a shallow angle are road-beside-rail, not a crossing.
			if absf(direction.dot(hits[0].track))>.94:
				if why:print("WHY %s: shallow angle, road beside the rail" % crossing.point)
				continue
			var centre:=Vector2.ZERO;var y:=0.0
			for h in hits:centre+=h.point;y+=h.y
			centre/=hits.size();y/=hits.size()
			var near:=-INF;var far:=INF
			for h in hits:
				var along: float=(h.point-centre).dot(direction)
				near=maxf(near,along);far=minf(far,along)
			# Centre the gates between the outermost tracks, not on the mean of them.
			centre+=direction*(near+far)*.5;var half_span:=(near-far)*.5;near=half_span;far=-half_span
			# A road over a platform road beside its platform meets the platform and its fence.
			var on_platform:=false
			for h in hits:
				for st in world.stations:
					if h.edge in st.platform_tracks:
						var span:=preload("res://sim/berth_clearance.gd").platform_span(world,h.edge)
						# 25 m beyond the platform's ends: its ramp and fence. On the further lines
						# 10 m: their mapped crossings stand just off the platform ends (Walayar).
						var margin:=10.0 if new_only else 25.0
						if h.s>span.x-margin and h.s<span.y+margin:on_platform=true
			if on_platform:
				if why:print("WHY %s: over a platform road beside its platform %s" % [crossing.point,hits.map(func(h):return [h.edge,snappedf(h.s,1),preload("res://sim/berth_clearance.gd").platform_span(world,h.edge)])])
				continue
			sites.append({point=centre,y=y,direction=direction,track=hits[0].track,span=near-far,tracks=hits.size(),
				width=float(WIDTHS.get(str(road.tags.get("highway","")),4.5)),highway=str(road.tags.get("highway","")),way=str(crossing.way),hits=hits})
	# One site per crossing: the map often has it in two tiles, or the road twice.
	var kept:=[]
	# Of two finds of one crossing, the one that meets more tracks (the map's road pieces may
	# each reach only some of a station's roads: Walayar's west end).
	for s: Dictionary in sites:
		var duplicate:=false
		for i in kept.size():
			if kept[i].point.distance_to(s.point)<20.0:
				duplicate=true
				if new_only and int(s.tracks)>int(kept[i].tracks):kept[i]=s
				break
		if not duplicate:kept.append(s)
	var rows:=[];var in_station:=0
	for s: Dictionary in kept:
		if s.highway in ["footway","path","steps"]:continue
		# Inside a station the game builds platforms and fences across the old road.
		if preload("res://game/coastal_station_sites.gd").contains(sites_at,s.point.x,s.point.y,12.0):
			if _why(s.point):print("WHY %s: inside a station site" % s.point)
			in_station+=1;continue
		var rail: Dictionary=geo.nearest_rail(s.point.x,s.point.y)
		var lodge:=_lodge(s.point,s.direction,s.width,s.span)
		rows.append({boards=[],lodge=lodge,id="lc:%d:%d" % [roundi(s.point.x),roundi(s.point.y)],point=[snappedf(s.point.x,.01),snappedf(s.y,.01),snappedf(s.point.y,.01)],
			road=[snappedf(s.direction.x,.0001),snappedf(s.direction.y,.0001)],track=[snappedf(s.track.x,.0001),snappedf(s.track.y,.0001)],
			span=snappedf(s.span,.01),tracks=s.tracks,width=s.width,highway=s.highway,way=s.way,km=snappedf(float(rail.get("s",0.0))*.001,.01)})
	rows.sort_custom(func(a,b):return a.km<b.km)
	print("LEVEL_CROSSINGS mapped=%d unmatched=%d sites=%d in_station=%d rows=%d" % [mapped,unmatched,sites.size(),in_station,rows.size()])
	return rows

## Drops the crossings under road overbridges, fits the rest and places their boards.
func _finish(world: RailWorld, geo, sites_at, rows: Array) -> Array:
	var kept:=[]
	for row: Dictionary in rows:
		if _under_bridge(geo,row):print("LEVEL_CROSSINGS under a road bridge, dropped: %s (%s)" % [row.id,row.get("way","")]);continue
		if _profile_bridge(row):print("LEVEL_CROSSINGS under a surveyed road overbridge, dropped: %s (%s)" % [row.id,row.get("way","")]);continue
		if _in_deep_cut(geo,row):print("LEVEL_CROSSINGS road bridged over a deep cutting, dropped: %s (%s)" % [row.id,row.get("way","")]);continue
		kept.append(row)
	_fit(world,kept)
	# A gate whose own track has been laid elsewhere (a station laid again from its map) goes
	# to the nearest track its road really crosses.
	var moved:=kept.filter(func(row):return (row.get("rails",[]) as Array).is_empty() and _recentre(world,row))
	if not moved.is_empty():_fit(world,moved)
	# The two tracks run apart here (a split) and none is under the gates' own middle.
	for row: Dictionary in kept:
		if (row.get("rails",[]) as Array).is_empty():print("LEVEL_CROSSINGS no track under it, dropped: %s (%s)" % [row.id,row.get("way","")])
	kept=kept.filter(func(row):return not (row.get("rails",[]) as Array).is_empty())
	_to_rail_height(kept)
	_boards(kept,sites_at)
	_banks(geo,kept)
	for row: Dictionary in kept:row.approaches=_approaches(geo,row)
	var boards:=0;var both:=0
	for row: Dictionary in kept:
		boards+=row.boards.size()
		if row.boards.size()>=2:both+=1
	print("LEVEL_CROSSINGS kept %d of %d; W/L boards %d, both approaches at %d" % [kept.size(),rows.size(),boards,both])
	return kept

const RECENTRE := 40.0 # m along the road
## A line raised or lowered since the row was made (Podanur's flyover) takes its crossings with it.
const HEIGHT_OFF := .15
func _to_rail_height(rows: Array) -> void:
	for row: Dictionary in rows:
		var y: float=rail_height(index,row)
		if is_nan(y) or absf(y-float(row.point[1]))<=HEIGHT_OFF:continue
		print("LEVEL_CROSSINGS %+.2f m to the height of its rails: %s (%s)" % [y-float(row.point[1]),row.id,row.get("way","")])
		row.point[1]=snappedf(y,.01)

## Roads' own banks (game/crossing_banks.gd) up to the crossings whose line was raised by BANK_FROM or more
## over the railway of the file without loops. The road falls evenly from the formation's edge to where it ends or turns
## off, or sooner where BANK_EASY brings it down to the land; steeper than that only as the land demands.
const BANK_FROM := 1.0
const BANK_EASY := 1.0/15.0
const BANK_REACH := 100.0
const BANK_END := .6    # m above the land where the road ends or turns: the side roads climb that much
const BED_ROOM := 2.0      # m of air under a railway bridge that a road's bank must leave
const TOO_STEEP := .12     # an approach steeper than this over 8 m gets a bank or a cutting
const CUT_EASY := 1.0/11.0
## How steep the land is along the road, over 8 m, anywhere in its first 60 m.
static func _steepest(path: Array) -> float:
	var worst:=0.0
	for i in mini(path.size(),30):
		for j in range(i+1,path.size()):
			var run:=Vector2(path[i][0]-path[j][0],path[i][1]-path[j][1]).length()
			if run>=7.5:
				worst=maxf(worst,absf(float(path[j][2])-float(path[i][2]))/run);break
	return worst
static func _rises(path: Array) -> bool:
	return float(path[mini(14,path.size()-1)][2])>float(path[0][2])+.5
## The road's cutting: up from the formation's edge at CUT_EASY until it meets the land. [[x, z, height]].
static func _cut(path: Array) -> Array:
	var first:=0
	# (The edge of the formation: the last place before the land goes up.)
	while first+1<path.size() and absf(float(path[first+1][2])-float(path[0][2]))<.25:first+=1
	var top: float=path[first][2];var run:=0.0;var line:=[[snappedf(path[first][0],.01),snappedf(path[first][1],.01),snappedf(top,.01)]]
	var runs:=[0.0]
	for i in range(first+1,path.size()):
		run+=Vector2(path[i][0]-path[i-1][0],path[i][1]-path[i-1][1]).length();runs.append(run)
	var last:=path.size()-1;var climb:=(float(path[last][2])-top)/maxf(1.0,run)
	for i in range(first+3,path.size()):
		var g:=(float(path[i][2])-top)/float(runs[i-first])
		if runs[i-first]>12.0 and g<=CUT_EASY:last=i;climb=g;break
	for i in range(first+1,last+1):
		line.append([snappedf(path[i][0],.01),snappedf(path[i][1],.01),snappedf(top+runs[i-first]*climb,.01)])
	return line
## Whether this road bank would raise the ground under a railway bridge to less than BED_ROOM below its rails.
static func _fills_a_bridge(beds: Array, line: Array, width: float) -> bool:
	const Banks:=preload("res://game/crossing_banks.gd")
	var bank: Array=Banks.index([{width=width,banks=[line]}]).values()[0]
	for bridge: Dictionary in beds:
		if not bridge.has("bed"):continue
		var rail: Array=bridge.bed.line
		if Vector2(rail[0][0]-line[0][0],rail[0][2]-line[0][1]).length()>600.0:continue
		for p: Array in rail:
			if Banks.raise(bank,p[0],p[2],-INF)>float(p[1])-BED_ROOM:return true
	return false
func _banks(geo, rows: Array) -> void:
	var Banks:=preload("res://game/crossing_banks.gd")
	Banks.use([])
	var beds: Array=JSON.parse_string(FileAccess.get_file_as_string("res://assets/open_trackside/works/rail_bridges.json")).bridges
	var before:={}
	for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/terrain/level_crossings_without_loops.json")).crossings:before[row.id]=float(row.point[1])
	for row: Dictionary in rows:
		row.erase("banks");row.erase("cuts")
		var raised:=float(row.point[1])-float(before.get(row.id,row.point[1]))>=BANK_FROM
		var basis:=Basis.looking_at(Vector3(row.road[0],0,row.road[1]),Vector3.UP)
		var banks:=[];var cuts:=[]
		for local: Array in _walk(geo,row,BANK_REACH,str(row.way)):
			var path:=[]   # [x, z, ground]
			for p: Array in local:
				var q: Vector3=basis*Vector3(p[0],0,p[1])
				path.append([float(row.point[0])+q.x,float(row.point[2])+q.z,float(p[2])+float(row.point[1])-.2])
			if not raised and _steepest(path)<=TOO_STEEP:continue
			if not raised and _rises(path):
				var cut:=_cut(path)
				if cut.size()>2:
					cuts.append(cut)
					print("LEVEL_CROSSINGS road in a cutting for %.0f m: %s (%s)" % [Vector2(cut[0][0]-cut[-1][0],cut[0][1]-cut[-1][1]).length(),row.id,row.way])
				continue
			var first:=0
			while first+1<path.size() and float(path[first+1][2])>float(row.point[1])-.25:first+=1
			if path.size()-first<3:continue
			var top: float=path[first][2];var run:=0.0;var runs:=[0.0]
			for i in range(first+1,path.size()):
				run+=Vector2(path[i][0]-path[i-1][0],path[i][1]-path[i-1][1]).length();runs.append(run)
			var last:=path.size()-1;var fall: float=(top-float(path[last][2])-BANK_END)/run
			if fall<=0.0:continue
			for i in range(first+2,path.size()):
				if top-runs[i-first]*BANK_EASY<=float(path[i][2]):last=i;fall=(top-float(path[i][2]))/runs[i-first];break
			var line:=[]
			for i in range(first,last+1):line.append([snappedf(path[i][0],.01),snappedf(path[i][1],.01),snappedf(top-runs[i-first]*fall,.01)])
			if not raised and _fills_a_bridge(beds,line,float(row.width)):
				print("LEVEL_CROSSINGS no road bank, it would fill a railway bridge: %s (%s)" % [row.id,row.way])
				continue
			banks.append(line)
			print("LEVEL_CROSSINGS road bank of %.0f m, 1 in %.1f: %s (%s)" % [runs[last-first],1.0/maxf(.0001,fall),row.id,row.way])
		if not banks.is_empty():row.banks=banks
		if not cuts.is_empty():row.cuts=cuts
	Banks.use(rows)

## The mean height of the tracks between a crossing's gates (NAN: none there).
static func rail_height(tracks, row: Dictionary) -> float:
	var p:=Vector2(row.point[0],row.point[2]);var d:=Vector2(row.road[0],row.road[1])*(float(row.span)*.5+2.5)
	var hits: Array=tracks.hits(p-d,p+d)
	if hits.is_empty():return NAN
	return hits.reduce(func(sum,h):return sum+h.y,0.0)/hits.size()

func _recentre(world: RailWorld, row: Dictionary) -> bool:
	var p:=Vector2(row.point[0],row.point[2]);var road:=Vector2(row.road[0],row.road[1])
	var best:=INF;var height:=0.0;var track:=Vector2.ZERO
	for id: String in world.graph.edges:
		var e: Dictionary=world.graph.edges[id]
		var pts: PackedVector3Array=e.get("local_points",e.points);var o: Array=e.get("metric_origin",[0,0,0])
		if minf(Vector2(pts[0].x+o[0],pts[0].z+o[2]).distance_to(p),Vector2(pts[-1].x+o[0],pts[-1].z+o[2]).distance_to(p))>e.length+RECENTRE:continue
		for i in pts.size()-1:
			var a:=Vector2(pts[i].x+o[0],pts[i].z+o[2]);var b:=Vector2(pts[i+1].x+o[0],pts[i+1].z+o[2])
			var hit=Geometry2D.segment_intersects_segment(a,b,p-road*RECENTRE,p+road*RECENTRE)
			if hit==null:continue
			var along:=(Vector2(hit)-p).dot(road)
			if absf(along)<absf(best):best=along;height=pts[i].y+o[1];track=(b-a).normalized()
	if is_inf(best):return false
	p+=road*best
	print("LEVEL_CROSSINGS moved %.1f m along its road to the track there: %s (%s)" % [best,row.id,row.get("way","")])
	row.point=[snappedf(p.x,.01),snappedf(height,.01),snappedf(p.y,.01)];row.track=[snappedf(track.x,.0001),snappedf(track.y,.0001)]
	return true

func _fit(_world: RailWorld, rows: Array) -> void:
	# Against the railway as the game runs it, with the portal tracks beyond the ends.
	var tracks:=preload("res://game/scenery_clearance.gd").new(preload("res://sim/layouts/kerala_coast.gd").build(true).graph)
	for row: Dictionary in rows:preload("res://game/level_crossing_view.gd").fit_row(row,tracks)
