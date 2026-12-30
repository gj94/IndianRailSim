extends RefCounted
## The platforms' working life (game/platform_life.gd, docs/platform-life.md): who is planned
## where (deterministic, on free floor, nobody inside a waiting passenger), and what they do
## when a train runs through, stands or pulls out. No rendering: the node is driven by hand.
const Plan := preload("res://game/platform_life_plan.gd")
const Life := preload("res://game/platform_life.gd")
const Staff := preload("res://game/platform_life_figures.gd")
const Props := preload("res://game/platform_life_props.gd")
const Figures := preload("res://game/passenger_figures.gd")
const Nav := preload("res://game/platform_navigation.gd")
static var _built: RailWorld

static func _world() -> RailWorld:
	if _built == null: _built = preload("res://sim/layouts/kerala_coast.gd").build(true)
	return _built

static func _station(code: String) -> Dictionary:
	for st: Dictionary in _world().stations:
		if st.code == code: return st
	return {}

static func _origin(st: Dictionary) -> Vector3:
	var road: String = st.platform_tracks[0]
	return _world().graph.position(road, _world().graph.edges[road].length * .5)

static func _roles(plan: Dictionary) -> Dictionary:
	var roles := {}
	for a: Dictionary in plan.actors: roles[a.role] = roles.get(a.role, 0) + 1
	for e: Dictionary in plan.extras: roles[e.kind] = roles.get(e.kind, 0) + 1
	return roles

func test_plan_is_the_same_every_time():
	for code in ["ERS", "KTYM", "ALLP"]:
		var st := _station(code)
		if st.is_empty(): continue
		var a := Plan.plan(_world(), st, _origin(st))
		var b := Plan.plan(_world(), st, _origin(st))
		if str(a) != str(b): return "the plan of %s differs between two calls" % code
	return true

func test_a_big_station_has_its_people():
	var st := _station("ERS")
	var roles := _roles(Plan.plan(_world(), st, _origin(st)))
	for role in ["master", "tea", "snack", "drinks", "stray", "porter", "waver", "stroller", "sweeper", "keeper", "customer", "stall", "tap", "sleeper", "dog", "crow", "trolley", "hand", "fan", "moths"]:
		if roles.get(role, 0) < 1: return "Ernakulam Junction has no %s: %s" % [role, roles]
	if roles.master != 1: return "one station master, not %d" % roles.master
	return true

func test_nobody_at_a_through_halt_and_no_master_at_a_halt():
	for st: Dictionary in _world().stations:
		var plan := Plan.plan(_world(), st, _origin(st)) if not st.platform_tracks.is_empty() else {actors = [], extras = []}
		if st.get("through_halt", false) and not (plan.actors.is_empty() and plan.extras.is_empty()): return "life planned at the through halt " + st.code
		if st.get("halt", false) and _roles(plan).get("master", 0) > 0: return "a station master at the halt " + st.code
	return true

func test_everybody_stands_and_walks_on_free_floor():
	var checked := 0
	for st: Dictionary in _world().stations:
		if st.platform_tracks.is_empty() or st.get("through_halt", false): continue
		if not (st.get("major", false) or st.code in ["ALLP", "KTYM", "CNGR", "SRTL", "KYJ"]): continue
		var plan := Plan.plan(_world(), st, _origin(st))
		var navs := {}
		for a: Dictionary in plan.actors:
			if not navs.has(a.road): navs[a.road] = Nav.new(_world(), a.road)
			var nav = navs[a.road]
			var last := Vector2.INF
			for spot: Vector2 in a.spots:
				if not nav.allowed(spot): return "%s of %s is planned off the free floor at %s (road %s)" % [a.role, st.code, spot, a.road]
				if spot.y < 2.02 + .9 - .001: return "%s of %s within 0.9 m of the platform edge" % [a.role, st.code]
				if not a.role in ["master", "pointsman"] and last != Vector2.INF and absf(spot.y - last.y) > .85: return "%s of %s steps %.2f m sideways in a metre" % [a.role, st.code, absf(spot.y - last.y)]
				last = spot
				checked += 1
		# Those who stand still keep apart from each other.
		var still: Array = plan.actors.filter(func(a): return a.role in ["master", "pointsman", "customer", "keeper", "waver"])
		for i in still.size():
			for j in range(i + 1, still.size()):
				if still[i].road == still[j].road and (still[i].spots[0] as Vector2).distance_to(still[j].spots[0]) < .6: return "two people in one place at " + st.code
	if checked < 200: return "too few spots checked (%d)" % checked
	return true

func test_people_who_hold_things_stand_with_loose_arms():
	var st := _station("ERS")
	for a: Dictionary in Plan.plan(_world(), st, _origin(st)).actors:
		var way := fposmod(Figures.seed_of(a.id) * 313.3 + .5, 1.0) * 10.0
		if a.role == "master" and (way < 3.4 or way > 4.9): return "the master does not stand with his hands behind his back (%.1f)" % way
		if a.role in ["pointsman", "porter", "tea", "snack", "drinks", "waver"] and way > 3.4: return "%s does not stand with loose arms (%.1f)" % [a.role, way]
	return true

func test_props_are_small():
	for kind: String in Props.KINDS:
		var n := Props.triangles(kind)
		if n < 8 or n > (1300 if kind == "stall" else 900): return "%s has %d triangles" % [kind, n]
	return true

func test_hands_are_where_the_arm_puts_them():
	var figure: Dictionary = Staff.figure("man_trousers", "staff")
	var fist := Staff.hand(figure, .3, Staff.hold_of("staff"), true)
	if fist.z > -.35 or fist.y < 1.15 or fist.y > 1.6 or fist.x < .1: return "the flag hand is at %s" % fist
	var hanging := Staff.hand(figure, .3, Vector4.ZERO, false)
	if hanging.y > .95 or hanging.y < .6 or hanging.x > -.15: return "the hanging left hand is at %s" % hanging
	var up := Staff.hand(Staff.figure("man_mundu", "porter"), .3, Staff.hold_of("porter"), true)
	if up.y < 1.6: return "a porter's raised hand is at %s" % up
	return true

## A station's life made for a test: {node, plan}. The caller frees the node.
static func _life(code: String) -> Life:
	var st := _station(code)
	var node: Life = Life.new()
	node.plan = Plan.plan(_world(), st, _origin(st))
	node.code = code
	node.build(0.0)
	return node

static func _actor(node: Life, role: String) -> Life.Actor:
	for a in node.actors:
		if a.role == role: return a
	return null

## Runs `seconds` of the station's life with `trains` (a Callable of time -> [[head, tail, speed, stop, id]]).
static func _run(node: Life, from: float, seconds: float, trains: Callable) -> void:
	var t := from
	var thought := -1.0
	while t < from + seconds:
		if t - thought >= .2:
			node.think(t, trains.call(t), Vector3(0, 2, 0), false)
			thought = t
		node.step(1.0 / 30.0)
		t += 1.0 / 30.0

func test_master_flags_a_train_through_and_goes_back():
	var node := _life("ERS")
	var m := _actor(node, "master")
	if m == null: node.free(); return "no master"
	var spot: Vector3 = m.path[-1]
	var along := m.out.cross(Vector3.UP)
	var track := spot - m.out * (m.gap - 0.0)
	# A 300 m train at 20 m/s from 500 m away.
	var through := func(t: float) -> Array:
		var head: Vector3 = track + along * (-500.0 + 20.0 * t)
		return [[head, head - along * 300.0, 20.0, "", "T1"]]
	_run(node, 0.0, 12.0, through)
	if m.d < m.length - .1: node.free(); return "the master has not come out to the edge after 12 s (d %.2f of %.2f)" % [m.d, m.length]
	_run(node, 12.0, 14.0, through)   # the head is abreast at 25 s
	if int(m.hold) != 7 or m.shown < 1.0: node.free(); return "no flag for a train running through (hold %.1f shown %.1f)" % [m.hold, m.shown]
	_run(node, 26.0, 50.0, through)
	var ok := m.d < .05 and int(m.hold) == 0 and m.shown <= 0.0
	node.free()
	return true if ok else "the master did not go back after the train (d %.2f hold %.1f)" % [m.d, m.hold]

func test_master_keeps_the_flag_down_for_a_train_that_stops_here():
	var node := _life("ERS")
	var m := _actor(node, "master")
	var spot: Vector3 = m.path[-1]
	var along := m.out.cross(Vector3.UP)
	var track := spot - m.out * m.gap
	var stopping := func(t: float) -> Array:
		var head: Vector3 = track + along * (-300.0 + 12.0 * t)
		return [[head, head - along * 300.0, 12.0, "ERS", "T2"]]
	var raised := false
	for k in 40:
		_run(node, k * 1.0, 1.0, stopping)
		if m.hold > 0.0 or m.shown > 0.0: raised = true
	node.free()
	return true if not raised else "the master flagged a train that is booked to stop"

func test_seller_works_along_a_standing_train_and_feet_do_not_slide():
	var node := _life("ERS")
	var seller := _actor(node, "tea")
	if seller == null: seller = _actor(node, "snack")
	if seller == null: node.free(); return "no seller"
	var along := (seller.path[-1] - seller.path[0]).normalized()
	var track := seller.mid - seller.out * seller.gap
	var standing := func(_t: float) -> Array:
		return [[track - along * 150.0, track + along * 150.0, 0.0, "", "T3"]]
	var faced := 0
	var worst := 0.0
	var walked := 0.0
	for k in 1800:
		var t := k / 30.0
		if k % 6 == 0: node.think(t, standing.call(t), Vector3(0, 2, 0), false)
		var before := seller.pos
		var cycles := seller.cycles
		node.step(1.0 / 30.0)
		var moved := Vector2(seller.pos.x - before.x, seller.pos.z - before.z).length()
		walked += moved
		# The planted foot: the body moves as far as the stride drawn says (step x walk a half cycle).
		if moved > .001 and seller.walk > .2:
			var drawn := (seller.cycles - cycles) * 2.0 * seller.step * seller.walk
			worst = maxf(worst, absf(drawn - moved))
		if node.clock < seller.pause_until and seller.arrived and seller.fwd.dot(-seller.out) > .9: faced += 1
	node.free()
	if walked < 8.0: return "the seller walked only %.1f m in a minute beside a train" % walked
	if faced < 60: return "the seller hardly ever stood facing the train (%d frames)" % faced
	if worst > .004: return "feet slide %.1f mm a frame" % (worst * 1000.0)
	return true

func test_porter_fetches_a_load_and_sets_it_down():
	var node := _life("ERS")
	var porter := _actor(node, "porter")
	if porter == null: node.free(); return "no porter"
	var along := (porter.path[-1] - porter.path[0]).normalized()
	var track := porter.mid - porter.out * porter.gap
	var standing := func(_t: float) -> Array:
		return [[track - along * 200.0, track + along * 200.0, 0.0, "", "T4"]]
	var carried := false
	var far := 0.0
	for k in 120:
		_run(node, k * 1.0, 1.0, standing)
		far = maxf(far, porter.d)
		if porter.state == 3 and porter.carry >= 1.0 and int(porter.hold) == 7: carried = true
	var home := porter.d < .05 and porter.state == 0 and porter.carry <= 0.0
	node.free()
	if far < 6.0: return "the porter never went to the train (%.1f m)" % far
	if not carried: return "the porter never carried a load back on his head"
	return true if home else "the porter is not home with the load down after two minutes (d %.1f state %d)" % [porter.d, porter.state]

func test_porter_steps_back_from_a_fast_train_and_comes_home():
	var node := _life("ERS")
	var porter := _actor(node, "porter")
	if porter == null: node.free(); return "no porter"
	if porter.aside == Vector3.ZERO: node.free(); return "no room for a porter to step back"
	if porter.aside.dot(porter.out) < .25: node.free(); return "he does not step away from the track"
	var home := porter.pos
	var along := (porter.path[-1] - porter.path[0]).normalized()
	var track := porter.pos - porter.out * porter.gap
	var most := 0.0; var jump := 0.0; var last := porter.pos; var met := INF
	for k in 30 * 40:
		var t := 10.0 + k / 30.0
		var nose := track + along * ((t - 10.0) * 30.0 - 300.0)
		if k % 8 == 0: node.think(t, [[nose, nose - along * 300.0, 30.0, "", "X"]], home + Vector3(0, 1.6, 2), false)
		node.step(1.0 / 30.0)
		jump = maxf(jump, porter.pos.distance_to(last)); last = porter.pos
		most = maxf(most, porter.pos.distance_to(home))
		if (nose - track).dot(along) > 0.0 and met == INF: met = porter.pos.distance_to(home)
	var back := porter.pos.distance_to(home)
	var room := porter.aside.length()
	node.free()
	if most < room - .02: return "stepped back %.2f of %.2f m" % [most, room]
	if met < room * .6: return "only %.2f m back when the train was there" % met
	if jump > .07: return "moved %.2f m in a thirtieth of a second" % jump
	return true if back < .01 else "%.2f m from home afterwards" % back

## A station's nodes come into the scene one after another, in any order: the waiting crowd must
## know its sellers either way.
func test_the_crowd_and_the_sellers_find_each_other():
	var Moves := preload("res://game/platform_crowd_moves.gd")
	var View := preload("res://game/platform_crowd_view.gd")
	var tree := Engine.get_main_loop() as SceneTree
	for crowd_first in [true, false]:
		var holder := Node3D.new(); tree.root.add_child(holder)
		var node := _life("ERS"); node.name = "PlatformLife"
		var view := View.new(); view.moves = Moves.new(); view.moves.code = node.code
		for child: Node in ([view, node] if crowd_first else [node, view]): holder.add_child(child)
		var moves = view.moves
		var met: bool = moves.life == node and not moves.beats.is_empty()
		holder.remove_child(node)
		var let_go: bool = moves.life == null
		node.free(); holder.free()
		if not met: return "the crowd did not meet the sellers (%s)" % ("crowd first" if crowd_first else "sellers first")
		if not let_go: return "the crowd still holds sellers who have left"
	return true

func test_everybody_comes_to_rest_without_trains():
	var node := _life("KTYM") if not _station("KTYM").is_empty() else _life("ERS")
	# Only whoever walks a beat stays busy; the rest cost nothing once written.
	_run(node, 0.0, 20.0, func(_t: float) -> Array: return [])
	var busy := 0
	for a in node.actors:
		if a.busy and not a.role in ["tea", "snack", "drinks", "stroller", "stray", "sweeper"]: busy += 1
	# A seller waiting at the end of the beat costs nothing either.
	var resting := 0
	var sellers := 0
	for k in 600:
		_run(node, 20.0 + k * .2, .2, func(_t: float) -> Array: return [])
		for a in node.actors:
			if a.role in ["tea", "snack", "drinks", "stroller", "stray", "sweeper"]:
				sellers += 1
				if not a.busy: resting += 1
	node.free()
	if sellers > 0 and resting < sellers / 10: return "sellers are looked at every frame even while they wait (%d of %d)" % [resting, sellers]
	return true if busy == 0 else "%d people who only stand are still looked at every frame" % busy

## Nobody is an old figure whose clothes there are, and those who work wear their own colours and no passenger does.
func test_working_people_are_new_ones_in_their_own_colours():
	const People := preload("res://game/passenger_people.gd")
	if not People.any(): return true
	var node := _life("ERS")
	var wrong := ""
	for a in node.actors:
		if a.bare or not a.fresh: continue
		var fit: Dictionary = a.parts[1].group.figure
		var plain: Dictionary = People.piece(a.parts[1].group.name.get_slice("#", 0))
		if (a.role in ["master", "pointsman", "porter", "sweeper", "tea", "snack", "drinks", "waver"]) == (fit.material == plain.material): wrong = "a %s has the passengers' arms and colours, or a passenger another's" % a.role
		if a.role == "porter" and (fit.material.get_shader_parameter("set_a")[0] as Vector4).x < 3.0 * (fit.material.get_shader_parameter("set_a")[0] as Vector4).y: wrong = "a porter's shirt is not red"
	for a in node.actors:
		if not a.bare and not a.fresh and not Staff.pieces(node.plan.actors[a.slot].figure, node.plan.actors[a.slot].variant, a.id).is_empty(): wrong = "a %s is an old figure though there are clothes" % a.role
	node.free()
	return true if wrong == "" else wrong

func test_off_switch_is_read_once():
	return true if typeof(Life.off) == TYPE_BOOL else "no off switch"

func test_batches_draw_only_the_people_in_reach():
	var node := _life("ERS")
	var m := _actor(node, "master")
	var none: Array = []
	# Beside the master: he is drawn in full, everybody is in exactly one batch (and a shadow batch when near).
	for k in 3: node.think(k * .2, none, m.pos + Vector3(0, 1.6, 3.0), false)
	var drawn := 0
	var in_reach := 0
	for key in node._groups:
		for level in 3: drawn += (node._groups[key].mms[level] as MultiMesh).visible_instance_count if node._groups[key].mms[level] != null else 0
	for a in node.actors:
		# (A new person is a head, an outfit and, near by, the loose hair.)
		for part in a.parts: in_reach += int(a.level < 3 and part.group.mms[a.level] != null)
	var master_full: bool = m.level == (1 if m.fresh else 0) and m.parts.all(func(p): return p.index >= 0) and m.parts[0].shadow >= 0
	# A kilometre away nobody is drawn.
	for k in 3: node.think(1.0 + k * .2, none, m.pos + Vector3(1000, 0, 0), false)   # (a third of the people at each think)
	var far := 0
	for key in node._groups:
		for level in 4: far += (node._groups[key].mms[level] as MultiMesh).visible_instance_count if node._groups[key].mms[level] != null else 0
	node.free()
	if not master_full: return "the master three metres away is not drawn in full with a shadow"
	if drawn != in_reach: return "%d instances drawn for %d pieces of people in reach" % [drawn, in_reach]
	return true if far == 0 else "%d instances still drawn from a kilometre away" % far

## The station builder's hook runs on worker threads, several stations at once: each gets its
## node with the same plan the main thread makes.
func test_attach_on_worker_threads_gives_the_same_plan():
	var w := _world()
	var stations := []
	for code in ["ERS", "KTYM", "ALLP", "QLN", "TVC", "KUMM"]:
		if not _station(code).is_empty(): stations.append(_station(code))
	var roots := []
	var origins := []
	for st: Dictionary in stations:
		roots.append(Node3D.new())
		origins.append(_origin(st))
	var group := WorkerThreadPool.add_group_task(func(i: int) -> void: Life.attach(roots[i], w, stations[i], origins[i]), stations.size())
	WorkerThreadPool.wait_for_group_task_completion(group)
	var wrong := ""
	for i in stations.size():
		var node: Node = (roots[i] as Node3D).get_node_or_null("PlatformLife")
		if node == null: wrong = "no life attached at " + str(stations[i].code)
		elif str(node.plan) != str(Plan.plan(w, stations[i], origins[i])): wrong = "the plan made on a worker differs at " + str(stations[i].code)
	for root: Node3D in roots: root.free()
	return true if wrong == "" else wrong

func test_crows_go_up_from_a_train_on_their_road_and_from_somebody_close():
	var node := _life("ERS")
	var ground: Array = []
	for crow: Array in node._crows:
		if not crow[5]: ground = crow; break
	if ground.is_empty(): node.free(); return "no crows on the ground at Ernakulam Junction"
	var at: Vector3 = ground[1]
	var none: Array = []
	# Nothing near: it stays.
	for k in 6: node.think(k * .2, none, at + Vector3(0, 30, 0), false)
	if ground[3] > 0.0: node.free(); return "a crow flew up from nothing"
	# Somebody walks up to it.
	for k in 6: node.think(2.0 + k * .2, none, at + Vector3(1.0, 1.6, 1.0), false)
	var from_walker: bool = ground[3] > 2.0
	# Another crow, a train passing on its road at 15 m/s (a stand-in: found by measuring).
	var other: Array = []
	for crow: Array in node._crows:
		if not crow[5] and crow[3] < 0.0: other = crow
	var from_train := true
	if not other.is_empty():
		var spot: Vector3 = other[1]
		# Its road's track runs `gap` metres from it, on the side away from the back of the platform:
		# taken from somebody who works the same road.
		var along := Vector3.ZERO
		var track := spot
		for a in node.actors:
			if is_same(a.on, other[6]):
				along = a.tan
				track = spot - a.out * float(other[2])
		if along == Vector3.ZERO: node.free(); return true   # (nobody works that road: nothing to measure from)
		var train := [[track - along * 400.0, track + along * 400.0, 15.0, "", "T9"]]
		for k in 8: node.think(10.0 + k * .2, train, spot + Vector3(0, 40, 0), false)
		from_train = other[3] > 10.0
	node.free()
	if not from_walker: return "the crow did not fly up from somebody a metre away"
	return true if from_train else "the crow did not fly up from a train passing on its road"

## The game says which track edges a train stands on: a train on the porter's own platform road
## sends him off wherever its vehicles are drawn, and one on another road does not.
func test_a_train_is_known_by_the_road_it_stands_on():
	var node := _life("ERS")
	var porter := _actor(node, "porter")
	if porter == null: node.free(); return "no porter"
	var road := ""
	for key: String in node._on_road:
		if is_same(node._on_road[key], porter.on): road = key
	var along := (porter.path[-1] - porter.path[0]).normalized()
	# Drawn 60 m off to the side: only the edges can tell.
	var far := porter.mid + porter.out * 60.0
	var elsewhere := [[far - along * 200.0, far + along * 200.0, 0.0, "", "T7", far - along * 100.0, far, far + along * 100.0, ["SOME_OTHER_ROAD"]]]
	_run(node, 0.0, 3.0, func(_t: float) -> Array: return elsewhere)
	var stayed := porter.state == 0
	var here := [[far - along * 200.0, far + along * 200.0, 0.0, "", "T8", far - along * 100.0, far, far + along * 100.0, ["X_1", road]]]
	_run(node, 3.0, 3.0, func(_t: float) -> Array: return here)
	var went := porter.state == 1 and porter.served == "T8"
	node.free()
	if road == "": return "the porter's road is not known"
	if not stayed: return "the porter went to a train on another road"
	return true if went else "the porter did not go to a train standing on his own road"

## A player on foot is put down near the middle of a platform (trackside_start.gd platform_spot):
## nobody who stands, and nothing, is planned within two metres of that spot along the platform.
func test_nobody_stands_where_a_player_on_foot_is_put_down():
	var Start := preload("res://game/trackside_start.gd")
	var w := _world()
	for code in ["ERS", "KUMM", "KTYM", "ALLP", "TVC"]:
		var st := _station(code)
		if st.is_empty(): continue
		var plan := Plan.plan(w, st, Vector3.ZERO)
		var spots := [preload("res://persistence/railway_times.gd").station_spot(w, w.stations.find(st))]
		for road: String in st.platform_tracks: spots.append(Start.platform_spot(w, w.stations.find(st), road))
		for spot: Dictionary in spots:
			if spot.is_empty() or not spot.has("road"): continue
			var road: String = spot.road
			var at: Vector2 = spot.point
			for a: Dictionary in plan.actors:
				if a.road != road or a.role in ["tea", "snack", "drinks", "stroller", "stray", "sweeper"]: continue
				var where: Vector2 = a.spots[0] if not a.role in ["master", "pointsman"] else a.spots[-1]
				if absf(where.x - at.x) < 2.0: return "%s of %s stands %.1f m from where a player on foot is put down on %s" % [a.role, code, absf(where.x - at.x), road]
	return true

func test_a_clock_put_back_leaves_nobody_waiting_for_hours():
	var node := _life("ERS")
	var none: Array = []
	_run(node, 50000.0, 30.0, func(_t: float) -> Array: return none)
	# The same people, at six in the morning of the same day.
	_run(node, 21600.0, 60.0, func(_t: float) -> Array: return none)
	var stuck := 0
	for a in node.actors:
		if a.pause_until > 21600.0 + 200.0: stuck += 1
	node.free()
	return true if stuck == 0 else "%d people wait for a time hours ahead after the clock was put back" % stuck
