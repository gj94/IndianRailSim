extends RefCounted
## Bridges, level crossings and what stands beside the line in the train's sound
## (game/structure_field.gd, game/structure_audio.gd, docs/structure-sounds.md): where the
## structures are, and that a deck is heard bogie by bogie, from the first coach to the last.
const Field := preload("res://game/structure_field.gd")
const Audio := preload("res://game/structure_audio.gd")
const Sound := preload("res://game/platform_audio.gd")
const Space := preload("res://game/listening_space.gd")
const Prefs := preload("res://game/audio_preferences.gd")
const SoundLoop := preload("res://game/sound_loop.gd")
const Stock := preload("res://sim/stock/ported_stock.gd")
const Motion := preload("res://game/train_motion.gd")

class Graphed extends RefCounted:
	var graph: TrackGraph
	var stations := []

class Game extends Node:
	var train
	var train_audio := {}
	var train_views := {}
	var audio_space := {inside = false, exposure = 1.0}
	var audio_options
	var profiling := false

class Ear extends Node3D:
	var mode := 0
	var pivot := Vector3.ZERO

static func _world() -> Graphed:
	var w := Graphed.new(); w.graph = TrackGraph.new()
	# A straight line of two edges with chainage, the second run the other way, as the map's are.
	w.graph.add_node("A", Vector3.ZERO); w.graph.add_node("B", Vector3(2000, 0, 0)); w.graph.add_node("C", Vector3(4000, 0, 0))
	w.graph.add_edge("AA_BB_D1", "A", "B"); w.graph.add_edge("BB_CC_U1", "C", "B")
	w.graph.edges["AA_BB_D1"].chainage_start = 10000.0; w.graph.edges["AA_BB_D1"].chainage_end = 12000.0
	w.graph.edges["BB_CC_U1"].chainage_start = 14000.0; w.graph.edges["BB_CC_U1"].chainage_end = 12000.0
	return w

static func _bridges() -> Array:
	var style := {tracks = {D = {deck = "plate_girder"}, U = {deck = "psc_girder"}, default = {deck = "psc_box"}}}
	return [{start = 10500.0, end = 10600.0, style = style}, {start = 11950.0, end = 12050.0, style = {tracks = {default = {deck = "through_truss"}}}},
		{start = 13000.0, end = 13010.0}]

static func _field() -> Field:
	var f := Field.new()
	f.build(_world(), _bridges(),
		[{point = [1500.0, 0.0, 1.0], road = [.6, .8], width = 5.0, span = 0.0}, {point = [1200.0, 0.0, 40.0], road = [0.0, 1.0], width = 5.0, span = 0.0}],
		[{point = [3200.0, 3.0], road = [0.0, 1.0], width = 8.0}])
	return f

func test_the_structures_lie_where_the_data_has_them() -> Variant:
	var f := _field()
	var one: Array = f.edges.get("AA_BB_D1", [])
	var two: Array = f.edges.get("BB_CC_U1", [])
	if one.map(func(d): return d.kind) != [Field.GIRDER, Field.PANELS, Field.TRUSS]: return "First edge: %s" % [one]
	if absf(one[0].a - 500) > .1 or absf(one[0].b - 600) > .1: return "The girder bridge at %s" % one[0]
	# The road crosses at a slant: its panels are longer along the track than the road is wide.
	if absf((one[1].b - one[1].a) - 5.0 / .8) > .05 or absf((one[1].a + one[1].b) * .5 - 1499.25) > .1: return "The crossing at %s" % one[1]
	# A bridge over an edge's end is cut there, and knows its own ends.
	if absf(one[2].b - 2000) > .1 or absf(one[2].to - 2050) > .1: return "The truss over the joint at %s" % one[2]
	if two.map(func(d): return d.kind) != [Field.OVER, Field.CONCRETE, Field.TRUSS]: return "Second edge: %s" % [two]
	if absf(two[0].a - 796) > .1 or absf(two[1].a - 990) > .1: return "Counted from the far end: %s" % [two]
	if f.deck_at("AA_BB_D1", 550).kind != Field.GIRDER or not f.deck_at("AA_BB_D1", 700).is_empty(): return "The deck under a place"
	if f.under_road(Vector3(3200, 2, 0)) < .99 or f.under_road(Vector3(3210, 2, 0)) > 0 or f.under_road(Vector3(3200, 9, 0)) > 0: return "Under the road bridge, beside it and on it"
	return true

## A crossing over several tracks reaches the farthest of them (`rails`), and its panels, not the
## culvert under them, are what the wheels are on there.
func test_a_crossing_takes_in_all_its_tracks() -> Variant:
	var f := Field.new()
	f.build(_world(), _bridges(), [{point = [1200.0, 0.0, 40.0], road = [0.0, 1.0], width = 5.0, span = 0.0, rails = [[0.0, 1.0, 0.0], [-40.0, 1.0, 0.0]]},
		{point = [550.0, 0.0, 0.0], road = [0.0, 1.0], width = 5.0, span = 0.0}], [])
	if f.deck_at("AA_BB_D1", 1200).get("kind", -1) != Field.PANELS: return "The far track has no crossing"
	if f.deck_at("AA_BB_D1", 550).kind != Field.PANELS or f.deck_at("AA_BB_D1", 560).kind != Field.GIRDER: return "A crossing on a bridge"
	return true

func test_a_lead_between_two_lines_has_no_bridges() -> Variant:
	var w := _world()
	w.graph.edges["AA_BB_D1"].chainage_end = 90000.0
	var f := Field.new(); f.build(w, _bridges(), [], [])
	return true if not f.edges.has("AA_BB_D1") else "A lead whose ends are on two lines' kilometres takes no bridge"

## The same stretch as the sound's own route snapshot places each bogie.
func test_a_trains_stretches_are_where_its_bogies_are() -> Variant:
	var w := _world(); var f := Field.new(); f.build(w, _bridges(), [], [])
	var t := Train.new("T", 400.0)
	t.path = [{edge = "BB_CC_U1", dir = -1}, {edge = "AA_BB_D1", dir = 1}]
	t.head_s = 1800.0     # 200 m past the joint, running to C
	var snap := Sound.RouteSnap.new(t, w.graph, 0.0)
	var under := f.under(snap)
	for i in 801:
		var back := i * .5
		var loc: Dictionary = snap.at(back)
		var on: Dictionary = f.deck_at(loc.edge, loc.s)
		var found := under.filter(func(u): return back >= u.from and back < u.to and back > u.lo + .01 and back < u.hi - .01)
		if found.size() > 1: return "One deck under a place, not %d" % found.size()
		var edge_near := under.any(func(u): return absf(back - u.lo) < .6 or absf(back - u.hi) < .6)
		if not edge_near and on.is_empty() != found.is_empty(): return "%.1f m back: %s by the edge, %s by the train" % [back, on, found]
	return true

## A rake runs over a 100 m girder bridge: heard from beside it, from the first coach and from
## the last, the roar is there while the wheels near the ear are on the deck.
func test_first_and_last_coach_hear_the_bridge_as_they_cross_it() -> Variant:
	var tree: SceneTree = Engine.get_main_loop()
	var world := RailWorld.new(); world.graph = TrackGraph.new()
	world.graph.add_node("A", Vector3.ZERO); world.graph.add_node("B", Vector3(4000, 0, 0)); world.graph.add_edge("L", "A", "B")
	var train := Train.new("OWN", Stock.length_of("icf", "express")); Stock.configure(train, "icf", "express")
	var game := Game.new(); game.train = train; game.audio_options = Prefs.new("user://test_structure_audio.cfg")
	tree.root.add_child(game)
	var ear := Ear.new(); tree.root.add_child(ear)
	var node := Audio.new(); node.game = game; tree.root.add_child(node); node.set_process(false)
	node.field.edges = {"L": [{a = 2000.0, b = 2100.0, from = 2000.0, to = 2100.0, kind = Field.GIRDER, span = 100.0}]}; node.field.ready = true
	world.place_train(train, "L", 1900.0, 1); train.speed = 25.0
	var sound := Sound.new(); sound.game = game; tree.root.add_child(sound); sound.set_process(false)
	var motion := Motion.new(train, world.graph); sound.motion = motion
	sound.setup(train, world, ear, Stock.sound_axles("icf", false, "express"))
	sound.listener_owner = sound
	game.train_audio[train.id] = sound
	var trouble := ""
	for back in [30.0, train.length - 30.0]:
		ear.mode = 3
		var heard := []
		for step in 160:
			train.head_s = 1900.0 + step * 5.0
			sound._snap = null
			ear.global_position = Vector3(train.head_s - back, 2.6, 2.0)
			sound._ear = {position = ear.global_position, forward = Vector3.RIGHT, up = Vector3.UP}
			for k in 6: node._update(.05)
			heard.append(Vector2(ear.global_position.x, node.levels[Field.GIRDER].length()))
		# Loud (within 6 dB of its loudest) while this coach is on the bridge; far down once it is
		# well away, though the rest of the train is still crossing.
		var most: float = heard.map(func(h): return h.y).max()
		var loud := heard.filter(func(h): return h.y > most * .5)
		if most < .05: trouble = "Nothing heard %.0f m back" % back; break
		if loud[0].x < 1975 or loud[0].x > 2015 or loud[-1].x < 2085 or loud[-1].x > 2125: trouble = "%.0f m back it is loud from %.0f to %.0f (the bridge: 2000 to 2100)" % [back, loud[0].x, loud[-1].x]; break
		if heard.any(func(h): return absf(h.x - 2050.0) > 150.0 and h.y > most * .16): trouble = "%.0f m back it is still loud 100 m past the bridge" % back; break
	# Off the bridge altogether: silent, its players stopped.
	if trouble.is_empty():
		train.head_s = 3500.0; sound._snap = null
		for k in 60: node._update(.05)
		if node.levels[Field.GIRDER] != Vector2.ZERO or node._beds[0][0].playing: trouble = "Off the bridge the roar stops"
	# In the reference mix, nothing.
	if trouble.is_empty():
		game.audio_options.reference = true
		if node.level() != 0.0: trouble = "The approved track reference has no bridges in it"
	for n in [sound, node, ear, game]: n.free()
	return true if trouble.is_empty() else trouble

func test_the_bank_loops_and_starts_with_the_clack() -> Variant:
	for kind in Audio.BEDS:
		for side in ["left", "right"]:
			var bed := Audio.stream("%s-%s" % [kind, side], true)
			if bed.loop_mode != AudioStreamWAV.LOOP_FORWARD or bed.loop_end < SoundLoop.frames(bed) - 2: return kind + " loops whole"
	for name in ["boom-0", "boom-1", "boom-2", "boom-3", "thud-0", "thud-1", "thud-2"]:
		for side in 2:
			var hit := Audio.stream(name + ["-left", "-right"][side])
			if hit.format != AudioStreamWAV.FORMAT_16_BITS or not hit.stereo: return name + " is stored plain (its lead is added at load)"
			var from := roundi((Audio.Data.PAD + Audio.Data.KERNEL_LEAD) * hit.mix_rate)
			for i in 20:
				if hit.data.decode_s16((from - 1 - i) * 4 + side * 2) != 0: return name + " begins before its clack"
			var most := 0; var other := 0
			for i in 800:
				most = maxi(most, absi(hit.data.decode_s16((from + i) * 4 + side * 2))); other = maxi(other, absi(hit.data.decode_s16((from + i) * 4 + (1 - side) * 2)))
			if most < 8000 or other > 1: return name + " is on its own side, at once"
	return true

func test_the_surroundings_throw_back_less_than_a_tunnel() -> Variant:
	var open := {inside = false, exposure = 1.0}
	for layer in ["track", "wind"]:
		var plain := Space.response(open, true, layer).x
		var most := Space.response(open.merged({reflect = Audio.MOST_DB}), true, layer).x
		var bore := Space.response(open.merged({tunnel = 1.0}), true, layer).x
		if most <= plain * 1.2: return layer + " is thrown back"
		if most > bore * 1.06: return layer + " is no louder than in a bore"
		if Space.response(open.merged({reflect = 0.0}), true, layer) != Space.response(open, true, layer): return "Nothing near, nothing changed"
	if Space.response(open.merged({reflect = 4.0}), true, "traction") != Space.response(open, true, "traction"): return "Only the track and the wind"
	return true

func test_it_has_a_level_and_a_mute_of_its_own() -> Variant:
	const Menu := preload("res://game/audio_menu.gd")
	if not "structures" in Prefs.DETAILS or not Menu.NAMES.has("structures") or not Menu.DETAILS.has("structures") or not "structures" in Menu.DETAIL_ORDER: return "In the mixer"
	return true if Menu.GROUPS.any(func(g): return "structures" in g.keys) else "In a group of the mixer"

class CountedDecks extends "res://game/structure_audio.gd":
	var asked := 0
	func _train(_sound, _master: float) -> float:
		asked += 1
		_targets[0] += Vector2(.25, .5)
		return .75

class FarSound:
	var _pending_frames := 0

## A far train's decks are worked out on the frames its own sound is, and kept between them.
func test_a_far_trains_decks_keep_their_level_between_its_updates() -> Variant:
	var decks := CountedDecks.new()
	var sound := FarSound.new()
	var heard := []
	for pending in [0, 1, 0]:
		sound._pending_frames = pending
		decks._targets[0] = Vector2.ZERO
		heard.append(decks._of("A", sound, 1.0))
		if decks._targets[0] != Vector2(.25, .5): decks.free(); return "the deck's level dropped out with %d frames pending" % pending
	var asked: int = decks.asked
	decks.free()
	if heard != [.75, .75, .75]: return "the sums differ: %s" % [heard]
	return true if asked == 2 else "worked out %d times, not 2" % asked

## The packaged game carries only the data files named in the export preset.
func test_the_road_bridges_are_packed_with_the_game() -> Variant:
	var preset := FileAccess.get_file_as_string("res://export_presets.cfg")
	return true if Field.OVERBRIDGES.trim_prefix("res://") in preset else "export_presets.cfg leaves out " + Field.OVERBRIDGES
