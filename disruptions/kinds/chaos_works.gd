extends "res://disruptions/blocked_line.gd"
## Track work that cannot wait: a gang has one line of a double line to itself, then stands clear while trains pass
## slowly, and goes home (docs/chaos-core.md).

func id() -> String: return "chaos_works"
func title() -> String: return "Track work"
func what() -> String: return "works"
## Less in heavy rain: nobody packs ballast then.
func odds(_w: RailWorld, how: Dictionary) -> float: return 1.0 if not LocalWeather.can_rain(how.weather) else .7
func shut_minutes() -> Array: return [8.0, 18.0]
func slow_minutes() -> Array: return [6.0, 12.0]

func why() -> String: return "a gang is working on the track ahead"
func waits_for(_run) -> String: return "We are waiting for a gang that is working on the track ahead. We go on as soon as they are clear of it."
func said_shut(run) -> String:
	return "A gang has the line %s, towards %s: sleepers have to be packed at once. Nothing runs there for %s. Trains towards %s are held at %s or before; the line the other way works as usual." % [run.place.where, run.place.towards, about(run.data.opens - run.now()), run.place.towards, held_name(run)]
func said_open(run) -> String:
	return "The gang %s stands clear. Trains towards %s may go one after another, at %d km/h over the place." % [run.place.where, run.place.towards, roundi(KMH)]
func said_over(run) -> String:
	return "The gang %s is done and off the track. Trains towards %s run at line speed again." % [run.place.where, run.place.towards]
