extends RefCounted
const View := preload("res://game/lineside_furniture_view.gd")
const Clearance := preload("res://game/scenery_clearance.gd")
const Pack := preload("res://sim/service_pack.gd")
static var _world=null

func world():
	if _world==null:
		var built: Dictionary=Pack.build(JSON.parse_string(FileAccess.get_file_as_string("res://art/timetables/kerala-coast-overtakes-v2.json")))
		_world=built.world
	return _world

func test_one_kilometre_post_per_kilometre_clear_of_the_track():
	var w=world()
	var view:=View.new(w)
	var clearance:=Clearance.new(w.graph)
	var kms:={}
	for job in view.jobs.filter(func(j):return j.item=="km_post"):
		# Each line counts its own kilometres from Ernakulam; the job id is unique.
		if kms.has(job.id):return "Two posts for %s" % job.id
		kms[job.id]=true
		if not clearance.clear_point(job.point,3.0):return "km %d post inside the track envelope" % job.km
	if kms.size()<150:return "Too few kilometre posts: %d" % kms.size()
	return true

func test_location_boxes_stand_beside_signals_outside_the_envelope():
	var w=world()
	var view:=View.new(w)
	var clearance:=Clearance.new(w.graph)
	var boxes: Array=view.jobs.filter(func(j):return j.item=="location_box")
	if boxes.size()<w.signals.size()*.6:return "Only %d boxes for %d signals" % [boxes.size(),w.signals.size()]
	for job in boxes:
		if not clearance.clear_point(job.point,3.0):return "Box inside the envelope: "+job.id
	return true
