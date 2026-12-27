extends "res://game/cab/demu_screen.gd"
## The DEMU driver's right display: the table of the three power cars (docs/cabs/demu.md, section 3).
## The game knows the notch; everything of the engine, its generator and the air is "--".
const ROWS := ["Notch", "EngRpm", "Op mode", "TE", "KWRef", "KWFbk", "DCLV", "DCLI", "MRPR", "BP", "BC", "LOP", "FOP", "BAP", "EWT", "BATV110", "ABCHOPI", "BATV24", "BATI24", "FOL"]
const COLUMNS := [0.0, 254.0, 510.0, 766.0, 1022.0]
const HEAD := Color("1c2f6b")

func shown(v) -> Array: return _head(v) + [roundi(v.notch), units(v)]

func paint(on: Control, now: Array) -> void:
	_page(on, now)
	on.draw_rect(Rect2(2, 36, 1020, 36), HEAD)
	for i in 4: _words(on, Rect2(COLUMNS[i], 36, 256, 36), ["Para Name", "Lead", "Remote1", "Remote2"][i], 27, WORDS, 700)
	var high := 568.0 / ROWS.size()
	for row in ROWS.size():
		var y := 74.0 + high * row
		on.draw_line(Vector2(2, y), Vector2(1022, y), LINE, 2.0)
		_words(on, Rect2(10, y, 240, high), ROWS[row], 24, WORDS, 700, HORIZONTAL_ALIGNMENT_LEFT)
		for i in 3:
			var what := NONE
			if row == 0 and i < now[3]: what = "IDLE" if now[2] == 0 else str(now[2])
			_words(on, Rect2(COLUMNS[i + 1] + 10, y, 236, high), what, 24, GOOD, 700, HORIZONTAL_ALIGNMENT_LEFT)
	for x: float in COLUMNS: on.draw_line(Vector2(x + 2, 36), Vector2(x + 2, 642), LINE, 3.0)
	on.draw_line(Vector2(2, 642), Vector2(1022, 642), LINE, 2.0)
	_lines(on, now)
