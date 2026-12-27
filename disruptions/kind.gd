extends RefCounted
## One kind of thing that goes wrong on the railway: a signal failure, an engine that
## fails, a slow order. A new kind is ONE new script in res://disruptions/kinds/ that
## extends this one (registry.gd finds it by itself); docs/disruptions/base.md has a
## worked example.
##
## A kind keeps nothing in its own variables: one object of it serves every railway.
## What a disruption must remember goes in `run.data` (plain numbers, texts, arrays and
## dictionaries), which is saved with the game. `run` is disruptions/run.gd: it holds
## the place, the clock and the effects, and has the methods that make things happen.

## A short name in lower case, the same for good: saves and settings use it.
func id() -> String: return ""

## What the player reads: "Signal failure".
func title() -> String: return "Disruption"

## How often this kind is drawn beside the others (1 = as often as most). 0: never drawn,
## only when asked for by name.
func weight(_w: RailWorld) -> float: return 1.0
## Only an example for who writes a kind, or for a test: no drive is offered with it.
func example() -> bool: return false

## The choices of a day ("few", "bad") in which it may be the engine or the coaches of the train at the player's own
## controls that fail so: control.gd draws that apart from the rest, seldom (OWN).
func own_fault() -> Array: return []

## Whether it can cost the railway an hour and more. With "a few" such a one is drawn less often, and
## two of them are never on one single line.
func heavy() -> bool: return false

## Where and what: a place that makes sense on this railway now, as a Dictionary (free,
## but plain data), or {} when there is none at the moment (another kind is drawn then).
## `ctx`: {rng: RandomNumberGenerator, train: a train id to choose a place ahead of, or
## "", control}. Take all chance from ctx.rng, and nothing from the clock on the wall.
## Name what the place has with these keys, so the base keeps two disruptions from falling
## on the same station or section: `signal_id`, `edge`, `edges`, `points`, `station`, `train`.
func pick(_w: RailWorld, _ctx: Dictionary) -> Dictionary: return {}

## Minutes from the start to the end when nothing else ends it (a kind may call
## run.end_in() or run.finish() itself). Drawn once, from `rng`.
func minutes(rng: RandomNumberGenerator) -> float: return rng.randf_range(10.0, 25.0)

## Minutes before the start at which people are told (warn). 0: it comes without warning.
func warning(_rng: RandomNumberGenerator) -> float: return 0.0

## Told of before it happens (only when warning() is more than 0): run.tell().
func warn(_run) -> void: pass

## Once a simulated second between warn() and begin().
func notice(_run) -> void: pass

## The longest it can last, in seconds, whatever can_end() says.
func longest() -> float: return 3.0 * 3600.0

## Whether it takes one of the places a day has for things going on at once (control.gd
## MODES `most`). False for what lies in the background for hours and hinders nothing else.
func counts() -> bool: return true

## What is known from the beginning of a day of this seed, wherever it is on the railway:
## [{place, starts: seconds after midnight, minutes}]. From `rng` and the layout only, not
## from the trains, so it is the same whenever the day is joined. `mode`: "few" or "bad".
func for_the_day(_w: RailWorld, _rng: RandomNumberGenerator, _mode: String) -> Array: return []

## It happens now: state the effects (run.hold_signal(), run.stand() ...) and tell people.
func begin(_run) -> void: pass

## Once a simulated second while it lasts. Change the effects as it develops.
func tick(_run) -> void: pass

## May it end now? Asked when its time is up; false keeps it going (until the base ends
## it: longest()).
func can_end(_run) -> bool: return true

## It is over. The base takes every effect of this run away right after this.
func end(_run) -> void: pass

## An authority this run asked for (run.ask()) was answered: `request` has `what`,
## `train`, `data` and `answer` ("given" or "refused"). Passing a stuck signal is the base's own
## business and does not come here.
func answered(_run, _request: Dictionary) -> void: pass
