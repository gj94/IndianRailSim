extends RefCounted
## Where a signal's head stands and what carries it (game/signal_post_place.gd,
## docs/signal-siting.md): left of its line, on the right only with the arrow, a gantry or a
## bracket where posts do not fit; never in a track, never on another signal's place.
const Place := preload("res://game/signal_post_place.gd")
const Survey := preload("res://tools/survey_signal_posts.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")

## Parallel straight tracks along -Z, each `x` metres east of the first. A signal reading
## north (dir 1) has the first track on its left, the last on its right.
func _yard(offsets: Array) -> TrackGraph:
	var g := TrackGraph.new()
	for i in offsets.size():
		g.add_node("a%d" % i, Vector3(offsets[i], 0, 0))
		g.add_node("b%d" % i, Vector3(offsets[i], 0, -600))
		g.add_edge("t%d" % i, "a%d" % i, "b%d" % i)
	return g

## One signal reading north on each of `roads`, at s 300.
func _signals(roads: Array) -> Dictionary:
	var out := {}
	for i: int in roads: out["S%d" % i] = {edge = "t%d" % i, s = 300.0, dir = 1}
	return out

## The rules every placement keeps (tools/survey_signal_posts.gd check()), "" when kept.
func _rules(g: TrackGraph, signals: Dictionary, places: Dictionary) -> String:
	var w := RailWorld.new()
	w.graph = g
	w.signals = signals
	var result: Dictionary = Survey.check(w, Place.index(g), places)
	return "" if result.violations.is_empty() else str(result.violations[0])

func test_a_clear_left_side_keeps_the_plain_post():
	var g := _yard([0.0, 5.3])
	var signals := _signals([0])
	var place: Dictionary = Place.placements(g, Place.index(g), signals).S0
	if place.kind != "left" or not is_equal_approx(place.head.x, Place.SIDE): return "a clear left side gave %s at %.2f" % [place.kind, place.head.x]
	return true if place.arrow == 0.0 and place.post else "a plain left post with an arrow or no post"

func test_a_narrower_six_foot_takes_a_tall_post_on_the_left():
	# The left six-foot is 5.5 m: a post 2.9 m out keeps only 2.6 m from the other road.
	var g := _yard([0.0, 5.5])
	var signals := _signals([1])
	var place: Dictionary = Place.placements(g, Place.index(g), signals).S1
	if place.kind != "tall" or place.head.x <= 0.0: return "got %s at %.2f" % [place.kind, place.head.x]
	if not is_equal_approx(place.lift, Place.LIFT): return "the tall post's head is not lifted"
	var bad := _rules(g, signals, {S1 = place})
	return true if bad.is_empty() else bad

func test_a_signal_with_no_room_on_its_left_stands_on_the_right_with_the_arrow():
	# A 4.5 m six-foot on the left takes no post; the right is open.
	var g := _yard([0.0, 4.5])
	var signals := _signals([1])
	var place: Dictionary = Place.placements(g, Place.index(g), signals).S1
	if place.kind != "right" or place.head.x >= 0.0: return "got %s at %.2f" % [place.kind, place.head.x]
	if place.arrow != 1.0: return "a right-hand signal without the arrow"
	var bad := _rules(g, signals, {S1 = place})
	return true if bad.is_empty() else bad

## Turavur's south end (7 Dec 2026): three roads 4.86 and 4.5 m apart, the middle one boxed
## in; its post was pushed past the right-hand road onto that road's own post.
func test_starters_side_by_side_with_no_room_hang_from_one_gantry():
	var g := _yard([0.0, 4.86, 9.36])
	var signals := _signals([0, 1, 2])
	var places := Place.placements(g, Place.index(g), signals)
	var leads := 0
	for sid: String in signals:
		var place: Dictionary = places[sid]
		if place.kind != "gantry": return "%s is on a %s, not the gantry" % [sid, place.kind]
		if place.head.x <= 0.0 or place.arrow != 0.0: return "%s hangs on the right of its road" % sid
		if place.has("structure"): leads += 1
	if leads != 1: return "%d structures for one gantry" % leads
	var uprights: Array = places[places.S1.lead].structure.uprights
	if uprights.size() != 2: return "a gantry with %d uprights" % uprights.size()
	var bad := _rules(g, signals, places)
	return true if bad.is_empty() else bad

## Ladyswood-like (LDY, 7 Dec 2026): the second road's left six-foot is 3.6 m (roads closing
## in), too narrow even for a hung head: on the gantry it hangs on its right, with the arrow,
## and its neighbour's head keeps its own place in the same six-foot.
func test_a_head_with_no_room_on_its_left_hangs_on_its_right_with_the_arrow():
	var g := _yard([0.0, 3.6, 9.3, 13.92])
	var signals := _signals([0, 1, 2, 3])
	var places := Place.placements(g, Place.index(g), signals)
	if places.S1.kind != "gantry" or places.S1.head.x >= 0.0 or places.S1.arrow != 1.0: return "S1: %s at %.2f, arrow %s" % [places.S1.kind, places.S1.head.x, places.S1.arrow]
	for sid in ["S0", "S2", "S3"]:
		if places[sid].kind != "gantry" or places[sid].head.x <= 0.0: return "%s: %s at %.2f" % [sid, places[sid].kind, places[sid].head.x]
	var bad := _rules(g, signals, places)
	return true if bad.is_empty() else bad

func test_a_signal_alone_with_no_room_either_side_hangs_from_a_bracket():
	var g := _yard([0.0, 4.5, 9.0])
	var signals := _signals([1])
	var place: Dictionary = Place.placements(g, Place.index(g), signals).S1
	if place.kind != "bracket" or place.post: return "got %s" % place.kind
	if place.head.x <= 0.0: return "the bracket's head is on the right of its road"
	if place.structure.uprights.size() != 1: return "a bracket with %d posts" % place.structure.uprights.size()
	var bad := _rules(g, signals, {S1 = place})
	return true if bad.is_empty() else bad

func test_the_placements_do_not_depend_on_the_order_of_the_signals():
	var g := _yard([0.0, 4.86, 9.36, 15.0])
	var signals := _signals([0, 1, 2, 3])
	var backwards := {}
	var keys := signals.keys(); keys.reverse()
	for sid in keys: backwards[sid] = signals[sid]
	var a := Place.placements(g, Place.index(g), signals)
	var b := Place.placements(g, Place.index(g), backwards)
	for sid in signals:
		if str(a[sid]) != str(b[sid]): return "%s: %s against %s" % [sid, a[sid], b[sid]]
	return true

static var _world: RailWorld
static var _idx: Dictionary
static var _places: Dictionary
static func _shipped() -> void:
	if _world != null: return
	Kerala.todays_railway(false)
	_world = Kerala.build(true)
	_idx = Place.index(_world.graph)
	_places = Place.placements(_world.graph, _idx, _world.signals)

## The whole map (tools/survey_signal_posts.gd): every head beside its own line (left, or
## right with the arrow) or hung to the left of it, none nearer another line, no two within
## 1.2 m, every post and upright clear of every track.
func test_every_signal_of_the_shipped_railway_is_sited_by_the_rules():
	_shipped()
	var result: Dictionary = Survey.check(_world, _idx, _places)
	if not result.violations.is_empty(): return "%d violations, first: %s" % [result.violations.size(), result.violations[0]]
	if int(result.counts.get("gantry", 0)) < 10: return "only %d heads on gantries" % int(result.counts.get("gantry", 0))
	if int(result.counts.get("right", 0)) < 5: return "only %d right-hand signals" % int(result.counts.get("right", 0))
	return true

## Turavur (the user, 7 Dec 2026: three starters on the map, two in 3D): each end's three
## heads stand apart, each to the left of its own road, on one gantry.
func test_turavur_shows_its_six_starters_each_beside_its_own_road():
	_shipped()
	var g = _world.graph
	var heads := {}
	for sid in ["TUVR-S1", "TUVR-S2", "TUVR-S3", "TUVR-N1", "TUVR-N2", "TUVR-N3"]:
		var place: Dictionary = _places[sid]
		var sig: Dictionary = _world.signals[sid]
		if place.kind != "gantry": return "%s is on a %s" % [sid, place.kind]
		if place.head.x <= 0.0: return "%s hangs on the right of its road" % sid
		var at := Place.head_at(g, sig, place)
		if Place.nearest_other(g, _idx, sig, at) < absf(place.head.x): return "%s is nearer another road than its own" % sid
		heads[sid] = at
	for a: String in heads:
		for b: String in heads:
			if a < b and Vector2(heads[a].x - heads[b].x, heads[a].z - heads[b].z).length() < Place.APART: return "%s and %s share a place" % [a, b]
	if _places["TUVR-S1"].lead != _places["TUVR-S3"].lead: return "the south end's starters are on two gantries"
	return true
