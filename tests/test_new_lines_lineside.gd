extends RefCounted
## The five further lines' lineside (docs/new-lines-lineside.md): kilometres counted along
## each line from its own datum (game/line_kilometres.gd), and their level crossings in
## data/terrain/level_crossings.json (tools/maps/build_level_crossings.gd --new-lines).
const LineKm := preload("res://game/line_kilometres.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const PATH := "res://data/terrain/level_crossings.json"

## The one pair with more room than 2 m: the suburban pair beside the main line into Chennai. Its stations carry the main line's
## kilometres, as Indian Railways writes them, but its axis counts its own length from Tambaram, and the two run apart and together
## again. Measured: 13 m at Chromepet, at most 25 m (Chennai Park). Nobody reads the file's number in the game; the posts beside
## the track count the axis.
const BESIDE := {"beach_suburban": 30.0}
static var _world: RailWorld
func _built() -> RailWorld:
	Kerala.todays_railway(false)   # the new day's railway (the runner pins today's)
	if _world==null:_world=Kerala.build()
	return _world

func _axes() -> Array:
	return LineKm.axes(_built().scenery.get("lines",[]))

func _near(a: float, b: float, metres: float=1.0) -> bool:
	return absf(a-b)<=metres

func test_each_station_on_a_further_line_stands_at_its_own_kilometre():
	var axes:=_axes()
	var checked:=0
	for st: Dictionary in _built().stations:
		if st.get("km")==null or float(st.s)<780000.0:continue
		var km:=LineKm.route_metres(axes,float(st.s))/1000.0
		if not _near(km,float(st.km),float(BESIDE.get(str(st.get("line","")),2.0))*.001):return "%s at km %.3f, the line file says %.3f" % [st.code,km,float(st.km)]
		checked+=1
	if checked<20:return "Only %d stations checked" % checked
	return true

func test_the_coast_and_kottayam_lines_count_as_before():
	var axes:=_axes()
	for chain in [-150000.0,-2500.0,0.0,1234.5,250000.0]:
		if not _near(LineKm.route_metres(axes,chain),absf(chain),.001):return "Coast %.1f moved" % chain
		if LineKm.group(axes,chain)!=0:return "Coast %.1f not in group 0" % chain
	var line: Dictionary=_built().scenery.lines[0]
	for chain in [400000.0,401581.557,459089.7]:
		var before:=absf(chain-float(line.base)+float(line.get("km_offset",0.0)))
		if not _near(LineKm.route_metres(axes,chain),before,.001):return "Kottayam %.1f moved" % chain
		if LineKm.group(axes,chain)!=1000:return "Kottayam keeps group 1000"
	return true

func test_every_line_and_ghat_leg_is_its_own_group():
	var axes:=_axes()
	var groups:={}
	for a: Dictionary in axes:
		if groups.has(a.group):return "Group %d twice (%s, %s)" % [a.group,groups[a.group],a.id]
		groups[a.group]=a.id
	# Line B's legs (slots 7-9) are on their own axes and count on from line A's kilometre.
	var palakkad: Dictionary=_built().scenery.lines.filter(func(l):return str(l.id)=="palakkad")[0]
	if palakkad.splits.is_empty():return "No ghat legs"
	for split: Dictionary in palakkad.splits:
		var host:=LineKm.route_metres(axes,float(split.diverge))
		var leg:=LineKm.route_metres(axes,float(split.base))
		if not _near(host,leg,.01):return "Leg %d starts at %.1f m, line A is at %.1f m there" % [split.slot,leg,host]
		if LineKm.group(axes,float(split.base)+100.0)!=int(split.slot)*1000:return "Leg %d group" % split.slot
	return true

func test_every_crossing_has_track_under_its_gates():
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	for row: Dictionary in data.crossings:
		if (row.get("rails",[]) as Array).is_empty():return "%s has no track" % row.id
		# The phantom on Ernakulam's old Kottayam alignment (no track there since the chord).
		if Vector2(row.point[0],row.point[2]).distance_to(Vector2(-1150,-3423))<30.0:return "The phantom at Ernakulam is back"
	return true

func test_further_lines_have_their_crossings_after_the_old_ones():
	var data: Dictionary=JSON.parse_string(FileAccess.get_file_as_string(PATH))
	var rows: Array=data.crossings
	var old:=rows.filter(func(r):return float(r.km)<780.0)
	var new:=rows.filter(func(r):return float(r.km)>=780.0)
	if old.size()!=298:return "Old lines have %d crossings (298 expected)" % old.size()
	if rows.slice(0,old.size())!=old:return "A further line's crossing is among the old ones (lc#n would move)"
	var lines:={}
	for r: Dictionary in new:lines[str(r.get("line",""))]=lines.get(str(r.get("line","")),0)+1
	for id in ["palakkad","nilambur","guruvayur"]:
		if lines.get(id,0)<8:return "Only %d crossings on the %s line: %s" % [lines.get(id,0),id,lines]
	for r: Dictionary in new:
		if (r.get("gates",[]) as Array).size()!=2:return "%s has no fitted gates" % r.id
	return true

func test_route_km_text_names_the_line():
	var Launch:=load("res://game/launch.gd")
	var pgt: float=0.0
	Kerala.todays_railway(false)
	for st: Dictionary in _built().stations:
		if str(st.code)=="PGT":pgt=float(st.s)
	var text: String=Launch._route_km(pgt)
	if text!="Palakkad line km 44.3":return "PGT reads '%s'" % text
	text=Launch._route_km(-2500.0)
	if text!="2.5 km north of Ernakulam":return "North of Ernakulam reads '%s'" % text
	return true

func test_the_dispatchers_map_draws_every_edge_of_the_new_railway():
	var w:=_built()
	var map=preload("res://game/dispatch_plan_map.gd").new()
	map.world=w;map.size=Vector2(1000,600);map._index()
	map.span=100.0;map._sync()
	var missing:=w.graph.edges.keys().filter(func(id):return not map._medges.has(id))
	var lead:="ERS_DEPOT_LY_LEAD0"
	var worst:=0.0
	if map._medges.has(lead):
		for f in [0.0,.3,.5,.8,1.0]:
			var laid: Vector3=w.graph.position(lead,w.graph.edges[lead].length*f)
			worst=maxf(worst,map._edge_world(lead,f).distance_to(Vector2(laid.x,laid.z)))
	map.free()
	if not missing.is_empty():return "Not on the map: %s" % [missing]
	if worst>.05:return "%s drawn %.2f m from where it was laid" % [lead,worst]
	return true
