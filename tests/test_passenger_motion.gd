extends RefCounted
## The new people's movements (game/passenger_motion.gd, assets/models/passengers/poses.*, seats.json): what the shader
## relies on, feet that stay where they are put down, and who sits how.
const Motion := preload("res://game/passenger_motion.gd")
const Things := preload("res://game/passenger_things.gd")
const PHASES := 24
const LEVEL := .26     # (poses.py: metres of two steps from one level of the walk to the next)

static var _image: Image
func _at(row: int, bone: int) -> Vector3:
	if _image == null: _image = load(Motion.FOLDER + "poses.res") as Image
	var c := _image.get_pixel(bone * 2 + 1, row); return Vector3(c.r, c.g, c.b)
func _turn(row: int, bone: int) -> Quaternion:
	if _image == null: _image = load(Motion.FOLDER + "poses.res") as Image
	var c := _image.get_pixel(bone * 2, row); return Quaternion(c.r, c.g, c.b, c.a)

## The station's people: the arm that shows a flag, steadies a load or waves is another than the passengers' under an umbrella.
func test_busy_arms_are_where_the_things_are():
	for sex in ["m", "w"]:
		var flag := Motion.arm_point(sex, "arm_flag", "R", .4); var load_ := Motion.arm_point(sex, "arm_load", "R", .4); var can := Motion.arm_point(sex, "arm_carry", "L", .4)
		var crown: Vector3 = Motion.hold_point({sex = sex}, false, .4).crown
		if flag.z > -.40 or absf(flag.y - 1.35) > .2: return "the flag of %s is shown at %s" % [sex, flag]
		if load_.y < crown.y or load_.y > crown.y + .16 or load_.x < .2 or load_.x > .3: return "the hand at the load of %s is at %s, the head ends at %s" % [sex, load_, crown]
		if can.x > -.15 or can.y > .9 or can.y < .6: return "the can of %s hangs at %s" % [sex, can]
		var upper := Motion.arm_point(sex, "arm_sweep", "R", .4); var lower := Motion.arm_point(sex, "arm_sweep", "L", .4)
		# (The broom's pole: game/platform_life_props.gd _broom.)
		var off := (lower - upper) - Vector3(0, -.680, -.733) * (lower - upper).dot(Vector3(0, -.680, -.733))
		if off.length() > .05 or upper.distance_to(lower) < .12: return "%s holds the pole %.3f m beside it, hands %.2f m apart" % [sex, off.length(), upper.distance_to(lower)]
	return true

func test_table_and_lists_of_poses_belong_together():
	var all := Motion.info(); _at(0, 0)
	if _image.get_width() != all.bones.size() * 2 or _image.get_height() != all.rows: return "table is %s, the list says %d bones and %d rows" % [_image.get_size(), all.bones.size(), all.rows]
	if all.sets.size() > 40: return "more sets than the shader keeps"
	for sex: String in all.bodies:
		var body: Dictionary = all.bodies[sex]; var names := []
		for s: Dictionary in all.sets:
			for name: String in s.clips:
				if body.clips.find_custom(func(c): return c.name == name) >= 64: return "%s of %s is beyond the clips the shader keeps" % [name, s.name]
		for c: Dictionary in body.clips:
			names.append(c.name)
			if c.row + c.frames > all.rows: return "%s %s ends outside the table" % [sex, c.name]
		for s: Dictionary in all.sets:
			for c: String in s.clips: if c not in names: return "%s knows no %s" % [sex, c]
		for arm in Motion.ARMS: if arm not in names: return "%s knows no %s" % [sex, arm]
	for i in Motion.STANDING.size():
		if Motion.told(Motion.STANDING[i]) != Motion.told(Motion.STANDING[0]) - i: return "the standing sets are not next to each other"
	for row in range(0, all.rows, 37):
		for bone in range(0, all.bones.size(), 5): if absf(_turn(row, bone).length() - 1.0) > .01: return "row %d bone %d is no turn" % [row, bone]
	return true

func test_the_foot_on_the_ground_stays_where_it_is():
	var all := Motion.info()
	for sex: String in all.bodies:
		var body: Dictionary = all.bodies[sex]
		for kind: String in body.walk:
			for level in range(1, 6):
				for side in ["L", "R"]:
					var bone: int = all.bones.find("foot_" + side); var from := -1.0
					# (From flat on the ground until the heel begins to rise.)
					for k in range(3, 8):
						var row := int(body.walk[kind]) + level * PHASES + (k + (0 if side == "L" else PHASES / 2)) % PHASES
						var on_ground := _at(row, bone).z - level * LEVEL * k / float(PHASES)
						if from < 0.0 and k == 3: from = on_ground
						elif absf(on_ground - from) > .012: return "%s %s: at %.2f m a stride the foot slides %.0f mm" % [sex, kind, level * LEVEL, absf(on_ground - from) * 1000]
	return true

func test_who_sits_has_their_feet_on_the_floor_and_keeps_their_seat():
	var all := Motion.info(); var pelvis: int = all.bones.find("pelvis"); var foot: int = all.bones.find("foot_L")
	for sex: String in all.bodies:
		for c: Dictionary in all.bodies[sex].clips:
			if not String(c.name).begins_with("sit"): continue
			var first := _at(c.row, pelvis)
			for i in range(0, int(c.frames), 3):
				if _at(c.row + i, pelvis).distance_to(first) > .04: return "%s %s slides about on the seat" % [sex, c.name]
				if _at(c.row + i, foot).y > .14: return "%s %s: the foot hangs at %.2f" % [sex, c.name, _at(c.row + i, foot).y]
	return true

func test_every_seat_of_every_coach_is_measured():
	var coaches: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var seats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Motion.FOLDER + "seats.json"))
	var empty := 0
	for id: String in coaches:
		var marks: Array = coaches[id].get("passengers", [])
		if marks.is_empty(): continue
		if not seats.has(id) or seats[id].size() != marks.size(): return "%s has %d marks (run tools/measure_seats.gd --write)" % [id, marks.size()]
		var hips := []
		for i in marks.size():
			var fit := Motion.seat(id, i); var moved: bool = seats[id][i].size() > 6     # (from a mark without a seat to a real one)
			if fit.has("none"): empty += 1; continue
			if absf(fit.place.origin.y) > .13 or (not moved and (absf(fit.offset.x) > .23 or absf(fit.offset.z) > .45)): return "%s %d is moved by %s" % [id, i, fit.offset]
			if moved and not id in ["ir_emu_dmc", "ir_memu_dmc", "ir_demu_dpc", "ir_vistadome"]: return "%s %d is moved to another seat" % [id, i]
			if moved and Vector2(fit.offset.x, fit.offset.z).length() > 3.4: return "%s %d sits %s away" % [id, i, fit.offset]
			var mark := Transform3D(Basis.looking_at(Vector3(marks[i].forward[0], 0, marks[i].forward[2]).normalized()), Vector3(marks[i].position[0], marks[i].position[1], marks[i].position[2])); var at: Vector3 = (mark * (fit.place as Transform3D)).origin
			for other: Vector3 in hips: if at.distance_to(other) < .38: return "%s: two people on one place at %s" % [id, at]
			hips.append(at)
	if empty > 4: return "%d seat marks have no seat" % empty
	return Motion.seat("no such coach", 3).offset == Vector3.ZERO

func test_people_choose_a_way_to_sit_that_fits_the_seat():
	var many := {}; var by_window := {}
	for id in 4000:
		var sex: String = "mwc"[id % 3]; var how := Motion.sits_as(id * 13, sex)
		if how != Motion.sits_as(id * 13, sex): return "somebody changes how they sit"
		if how.contains("_L") or how.contains("_R") or how == "sit_armrests": return "%s without a window or an armrest" % how
		if how == "sit_with_bag" and sex != "w": return "a handbag on the wrong lap"
		many[how] = many.get(how, 0) + 1
		var beside := Motion.sits_as(id * 13, sex, {window = 2}); by_window[beside] = by_window.get(beside, 0) + 1
		if beside.ends_with("_L"): return "leaning away from the window"
	for how: String in many: if how != "sit_with_phone" and many[how] >= many.sit_with_phone: return "%s is commoner than the phone" % how
	if by_window.get("sit_window_R", 0) < 1200 or by_window.get("sit_dozing_R", 0) < 250: return "too few lean at the window: %s" % by_window
	return Motion.sits_as(5, "w", {beside = -1}) == "sit_talking_L"

func test_what_is_held_stays_in_the_hand():
	var all := Motion.info(); var by_clip := {}
	for c: Dictionary in all.bodies.m.clips: by_clip[c.name] = int(c.prop)
	for s: Dictionary in all.sets:
		for c: String in s.clips: if by_clip[c] != by_clip[s.clips[0]]: return "in %s a thing comes and goes" % s.name
	for kind in [Things.PHONE, Things.PAPER, Things.LAP_BAG, Things.HAND_BAG]:
		for sex in ["m", "w", "c"]:
			var mesh := Things.mesh(kind, sex)
			if mesh.get_surface_count() != 1: return "%s is not one surface" % Things.NAMES[kind]
			var data := mesh.surface_get_arrays(0); var bones: PackedInt32Array = data[Mesh.ARRAY_BONES]
			if data[Mesh.ARRAY_VERTEX].size() > 2100: return "%s has %d corners" % [Things.NAMES[kind], data[Mesh.ARRAY_VERTEX].size()]
			for i in range(0, bones.size(), 4): if not String(all.bones[bones[i]]).begins_with("prop"): return "%s hangs on %s" % [Things.NAMES[kind], all.bones[bones[i]]]
	return true

func test_a_seats_height_goes_to_the_feet_without_changing_the_way_to_sit():
	# (As the shader reads the number: game/shaders/passenger_motion.gdshaderinc.)
	for feet in [-.1, -.045, 0.0, .03, .1]:
		for set_name in ["sit_quiet", "sit_with_phone", "sit_bench"]:
			var g := Motion.told(set_name, feet); var number := floorf(-g - .5)
			if number != roundf(-Motion.told(set_name) - 1.0): return "%s with %.2f is another set" % [set_name, feet]
			if absf((-g - 1.0 - number) * .25 - feet) > .001: return "%.3f came through as %.3f" % [feet, (-g - 1.0 - number) * .25]
	for kind in Motion.BENCHES:
		var how := Motion.sits_as(77, "m", Motion.bench(kind))
		if how.begins_with("sit_bench") == Motion.bench(kind).back: return "%s on %s" % [how, kind]
	return true

func test_an_umbrella_is_in_the_hand_that_is_drawn():
	# The arm of arm_umbrella on the trunk of the pose under an umbrella, mixed as the shader does it.
	var all := Motion.info(); var chest: int = all.bones.find("chest"); var fist: int = all.bones.find("prop_R")
	for sex: String in all.bodies:
		var row := {}
		for c: Dictionary in all.bodies[sex].clips: row[c.name] = int(c.row)
		for seated in [false, true]:
			var on: int = row["sit_umbrella" if seated else "stand_umbrella"]; var hand := _at(on, chest) + _turn(on, chest) * _at(row.arm_umbrella, fist)
			var said: Array = all.bodies[sex].hold["sit" if seated else "stand"].hand
			if hand.distance_to(Vector3(said[0], said[1], said[2])) > .004: return "%s: the hand is at %s, said to be at %s" % [sex, hand, said]
			for person_seed in [.1, .6]:     # (a seated child sits 2.5 cm farther back: poses.py NARROW)
				var at := Motion.hold_point({sex = sex}, seated, person_seed)
				if at.hand.y < at.down.y + .2 or at.hand.y > at.head - .1 or at.hand.x < .05 or at.hand.z > (-.075 if seated and sex == "c" else -.1): return "%s %s holds it at %s under a head at %.2f" % [sex, "sitting" if seated else "standing", at.hand, at.head]
	return true

## Whoever sits on the floor has their hips and feet on it, whatever their size, and nothing under it.
func test_who_sits_on_the_floor_is_on_it():
	var all: Dictionary = Motion.info(); var ways := {}
	for id in 60:
		var person_seed := fposmod(id * .6180339887, 1.0); var way: Dictionary = Motion.on_floor(id, person_seed); var set_name: String = all.sets[int(-1.0 - way.g + .5)].name
		ways[set_name] = true
		if not set_name.begins_with("floor"): return "sits on the floor as " + set_name
		var tall := .965 + .065 * fposmod(person_seed * 71.13 + .37, 1.0); var down: float = (way.place as Transform3D).origin.y
		if absf(.45 + (0.0 - .45) * tall + down) > .001: return "their floor is %.3f m from the floor" % (.45 - .45 * tall + down)
	if ways.size() != 2: return "only one way of sitting on the floor"
	for sex: String in all.bodies:
		for clip: Dictionary in all.bodies[sex].clips:
			if not str(clip.name) in ["sit_cross_lap", "sit_cross_knees", "sit_knees_up"]: continue
			for frame in int(clip.frames):
				for bone: String in ["thigh_L", "thigh_R", "shin_L", "shin_R", "foot_L", "foot_R", "toe_L", "toe_R"]:
					var at := _at(int(clip.row) + frame, all.bones.find(bone))
					if at.y < .012: return "%s %s: %s is %.3f m over the floor" % [sex, clip.name, bone, at.y]
				if absf(_at(int(clip.row) + frame, all.bones.find("thigh_L")).y - .092) > .03: return "%s %s: hips not on the floor" % [sex, clip.name]
	return true

## The floor of a coach is flat: all who sit in it have their soles at one height (each deck its own).
func test_all_who_sit_in_a_coach_have_their_feet_on_one_floor():
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var seats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/passengers/seats.json"))
	for id: String in seats:
		var floors := {}
		for i in (seats[id] as Array).size():
			var fit: Dictionary = Motion.seat(id, i)
			if fit.has("none"): continue
			var mark: float = all[id].passengers[i].position[1]; var deck := snappedf(mark, .5); var floor_y: float = mark + (fit.place as Transform3D).origin.y - float(fit.feet)
			if not floors.has(deck): floors[deck] = floor_y
			elif absf(floors[deck] - floor_y) > .012: return "%s, seat %d: the floor is %.3f m from the others'" % [id, i, floor_y - floors[deck]]
	return true

## Nobody's elbow stands out of the side of a coach (R138's first build: Humsafar, 18:30, Ernakulam platform 1).
func test_every_elbow_stays_in_the_coach():
	var seats: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Motion.FOLDER + "seats.json"))
	var walls: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Motion.FOLDER + "seat_walls.json"))
	var leaning := 0; var beside := 0; var most := 0.0
	for id: String in seats:
		if not walls.rooms.has(id) or walls.rooms[id].size() != seats[id].size(): return "%s: run tools/measure_elbows.gd --write" % id
		for i in seats[id].size():
			var at := Motion.seat(id, i)
			if at.has("none") or minf(at.room.x, at.room.y) > 1.0: continue
			for n in 30:
				var sex: String = "mwc"[n % 3]; var way := Motion.sits_as(n * 7919 + i * 31, sex, at)
				var go := Motion.inwards(way, sex, at.room); var reach: Array = walls.arms[sex][way]
				beside += 1; leaning += int(way.begins_with("sit_window")); most = maxf(most, absf(go))
				var over := maxf(reach[0] * 1.02 - go + Motion.ELBOW - at.room.x, reach[1] * 1.02 + go + Motion.ELBOW - at.room.y)
				if over > .015: return "%s seat %d, %s %s: an elbow %.0f mm in the wall" % [id, i, sex, way, over * 1000.0]
	if beside < 10000: return "only %d looked at" % beside
	if leaning * 5 < beside: return "hardly anybody leans at the window: %d of %d" % [leaning, beside]
	return true if most < .125 else "somebody moved by %.2f m" % most
