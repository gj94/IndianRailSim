extends "res://tools/chennai_trial.gd"
## tools/chennai_trial.gd with the Chennai EMU (`emu_chn`) as every suburban train (docs/chennai/emu.md "Width"), and the close
## tracks as asked: `built` as the game has them, the list for all trains and the one for wide trains; `today` the first alone;
## `every` with the second counting for every train from Chengalpattu to Beach.
##   <godot> --headless --path . --script res://tools/chennai_emu_trial.gd -- [--rows=built|today|every] [--more=1.0: times as many EMUs] --hour=peak --hours=2 [as chennai_trial.gd]
const Stock := preload("res://sim/stock/ported_stock.gd")
const Close := preload("res://sim/track_fouling.gd")
const Moves := preload("res://tools/chennai_emu_moves.gd")

func put(group: String, stock: String, codes: Array, dir: int, count: int, first: float, hours: float, roads: Array) -> int:
	return super(group, stock, codes, dir, roundi(count * float(option("more", "1"))) if stock == "emu" else count, first, hours, roads)

func link() -> int:
	for t: Train in made:
		if t.can_change_ends: Stock.configure(t, "emu_chn", "")
	var rows := option("rows", "built")
	if rows == "today": w.set_fouls(Close.of(w.graph))
	elif rows == "every":
		var every := []
		for r: Dictionary in Close.wide(w.graph):
			if Moves.here(r.a) and Moves.here(r.b): var q := r.duplicate(); q.erase("wide"); every.append(q)
		w.set_fouls(Close.of(w.graph) + every)
	print("ROWS %s: %d places, %d of them for wide trains, %d EMUs; roads that count as one here: %s" % [rows, w.foul_rows.size(), w.foul_rows.filter(func(r): return r.get("wide", false)).size(),
		made.filter(func(t): return t.stock_kind == "ported:emu_chn").size(), w._fouls.as_one.keys().filter(func(k): return Moves.here(k))])
	return super()
