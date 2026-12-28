extends RefCounted
## Where one can walk in the cabs of vehicles that data/interiors has no grid for (the WAG-9 and the WAG-12B), with
## their side doors at a platform, or an old one (the Amrit Bharat's WAP5). Baked by tools/blender/bake_cab_floor.py --own into assets/models/cabs/floors.json.
## They are added to what train_walk.gd, gangway_connection.gd and platform_walk.gd read, which stay as they are.
const FILE := "res://assets/models/cabs/floors.json"
static var _added := false

static func add() -> void:
	if _added: return
	_added = true
	var own: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	var Walk: GDScript = load("res://game/train_walk.gd")
	var Platform: GDScript = load("res://game/platform_walk.gd")
	var Gangway: GDScript = load("res://game/gangway_connection.gd")
	# (Each is read once, by whoever comes first.)
	if Walk._profiles.is_empty(): Walk._profiles = JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/walkways.json"))
	if Platform._doors.is_empty(): Platform._doors = JSON.parse_string(FileAccess.get_file_as_string("res://data/interiors/exterior_doors.json"))
	var open: Dictionary = Gangway.load_profiles()
	for key: String in own:
		own[key].open.gangway_ends = own[key].open.gangway_ends.map(func(end: float) -> int: return int(end))
		# `over`: a vehicle that has grids there, but whose cab is new (its machine room and rear cab are the old ones').
		var over: bool = own[key].get("over", false)
		if over or not Walk._profiles.has(key): Walk._profiles[key] = own[key].closed
		if over or not open.has(key): open[key] = own[key].open
		if own[key].has("doors") and not Platform._doors.has(key): Platform._doors[key] = {doors = own[key].doors}
