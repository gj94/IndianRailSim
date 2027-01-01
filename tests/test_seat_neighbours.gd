extends RefCounted
## Nobody's face in the player's own (game/passenger_crowd.gd in_the_eye): the people right beside a seat are not drawn while you
## sit in it, and the others are.
const Crowd := preload("res://game/passenger_crowd.gd")

func test_nobody_sits_in_your_eye_and_the_rest_of_the_bay_stays():
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	for key: String in catalog:
		var at: Array = catalog[key].get("passengers", []).map(func(s): return Vector3(s.position[0], s.position[1], s.position[2]))
		for i in at.size():
			var eye: Vector3 = at[i] + Vector3.UP * 1.12; var gone := 0
			for j in at.size():
				if j == i: continue
				var hidden := Crowd.in_the_eye(at[j], eye, Crowd.SEATED_HIGH); var away := Vector2(at[j].x - at[i].x, at[j].z - at[i].z).length()
				if not hidden and away < .45: return "%s: seat %d is %.2f m from the eye of seat %d and drawn" % [key, j, away, i]
				if hidden and away > .55: return "%s: seat %d is %.2f m away and not drawn" % [key, j, away]
				gone += int(hidden)
			if gone > 2: return "%s: %d people round seat %d are not drawn" % [key, gone, i]
	return true

func test_people_in_the_aisle_do_not_walk_through_your_eye():
	var eye := Vector3(0, 2.4, 0)
	if not Crowd.in_the_eye(Vector3(.2, 1.27, .1), eye, Crowd.STANDING_HIGH): return "somebody walks through the eye"
	if Crowd.in_the_eye(Vector3(.8, 1.27, 0), eye, Crowd.STANDING_HIGH): return "the aisle is empty"
	return true if not Crowd.in_the_eye(Vector3(0, 1.27, 0), Vector3(0, 6.0, 0), Crowd.STANDING_HIGH) else "a camera high over the train clears the platform"
