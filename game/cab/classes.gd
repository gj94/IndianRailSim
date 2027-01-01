extends RefCounted
## Which vehicle has a working driver's desk, and where its description is (docs/cabs/system.md).
## A new class is one line here and its own files.
const DESKS := {
	wap7 = "res://game/cab/wap7.gd",
	ir_wap5 = "res://game/cab/wap5.gd",
	ab2_wap5 = "res://game/cab/ab2_wap5.gd",
	vb_dtc = "res://game/cab/vande_bharat.gd",
	ir_wdm3a = "res://game/cab/wdm3.gd",
	ir_wdm3d = "res://game/cab/wdm3d.gd",
	ir_wap4 = "res://game/cab/wap4.gd",
	ir_memu_dmc = "res://game/cab/memu.gd",
	ir_demu_dpc = "res://game/cab/demu.gd",
	ir_chn_dmc = "res://game/cab/chn_emu.gd",
	ir_wdp4 = "res://game/cab/wdp4.gd",
	ir_wdp4b = "res://game/cab/wdp4b.gd",
	ir_wdp4d = "res://game/cab/wdp4d.gd",
	wag9 = "res://game/cab/wag9.gd",
	wag12b_a = "res://game/cab/wag12b.gd",
	wag12b_b = "res://game/cab/wag12b.gd",
}
## Descriptions given by a test or a tool, before those above: key -> description.
static var given := {}
static var _read := {}

## The description of a vehicle's desk, or {} when it has none (yet).
static func desk(key: String) -> Dictionary:
	if given.has(key): return given[key]
	if not DESKS.has(key): return {}
	if not _read.has(key):
		var script = load(DESKS[key]) if ResourceLoader.exists(DESKS[key]) else null
		_read[key] = script.DESK if script != null else {}
	return _read[key]

## The driver's eye in a vehicle: the description's `eye` (front cab, turned for the rear one) where it gives
## one, else the vehicle's own mark. `eyes`: the marks of the vehicle files; `opposite`: driven from its rear cab.
static func eye(key: String, eyes: Array, opposite: bool) -> Vector3:
	var own = desk(key).get("eye")
	if own != null: return Vector3(-own.x, own.y, -own.z) if opposite else own
	var at: Array = eyes[1 if opposite and eyes.size() > 1 else 0].position
	return Vector3(-at[0], at[1], -at[2]) if opposite and eyes.size() < 2 else Vector3(at[0], at[1], at[2])

## The keys with a desk among the trains of a railway: what is made ready behind the loading screen.
static func used(trains: Array) -> Array:
	var Stock := preload("res://sim/stock/ported_stock.gd")
	var out := []
	var seen := {}
	for t: Train in trains:
		var rake := t.stock_kind + "|" + t.rake_profile
		if seen.has(rake) or not t.stock_kind.begins_with("ported:"): continue
		seen[rake] = true
		for entry: Dictionary in Stock.formation(t.stock_kind.trim_prefix("ported:"), t.rake_profile):
			if not out.has(entry.model) and not desk(entry.model).is_empty(): out.append(entry.model)
	return out
