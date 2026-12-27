extends RefCounted
## What people are told, in plain words, in the order it was said. One list for the
## driver, the dispatcher's desk and the passengers; a screen reads since(last seq it
## showed). Not RailWorld.events: a new event there stops a time skip.
const LIMIT := 200
const DRIVER := "driver"
const DESK := "desk"
const PASSENGERS := "passengers"
## {seq, clock, run, kind, to: [DRIVER...], train: id or "" (everybody), level: "info", "warn" or "clear", text}
var rows: Array = []
var said := 0

func say(clock: float, run: int, kind: String, to: Array, text: String, train: String = "", level: String = "info") -> Dictionary:
	said += 1
	var row := {seq = said, clock = clock, run = run, kind = kind, to = to.duplicate(), train = train, level = level, text = text}
	rows.append(row)
	if rows.size() > LIMIT: rows.pop_front()
	return row

## The notices after number `seq`: those for `to` ("" any), and of those for a train the
## ones for `train` ("" any). The oldest first.
func since(seq: int, to: String = "", train: String = "") -> Array:
	return rows.filter(func(r): return r.seq > seq and (to.is_empty() or to in r.to) and (train.is_empty() or r.train.is_empty() or r.train == train))
