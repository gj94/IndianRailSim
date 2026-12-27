extends RefCounted
## How one station's waiting crowd moves about (docs/people.md "People who move"): away from the
## edge while a fast train passes and back again, under the roof when rain comes and out again
## after it. Presentation only: the plan (game/platform_crowd_plan.gd) and everything the railway
## and boarding read are untouched; everybody has a home there and comes back to it.
##
## Nobody walks through anybody or anything, because everything is worked out beforehand, on a
## worker thread, on the walker's own map of the platform (game/platform_navigation.gd):
## * step back: each person near the edge has a straight line away from the track and the room
##   there is along it before the next person, bag, bench or column (plan_steps);
## * shelter: whoever stands in the open with a roof near has a place under it, a way there round
##   everything that stands, and a time to set off at which they meet nobody (plan_shelter).
##   All of it hangs on one clock per platform road, `tau`: seconds since the rain came. When the rain
##   is over the same clock runs backwards, so a crowd that met nobody going in meets nobody
##   coming out, even when the rain stops half-way. Passengers getting on and off were not there
##   when it was worked out: the clock stops while one of them is in a walker's way (_give_way).
## game/platform_crowd_view.gd steps it, draws the people where it says; the umbrellas
## (game/weather_umbrellas.gd) and the walker's map read it.
const PoolJob := preload("res://game/pool_job.gd")   # (never on the render thread)
const Bands := preload("res://game/station_platform_bands.gd")
const Civil := preload("res://game/station_platform_civil.gd")
const Nav := preload("res://game/platform_navigation.gd")
const Figures := preload("res://game/passenger_figures.gd")
const EDGE := 2.02
## Room between two people's middles that nobody goes under (shoulder to shoulder is .45).
const APART := .5
## How far anybody steps back at most.
const MOST_BACK := 1.5
## A roof farther than this is not run for (without an umbrella; with one, NEAR_ROOF).
const FAR_ROOF := 75.0
const NEAR_ROOF := 45.0
const CELL := .2
const SAMPLE := .2
## Trains slower than this move nobody (m/s); at FAST the reaction is whole.
const SLOW := 8.0
const FAST := 30.0
## Rain over the station at which people begin to make for the roof, and below which they come out.
const RAIN_IN := .17
const RAIN_OUT := .06
const DRY_WAIT := 22.0
## TRAIN_GAME_STILL_CROWD=1: nobody moves, as before 24 December 2026 (for comparisons).
static var off := OS.get_environment("TRAIN_GAME_STILL_CROWD") == "1"
## code -> this station's moves (the station whose people are in the scene).
static var stations := {}
## Changes whenever somebody starts or stops moving (the umbrellas look at it).
static var version := 0

## One road's walk in and out of the rain: everybody on it goes by this clock.
class Walk:
	var tau := 0.0
	var span := 0.0          # tau at which the last one is in
	var rate := 0.0
	var movers: Array[Person] = []
	var held := false        # a passenger is in somebody's way: all stop until they have gone by
	var waited := 0.0

class Person:
	var index := 0
	var id := 0
	var figure := 0
	var road := ""
	var seated := false
	var open := false            # no roof over their home
	var home := Vector2.ZERO    # (metres along the road, metres out from the track centre)
	var home_at := Vector3.ZERO # the same in the station's space
	var home_face := Vector3.FORWARD
	var out := Vector3.RIGHT    # away from the track there
	var along := Vector3.FORWARD # the way `s` grows
	var person_seed := 0.0
	var skirt := false
	var r := 0.0                # their own two chances 0..1
	var r2 := 0.0
	# --- stepping back
	var way := Vector2(0, 1)    # (along, out), unit
	var minds := false          # has luggage at their feet: stays by it in the rain
	var room := 0.0
	var back := 0.0             # metres back now
	var back_to := 0.0
	var back_pace := 0.0
	var until := -1.0           # the train's tail is past and they have waited: go back then
	var alarmed := false
	# --- shelter
	var route: PackedVector3Array   # the station's space, a point every CELL or so; empty: they stay
	var flat: PackedVector2Array    # the same as (s, lateral)
	var cum: PackedFloat32Array
	var length := 0.0
	var roofed := INF           # metres along the route from which the roof is over them
	var t0 := 0.0
	var duration := 0.0
	var pace := 1.4
	var slot_face := Vector3.FORWARD
	var gone := 0.0             # metres along the route now
	var walk_in: Walk = null    # their road's clock
	# --- now
	var at := Vector3.ZERO
	var place := Vector2.ZERO   # (s, lateral)
	var fwd := Vector3.FORWARD
	var covered := false
	var step := .5
	var walk := 0.0
	var cycles := 0.0
	var brace := 0.0
	var brace_to := 0.0
	var hunch := 0.0
	var hunch_to := 0.0
	var moving := false         # their place or heading changes
	var busy := false           # anything about them changes
	var sent := -1              # brace and hunch as last drawn
	var lod := 0                # how near the eye they are (platform_crowd_view.gd)
	var owed := 0.0             # time that has passed since they were last moved on

var graph
var world
var station: Dictionary
var origin := Vector3.ZERO
var code := ""
var people: Array[Person] = []
var by_road := {}
## The railway's working people here (platform_life.gd), whose beats the shelter keeps clear of.
var beats: Array = []
var life = null
## The station's root in the scene, as last drawn.
var frame := Transform3D.IDENTITY
var ready_steps := false
var ready_shelter := false
var _planning_shelter := false
var _asked := 0
var _made: Array[Person] = []
var _made_walks: Array[Walk] = []
var walks: Array[Walk] = []
var span := 0.0              # tau at which the last one of the station is in
## Passengers on their way to and from the trains, in the station's space (platform_crowd_view.gd).
var strangers := PackedVector3Array()
var rain := 0.0
var movers: Array[Person] = []
var displaced := {}          # road -> [Vector2]: who is not at home (the walker's map asks)
var clock := -1.0
var plan_msec := 0.0         # what plan_shelter() took, on its worker
var _dry := 0.0
var _task := -1
var _heads := {}
var _busy: Array[Person] = []
var _think := 0.0
var _placed := false
var _hunch_wait := .1       # (never in the same frame as _think)
var _displaced_wait := 0.0
var _displaced_due := false
var _turn := 0
## Who is farther off is moved on every so many frames only: a few centimetres at a time.
const EVERY := [1, 2, 4, 8]

## The station builder's (worker thread): who and where. `list` is in the crowd view's order.
func setup(of_world, of_station: Dictionary, of_origin: Vector3) -> void:
	world = of_world
	graph = of_world.graph
	station = of_station
	origin = of_origin
	code = String(of_station.code)

func add(id: int, figure: int, road: String, seated: bool, open: bool, home: Vector2, at: Transform3D, away: Vector3, onward: Vector3, minds: bool = false) -> void:
	var p := Person.new()
	p.index = people.size()
	p.id = id; p.figure = figure; p.road = road; p.seated = seated; p.open = open; p.minds = minds
	p.home = home; p.home_at = at.origin; p.home_face = -at.basis.z
	p.out = Vector3(away.x, 0, away.z).normalized()
	p.along = Vector3(onward.x, 0, onward.z).normalized()
	p.person_seed = Figures.seed_of(id)
	p.skirt = Figures.wears_skirt(Figures.PEOPLE[figure])
	p.r = fposmod(p.person_seed * 53.9 + .17, 1.0)
	p.r2 = fposmod(p.person_seed * 87.1 + .61, 1.0)
	p.at = p.home_at; p.place = home; p.fwd = p.home_face
	p.covered = not open
	people.append(p)
	if not by_road.has(road): by_road[road] = []
	by_road[road].append(p)

## The crowd turned its talkers to each other (platform_crowd_view.gd _ready).
func face_home(index: int, facing: Vector3) -> void:
	people[index].home_face = facing
	people[index].fwd = facing

func enrol() -> void: stations[code] = self
## The railway's working people of this station (platform_life.gd) and where their beats run.
func meet(working) -> void:
	life = working
	if beats.is_empty():
		for actor: Dictionary in working.plan.get("actors", []): beats.append(actor.path)
func strike() -> void:
	if _task >= 0:
		PoolJob.wait_for_task_completion(_task)
		_task = -1
	if stations.get(code) == self: stations.erase(code)

# ---------------------------------------------------------------- worked out beforehand

func _nav(road: String): return Nav.new(world, road)

## The rectangles of one road's map that are not people: [Rect2] already grown by the walker's radius.
static func _things(nav) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for i in nav.obstacles.size():
		if not nav.who.has(i): out.append(nav.obstacles[i])
	return out

static func _to_line(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var k := ab.length_squared()
	return p.distance_to(a + ab * (clampf((p - a).dot(ab) / k, 0.0, 1.0) if k > .000001 else 0.0))

## Everybody's room to step back.
func plan_steps() -> void:
	for road: String in by_road:
		var nav = _nav(road)
		if nav.edge.is_empty(): continue
		var things := _things(nav)
		var here: Array = by_road[road].duplicate()
		# The rear ones first: whoever stands in front goes no farther than they leave room for.
		here.sort_custom(func(a, b): return a.home.y > b.home.y)
		for p: Person in here:
			if p.seated or p.home.y > EDGE + 3.0: continue
			var near: Array = here.filter(func(q): return q != p and absf(q.home.x - p.home.x) < 3.2)
			var close: Array[Rect2] = []
			for r in things:
				if absf(r.get_center().x - p.home.x) < 3.0 + r.size.x: close.append(r)
			# (Straight back if that will do; aslant past a pillar or a bag right behind them.)
			for slant: float in [0.0, .3, -.3, .6, -.6, 1.1, -1.1, 1.8, -1.8]:
				var way := Vector2(slant, 1.0).normalized()
				var room := 0.0
				var d := .05
				while d * way.y <= MOST_BACK and d < 2.1:
					if not _clear_step(p.home, p.home + way * d, near, close, nav): break
					room = d
					d += .05
				if room * way.y > p.room * p.way.y + .15: p.room = room; p.way = way
	ready_steps = true

func _clear_step(from: Vector2, to: Vector2, near: Array, things: Array[Rect2], nav) -> bool:
	if to.y > EDGE + nav.width - .35: return false
	for r in things:
		if r.has_point(to) and not r.has_point(from): return false
	for q: Person in near:
		var gap := _to_line(to, q.home, q.home + q.way * q.room)
		if gap < APART and gap < _to_line(from, q.home, q.home + q.way * q.room) - .001: return false
	return true

## What somebody carries against the rain: 0 an umbrella, 1 a towel, 2 nothing (weather_umbrellas.gd).
static func carries(id: int) -> int:
	var pick := float(absi(id) % 1000) / 1000.0
	return 0 if pick < .74 else (1 if pick < .90 else 2)

## Places under the roof, ways to them and times to set off, at once.
func plan_shelter() -> void:
	_work_out_shelter()
	_take_shelter()

## The worker's finished plan, taken over on the main thread: until then nobody has a clock
## (`walk_in`), and whoever has none stays outside, whatever is written in their `route` so far.
func _take_shelter() -> void:
	movers = _made
	walks = _made_walks
	_made = []; _made_walks = []
	for w in walks:
		for p: Person in w.movers: p.walk_in = w
	ready_shelter = true

## (Any thread. It writes only what nobody reads before _take_shelter().)
func _work_out_shelter() -> void:
	var began := Time.get_ticks_usec()
	var Umbrellas: Script = load("res://game/weather_umbrellas.gd")
	var last := 0.0
	var made: Array[Person] = []
	var made_walks: Array[Walk] = []
	for road: String in by_road:
		var going: Array = by_road[road].filter(func(p): return p.open and not p.seated and not p.minds)
		if going.is_empty(): continue
		var nav = _nav(road)
		if nav.edge.is_empty(): continue
		var face: Dictionary = Bands.face(station, road)
		if face.is_empty(): continue
		var cache := {}
		var runs: Array = Civil.shed_runs(graph, station, face)
		if runs.is_empty(): continue
		var here: Array = by_road[road]
		# ---- the floor as a grid: what stands, everybody's home and their room to step back.
		var lo := INF; var hi := -INF
		for p: Person in here: lo = minf(lo, p.home.x); hi = maxf(hi, p.home.x)
		for run: Array in runs: lo = minf(lo, float(run[0])); hi = maxf(hi, float(run[-1]))
		lo = maxf(lo - 12.0, nav.start + .3); hi = minf(hi + 12.0, nav.end - .3)
		var grid := AStarGrid2D.new()
		grid.region = Rect2i(0, 0, ceili((hi - lo) / CELL), ceili(nav.width / CELL))
		grid.cell_size = Vector2(CELL, CELL)
		grid.offset = Vector2(lo, EDGE)
		grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		grid.update()
		var nx: int = grid.region.size.x; var ny: int = grid.region.size.y
		grid.fill_solid_region(Rect2i(0, 0, nx, ceili(.7 / CELL)))
		var rear := ceili((nav.width - .35) / CELL)
		if rear < ny: grid.fill_solid_region(Rect2i(0, rear, nx, ny - rear))
		var things := _things(nav)
		for r in things: _solid(grid, r.grow(.06))
		for p: Person in here:
			var r := Rect2(p.home, Vector2.ZERO).expand(p.home + p.way * p.room)
			_solid(grid, r.grow(APART - .02))
		# (Nobody goes along the edge who can go behind: that is where people get off.)
		grid.fill_weight_scale_region(Rect2i(0, 0, nx, mini(ny, ceili(1.7 / CELL))), 2.5)
		# ---- places under the roof, clear of the edge, the sellers' beats and each other
		var spots: Array[Vector2] = []
		var front := EDGE + (2.0 if nav.width >= 3.3 else 1.4)
		var strip: Vector2 = Umbrellas.roofed_strip(face)
		for run: Array in runs:
			var s: float = maxf(float(run[0]) - Civil.BAY * .5 + .8, lo)
			var end: float = minf(float(run[-1]) + Civil.BAY * .5 - .8, hi)
			while s < end:
				var y := front if Civil.shade_at(runs, s - .14) >= .6 and Civil.shade_at(runs, s + .14) >= .6 else INF
				while y < EDGE + nav.width - .4:
					var spot := Vector2(s + .14 * sin(s * 12.7 + y * 5.0), y + .1 * sin(s * 7.3 + y * 3.0))
					y += .42
					var cell := _cell(grid, spot)
					if not grid.is_in_boundsv(cell) or grid.is_point_solid(cell): continue
					if spot.y - .35 <= strip.x or minf(spot.y + .35, EDGE + nav.width - .1) >= strip.y: continue
					spots.append(spot)
				s += .5
		if spots.is_empty(): continue
		spots = _off_the_beats(spots, nav)
		# ---- the nearest to a roof choose first
		var edge_of := func(p: Person) -> float:
			var best := INF
			for run: Array in runs:
				best = minf(best, maxf(maxf(float(run[0]) - Civil.BAY * .5 - p.home.x, p.home.x - float(run[-1]) - Civil.BAY * .5), 0.0))
			return best
		var order := []
		for p: Person in going:
			var d: float = edge_of.call(p)
			var kit := carries(p.id)
			# A roof a few steps away, everybody; farther off, those with nothing to put up, and
			# some of the others (the rest stand under their umbrellas).
			if d > FAR_ROOF or (kit == 0 and d > NEAR_ROOF and p.r > .35): continue
			order.append([d, p])
		order.sort_custom(func(a, b): return a[0] < b[0])
		var taken: Array[Vector2] = []
		var walk := Walk.new()
		var scheduled: Array = []    # [PackedVector2Array of samples, least s, most s]
		for entry: Array in order:
			var p: Person = entry[1]
			var ranked := []
			for i in spots.size():
				var d := absf(spots[i].x - p.home.x) + absf(spots[i].y - p.home.y) * .4
				if d < FAR_ROOF + 25.0: ranked.append([d + 14.0 * fposmod(sin(float(i) * 12.9898 + float(p.index) * 78.233) * 43758.5453, 1.0), i])
			ranked.sort_custom(func(a, b): return a[0] < b[0])
			var tried := 0
			var done := false
			for rank: Array in ranked:
				if done or tried >= 5: break
				var spot: Vector2 = spots[rank[1]]
				var cell := _cell(grid, spot)
				if grid.is_point_solid(cell): continue
				var company := 0
				for q in taken:
					if q.distance_squared_to(spot) < 2.2: company += 1
				if company > 3: continue
				tried += 1
				var points := _way(grid, p, spot, here, things)
				if points.size() < 2: continue
				_set_route(p, points, cache, Umbrellas)
				# Setting off: each in their own time after the first drops, sooner with nothing in
				# hand; put off a second at a time until they meet nobody.
				p.pace = 1.2 + .4 * p.r2 + (.25 if carries(p.id) == 2 else 0.0)
				p.duration = _time_for(p.length, p.pace)
				p.t0 = 1.5 + p.r * (12.0 if carries(p.id) > 0 else 6.0)
				for attempt in 24:
					var samples := _samples(p)
					if _meets_nobody(samples, scheduled):
						scheduled.append(samples)
						done = true
						break
					p.t0 += 1.0
				if done:
					taken.append(spot)
					_solid(grid, Rect2(spot, Vector2.ZERO).grow(APART))
					p.slot_face = (-p.out).rotated(Vector3.UP, (p.r2 - .5) * 1.3)
					made.append(p)
					walk.movers.append(p)
					walk.span = maxf(walk.span, p.t0 + p.duration + 1.0)
					last = maxf(last, p.t0 + p.duration)
			if not done: p.route = PackedVector3Array(); p.length = 0.0
		if not walk.movers.is_empty(): made_walks.append(walk)
	_made = made
	_made_walks = made_walks
	span = last + 1.0
	plan_msec = (Time.get_ticks_usec() - began) / 1000.0

static func _cell(grid: AStarGrid2D, p: Vector2) -> Vector2i:
	return Vector2i(floori((p.x - grid.offset.x) / CELL), floori((p.y - grid.offset.y) / CELL))

static func _middle(grid: AStarGrid2D, c: Vector2i) -> Vector2:
	return grid.offset + (Vector2(c) + Vector2(.5, .5)) * CELL

static func _solid(grid: AStarGrid2D, r: Rect2) -> void:
	var a := _cell(grid, r.position); var b := _cell(grid, r.end)
	var box := Rect2i(a, b - a + Vector2i.ONE).intersection(grid.region)
	if box.size.x > 0 and box.size.y > 0: grid.fill_solid_region(box)

## Not where a seller walks past (platform_life_plan.gd's beats keep half a metre round them).
func _off_the_beats(spots: Array[Vector2], nav) -> Array[Vector2]:
	if beats.is_empty(): return spots
	var lines := {}
	for path: PackedVector3Array in beats:
		for q: Vector3 in path:
			var c := Vector2i(floori(q.x), floori(q.z))
			if not lines.has(c): lines[c] = []
			lines[c].append(Vector2(q.x, q.z))
	var out: Array[Vector2] = []
	for spot in spots:
		var here: Vector3 = nav.point(spot, origin)
		var c := Vector2i(floori(here.x), floori(here.z))
		var clear := true
		for dx in [-1, 0, 1]:
			for dz in [-1, 0, 1]:
				for q: Vector2 in lines.get(c + Vector2i(dx, dz), []):
					if q.distance_squared_to(Vector2(here.x, here.z)) < .49: clear = false
		if clear: out.append(spot)
	return out

## A way from their home to `spot` round everything, straightened and with its corners rounded.
func _way(grid: AStarGrid2D, p: Person, spot: Vector2, here: Array, things: Array[Rect2]) -> PackedVector2Array:
	# Out of the ring of their own company: the free cell nearest the way they are going that can
	# be reached in a straight line without brushing anybody.
	var from := _cell(grid, p.home)
	var best := Vector2i(-1, -1); var least := INF
	var near: Array = here.filter(func(q): return q != p and absf(q.home.x - p.home.x) < 3.0)
	var close: Array[Rect2] = []
	for r in things:
		if absf(r.get_center().x - p.home.x) < 3.0 + r.size.x: close.append(r)
	for dx in range(-9, 10):
		for dy in range(-9, 10):
			var c := from + Vector2i(dx, dy)
			if not grid.is_in_boundsv(c) or grid.is_point_solid(c): continue
			var m := _middle(grid, c)
			var cost := m.distance_to(p.home) + m.distance_to(spot) * .6
			if cost >= least: continue
			var clear := true
			for q: Person in near:
				var gap := _to_line(q.home, p.home, m)
				if gap < APART - .06 and gap < q.home.distance_to(p.home) - .02: clear = false; break
			# (Their own bag, most of all, stands at their feet.)
			if clear and _crosses(p.home, m, close): clear = false
			if clear: best = c; least = cost
	if best.x < 0: return PackedVector2Array()
	var cells := grid.get_id_path(best, _cell(grid, spot))
	if cells.is_empty(): return PackedVector2Array()
	# Pulled straight: from each corner to the farthest cell seen from it.
	var points := PackedVector2Array([p.home])
	var i := 0
	points.append(_middle(grid, cells[0]))
	while i < cells.size() - 1:
		var j := mini(cells.size() - 1, i + 60)
		while j > i + 1 and not _sees(grid, _middle(grid, cells[i]), _middle(grid, cells[j])): j -= 1
		points.append(_middle(grid, cells[j]))
		i = j
	points[-1] = spot
	var length := 0.0
	for k in range(1, points.size()): length += points[k].distance_to(points[k - 1])
	if length > absf(spot.x - p.home.x) * 1.5 + 9.0: return PackedVector2Array()
	# The corners rounded twice over (kept where the cut corner is free too), then a point every CELL.
	for turn in 2:
		var soft := PackedVector2Array([points[0]])
		for k in range(1, points.size() - 1):
			var a := points[k].lerp(points[k - 1], .28); var b := points[k].lerp(points[k + 1], .28)
			if (not _crosses(a, b, close)) if k == 1 else _sees(grid, a, b): soft.append(a); soft.append(b)
			else: soft.append(points[k])
		soft.append(points[-1])
		points = soft
	var dense := PackedVector2Array([points[0]])
	for k in range(1, points.size()):
		var n := maxi(1, ceili(points[k].distance_to(points[k - 1]) / CELL))
		for m in range(1, n + 1): dense.append(points[k - 1].lerp(points[k], float(m) / n))
	return dense

## Does the straight line from a to b go into any of these (one that `a` is already in, only farther in)?
static func _crosses(a: Vector2, b: Vector2, things: Array[Rect2]) -> bool:
	var n := maxi(1, ceili(a.distance_to(b) / .1))
	for r in things:
		var inside := r.has_point(a)
		var deep := 0.0
		if inside: deep = minf(minf(a.x - r.position.x, r.end.x - a.x), minf(a.y - r.position.y, r.end.y - a.y))
		for k in range(1, n + 1):
			var q := a.lerp(b, float(k) / n)
			if not r.has_point(q): inside = false; continue
			if not inside: return true
			var now := minf(minf(q.x - r.position.x, r.end.x - q.x), minf(q.y - r.position.y, r.end.y - q.y))
			if now > deep + .02: return true
	return false

static func _sees(grid: AStarGrid2D, a: Vector2, b: Vector2) -> bool:
	var n := maxi(1, ceili(a.distance_to(b) / (CELL * .5)))
	for k in n + 1:
		var c := _cell(grid, a.lerp(b, float(k) / n))
		if not grid.is_in_boundsv(c) or grid.is_point_solid(c): return false
	return true

func _set_route(p: Person, points: PackedVector2Array, cache: Dictionary, Umbrellas: Script) -> void:
	p.flat = points
	p.route = PackedVector3Array()
	p.cum = PackedFloat32Array()
	var length := 0.0
	for k in points.size():
		if k > 0: length += points[k].distance_to(points[k - 1])
		p.cum.append(length)
		var right: Vector3 = graph.tangent(p.road, points[k].x, 1).cross(Vector3.UP)
		var side := 1.0 if right.dot(p.out) > 0.0 else -1.0
		p.route.append(graph.position_relative(p.road, points[k].x, origin) + right * side * points[k].y + Vector3.UP * 1.27)
	p.length = length
	p.roofed = length
	for k in range(points.size() - 1, -1, -1):
		if not Umbrellas.covered(graph, station, p.road, points[k].x, points[k].y, cache): break
		p.roofed = p.cum[k]

const ACCEL := 1.5
## Seconds to walk `length` metres at `pace`, setting off and stopping at ACCEL.
static func _time_for(length: float, pace: float) -> float:
	if length < pace * pace / ACCEL: return 2.0 * sqrt(length / ACCEL)
	return length / pace + pace / ACCEL

## Metres covered `t` seconds after setting off on such a walk (the same read backwards from its end).
static func covered_at(t: float, length: float, pace: float) -> float:
	var whole := _time_for(length, pace)
	if t <= 0.0: return 0.0
	if t >= whole: return length
	var top := minf(pace, ACCEL * whole * .5)
	var ramp := top / ACCEL
	if t < ramp: return .5 * ACCEL * t * t
	if t > whole - ramp: return length - .5 * ACCEL * (whole - t) * (whole - t)
	return .5 * top * ramp + top * (t - ramp)

static func _along(p: Person, d: float) -> Vector2:
	var k := clampi(p.cum.bsearch(d), 1, p.cum.size() - 1)
	var piece := p.cum[k] - p.cum[k - 1]
	return p.flat[k - 1].lerp(p.flat[k], clampf((d - p.cum[k - 1]) / maxf(piece, .0001), 0.0, 1.0))

func _samples(p: Person) -> Array:
	var out := PackedVector2Array()
	var least := INF; var most := -INF
	var n := ceili((p.t0 + p.duration) / SAMPLE) + 1
	for k in n:
		var q := _along(p, covered_at(k * SAMPLE - p.t0, p.length, p.pace))
		out.append(q)
		least = minf(least, q.x); most = maxf(most, q.x)
	return [out, least, most]

static func _meets_nobody(mine: Array, others: Array) -> bool:
	var a: PackedVector2Array = mine[0]
	for other: Array in others:
		if float(other[1]) > float(mine[2]) + APART or float(other[2]) < float(mine[1]) - APART: continue
		var b: PackedVector2Array = other[0]
		var na := a.size(); var nb := b.size()
		var before := INF
		for k in maxi(na, nb):
			var d := a[mini(k, na - 1)].distance_squared_to(b[mini(k, nb - 1)])
			# (Two of one group may stand closer than that at home: they may only draw apart.)
			if d < APART * APART and d < before - .0001 and not (k == 0): return false
			before = d
	return true

# ---------------------------------------------------------------- each frame

## The worker's part, begun when it is first wanted.
func prepare(shelter: bool) -> void:
	if _task >= 0:
		if PoolJob.is_task_completed(_task):
			PoolJob.wait_for_task_completion(_task)
			_task = -1
			if _planning_shelter: _planning_shelter = false; _take_shelter()
		return
	if not ready_steps: _task = PoolJob.add_task(plan_steps, false, "crowd steps")
	elif shelter and not ready_shelter:
		# (The sellers' beats are wanted first; a station without sellers waits a second in vain.)
		_asked += 1
		if life == null and _asked < 60: return
		_planning_shelter = true
		_task = PoolJob.add_task(_work_out_shelter, false, "crowd shelter")

## Everybody where they belong with no walking: the crowd has just come into sight, or the clock jumped.
func settle(raining: bool) -> void:
	for p in people:
		p.back = 0.0; p.back_to = 0.0; p.back_pace = 0.0; p.alarmed = false; p.until = -1.0
		p.brace = 0.0; p.brace_to = 0.0; p.walk = 0.0
		p.hunch = p.hunch_to
	for w in walks:
		w.tau = w.span if raining and ready_shelter else 0.0
		w.rate = 0.0; w.held = false; w.waited = 0.0
	_dry = 0.0
	for p in people: p.owed = 0.0
	for p in movers: _put_on_route(p); p.fwd = p.slot_face if p.walk_in.tau > 0.0 else p.home_face
	_heads.clear()
	_placed = true
	_list_displaced()
	for p in people: _wake(p)
	version += 1

func _wake(p: Person) -> void:
	if not p.busy:
		p.busy = true
		_busy.append(p)

## `now` the railway's time; `trains` as platform_life_manager.gd gathers them, in the station's
## space; `rain_here` 0..1. Returns who has to be drawn again.
func step(now: float, trains: Array, rain_here: float, wet: float, seen: bool) -> Array[Person]:
	var dt := now - clock
	var jump := clock < 0.0 or dt < 0.0 or dt > 6.0
	clock = now
	rain = rain_here
	if off or not ready_steps: return []
	var raining := rain_here > (RAIN_OUT if walks.any(func(w): return w.rate > 0.0 or w.tau > 0.0) else RAIN_IN)
	if not _placed or jump or not seen:
		if not seen: _placed = false
		if raining and not ready_shelter: return []
		if seen:
			_hunches(rain_here, wet, true)
			settle(raining)
			var all: Array[Person] = people.duplicate()
			return all
		return []
	if dt <= 0.0: return []
	dt = minf(dt, .5)
	_shelter_clock(dt, raining)
	_think -= dt
	if _think <= 0.0:
		_think = .25
		_watch(now, trains, wet)
		for w in walks: _give_way(w)
	_hunch_wait -= dt
	if _hunch_wait <= 0.0:
		_hunch_wait = .5
		_hunches(rain_here, wet, false)
	_displaced_wait -= dt
	if _displaced_due and (_displaced_wait <= 0.0 or _busy.is_empty()):
		_displaced_due = false
		_displaced_wait = .12
		_list_displaced()
	if _busy.is_empty(): return []
	var drawn: Array[Person] = []
	var still: Array[Person] = []
	var changed := false
	_turn += 1
	for p in _busy:
		p.owed += dt
		if (_turn + p.index) % EVERY[p.lod] != 0:
			still.append(p)
			continue
		var was := p.moving
		if _move(p, now, minf(p.owed, .5)): still.append(p)
		else: p.busy = false
		p.owed = 0.0
		if p.moving != was: changed = true
		var look := roundi(p.brace * 15.0) * 16 + roundi(p.hunch * 15.0)
		if p.moving or was or look != p.sent:
			p.sent = look
			drawn.append(p)
	_busy = still
	if changed: version += 1
	if not drawn.is_empty(): _displaced_due = true
	return drawn

func _list_displaced() -> void:
	displaced.clear()
	for p in people:
		if p.place.distance_squared_to(p.home) < .01: continue
		if not displaced.has(p.road): displaced[p.road] = []
		displaced[p.road].append(p.place)

func _shelter_clock(dt: float, raining: bool) -> void:
	if not ready_shelter or movers.is_empty(): return
	_dry = 0.0 if raining else _dry + dt
	for w in walks: _run_clock(w, dt, raining)

func _run_clock(w: Walk, dt: float, raining: bool) -> void:
	var wanted := 0.0
	if raining:
		if w.tau < w.span: wanted = 1.0
	elif w.tau > 0.0 and _dry > DRY_WAIT: wanted = -1.0
	# Nobody sets off for the roof from half-way back from the edge.
	if wanted > 0.0 and w.tau <= 0.0:
		for p in w.movers:
			if p.back > .02 or p.back_to > 0.0: return
	if w.held:
		w.waited += dt
		wanted = 0.0
	else: w.waited = maxf(w.waited - dt * 4.0, 0.0)
	if wanted == 0.0 and w.rate == 0.0: return
	# (They stop for somebody within a step, and set off again more gently.)
	w.rate = move_toward(w.rate, wanted, dt * (3.0 if w.held else 1.2))
	var before := w.tau
	w.tau = clampf(w.tau + w.rate * dt, 0.0, w.span)
	if w.tau == before and wanted == 0.0: w.rate = 0.0; return
	if w.tau <= 0.0 or w.tau >= w.span: w.rate = 0.0
	for p in w.movers:
		var t := w.tau - p.t0
		if t > -1.2 and t < p.duration + 1.2: _wake(p)

## A walker lets a passenger who gets on or off go by, and the others on that road with them: they
## meet nobody only as long as they all keep one time. Never longer than MOST_WAIT.
const MOST_WAIT := 60.0
func _give_way(w: Walk) -> void:
	var going := w.tau > 0.0 and w.tau < w.span and (w.rate != 0.0 or w.held)
	if not going or strangers.is_empty() or w.waited > MOST_WAIT:
		w.held = false
		return
	var way := 1.0 if (w.rate > 0.0 if w.rate != 0.0 else _dry <= DRY_WAIT) else -1.0
	for p in w.movers:
		if p.gone <= .01 or p.gone >= p.length - .01: continue
		var a := p.at
		var b := _point(p, clampf(p.gone + way * 1.1, 0.0, p.length))
		for q in strangers:
			if absf(q.y - a.y) > 1.0: continue
			var near := Geometry3D.get_closest_point_to_segment(q, a, b)
			# (Whoever is beside them or behind is no reason to stop.)
			if near.distance_squared_to(a) > .01 and Vector2(q.x - near.x, q.z - near.z).length_squared() < .3:
				w.held = true
				return
	w.held = false

func _put_on_route(p: Person) -> void:
	p.gone = covered_at(p.walk_in.tau - p.t0, p.length, p.pace)
	if p.gone <= 0.0:
		p.at = p.home_at; p.place = p.home
	else:
		var k := clampi(p.cum.bsearch(p.gone), 1, p.cum.size() - 1)
		var f := clampf((p.gone - p.cum[k - 1]) / maxf(p.cum[k] - p.cum[k - 1], .0001), 0.0, 1.0)
		p.at = p.route[k - 1].lerp(p.route[k], f)
		p.place = p.flat[k - 1].lerp(p.flat[k], f)
	p.covered = p.gone >= p.roofed if p.open else true

## Moves one person on; false when nothing about them changes any more.
func _move(p: Person, now: float, dt: float) -> bool:
	var before := p.at
	var going := false
	var heading := p.home_face
	var hurry := 4.0
	if p.walk_in != null and p.walk_in.tau > 0.0:
		var tau := p.walk_in.tau; var rate := p.walk_in.rate
		# ---- to or from the roof, by the station's clock
		_put_on_route(p)
		var t := tau - p.t0
		going = (rate != 0.0 or p.walk_in.held) and t > -.7 and t < p.duration + .7
		if going and rate == 0.0: heading = p.fwd
		elif going and p.cum.size() > 1:
			var ahead := clampf(p.gone + signf(rate) * .35, 0.0, p.length)
			var a := _point(p, minf(ahead, p.gone)); var b := _point(p, maxf(ahead, p.gone))
			if a.distance_squared_to(b) < .0004:
				a = _point(p, clampf(p.gone - .3, 0.0, p.length)); b = _point(p, clampf(p.gone + .3, 0.0, p.length))
			var to := (b - a) * signf(rate)
			to.y = 0.0
			if to.length_squared() > .000001: heading = to.normalized()
			if (rate > 0.0 and t > p.duration) or (rate < 0.0 and t < 0.0): heading = p.slot_face if rate > 0.0 else p.home_face
		elif t > p.duration * .5: heading = p.slot_face
		hurry = 5.0
	else:
		# ---- a few steps back from the edge, and home again
		if p.alarmed and now > p.until:
			p.alarmed = false
			p.back_to = 0.0; p.brace_to = 0.0
		var left := p.back_to - p.back
		if absf(left) > .004:
			var top := (.75 + .35 * p.r2) if left > 0.0 else (.42 + .25 * p.r)
			var wanted := minf(top, sqrt(2.0 * 1.3 * absf(left)) + .04)
			p.back_pace = move_toward(p.back_pace, wanted * signf(left), dt * 2.4)
			p.back = move_toward(p.back, p.back_to, absf(p.back_pace) * dt)
		else:
			p.back = p.back_to
			p.back_pace = 0.0
		p.at = p.home_at + (p.out * p.way.y + p.along * p.way.x) * p.back
		p.place = p.home + p.way * p.back
		p.covered = not p.open
		going = p.back > .004 or p.back_to > 0.0
		if going or (p.alarmed and p.brace_to > .6 and p.home_face.dot(p.out) < .3): heading = (-p.out + p.home_face * .55).normalized() if p.home_face.dot(p.out) < .6 else -p.out
	# ---- turning, with small steps; the stride goes with the distance covered
	var turn := p.fwd.signed_angle_to(heading, Vector3.UP)
	var swing := 0.0
	if absf(turn) > .004:
		swing = clampf(turn * hurry * dt, -3.6 * dt, 3.6 * dt)
		if absf(swing) > absf(turn): swing = turn
		p.fwd = p.fwd.rotated(Vector3.UP, swing).normalized()
	var by := p.at - before
	by.y = 0.0
	var moved := by.length()
	var speed := moved / dt
	var forwards := 1.0 if by.dot(p.fwd) >= 0.0 else -1.0
	var pace_walk := clampf(speed / .5, 0.0, 1.0)
	var shuffle := clampf(absf(swing) / dt * .22, 0.0, .3)
	if moved > .0003:
		p.step = Figures.step_length(maxf(speed, .3), p.person_seed, p.skirt)
		p.walk = move_toward(p.walk, maxf(pace_walk, .12), dt * 6.0)
		p.cycles += forwards * moved / (2.0 * maxf(p.step * p.walk, .04))
	elif shuffle > .04:
		p.walk = move_toward(p.walk, shuffle, dt * 2.5)
		p.cycles += dt * 1.1
	else: p.walk = move_toward(p.walk, 0.0, dt * 3.0)
	p.brace = move_toward(p.brace, p.brace_to, dt * (2.2 if p.brace_to > p.brace else .8))
	p.hunch = move_toward(p.hunch, p.hunch_to, dt * .8)
	p.moving = moved > .00001 or absf(swing) > .00001 or p.walk > 0.0
	return p.moving or going or p.alarmed or p.brace != p.brace_to or p.hunch != p.hunch_to

static func _point(p: Person, d: float) -> Vector3:
	var k := clampi(p.cum.bsearch(d), 1, p.cum.size() - 1)
	return p.route[k - 1].lerp(p.route[k], clampf((d - p.cum[k - 1]) / maxf(p.cum[k] - p.cum[k - 1], .0001), 0.0, 1.0))

## How far from the coping people want to be from a train at `speed` in this much water (metres).
static func comfortable(speed: float, wet: float) -> float:
	var fast := smoothstep(SLOW, FAST, speed)
	return .55 + 1.35 * fast + .75 * wet * fast

## Four times a second: which trains run past whom, and what they make of it.
func _watch(now: float, trains: Array, wet: float) -> void:
	var heads := {}
	for train: Array in trains:
		if train.size() < 5: continue
		var head: Vector3 = train[0]; var tail: Vector3 = train[1]
		var speed := absf(float(train[2]))
		heads[train[4]] = head
		if speed < SLOW * .8 or not _heads.has(train[4]): continue
		var way: Vector3 = head - (_heads[train[4]] as Vector3)
		way.y = 0.0
		if way.length_squared() < .01: continue
		way = way.normalized()
		# (Built from either end: the nose is the end farther on.)
		var nose := head if (head - tail).dot(way) >= 0.0 else tail
		var rear := tail if nose == head else head
		for road: String in by_road:
			if train.size() >= 9:
				if not (train[8] as Array).has(road): continue
			elif not _beside(by_road[road][0], nose, rear): continue
			for p: Person in by_road[road]: _notice(p, now, nose, rear, way, speed, wet)
	_heads = heads

## (A tool's train has no track edges: is it on this person's own platform road?)
static func _beside(p: Person, nose: Vector3, rear: Vector3) -> bool:
	var line := rear - nose; line.y = 0.0
	var dir := line.normalized()
	var off := (p.home_at - nose); off.y = 0.0
	return absf((off - dir * off.dot(dir)).length() - p.home.y) < 1.6

func _notice(p: Person, now: float, nose: Vector3, rear: Vector3, way: Vector3, speed: float, wet: float) -> void:
	var from_edge := p.place.y - EDGE
	if from_edge > 4.2: return
	var t: Vector3 = p.along if p.along.dot(way) >= 0.0 else -p.along
	var to_nose := (p.at - nose).dot(t)     # metres it has yet to come (it is by when < 0)
	var to_rear := (p.at - rear).dot(t)
	var fast := smoothstep(SLOW, FAST, speed)
	# (Seen from afar: everybody stands still again, a step farther back, when the nose is there.)
	var lead := 2.9 + 2.2 * p.r + .8 * wet
	if to_nose > speed * lead or to_rear < -3.0: return
	var close := 1.0 - smoothstep(.8, 4.2, from_edge)
	var beside := to_nose < 6.0
	p.alarmed = true
	p.until = now + maxf(to_rear, 0.0) / speed + .8 + 3.2 * p.r2 + 1.2 * wet
	p.brace_to = maxf(fast * close * (1.0 if beside else .5), p.brace_to if not beside else 0.0)
	if not p.seated and (p.walk_in == null or p.walk_in.tau <= 0.0):
		var want := comfortable(speed, wet) - (p.home.y - EDGE) + (p.r - .4) * .3
		want = minf(want / p.way.y, _room_now(p))
		if want > .14: p.back_to = maxf(p.back_to, want)
	_wake(p)

## The room there is this moment: a seller standing in the way shortens it.
func _room_now(p: Person) -> float:
	var room := p.room
	if life == null or p.back > .01: return room
	var dir := p.out * p.way.y + p.along * p.way.x
	for a in life.actors:
		if a.bare: continue
		var to: Vector3 = a.pos - p.home_at; to.y = 0.0
		var ahead := to.dot(dir)
		if ahead <= 0.0 or ahead > room + APART: continue
		if (to - dir * ahead).length() < APART: room = minf(room, ahead - APART)
	return maxf(room, 0.0)

## Whoever has nothing over them in the rain draws the head in.
func _hunches(rain_here: float, wet: float, at_once: bool) -> void:
	var pour := smoothstep(.1, .5, rain_here)
	for p in people:
		if not p.open: continue
		var to := 0.0
		if pour > 0.0 and not p.covered:
			var kit := carries(p.id)
			to = pour * (1.0 if kit == 2 else (.55 if kit == 1 else .8 * (0.0 if Figures.holding.has(p.id) else 1.0)))
		elif wet > .2 and pour > 0.0: to = .15
		to = snappedf(to, .1)
		if to == p.hunch_to: continue
		p.hunch_to = to
		if at_once: p.hunch = to
		_wake(p)

## Is somebody who left home standing there now? (the walker's map, s and metres out)
static func in_the_way(of_code: String, road: String, spot: Vector2, radius: float = .42) -> bool:
	var here = stations.get(of_code)
	if here == null: return false
	for q: Vector2 in here.displaced.get(road, []):
		if q.distance_squared_to(spot) < radius * radius: return true
	return false

## Somebody walking within `radius` of a point of the station's space (the sellers wait for them).
func walking_near(at: Vector3, radius: float) -> bool:
	for p in _busy:
		if p.moving and p.at.distance_squared_to(at) < radius * radius: return true
	return false
