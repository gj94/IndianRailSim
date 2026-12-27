extends "res://disruptions/blocked_line.gd"
## Rocks and earth have come down from a cutting onto one line of a double line. Men with bars and baskets clear it, then
## trains creep past while they look at the bank (docs/chaos-core.md). Only where the ground really stands over the
## line: data/scenery/cuttings.json, made by tools/find_cuttings.gd.
const CUTTINGS := "res://data/scenery/cuttings.json"
static var _cuttings := {}
static var _read := false

## Read once, when the kind is made, behind the loading screen.
static func cuttings() -> Dictionary:
	if not _read:
		_read = true
		var data = JSON.parse_string(FileAccess.get_file_as_string(CUTTINGS)) if FileAccess.file_exists(CUTTINGS) else null
		if data is Dictionary: _cuttings = data
	return _cuttings

func _init() -> void: cuttings()
func id() -> String: return "chaos_rockfall"
func title() -> String: return "Rocks on the line"
func what() -> String: return "rockfall"
## Banks come down when they are wet.
func odds(_w: RailWorld, how: Dictionary) -> float: return .8 + 1.6 * float(how.get("rain", 0.0))
func shut_minutes() -> Array: return [10.0, 20.0]
func slow_minutes() -> Array: return [5.0, 10.0]
func metres(rng: RandomNumberGenerator) -> float: return rng.randf_range(12.0, 30.0)

## On the railway of the map in a cutting; on a made-up one, which has no ground, anywhere.
func site(w: RailWorld, leg: Dictionary, rng: RandomNumberGenerator, how: Dictionary) -> Dictionary:
	if not w.scenery.get("geographic", false): return super(w, leg, rng, how)
	var banks: Array = cuttings().get(leg.edge, [])
	if banks.is_empty() or w.graph.edges[leg.edge].length < banks[-1][1]: return {}
	var place := super(w, leg, rng, how)
	if place.is_empty(): return {}
	var bank: Array = banks[rng.randi_range(0, banks.size() - 1)]
	place.s = lerpf(bank[0], bank[1], rng.randf_range(.3, .7))
	place.side = int(bank[2])
	place.height = float(bank[3])
	return place

func why() -> String: return "rocks have fallen on the line ahead"
func waits_for(_run) -> String: return "We are waiting because rocks have fallen on the line ahead. They are being cleared away; we go on slowly as soon as there is room."
func said_shut(run) -> String:
	return "Rocks and earth have come down on the line %s, towards %s. Men are clearing it, for %s. Trains towards %s are held at %s or before; the line the other way works as usual." % [run.place.where, run.place.towards, about(run.data.opens - run.now()), run.place.towards, held_name(run)]
func said_open(run) -> String:
	return "The rocks %s are off the rails. Trains towards %s may go one after another, at %d km/h past the place, while the bank is looked at." % [run.place.where, run.place.towards, roundi(KMH)]
func said_over(run) -> String:
	return "The bank %s is safe. Trains towards %s run at line speed again." % [run.place.where, run.place.towards]

func sight(w: RailWorld, run, event: Dictionary, row: Dictionary) -> void:
	super(w, run, event, row)
	row.done = cleared(run)
