extends RefCounted
## Lineside polish (night pass, 4 Dec 2026): gradient posts, cess grass and cable markers.
const View := preload("res://game/lineside_furniture_view.gd")
const Clearance := preload("res://game/scenery_clearance.gd")
const Pack := preload("res://sim/service_pack.gd")
static var _world=null

func world():
	if _world==null:
		var built: Dictionary=Pack.build(JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-coast-overtakes-v2.json")))
		_world=built.world
	return _world

func test_gradient_figures_read_like_designed_grades():
	if View.grade_text(0.0)!="L" or View.grade_text(.0004)!="L":return "Level not L"
	if View.grade_text(1.0/200.0)!="1 IN 200":return View.grade_text(1.0/200.0)
	if View.grade_text(-1.0/83.0)!="1 IN 80":return View.grade_text(-1.0/83.0)
	return View.grade_text(1.0/640.0)=="1 IN 600"

func test_gradient_posts_are_sparse_and_clear_of_the_track():
	var w=world()
	var view:=View.new(w)
	var clearance:=Clearance.new(w.graph)
	var posts: Array=view.jobs.filter(func(j):return j.item=="gradient_post")
	if posts.size()<10:return "Only %d gradient posts" % posts.size()
	for job in posts:
		if not clearance.clear_point(job.point,3.0):return "Post inside the envelope: "+job.id
	return true

func test_cess_grass_keeps_to_the_outer_cess():
	var w=world()
	var view:=View.new(w)
	var clearance:=Clearance.new(w.graph)
	var strips: Array=view.jobs.filter(func(j):return j.item=="cess")
	if strips.is_empty():return "No cess jobs"
	var tufts:=0
	for i in range(0,strips.size(),37):
		var placed: Dictionary=view.cess_placements(strips[i])
		for piece in placed.pieces.values():
			for t: Transform3D in piece:
				# Never in the ballast: every tuft stands beyond the ballast toe of every track.
				if not clearance.clear_point(t.origin,2.5):return "Tuft in the ballast at %s (%s)" % [t.origin,strips[i].id]
				tufts+=1
		for t: Transform3D in placed.markers:
			if not clearance.clear_point(t.origin,3.5):return "Cable marker too close at %s" % t.origin
	return true if tufts>0 else "No tufts built"
