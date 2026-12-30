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

## The camera walks through three hundred people: whoever is moved to another level alone ends exactly as when everybody is written anew.
func test_sorting_the_changed_ones_draws_what_sorting_everybody_does():
	const View := preload("res://game/platform_crowd_view.gd")
	var picture := func(v) -> Array:
		var out := []
		for i in v.people.size():
			for k in v._parts[i].size():
				for table: Array in [[v._index, v._levels[i]], [v._shadow, 3]]:
					var at: int = table[0][i * 4 + k]
					if at < 0: out.append([i, k, table[1], "none"]); continue
					var b = v._batches[v._parts[i][k] * 4 + 3] if table[0] == v._shadow else v._batch(i, k, table[1])
					if at >= b.count or b.who[at] != i * 4 + k: return ["person %d, piece %d, level %d: at place %d of %d stands %d" % [i, k, table[1], at, b.count, b.who[at]]]
					out.append([i, k, table[1], b.buf.slice(at * 16, at * 16 + 16)])
		return out
	var views := [View.new(), View.new()]
	for v in views:
		for i in 300: v.add(Transform3D(Basis(Vector3.UP, i), Vector3((i % 60) * 1.5, 0, i / 60 * 1.2)), i * 13 + 5, i % 5 == 0)
		v._ready(); v._build()
	var wrong := ""
	var changed := 0
	for step in 90:
		var eye := Vector3(-20.0 + step * 1.6, 1.6, 2.0 + 3.0 * sin(step * .3))
		var before: PackedInt32Array = views[0]._levels.duplicate()
		if step == 0: views[0]._sort_all(eye)
		else: views[0]._sort_changed(eye)
		views[1]._sort_all(eye)
		for i in 300: changed += int(before[i] != views[0]._levels[i])
		var a: Array = picture.call(views[0]); var b: Array = picture.call(views[1])
		if a != b: wrong = "step %d: %s" % [step, a if a.size() == 1 else "they differ"]; break
		for key in views[0]._batches:
			if views[0]._batches[key].count != views[1]._batches[key].count: wrong = "step %d: a batch of %d, not %d" % [step, views[0]._batches[key].count, views[1]._batches[key].count]
	for v in views: v.free()
	if wrong != "": return wrong
	return true if changed > 200 else "only %d changes of level: nothing was tried" % changed
