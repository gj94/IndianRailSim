extends RefCounted
## One disruption: its life, its place and what it does to the railway.
##
## A run only STATES its effects, below, and may change them at any time. control.gd
## puts the effects of all runs together, makes the railway follow, and puts everything
## back when no run states it any more. So a kind never undoes anything, two disruptions
## on one place do not end each other, and nothing is left behind.
##
## Everything here is plain data in `state`, which is what is saved.
## (Whatever a kind does, its disruption is over kind.longest() after it began.)
const EFFECTS := ["signals", "points", "by_hand", "shows", "shut", "closed", "avoid", "edge_speed", "train_speed", "train_rank", "train_power", "dead", "standing", "unreliable"]

var state := {}
var changed := true # an effect changed since control last looked
var _control: WeakRef

func _init(owner, saved: Dictionary) -> void:
	_control = weakref(owner)
	state = saved

static func fresh(count: int, kind_id: String, chosen: Dictionary, starts: float, warns: float, ends: float, rng_seed: int) -> Dictionary:
	var effects := {}
	for name in EFFECTS: effects[name] = {}
	return {number = count, kind = kind_id, place = chosen, phase = "waiting", stage = "", warns = warns, starts = starts, ends = ends,
		began = -1.0, finished = false, rng = rng_seed, data = {}, effects = effects}

# --- what it is ----------------------------------------------------------------

func number() -> int: return state.number
func kind(): return preload("res://disruptions/registry.gd").kind(state.kind)
func world() -> RailWorld: return control().world()
func control(): return _control.get_ref()
## The place kind.pick() chose.
var place: Dictionary:
	get: return state.place
## What the kind wants to remember; saved.
var data: Dictionary:
	get: return state.data
## Any words of the kind's own for how far it has come ("inspecting"); for screens too.
var stage: String:
	get: return state.stage
	set(value): state.stage = value
func now() -> float: return world().clock_seconds()
## "waiting", "warned", "active" or "over".
var phase: String:
	get: return state.phase
## Seconds since it began.
func lasted() -> float: return now() - state.began if state.began >= 0.0 else 0.0
func ends_at() -> float: return state.ends

## A number from 0 to 1, the next of this run's own series (the same on every run of the day).
func chance() -> float:
	state.rng += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = state.rng
	rng.randi()
	return rng.randf()

func train(id: String) -> Train: return world().trains.get(id)

# --- how long it lasts -----------------------------------------------------------

func end_in(minutes: float) -> void: state.ends = now() + minutes * 60.0
## Over at the end of this second, whatever kind.can_end() says.
func finish() -> void:
	state.ends = now()
	state.finished = true

# --- what it does ----------------------------------------------------------------
# `why`: plain words the player may read, as the end of "Signal X: ...".

## The signal stays at danger. A train may pass it only on an authority, which the base
## asks for and gives by itself (authority.gd). It goes to danger as soon as no train is
## too close to stop at it.
func hold_signal(id: String, why: String) -> void: _state("signals", id, why)
## The points stay as they lie: only routes over them as they lie can be set. Roads a train
## could not get to, or not out of again, are left out of its plans (roads.gd).
## `by_hand`: somebody winds them over when a train wants it, so its plans may count on them.
func stick_points(node: String, why: String, by_hand: bool = false) -> void:
	_state("points", node, why)
	if by_hand: _state("by_hand", node, why)
## The track shows occupied with nothing on it: no route over it, and trains pass the
## signal before it only on an authority, as above.
func show_occupied(edge: String, why: String) -> void: _state("shows", edge, why)
## Nothing may run onto this track, authority or not. Also a set of points, by its own name:
## no road over them, whichever way they lie (somebody works at them).
func block(edge: String, why: String) -> void: _state("shut", edge, why)
## No train is let in from outside: one is kept at the station or signal before. A train that
## is inside already runs on. `who`: "all", or "electric" for trains that need the wire.
func close(edges: Array, why: String, who: String = "all") -> void:
	for edge: String in edges: _state("closed", edge, [why, who])
## The dispatcher makes no plan over this road (a platform road that cannot be reached).
## block() and show_occupied() say so by themselves.
func avoid(road: String, why: String) -> void: _state("avoid", road, why)
## A speed limit on track; never raises one. All trains, forecasts too.
func limit_speed(edges: Array, kmh: float) -> void:
	for edge: String in edges: _state("edge_speed", edge, maxf(1.0, kmh / 3.6))
## A speed limit on one train; never raises its own.
func limit_train(id: String, kmh: float) -> void: _state("train_speed", id, maxf(1.0, kmh / 3.6))
## The place the dispatcher gives the train among the others while this lasts (Train.dispatch_priority:
## sim/precedence.gd TIERS); never raises it. For a train so slow that others ought to pass it.
func rank_train(id: String, priority: int) -> void: _state("train_rank", id, priority)
## The share of its power the engine still gives, 0 to 1.
func reduce_power(id: String, share: float) -> void: _state("train_power", id, clampf(share, 0.0, 1.0))
## No current in the overhead line here: an electric train whose engine is on this track
## has no power (it coasts); diesels do not mind.
func cut_overhead(edges: Array, why: String) -> void:
	for edge: String in edges: _state("dead", edge, why)
## The train is brought to a stand and stays there. `hard`: by the emergency brake, else as at a
## signal; a driver at the controls is only told, and held once he has stopped. The dispatcher does not
## count on it to go on.
func stand(id: String, why: String, hard: bool = false) -> void: _state("standing", id, [why, hard])
## The dispatcher gives it no new road and makes no plan that needs it to move.
func unreliable(id: String, why: String) -> void: _state("unreliable", id, why)

func _state(effect: String, key: String, value) -> void:
	var table: Dictionary = state.effects[effect]
	if table.has(key) and table[key] == value: return
	table[key] = value
	changed = true

## Take back one effect ("signals", "standing" ...: EFFECTS), or all of that sort.
func lift(effect: String, key: String = "") -> void:
	var table: Dictionary = state.effects[effect]
	if key.is_empty():
		if table.is_empty(): return
		table.clear()
	elif not table.erase(key): return
	changed = true

func lift_all() -> void:
	for name in EFFECTS: lift(name)

func states(effect: String, key: String) -> bool: return state.effects[effect].has(key)

# --- people ------------------------------------------------------------------------

## Tell the driver of `train`, the dispatcher's desk, or its passengers ("" train: all).
## One text for each reader reads better than one for all.
func tell(to: Array, text: String, train_id: String = "", level: String = "warn") -> void:
	control().feed.say(now(), state.number, state.kind, to, text, train_id, level)

## Ask the player (or, when nobody answers within `wait` seconds, the automatic
## dispatcher, which gives it) for an authority of this kind's own; kind.answered() gets
## the answer. The same `what` for the same train is asked once. Its number.
func ask(what: String, train_id: String, text: String, wait: float = 60.0, more: Dictionary = {}) -> int:
	return control().authority.ask(state.number, what, train_id, "", text, wait, more)
