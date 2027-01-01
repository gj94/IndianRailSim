extends RefCounted
## Where each vehicle that can lead a train carries its main headlight (docs/headlights.md):
## for each end, the height over the rail top and the place along the car (its own frame, front
## towards -z), read off the lamps on its model. The pair of lamps sits on the centre line; the
## Vande Bharat's stand either side of its nose (ported_train_view.gd lamp_sides) and its light
## comes from between them. tests/test_night_lights.gd holds this table against the models.
const PLACES := {
	"wap7": {front = [1.99, -9.65], rear = [1.99, 9.65]},
	"wag9": {front = [2.50, -9.61], rear = [2.50, 9.61]},
	"wag12b_a": {front = [2.27, -9.19]},
	"wag12b_b": {front = [2.27, -9.19]},
	"ab2_wap5": {front = [3.70, -8.43], rear = [3.99, 8.22]},
	"ir_wap4": {front = [3.85, -8.53], rear = [3.85, 8.53]},
	"ir_wap5": {front = [2.25, -8.47], rear = [2.25, 8.47]},
	"ir_wdm3a": {front = [3.48, -7.61], rear = [3.52, 7.60]},
	"ir_wdm3d": {front = [3.63, -8.31], rear = [3.66, 8.30]},
	"ir_wdp4": {front = [2.70, -9.67], rear = [3.60, 9.32]},
	"ir_wdp4b": {front = [2.70, -9.67], rear = [3.60, 9.32]},
	"ir_wdp4d": {front = [2.74, -10.64], rear = [2.74, 10.64]},
	"ir_emu_dmc": {front = [3.65, -9.87]},
	"ir_chn_dmc": {front = [3.66, -10.10]},
	"ir_memu_dmc": {front = [3.65, -10.09]},
	"ir_demu_dpc": {front = [3.65, -10.31]},
	"vb_dtc": {front = [2.10, -11.70]}}
## The light stands this far in front of its glass, so its own lamp housing throws no shadow.
const AHEAD := .12
const HEIGHT := 1.99 # the usual one (WAP-7), for a vehicle with no headlamp of its own

## [height, z] of the light at one end of a vehicle `pitch` long.
static func at(model: String, rear: bool, pitch: float) -> Array:
	var place: Array = PLACES.get(model, {}).get("rear" if rear else "front", [])
	if place.is_empty(): return [HEIGHT, pitch * .5 - .30 if rear else -pitch * .5 + .30]
	return [place[0], float(place[1]) + (AHEAD if rear else -AHEAD)]

## The headlight's height on a train not drawn: its leading vehicle's. Once per formation.
static var _heights := {}
static func height_of(t: Train) -> float:
	if not t.stock_kind.begins_with("ported:"): return HEIGHT
	var backwards := t.cab_end == 2
	var key := [t.stock_kind, t.rake_profile, backwards]
	if not _heights.has(key):
		var cars := preload("res://sim/stock/ported_stock.gd").formation(t.stock_kind.trim_prefix("ported:"), t.rake_profile)
		var lead: Dictionary = cars[-1 if backwards else 0]
		_heights[key] = at(lead.model, bool(lead.reverse) != backwards, lead.pitch)[0]
	return _heights[key]
