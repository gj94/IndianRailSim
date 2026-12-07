extends RefCounted
## What a time cell accepts (docs/tt-builder-app.md): 0615, 615, 6:15, 06:15:30, 6.15,
## +3 (minutes after the previous time), +1:30 (a minute and a half after it), D2 06:15
## or 30:15 for the next morning; an empty cell clears the time. A time more than twelve
## hours before the previous one is read as the next morning. Anything the app does not
## read itself goes to the core's parse_time.

const DAY := 86400


## {ok, value, error}. `previous` is the time before this cell (-1 if none);
## `core_parse` is the core's parse_time (a Callable, optional).
static func parse_cell(text: String, previous: int, core_parse := Callable()) -> Dictionary:
	var t := text.strip_edges()
	if t.is_empty() or t == "-" or t == "--":
		return {"ok": true, "value": -1, "error": ""}
	if t.begins_with("+"):
		if previous < 0:
			return {"ok": false, "value": -1, "error": "+%s needs a time before it." % t.substr(1)}
		var step := _parse_step(t.substr(1))
		if step < 0:
			return {"ok": false, "value": -1, "error": "Not a step: %s (try +3 or +1:30)." % t}
		return {"ok": true, "value": previous + step, "error": ""}
	var day := 0
	var upper := t.to_upper()
	if upper.begins_with("D2"):
		day = DAY
		t = t.substr(2).strip_edges().trim_prefix("-").strip_edges()
	var value := parse_clock(t)
	if value < 0 and core_parse.is_valid():
		var parsed = core_parse.call(t)
		if typeof(parsed) in [TYPE_INT, TYPE_FLOAT] and parsed >= 0:
			value = int(parsed)
	if value < 0:
		return {"ok": false, "value": -1, "error": "Not a time: %s (try 0615, 6:15 or +3)." % text.strip_edges()}
	value += day
	if previous >= 0 and value < previous - DAY / 2 and day == 0:
		value += DAY
	return {"ok": true, "value": value, "error": ""}


## A clock time: 615, 0615, 061530, 6:15, 06:15:30, 6.15; hours up to 47. -1 if not one.
static func parse_clock(text: String) -> int:
	var t := text.strip_edges().replace(".", ":").replace("h", ":")
	if t.is_empty():
		return -1
	var parts: PackedStringArray
	if t.is_valid_int():
		match t.length():
			1, 2:
				parts = PackedStringArray([t, "0"])
			3, 4:
				parts = PackedStringArray([t.left(t.length() - 2), t.right(2)])
			5, 6:
				parts = PackedStringArray([t.left(t.length() - 4), t.substr(t.length() - 4, 2), t.right(2)])
			_:
				return -1
	else:
		parts = t.split(":")
	if parts.size() < 2 or parts.size() > 3:
		return -1
	for p in parts:
		if p.is_empty() or not p.is_valid_int() or int(p) < 0:
			return -1
	var h := int(parts[0])
	var m := int(parts[1])
	var s := int(parts[2]) if parts.size() == 3 else 0
	if h > 47 or m > 59 or s > 59 or parts[1].length() != 2:
		return -1
	return h * 3600 + m * 60 + s


## A step after `+`: 3 (minutes), 2.5 (minutes), 1:30 (minutes and seconds), 90s (seconds).
static func _parse_step(text: String) -> int:
	var t := text.strip_edges()
	if t.ends_with("s") and t.trim_suffix("s").is_valid_int():
		return int(t.trim_suffix("s"))
	if t.ends_with("m"):
		t = t.trim_suffix("m")
	if t.is_valid_int():
		return int(t) * 60
	if t.is_valid_float():
		return int(round(float(t) * 60.0))
	var parts := t.split(":")
	if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int() and parts[1].length() == 2 and int(parts[1]) < 60:
		return int(parts[0]) * 60 + int(parts[1])
	return -1


## A duration as 1:30 (minutes:seconds) or 1h05 for an hour or more.
static func duration_text(seconds: int) -> String:
	var sign := "-" if seconds < 0 else ""
	var s := absi(seconds)
	if s >= 3600:
		return "%s%dh%02d" % [sign, s / 3600, (s % 3600) / 60]
	return "%s%d:%02d" % [sign, s / 60, s % 60]


## A clock time for labels and axes, written as the core writes times: 06:15, 06:15:30,
## 00:15+1 after midnight.
static func clock_text(seconds: int) -> String:
	if seconds < 0:
		return ""
	var day := seconds / DAY
	var s := seconds % DAY
	var text := "%02d:%02d" % [s / 3600, (s % 3600) / 60]
	if s % 60 != 0:
		text += ":%02d" % (s % 60)
	return text if day == 0 else "%s+%d" % [text, day]
