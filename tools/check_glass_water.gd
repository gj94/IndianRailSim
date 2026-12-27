extends SceneTree
## The windscreen's water on the real graphics card (game/glass_water.gd; docs/windshield-rain.md):
## that no water is lost or made, that small drops stick and big ones run, which way the water goes
## standing and at speed, that a blade clears its arc, that a dry glass stays dry and a wet one dries.
## Windowed (headless Godot has no compute), about 15 s:
##   <godot> --path . --resolution 320x180 --script res://tools/check_glass_water.gd
## Prints PASS / FAIL lines; exit code 1 when any fails.
const Water := preload("res://game/glass_water.gd")
const SECONDS := 8.0
var _runs := {}
var _failed := 0

func _initialize() -> void:
	run.call_deferred()

static func glass(rake_deg: float) -> Dictionary:
	var size := Vector2(1.2, 0.9)
	var grid := Vector2i(120, 90)
	var mask := PackedByteArray(); mask.resize(grid.x * grid.y); mask.fill(1)
	return {size = size, grid = grid, mask = mask, rake_deg = rake_deg, frame = Transform3D(Basis.IDENTITY, Vector3(-0.6, 1.9, 0.0))}

func _add(called: String, rake: float, rain: float, kmh: float, more := {}) -> void:
	var w := Water.new()
	var wipers := [{pivot = Vector2(0.6, 0.02), r0 = 0.15, r1 = 0.8, park = 0.2, phi = 0.0}] if more.has("sweep") else []
	w.setup(glass(rake), wipers, "low")
	w.rain = rain; w.speed = kmh / 3.6
	for k in more:
		if k in w: w.set(k, more[k])
	_runs[called] = {water = w, sweep = more.get("sweep", false), stop = more.get("stop", INF), at_stop = 0.0}

func _check(what: String, good: bool, note := "") -> void:
	if not good: _failed += 1
	print("%s %s%s" % ["PASS" if good else "FAIL", what, "  (" + note + ")" if not note.is_empty() else ""])

func _count() -> void:
	for r in _runs.values(): r.water.read_account()
	for i in 12: await process_frame

func run() -> void:
	if not Water.supported():
		print("FAIL no compute here: run it in a window"); quit(1); return
	_add("dry", 20.0, 0.0, 60.0)
	_add("drizzle, standing", 12.0, 0.15, 0.0)
	_add("downpour, standing", 12.0, 1.0, 0.0)
	_add("downpour, 130, upright", 12.0, 1.0, 130.0)
	_add("downpour, 130, raked", 55.0, 1.0, 130.0)
	_add("steady, 60, no wiper", 30.0, 0.7, 60.0)
	_add("steady, 60, wiped", 30.0, 0.7, 60.0, {sweep = true})
	_add("roof only", 30.0, 0.0, 20.0, {roof_pour = 0.8, acceleration = -1.0})
	_add("rain then dry", 30.0, 0.7, 100.0, {stop = 4.0})
	await process_frame
	await process_frame
	var t := 0.0
	var half := false
	while t < SECONDS:
		t += 4.0 / 60.0
		for r in _runs.values():
			if t > r.stop: r.water.rain = 0.0
			# (A slow wiper: a stroke in three quarters of a second.)
			var a: float = 0.2 + (PI - 0.4) * (0.5 - 0.5 * cos(t * TAU / 1.5)) if r.sweep else 0.0
			r.water.run_steps(4, PackedFloat32Array([a] if r.sweep else []))
		if t > 4.0 and not half:
			half = true
			_runs["rain then dry"].water.read_account()
		await process_frame
		if half and _runs["rain then dry"].at_stop == 0.0 and not _runs["rain then dry"].water.account.is_empty():
			var a: Dictionary = _runs["rain then dry"].water.account
			_runs["rain then dry"].at_stop = a.film + a.drops
	await _count()
	var got := {}
	for k: String in _runs:
		var a: Dictionary = _runs[k].water.account
		if a.is_empty():
			_check(k, false, "nothing counted"); continue
		got[k] = a
		print("  %-26s landed %8.0f  left on it %7.0f  %5d drops, %4d running (%d up, %d down)  balance %.5f mm3" % [k, a.landed, a.film + a.drops, a.count, a.running, a.up, a.down, a.balance])
	if got.size() == _runs.size():
		var worst := 0.0
		for a in got.values(): worst = maxf(worst, absf(a.balance))
		_check("no water is lost or made", worst < 0.01, "worst %.5f mm3" % worst)
		_check("a dry glass stays dry", got["dry"].landed == 0.0 and got["dry"].count == 0)
		var a: Dictionary = got["drizzle, standing"]
		_check("a drizzle's drops hang where they landed", a.count > 50 and a.running < a.count * 0.05, "%d of %d run" % [a.running, a.count])
		a = got["downpour, standing"]
		_check("a downpour's run", a.running > 20)
		_check("standing, water runs down", a.down > 10 * maxi(int(a.up), 1), "%d down, %d up" % [a.down, a.up])
		for k in ["downpour, 130, upright", "downpour, 130, raked"]:
			a = got[k]
			_check("%s: water runs up" % k, a.up > 4 * maxi(int(a.down), 1), "%d up, %d down" % [a.up, a.down])
		var with: Dictionary = got["steady, 60, wiped"]
		var without: Dictionary = got["steady, 60, no wiper"]
		_check("a wiper clears the glass", with.film + with.drops < 0.6 * (without.film + without.drops), "%.0f mm3 against %.0f" % [with.film + with.drops, without.film + without.drops])
		_check("the roof's water comes down the glass", got["roof only"].landed > 1000.0 and got["roof only"].ran_off + got["roof only"].film + got["roof only"].drops > 1000.0)
		a = got["rain then dry"]
		_check("a wet glass dries", a.film + a.drops < _runs["rain then dry"].at_stop, "%.0f mm3, %.0f when the rain stopped" % [a.film + a.drops, _runs["rain then dry"].at_stop])
	for r in _runs.values(): r.water.release()
	Water.forget()
	await process_frame
	await process_frame
	print("GLASSWATER %s" % ("all pass" if _failed == 0 else "%d failed" % _failed))
	quit(0 if _failed == 0 else 1)
