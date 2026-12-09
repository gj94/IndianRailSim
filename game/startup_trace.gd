extends RefCounted
## Where the time goes between starting a journey and seeing the railway.
## `--startup-trace` after `--` prints one line per stage; the benchmark report
## carries the same rows as `startup`. Costs nothing when neither asks for it.
const Load := preload("res://game/journey_load_log.gd")
static var enabled := "--startup-trace" in OS.get_cmdline_user_args() or "--benchmark" in OS.get_cmdline_user_args()
static var rows: Array = []
static var _last := 0

## Time since the previous mark is charged to `label`. The first mark is
## charged from engine start.
static func mark(label: String) -> void:
	Load.mark("setup: "+label)
	if not enabled: return
	var now := Time.get_ticks_msec()
	rows.append({stage=label, ms=now - _last, at_ms=now})
	if "--startup-trace" in OS.get_cmdline_user_args(): print("STARTUP %-30s %6d ms" % [label, now - _last])
	_last = now

## A stage that ran on its own thread: recorded without moving the clock.
static func note(label: String, ms: int) -> void:
	Load.mark("setup: %s took %d ms on its own thread" % [label, ms])
	if not enabled: return
	rows.append({stage=label, ms=ms, lane=true})
	if "--startup-trace" in OS.get_cmdline_user_args(): print("STARTUP   %-28s %6d ms (on its own thread)" % [label, ms])
