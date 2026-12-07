extends RefCounted
## MPFB passengers: every crowd kind exists, is budgeted and carries walk pivots.
const Crowd:=preload("res://game/passenger_crowd.gd")

func _manifest() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/people/manifest.json"))

func test_every_crowd_kind_has_a_model_and_manifest_entry():
	var manifest:=_manifest()
	if Crowd.KINDS.size()!=Crowd.PEOPLE.size()*2:return "kinds are not standing+seated per person"
	for kind in Crowd.KINDS:
		if not ResourceLoader.exists("res://assets/models/people/"+kind+".glb"):return "missing model "+kind
		if not manifest.has(kind):return "missing manifest "+kind
		var tris: int=manifest[kind].triangles
		if tris<3000 or tris>20000:return "%s has %d triangles" % [kind,tris]
	return true

func test_seated_figures_sit_on_the_seat_plane():
	var manifest:=_manifest()
	for person in Crowd.PEOPLE:
		var standing: Dictionary=manifest["pax_"+person]
		var seated: Dictionary=manifest["pax_seated_"+person]
		if seated.seated!=true or standing.seated!=false:return person+" seated flags"
		# Feet on the floor, never below it; standing height of a real adult.
		if absf(standing.godot_min[1])>.02:return person+" standing feet off the floor"
		if standing.godot_max[1]<1.45 or standing.godot_max[1]>1.95:return person+" standing height %.2f" % standing.godot_max[1]
		if seated.godot_min[1]<-.03:return person+" seated below the floor"
		if seated.godot_max[1]>1.5:return person+" seated too tall"
	return true

func test_walk_pivots_are_mirrored_hips_and_shoulders():
	var manifest:=_manifest()
	for person in Crowd.PEOPLE:
		var p: Dictionary=manifest["pax_"+person].pivots
		if signf(p.hip_L[0])==signf(p.hip_R[0]):return person+" hips not on both sides"
		if p.shoulder_L[1]<p.hip_L[1]+.3:return person+" shoulders below hips"
	return true

func test_style_table_mixes_men_and_women():
	var women:=0
	for style in Crowd.STYLE:
		if str(Crowd.PEOPLE[style]).begins_with("woman"):women+=1
	return true if women*2==Crowd.STYLE.size() else "women %d of %d" % [women,Crowd.STYLE.size()]
