extends "res://disruptions/kind.gd"
## A thunderstorm over the line: lightning trips the overhead line again and again, a
## minute or three each time, with power between. Where the weather over the map has a
## thunderstorm, it is there; how often it is drawn goes by the weather too.
## docs/disruptions/power.md.
const Places := preload("res://disruptions/places.gd")
const Overhead := preload("res://disruptions/overhead.gd")
const Trip := preload("res://disruptions/kinds/power_trip.gd")
const WeatherState := preload("res://game/weather_state.gd")
## A cell of the weather field with at least this much of `storm` has lightning.
const LIGHTNING := .4

func id() -> String: return "storm_trips"
func title() -> String: return "Lightning trips the overhead line"

## Never in weather without lightning.
func weight(w: RailWorld) -> float:
	if WeatherState.field != null: return 0.0 if under_storms(w).is_empty() else 1.5
	return {heavy = .5, stormy = 1.5}.get(WeatherState.choice, 0.0)

## The running trains with a thunderstorm over them, by the weather the player sees (a pure
## function of its seed, the clock and the place). Read here only, and what comes of it is saved.
static func under_storms(w: RailWorld) -> Array:
	if WeatherState.field == null: return []
	var storms: Array = WeatherState.field.cells_near(Vector2.ZERO, w.clock_seconds(), 1.0e6).filter(func(c): return c.storm >= LIGHTNING)
	if storms.is_empty(): return []
	return Places.running(w).filter(func(t):
		var at: Vector3 = w.graph.nodes[w.graph.edges[t.path[0].edge].a].pos
		return storms.any(func(c): return c.centre.distance_to(Vector2(at.x, at.z)) < c.length))

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var wet := under_storms(w) if str(ctx.get("train", "")).is_empty() else []
	if wet.is_empty(): return Trip.somewhere(w, ctx) # asked for by name in dry weather
	return Trip.somewhere(w, ctx.merged({train = wet[ctx.rng.randi_range(0, wet.size() - 1)].id}, true))

func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(20.0, 40.0)
func warning(_rng: RandomNumberGenerator) -> float: return 4.0

func warn(run) -> void:
	run.tell(["desk"], "A thunderstorm is over the line %s. Lightning may trip the overhead line." % run.place.where)

## Two to four times, the first at once: [[off, on], ...] in seconds of the clock.
func begin(run) -> void:
	var length: float = run.ends_at() - run.now()
	var times := 2 + int(run.chance() * 3.0)
	run.data.trips = []
	for i in times:
		var from: float = run.now() + length * i / times + (0.0 if i == 0 else run.chance() * length / times * .3)
		run.data.trips.append([from, from + minf(60.0 + 120.0 * run.chance(), length / times * .5)])
	run.stage = "on"
	run.data.struck = 0
	tick(run)

func tick(run) -> void:
	if run.data.has("stood"): Overhead.tick(run)
	var now: float = run.now()
	if run.stage == "off":
		if now >= run.data.trips[0][1]:
			run.data.trips.pop_front()
			Trip.comes_back(run)
			run.stage = "on"
	elif not run.data.trips.is_empty() and now >= run.data.trips[0][0]:
		run.stage = "off"
		run.data.struck += 1
		Trip.goes_off(run, "Lightning has tripped the overhead line %s%s: no power on any track. The controller switches on again in a few minutes." % [run.place.where, "" if run.data.struck == 1 else " again"])

func can_end(run) -> bool: return run.stage == "on" and run.data.trips.is_empty() and Overhead.settled(run)

func end(run) -> void:
	run.tell(["desk"], "The storm has moved on from the line %s." % run.place.where, "", "clear")
