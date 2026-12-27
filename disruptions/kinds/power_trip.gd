extends "res://disruptions/kind.gd"
## The breaker that feeds a length of overhead line trips: both lines are dead between two
## supply posts. After a minute the controller switches on again; when the fault is
## still there it trips at once, and he tries again after a while. A few minutes in all.
## Electric trains roll on, or stand; diesels do not mind. docs/disruptions/power.md.
const Places := preload("res://disruptions/places.gd")
const Overhead := preload("res://disruptions/overhead.gd")
## Seconds until the first try, and at least between two more (assumed).
const FIRST_TRY := 60.0
const NEXT_TRY := 120.0

func id() -> String: return "power_trip"
func title() -> String: return "Power off in the overhead line"

func pick(w: RailWorld, ctx: Dictionary) -> Dictionary: return somewhere(w, ctx)

## A length of line some running train is on its way to, an electric one if there is one.
static func somewhere(w: RailWorld, ctx: Dictionary) -> Dictionary:
	var ahead := Overhead.track_ahead(w, ctx, 0.0, 12000.0)
	var wanted := ahead.filter(func(row): return Places.electric(w.trains[row.train]))
	if wanted.is_empty(): wanted = ahead
	if wanted.is_empty(): return {}
	var edge: String = wanted[ctx.rng.randi_range(0, wanted.size() - 1)].edge
	return Overhead.feed(w, edge).merged({edge = edge})

## Most are over at the first try; the longer the rarer.
func minutes(rng: RandomNumberGenerator) -> float:
	var luck := rng.randf()
	if luck < .35: return 1.0
	return rng.randf_range(3.0, 5.0) if luck < .75 else rng.randf_range(5.0, 9.0)

func begin(run) -> void:
	run.stage = "off"
	run.data.tried = 0
	run.data.again = run.now() + FIRST_TRY
	goes_off(run, "The overhead line has tripped %s: no power on any track. The controller will switch on again in a minute." % run.place.where)

static func goes_off(run, text: String) -> void:
	Overhead.off(run, run.place.edges, "the power is off " + run.place.where, run.place.where)
	run.tell(["desk"], text + " " + Overhead.listed(run.world(), run.place.edges))

static func comes_back(run) -> void:
	Overhead.on(run)
	run.stage = "on again"
	run.tell(["desk"], "The power is back %s.%s" % [run.place.where, "" if run.data.queue.is_empty() else " Trains start one after the other: %s." % ", ".join(run.data.queue)], "", "clear")

func tick(run) -> void:
	Overhead.tick(run)
	if run.stage != "off": return
	if run.now() >= run.ends_at(): comes_back(run)
	elif run.now() >= run.data.again and run.now() < run.ends_at() - 30.0:
		run.data.tried += 1
		run.data.again = run.now() + NEXT_TRY * run.data.tried
		run.tell(["desk"], ["", "Switched on again %s: it tripped at once. The next try is in two minutes.", "It tripped again %s. The controller looks for the fault."][mini(run.data.tried, 2)] % run.place.where if run.data.tried < 3 else "Still no power %s." % run.place.where)

func can_end(run) -> bool: return run.stage == "on again" and Overhead.settled(run)
