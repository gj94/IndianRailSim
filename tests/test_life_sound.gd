extends RefCounted
## The sound of an inhabited railway (13 December 2026, docs/life-sound.md): vendors and the
## crowd at a platform, a crossing's bell and horns, the lineside's birds, dogs and villages,
## fellow passengers in a coach. Presentation only. Runs the node by hand (`manual`): the
## test says where the listener is and what is around; no game, no cameras.
const Life := preload("res://game/life_sound.gd")
const Prefs := preload("res://game/audio_preferences.gd")
const Menu := preload("res://game/audio_menu.gd")
const Gates := preload("res://game/level_crossing_view.gd")
const DT := 1.0 / 60.0

func _node() -> Node:
	var node: Node = Life.new()
	node.manual = true
	(Engine.get_main_loop() as SceneTree).root.add_child(node)
	# Nothing by chance from the lineside unless a test asks: in a bore.
	node.ctx.tunnel = 1.0
	return node

func _run(node: Node, seconds: float) -> void:
	for i in int(seconds / DT): node._frame(DT)

func _done(node: Node) -> void:
	if is_instance_valid(node): node.queue_free()

func _playing(node: Node) -> int:
	var n := 0
	for child in node.get_children():
		if (child is AudioStreamPlayer or child is AudioStreamPlayer3D) and child.playing: n += 1
	return n

func _kinds(node: Node) -> Dictionary:
	var seen := {}
	for row: Dictionary in node.log: seen[row.kind] = int(seen.get(row.kind, 0)) + 1
	return seen

## A station with a train standing 4 m from the listener, who is on the platform.
func _at_station(node: Node, hour: float, tamil: bool = false) -> void:
	node.ctx.tunnel = 0.0
	node.ctx.hour = hour
	node.ctx.ear = Vector3(1000, 12, 2000)
	node.ctx.station = {code = "TST", tamil = tamil, platforms = 4, sites = [Vector3(1004, 15, 2000), Vector3(1004, 15, 2060), Vector3(1004, 15, 1940)]}
	node.ctx.standing = [{id = "T1", at = Vector3(996, 10, 2010), axis = Vector3(0, 0, 1), across = Vector3(1, 0, 0), side = 1.0, distance = 10.0, hauled = true}]

func test_bank_is_on_disk_small_and_levelled() -> Variant:
	var bank: Dictionary = Life.bank()
	if bank.is_empty(): return "assets/sounds/life/bank.json loads"
	var bytes := 0
	for name: String in bank.files:
		var info: Dictionary = bank.files[name]
		if not ResourceLoader.exists(Life.ROOT + name + ".wav"): return name + ".wav is imported"
		bytes += int(info.bytes)
		if absf(float(info.active_db) + 20.0) > 1.5: return "%s is levelled to -20 dBFS over its sounding part (%.1f)" % [name, info.active_db]
		if float(info.peak_db) > -1.0: return "%s does not clip (%.1f)" % [name, info.peak_db]
	if bytes > 25 * 1000 * 1000: return "the bank is under 25 MB (%d bytes)" % bytes
	for group in ["song", "kite", "rooster", "cow", "goat", "say", "wings", "crow", "koel", "dog", "sparrows", "pigeons", "horn-small", "horn-car", "horn-big", "trolley", "glass", "whistle", "phone", "baby", "cough", "cooker", "kids", "shout-ml", "shout-ta"]:
		if (bank.groups.get(group, []) as Array).is_empty(): return "the bank has the group " + group
	for name in ["crickets", "melam", "crossing-bell", "idle-bike", "idle-auto", "idle-bus", "tube-hum", "fan", "snore", "loudspeaker-melody", "babble-platform", "babble-crowd", "babble-coach"]:
		if not bool(bank.files.get(name, {}).get("loop", false)): return name + " is a loop"
	for lang in ["ml", "ta"]:
		var vendors: Array = bank.vendors.get(lang, [])
		if vendors.size() < 3: return "at least three vendors call in " + lang
		for v: Dictionary in vendors:
			if (v.takes as Array).is_empty(): return "every vendor has a take"
			for take: String in v.takes:
				if not bank.files.has(take): return "a vendor's take is in the bank: " + take
	return true

func test_twelve_players_and_no_more() -> Variant:
	var node := _node()
	var players := 0
	for child in node.get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer3D: players += 1
	_done(node)
	if players != Life.VOICES or Life.VOICES > 12: return "twelve players are made, once (%d)" % players
	return true

func test_off_switch_is_read_once() -> Variant:
	# Not set in the test run: on. The game adds the node only when it is (main.gd).
	var on: bool = OS.get_environment("TRAIN_GAME_NO_LIFE_SOUND").is_empty() and (Life.DEFAULT_ON or OS.get_environment("TRAIN_GAME_LIFE_SOUND") == "1")
	if Life.enabled != on: return "TRAIN_GAME_NO_LIFE_SOUND switches it off (and TRAIN_GAME_LIFE_SOUND on, where it is off by default)"
	var source := FileAccess.get_file_as_string("res://game/main.gd")
	if not "life_sound.gd\").enabled" in source: return "main.gd adds the node only when it is enabled"
	return true

func test_nothing_sounds_with_nothing_around() -> Variant:
	var node := _node()
	_run(node, 30.0)
	var playing := _playing(node)
	_done(node)
	return true if playing == 0 and node.log.is_empty() else "in a bore, away from everything, nothing plays (%d playing)" % playing

func test_vendors_walk_past_a_standing_train_calling() -> Variant:
	var node := _node()
	_at_station(node, 9.0)
	var nearest := INF; var farthest := 0.0; var calls := 0; var last := -1.0
	for i in int(90.0 / DT):
		node._frame(DT)
		for s: Dictionary in node._shots:
			if str(s.kind) == "call" and node._clock < float(s.until):
				var d: float = (s.player.global_position as Vector3).distance_to(node.ctx.ear - node.ctx.origin)
				nearest = minf(nearest, d); farthest = maxf(farthest, d)
	for row: Dictionary in node.log:
		if row.kind == "call": calls += 1
	var crowd: float = node.gains.crowd
	var murmur: float = node.gains.murmur
	_done(node)
	if calls < 4: return "a vendor calls every few seconds beside a standing train by day (%d calls in 90 s)" % calls
	if nearest > 8.0 or farthest < 18.0: return "the call comes up to the listener and goes away again (%.1f .. %.1f m)" % [nearest, farthest]
	if crowd < .3 or murmur <= 0.0: return "the crowd is heard with a train standing (%.2f, %.2f)" % [crowd, murmur]
	return true

class Seller:
	extends RefCounted
	var role := "tea"
	var pos := Vector3.ZERO
	var person_seed := .37

func test_the_platforms_own_sellers_do_the_calling() -> Variant:
	# Where the platform draws its sellers (docs/platform-life.md), the calls come from them.
	var station := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(station)
	station.global_position = Vector3(1000, 10, 2000)
	var tea := Seller.new(); tea.pos = Vector3(3, 0, 12)
	var snack := Seller.new(); snack.role = "snack"; snack.pos = Vector3(3, 0, -20); snack.person_seed = .81
	var node := _node()
	_at_station(node, 9.0)
	node.ctx.has_sellers = true
	node.ctx.sellers = [{node = station, actor = tea, role = "tea", seed = tea.person_seed}, {node = station, actor = snack, role = "snack", seed = snack.person_seed}]
	var wrong := ""; var calls := 0
	for i in int(60.0 / DT):
		tea.pos.z -= DT * 1.1
		node._frame(DT)
		for s: Dictionary in node._shots:
			if str(s.kind) != "call" or node._clock >= float(s.until): continue
			var at: Vector3 = s.player.global_position
			var d_tea := at.distance_to(station.global_transform * tea.pos + Vector3(0, 1.5, 0))
			var d_snack := at.distance_to(station.global_transform * snack.pos + Vector3(0, 1.5, 0))
			if minf(d_tea, d_snack) > .5: wrong = "a call is where its seller is (%.1f m off)" % minf(d_tea, d_snack)
	var names := {}
	for row: Dictionary in node.log:
		if row.kind == "call": calls += 1; names[row.name] = true
	var tea_takes := []; var other := []
	for v: Dictionary in Life.bank().vendors.ml:
		if v.tea: tea_takes.append_array(v.takes)
		else: other.append_array(v.takes)
	var has_tea := false; var has_snack := false
	for name in names:
		if name in tea_takes: has_tea = true
		if name in other: has_snack = true
	# The sellers leave (the station goes to sleep): the voices stop with them.
	node.ctx.sellers = []
	_run(node, 8.0)
	var left: int = node._vendors.size()
	station.queue_free(); _done(node)
	if not wrong.is_empty(): return wrong
	if calls < 6 or not has_tea or not has_snack: return "the tea man calls tea and the snack man his snacks (%d calls: %s)" % [calls, str(names.keys())]
	if left != 0: return "no seller, no voice"
	return true

func test_what_is_sold_goes_by_the_hour() -> Variant:
	if Life.sold_at("paper", 15.0) or not Life.sold_at("paper", 7.0): return "newspapers in the morning"
	if Life.sold_at("meals", 7.0) or not Life.sold_at("meals", 12.5) or not Life.sold_at("meals", 20.0): return "meals at meal times"
	if Life.sold_at("nuts", 8.0) or not Life.sold_at("nuts", 18.0): return "roasted nuts from the afternoon"
	if not Life.sold_at("tea", 3.0) or not Life.sold_at("snacks", 16.0) or not Life.sold_at("water", 13.0): return "tea, snacks and water all day"
	var node := _node()
	_at_station(node, 7.5)
	_run(node, 240.0)
	var wrong := ""
	for row: Dictionary in node.log:
		if row.kind == "call" and ("biriyani" in str(row.name) or "kadala" in str(row.name)): wrong = row.name
	_done(node)
	return true if wrong.is_empty() else "nobody calls meals or nuts at half past seven in the morning: " + wrong

func test_tamil_stations_call_in_tamil() -> Variant:
	var node := _node()
	_at_station(node, 9.0, true)
	_run(node, 60.0)
	var names := []
	for row: Dictionary in node.log:
		if row.kind == "call": names.append(row.name)
	_done(node)
	if names.is_empty(): return "vendors call at a Tamil station"
	var tamil := []
	for v: Dictionary in Life.bank().vendors.ta: tamil.append_array(v.takes)
	for name in names:
		if name not in tamil: return "a Tamil station's vendors call in Tamil: " + str(name)
	return true

func test_the_platform_is_quiet_at_night() -> Variant:
	var day := Life.busy_of(9.0, 4, 1, false)
	var night := Life.busy_of(2.0, 4, 1, false)
	var empty := Life.busy_of(9.0, 4, 0, false)
	var due := Life.busy_of(9.0, 4, 0, true)
	if not (night < day * .25 and empty < due and due < day): return "the crowd grows as a train is due and when it stands, and thins at night (%.2f %.2f %.2f %.2f)" % [night, empty, due, day]
	var node := _node()
	_at_station(node, 2.0)
	_run(node, 120.0)
	var seen := _kinds(node)
	var crowd: float = node.gains.crowd
	_done(node)
	if seen.has("call") or seen.has("crow") or seen.has("sparrows") or seen.has("trolley"): return "no vendors, birds or trolleys at two in the morning: " + str(seen)
	if not seen.has("hum"): return "the tube lights hum at night"
	if not seen.has("crickets"): return "crickets on a dry night"
	if crowd > .1: return "hardly a crowd at night (%.2f)" % crowd
	return true

func test_the_guard_whistles_a_hauled_train_away() -> Variant:
	var node := _node()
	_at_station(node, 9.0)
	node.ctx.standing = []
	node.ctx.started = [{tail = Vector3(996, 10, 2100), hauled = true}, {tail = Vector3(990, 10, 2100), hauled = false}]
	_run(node, .6)
	var seen := _kinds(node)
	_done(node)
	return true if int(seen.get("whistle", 0)) == 1 else "one whistle for the locomotive-hauled train starting away, none for the unit: " + str(seen)

func test_a_closed_crossing_rings_and_the_traffic_hoots() -> Variant:
	var node := _node()
	node.ctx.tunnel = 0.0; node.ctx.hour = 10.0
	node.ctx.ear = Vector3(5000, 10, 5000)
	node.ctx.velocity = Vector3(0, 0, 25.0)
	node.ctx.crossing = {point = Vector3(5004, 10, 5100), road = Vector3(1, 0, 0), state = Gates.STATE_CLOSED, traffic = 1.0}
	node._due.cell = 1.0e9
	_run(node, 1.0)
	var bell = null
	for s: Dictionary in node._placed:
		if str(s.key) == "bell" and s.player.playing: bell = s
	if bell == null: _done(node); return "the bell rings while the gates are shut"
	# Coming up to it the bell is sharp; past it, flat.
	if not bell.player.pitch_scale > 1.03: _done(node); return "the bell's pitch rises as the train runs up to it (%.3f)" % bell.player.pitch_scale
	node.ctx.ear = Vector3(5000, 10, 5200)
	_run(node, .3)
	if not bell.player.pitch_scale < .97: _done(node); return "and falls once past it (%.3f)" % bell.player.pitch_scale
	node.ctx.velocity = Vector3.ZERO
	_run(node, 45.0)
	var horns := int(_kinds(node).get("horn", 0)) + int(_kinds(node).get("cycle", 0))
	if horns < 2: _done(node); return "waiting traffic hoots now and then (%d in 45 s)" % horns
	var before: int = node.log.size()
	node.ctx.crossing.state = Gates.STATE_OPEN
	_run(node, 6.0)
	var rush := 0
	for i in range(before, node.log.size()):
		if node.log[i].kind in ["horn", "cycle"]: rush += 1
	var ringing := false
	for s: Dictionary in node._placed:
		if str(s.key) == "bell" and s.player.playing: ringing = true
	_done(node)
	if ringing: return "the bell stops when the gates open"
	if rush < 2: return "a burst of horns as the gates open (%d)" % rush
	# Another, open crossing becoming the nearest is not gates opening: no burst.
	node = _node()
	node.ctx.tunnel = 0.0; node.ctx.hour = 10.0; node._due.cell = 1.0e9
	node.ctx.ear = Vector3(5000, 10, 5000)
	node.ctx.crossing = {point = Vector3(5004, 10, 5020), road = Vector3(1, 0, 0), state = Gates.STATE_CLOSED, traffic = 1.0}
	_run(node, 2.0)
	var mark: int = node.log.size()
	node.ctx.crossing = {point = Vector3(5004, 10, 4900), road = Vector3(1, 0, 0), state = Gates.STATE_OPEN, traffic = 1.0}
	_run(node, 6.0)
	var burst := 0
	for i in range(mark, node.log.size()):
		if node.log[i].kind in ["horn", "cycle"]: burst += 1
	_done(node)
	if burst > 0: return "no burst of horns when another, open crossing is the nearest (%d)" % burst
	return true

func test_small_birds_sing_at_first_light() -> Variant:
	if not (Life.song_of(6.2) > .9 and Life.song_of(12.0) < .2 and Life.song_of(12.0) > 0.0 and Life.song_of(18.0) > .3 and Life.song_of(23.0) == 0.0): return "song is full at dawn, a little by day, some at dusk, none at night"
	var counts := {}
	for hour in [6.2, 12.0, 23.0]:
		var node := _node()
		node.ctx.tunnel = 0.0; node.ctx.hour = hour; node._due.cell = 1.0e9
		_run(node, 120.0)
		counts[hour] = int(_kinds(node).get("song", 0))
		_done(node)
	if not (counts[6.2] >= 8 and counts[12.0] >= 1 and counts[12.0] < counts[6.2] and counts[23.0] == 0): return "many phrases at dawn, a few by day, none at night: " + str(counts)
	# Not from a train at speed.
	var fast := _node()
	fast.ctx.tunnel = 0.0; fast.ctx.hour = 6.2; fast._due.cell = 1.0e9; fast.ctx.velocity = Vector3(0, 0, 25.0)
	_run(fast, 60.0)
	var heard := int(_kinds(fast).get("song", 0))
	_done(fast)
	return true if heard == 0 else "no birdsong started from a train at 90 km/h (%d)" % heard

func test_the_bell_takes_a_player_from_a_lesser_loop() -> Variant:
	# At night at a station the two placed loops are the tube lights and the crickets; when a
	# crossing beside it shuts, its bell and the waiting engine take their players.
	var node := _node()
	_at_station(node, 2.0)
	node.ctx.standing = []
	_run(node, 4.0)
	var before := {}
	for s: Dictionary in node._placed: before[str(s.key)] = true
	node.ctx.crossing = {point = Vector3(1010, 12, 2030), road = Vector3(1, 0, 0), state = Gates.STATE_CLOSED, traffic = 1.0}
	_run(node, 5.0)
	var after := {}
	for s: Dictionary in node._placed: after[str(s.key)] = true
	_done(node)
	if not (before.has("hum") and before.has("crickets")): return "tube lights and crickets at a station at night: " + str(before.keys())
	if not after.has("bell"): return "the bell gets a player within a few seconds: " + str(after.keys())
	return true

func test_the_lineside_by_day_and_by_night() -> Variant:
	# By place alone, and the same every time.
	var silent := 0; var kinds := {}
	for x in 40:
		for z in 40:
			var a := Life.cell_sound(Vector2i(x - 20, z - 20))
			var b := Life.cell_sound(Vector2i(x - 20, z - 20))
			if a.kind != b.kind or a.at != b.at: return "a cell's sound is fixed by its place"
			if str(a.kind).is_empty(): silent += 1
			else: kinds[a.kind] = true
	if silent < 300 or silent > 500: return "about a quarter of the cells are silent (%d of 1600)" % silent
	for kind in ["crow", "dog", "kids", "koel", "cooker", "cycle", "temple", "church", "melody", "melam", "rooster", "cow", "goat", "kite"]:
		if not kinds.has(kind): return "some cell has a " + kind
	if Life.cell_plays("crow", 23.0, 0.0, 20.0) or not Life.cell_plays("crow", 10.0, 0.0, 20.0): return "crows by day only"
	if Life.cell_plays("kids", 10.0, 0.0, 0.0) or not Life.cell_plays("kids", 10.0, 0.0, 20.0) or Life.cell_plays("kids", 21.0, 0.0, 20.0): return "children shout at a passing train, by day"
	if Life.cell_plays("crow", 10.0, .8, 20.0): return "no crows in a downpour"
	if not Life.cell_plays("dog", 2.0, 0.0, 0.0): return "a dog at night"
	# The tune and the drums nobody has heard are played only when asked for.
	if Life.cell_plays("melody", 7.0, 0.0, 0.0) != Life.extras or Life.cell_plays("melam", 19.0, 0.0, 0.0) != Life.extras: return "the loudspeaker's tune and the festival drums wait for TRAIN_GAME_LIFE_SOUND_EXTRAS"
	if Life.extras != (OS.get_environment("TRAIN_GAME_LIFE_SOUND_EXTRAS") == "1"): return "TRAIN_GAME_LIFE_SOUND_EXTRAS switches the extras on"
	if Life.cell_plays("rooster", 14.0, 0.0, 0.0) or not Life.cell_plays("rooster", 5.5, 0.0, 0.0): return "the cock crows at first light"
	if Life.cell_plays("temple", 13.0, 0.0, 0.0) or not Life.cell_plays("temple", 6.0, 0.0, 0.0): return "the temple's bell morning and evening"
	# Riding along the line by day something is heard now and then; in a sealed coach, muffled.
	var node := _node()
	node.ctx.tunnel = 0.0; node.ctx.hour = 9.5
	node.ctx.velocity = Vector3(0, 0, 25.0)
	for i in int(120.0 / DT):
		node.ctx.ear = Vector3(300.0, 10.0, i * DT * 25.0)
		node._frame(DT)
	var seen := _kinds(node)
	var count: int = node.log.size()
	_done(node)
	if count < 3 or count > 30: return "now and then, not all the time: %d sounds in two minutes at 90 km/h: %s" % [count, str(seen)]
	return true

func test_a_closed_coach_muffles_the_world_outside() -> Variant:
	var open := Life.shell_of({inside = false})
	var sealed := Life.shell_of({inside = true, exposure = .04, model = "lhb_3a", position = Vector3.ZERO})
	var window := Life.shell_of({inside = true, exposure = .74, model = "icf_sl", position = Vector3.ZERO})
	if open.x != 1.0 or sealed.x > .3 or sealed.y > 3000.0: return "an AC coach lets little in, and dull (%.2f, %.0f Hz)" % [sealed.x, sealed.y]
	if window.x < .6: return "an open window lets most of it in (%.2f)" % window.x
	var node := _node()
	node.ctx.shell = sealed
	_run(node, .5)
	var bus := AudioServer.get_bus_index(Life.BUS_OUT)
	var db := AudioServer.get_bus_volume_db(bus)
	_done(node)
	return true if db < -10.0 else "the outside bus is turned down in a closed coach (%.1f dB)" % db

func test_inside_a_coach() -> Variant:
	var car := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(car)
	car.global_position = Vector3(50, 0, 0)
	var node := _node()
	node.ctx.hour = 11.0
	node.ctx.coach = {car = car, local = Vector3(.9, 1.2, 2.0), open = true, speed = 25.0}
	for key in ["cough", "phone", "aisle"]: node._due[key] = 1.0
	_run(node, 20.0)
	var seen := _kinds(node)
	var talk_open: float = node._beds.talk.volume_db
	if not node._beds.talk.playing or not node._beds.fan.playing: car.queue_free(); _done(node); return "a sleeper coach by day: people talking, the fans turning"
	if not seen.has("aisle") or not seen.has("cough") or not seen.has("say"): car.queue_free(); _done(node); return "a vendor comes through, someone coughs, a neighbour speaks: " + str(seen)
	# What is in the coach rides with it.
	car.global_position = Vector3(500, 0, 80)
	node._due.phone = 0.0
	_run(node, 1.0)
	var rides := true; var any := false
	for s: Dictionary in node._shots:
		if s.car != null and node._clock < float(s.until):
			any = true
			if (s.player.global_position as Vector3).distance_to(car.to_global(s.local)) > .01: rides = false
	if not any or not rides: car.queue_free(); _done(node); return "a sound inside the coach moves with the coach"
	# Air-conditioned: no fans, quieter talk.
	node.ctx.coach.open = false
	_run(node, 6.0)
	var talk_ac: float = node._beds.talk.volume_db
	if node._beds.fan.playing or talk_ac > talk_open - 6.0: car.queue_free(); _done(node); return "an AC coach has no fans and quieter talk (%.1f against %.1f dB)" % [talk_ac, talk_open]
	# Night: hardly any talk, someone snoring.
	node.ctx.coach.open = true; node.ctx.hour = 1.5
	_run(node, 8.0)
	var snoring := false
	for s: Dictionary in node._placed:
		if str(s.key) == "snore" and s.player.playing: snoring = true
	var talk_night: float = node._beds.talk.volume_db
	car.queue_free(); _done(node)
	if not snoring or talk_night > talk_open - 10.0: return "at night someone snores and the talk is nearly gone (%.1f against %.1f dB)" % [talk_night, talk_open]
	return true

func test_it_drops_under_an_announcement() -> Variant:
	var node := _node()
	_at_station(node, 9.0)
	_run(node, 3.0)
	var bus := AudioServer.get_bus_index(Life.BUS)
	var before := AudioServer.get_bus_volume_db(bus)
	node.ctx.announcing = true
	_run(node, 1.5)
	var under := AudioServer.get_bus_volume_db(bus)
	node.ctx.announcing = false
	_run(node, 1.5)
	var after := AudioServer.get_bus_volume_db(bus)
	_done(node)
	if absf(before) > .01 or under > Life.DUCK_DB + .5 or absf(after) > .01: return "everything drops %.0f dB under an announcement and comes back (%.1f, %.1f, %.1f)" % [Life.DUCK_DB, before, under, after]
	return true

func test_never_more_than_twelve_voices_and_cheap() -> Variant:
	var car := Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(car)
	var node := _node()
	_at_station(node, 9.0)
	node.ctx.crossing = {point = Vector3(1030, 12, 2040), road = Vector3(1, 0, 0), state = Gates.STATE_CLOSED, traffic = 1.0}
	node.ctx.coach = {car = car, local = Vector3(.9, 1.2, 2.0), open = true, speed = 0.0}
	var total := 0; var worst := 0; var frames := 0
	for i in int(180.0 / DT):
		# Everything due all the time: the worst the rules can ask for.
		if i % 30 == 0:
			for key in node._due: node._due[key] = 0.0
		var began := Time.get_ticks_usec()
		node._frame(DT)
		var took := Time.get_ticks_usec() - began
		total += took; worst = maxi(worst, took); frames += 1
	var most: int = node.most_voices
	var playing := _playing(node)
	car.queue_free(); _done(node)
	if most > 12 or playing > 12: return "at most twelve voices (%d)" % most
	var mean := total * .001 / frames
	print("life sound, everything at once: %.4f ms a frame, worst %.3f ms, most voices %d" % [mean, worst * .001, most])
	# The budget is 0.10 ms a frame; a busy test machine gets some slack.
	if mean > .10: return "under 0.10 ms a frame with everything at once (%.4f ms)" % mean
	return true

func test_the_mixer_has_its_three_levels() -> Variant:
	for key in ["life", "life_line", "life_coach"]:
		if key not in Prefs.DETAILS: return key + " is saved with the mix"
		if not Menu.NAMES.has(key) or not Menu.DETAILS.has(key): return key + " has a name and a description in the mixer"
		if key not in Menu.GROUPS[0].keys: return key + " is listed under Overall"
	var path := "user://test_life_sound_mix.cfg"
	var prefs = Prefs.new(path)
	prefs.levels.life_line = -12.0; prefs.muted.life_coach = true
	prefs.save()
	var again = Prefs.new(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if again.levels.life_line != -12.0 or not again.muted.life_coach or again.gain("life") != 1.0: return "the three levels are saved and read back"
	# A muted group starts nothing.
	var node := _node()
	node.ctx.tunnel = 0.0; node.ctx.hour = 10.0
	node.ctx.crossing = {point = Vector3(10, 0, 30), road = Vector3(1, 0, 0), state = Gates.STATE_CLOSED, traffic = 1.0}
	node._levels.life_line = 0.0
	node._due.cell = 1.0e9
	_run(node, 30.0)
	var playing := _playing(node)
	_done(node)
	return true if playing == 0 else "with Lineside life muted a closed crossing is silent (%d playing)" % playing
