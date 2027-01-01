extends RefCounted
## The trains a custom service can be run with. A fixed list: nothing is put together by the
## player. `kmh`: the highest speed it is timed and driven at, as in the running day.
## `line`: only on the railway with this line (Kerala.switch_on): the suburban EMU is too wide for a railway without
## the second list of close tracks, which comes with the line into Chennai (sim/fouling.gd).
const Stock := preload("res://sim/stock/ported_stock.gd")
const Kerala := preload("res://sim/layouts/kerala_coast.gd")
const LIST := [
	{id = "lhb", name = "WAP-7 + LHB, 22 coaches", stock = "lhb", rake = "express", kmh = 110, type = "superfast"},
	{id = "icf", name = "WAP-7 + ICF, 22 coaches", stock = "icf", rake = "express", kmh = 110, type = "mail"},
	{id = "icf_seated", name = "WAP-7 + ICF, 20 seated coaches", stock = "icf", rake = "passenger", kmh = 110, type = "local"},
	{id = "lhb_wap5", name = "WAP-5 + LHB, 22 coaches", stock = "lhb_wap5", rake = "express", kmh = 110, type = "superfast"},
	{id = "lhb_wap4", name = "WAP-4 + LHB, 22 coaches", stock = "lhb_wap4", rake = "express", kmh = 110, type = "superfast"},
	{id = "lhb_wdp4d", name = "WDP-4D diesel + LHB, 22 coaches", stock = "lhb_wdp4d", rake = "express", kmh = 110, type = "superfast"},
	{id = "icf_wdm3a", name = "WDM-3A diesel + ICF, 22 coaches", stock = "icf_wdm3a", rake = "express", kmh = 110, type = "mail"},
	{id = "lhb_wag9", name = "WAG-9 goods engine + LHB, 22 coaches", stock = "lhb_wag9", rake = "express", kmh = 110, type = "mail"},
	{id = "icf_wag9", name = "WAG-9 goods engine + ICF, 22 coaches", stock = "icf_wag9", rake = "express", kmh = 110, type = "mail"},
	{id = "vb16", name = "Vande Bharat, 16 cars", stock = "vb16", rake = "fixed", kmh = 130, type = "vb"},
	{id = "vb8", name = "Vande Bharat, 8 cars", stock = "vb8", rake = "fixed", kmh = 130, type = "vb"},
	{id = "vb16o", name = "Vande Bharat orange, 16 cars", stock = "vb16o", rake = "fixed", kmh = 130, type = "vb"},
	{id = "vb8o", name = "Vande Bharat orange, 8 cars", stock = "vb8o", rake = "fixed", kmh = 130, type = "vb"},
	{id = "ab2", name = "Amrit Bharat 2.0, 22 coaches", stock = "ab2", rake = "fixed", kmh = 110, type = "mail"},
	{id = "tejas", name = "Tejas, 12 chair cars", stock = "tejas", rake = "fixed", kmh = 110, type = "superfast"},
	{id = "humsafar", name = "Humsafar, 16 AC coaches", stock = "humsafar", rake = "fixed", kmh = 110, type = "superfast"},
	{id = "garibrath", name = "Garib Rath, 16 AC coaches", stock = "garibrath", rake = "fixed", kmh = 110, type = "superfast"},
	{id = "antyodaya", name = "Antyodaya, 16 general coaches", stock = "antyodaya", rake = "fixed", kmh = 110, type = "superfast"},
	{id = "ddeck", name = "Double Decker, 10 coaches", stock = "ddeck", rake = "fixed", kmh = 110, type = "superfast"},
	{id = "memu3", name = "MEMU, 8 cars", stock = "memu3", rake = "fixed", kmh = 110, type = "local"},
	{id = "demu", name = "DEMU, 6 cars", stock = "demu", rake = "fixed", kmh = 110, type = "local"},
	{id = "emu_chn", name = "Chennai suburban EMU, 12 cars", stock = "emu_chn", rake = "fixed", kmh = 100, type = "local", line = "chennai_line"},
]

static func offered() -> Array: return LIST.filter(func(row): return not row.has("line") or Kerala.switch_on(row.line))

static func find(id: String) -> Dictionary:
	for row: Dictionary in offered():
		if row.id == id: return row
	return {}

## The consist as the sim has it, at the speed it is run at here.
static func train(row: Dictionary, id: String = "custom") -> Train:
	var t := Train.new(id, 1.0)
	Stock.configure(t, row.stock, row.rake)
	t.max_speed = minf(t.max_speed, float(row.kmh) / 3.6)
	return t
