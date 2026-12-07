extends RefCounted
const Plan := preload("res://game/platform_crowd_plan.gd")
const Nav := preload("res://game/platform_navigation.gd")
const Pack := preload("res://sim/service_pack.gd")
static var _world=null

func world():
	if _world==null:
		_world=Pack.build(JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-coast-overtakes-v2.json"))).world
	return _world

func test_waiting_crowd_stands_on_the_platform_clear_of_the_column_line():
	var w=world()
	var people:=0
	for st in w.stations:
		var plan: Dictionary=Plan.plan(w.graph,st)
		for road in plan:
			# The drawn width (station_platform_bands): island halves reach their midline.
			var width: float=preload("res://game/station_platform_bands.gd").face(st,road).platform_width
			var mid: float=w.graph.edges[road].length*.5
			var span_half:=maxf(0,minf(320,mid-200))
			for item in plan[road]:
				people+=1
				if absf(item.across)>width*.5-.45:return "%s %s: person off the platform (%.2f)" % [st.code,road,item.across]
				if not item.get("seated",false) and absf(item.across)<.34:return "%s %s: person on the column line" % [st.code,road]
				if absf(item.s-mid)>span_half:return "%s %s: person beyond the platform" % [st.code,road]
	if people<600:return "Too few waiting passengers on the route: %d" % people
	return true

func test_walker_cannot_pass_through_the_people_it_sees():
	var w=world()
	var st: Dictionary=w.stations.filter(func(s):return s.code=="KYJ")[0]
	var plan: Dictionary=Plan.plan(w.graph,st)
	var road: String=plan.keys()[0]
	var nav:=Nav.new(w,road)
	if nav.edge!=road:return "No navigation for "+road
	for item in plan[road]:
		var p:=Vector2(item.s,2.02+nav.width*.5+item.across)
		if nav.allowed(p):return "Walker can stand inside a passenger at s=%.1f" % item.s
	return true
