extends RefCounted
## Drops out of the crowns after rain (game/crown_drips.gd).
const Drips := preload("res://game/crown_drips.gd")
const Water := preload("res://game/crown_water.gd")

func _rain(state: Vector4,rain: float,minutes: float) -> Vector4:
	for i in int(minutes*12.0):state=Water.step_point(state,rain,5.0,0.0)
	return state

func test_a_crown_fills_lets_through_and_drips_on():
	var state:=_rain(Vector4.ZERO,.75,1.0)
	if state.x<.3 or state.x>.8:return "after a minute of heavy rain the leaves are %.2f wet" % state.x
	if state.w>.1:return "after a minute the rain comes through already, %.2f" % state.w
	state=_rain(state,.75,5.0)
	if state.w<.9:return "after six minutes only %.2f of the rain comes through" % state.w
	if state.z<.2 or state.z>.9:return "after six minutes the water is %.2f down the trunk" % state.z
	state=_rain(state,.75,15.0);state=_rain(state,0.0,15.0)
	if state.y<.1 or state.y>.4:return "a quarter of an hour after the rain the crown holds %.2f" % state.y
	state=_rain(state,0.0,20.0)
	if state.y>.1:return "35 minutes after the rain it still holds %.2f" % state.y
	if state.z<state.x or state.z<.3:return "the trunk (%.2f) does not dry last (leaves %.2f)" % [state.z,state.x]
	return true

func test_light_rain_takes_longer():
	var light:=_rain(Vector4.ZERO,.15,6.0);var heavy:=_rain(Vector4.ZERO,.75,6.0)
	return true if light.w<.2 and heavy.w>.9 else "through after six minutes: light %.2f, heavy %.2f" % [light.w,heavy.w]

func test_drops_fall_from_under_the_crown():
	for kind: String in ["tree_Mango_A","tf3_KL_LS_Coconut_Tall_A"]:
		var model: Dictionary=Drips.Trees.MODELS[kind];var found:=[]
		var item:={origin=Vector3.ZERO,count=1,packed=PackedFloat32Array([1,0,0,5, 0,1,0,2, 0,0,1,-4, .5,.5,.5,1])}
		Drips.Job._trees(Vector3.ZERO,item,model,found)
		if found.is_empty():return kind+" drips nowhere"
		for line: Array in found:
			var from: Vector3=line[1];var across:=Vector2(from.x-5.0,from.z+4.0).length()
			if across>float(model.get("width",model.get("reach",0.0)*2.0))*.5+3.0:return "%s drips %.1f m from its trunk" % [kind,across]
			if from.y-line[3]<1.0 or from.y>2.0+model.height:return "%s drips from %.1f m and falls %.1f" % [kind,from.y,line[3]]
	return true

func test_the_map_of_crowns_over_the_ground():
	var job=preload("res://game/crown_shelter.gd").Job.new()
	# One tree of 5 m radius, 40 m from the map's corner both ways, twice as large as the model; and one far off the map.
	job.groups=[[Vector2(30,30),PackedFloat32Array([2,0,0,10, 0,2,0,0, 0,0,2,10, 0,0,0,0]),1,2.5,.95,Vector3.ZERO],[Vector2(900,0),PackedFloat32Array([1,0,0,0, 0,1,0,0, 0,0,1,0, 0,0,0,0]),1,5.0,.95,Vector3.ZERO]]
	job.run()
	var at:=func(x: int,y: int) -> int:return job.bytes[y*128+x]
	if job.trees!=1:return "%d trees drawn, one stands on the map" % job.trees
	if at.call(40,40)<235:return "the middle of the crown keeps off only %d of 255" % at.call(40,40)
	if at.call(43,40)<at.call(44,40) or at.call(44,40)<=0:return "the crown has no soft edge"
	if at.call(47,40)!=0 or at.call(10,10)!=0:return "open ground is sheltered"
	return true

func test_the_shelter_goes_from_dry_to_dripping():
	var state:=_rain(Vector4.ZERO,.75,1.0)
	if state.w>.1:return "after a minute the earth under the crown is wet already (%.2f)" % state.w
	state=_rain(state,.75,14.0)
	if state.w<.95:return "after a quarter of an hour it is still dry (%.2f)" % (1.0-state.w)
	var short:=_rain(_rain(Vector4.ZERO,.5,2.0),0.0,30.0)
	return true if short.w<.3 else "a shower of two minutes wets the earth under the crown (%.2f)" % short.w
