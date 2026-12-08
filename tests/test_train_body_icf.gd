extends RefCounted
## ICF coaches: their measured shell, the open windows of the sleeper family, the rain gutter
## and its corner spouts (game/train_body_profiles.gd, game/train_body_spouts.gd). No window needed.
const Drops := preload("res://game/train_body_drops.gd")
const Profiles := preload("res://game/train_body_profiles.gd")
const Spouts := preload("res://game/train_body_spouts.gd")
const Water := preload("res://game/train_body_water.gd")

func _drops(model: String, rain: float, seconds: float = 20.0) -> Drops:
	var shape: Dictionary = Profiles.of(model)
	var d := Drops.new((float(shape.z1) - float(shape.z0)) / Water.TILES, float(shape.height), 1200, 5)
	d.set_lean(shape.lean)
	d.fall = float(shape.fall)
	d.gutter = shape.has("gutter")
	d.side_catch = Water.side_catch_at(shape.get("side_catch", []), rain)
	d.rain = rain
	for k in int(seconds * 30.0): d.step(1.0 / 30.0)
	return d

func _spouts(model: String, rain: float, kmh: float = 0.0, seconds: float = 20.0) -> Spouts:
	var s := Spouts.new(Profiles.of(model), 3)
	s.rain = rain
	s.air_along = kmh / 3.6
	for k in int(seconds * 30.0): s.step(1.0 / 30.0)
	return s

func test_every_icf_coach_has_the_shell():
	for model in ["icf_1a", "icf_2a", "icf_3a", "icf_cc", "icf_sl", "icf_gs", "icf_2s"]:
		var shape: Dictionary = Profiles.of(model)
		if shape.is_empty(): return "%s has no shape" % model
		var lip: Vector2 = Profiles.at(shape, 0.0)[0]
		var top: Vector2 = Profiles.at(shape, float(shape.height))[0]
		if absf(lip.y - 1.01) > 0.01 or absf(lip.x - 1.503) > 0.01: return "%s: the lip is the sole bar's lower edge (1.01 m up, 1.503 m out)" % model
		if top.y > 3.38 or absf(top.x - 1.622) > 0.005: return "%s: the strip ends on the upright side under the gutter, got %s" % [model, top]
		if not shape.has("gutter") or not shape.has("spouts"): return "%s has a gutter and corner spouts" % model
		if float(shape.z1) > 10.67 or float(shape.z0) < -10.67: return "%s: nothing beyond the body's ends (10.67 m)" % model
	return true

static func _windows(shape: Dictionary) -> Array:
	return (shape.get("holes", []) as Array).filter(func(h: Array) -> bool: return float(h[2]) > 1.5)

static func _open(shape: Dictionary, z: float, y: float) -> bool:
	for h: Array in shape.get("holes", []):
		if z > float(h[0]) and z < float(h[1]) and y > float(h[2]) and y < float(h[3]): return true
	return false

func test_open_windows_only_on_non_ac_coaches():
	for model in ["icf_sl", "icf_gs", "icf_2s"]:
		if _windows(Profiles.of(model)).size() != 18: return "%s has 18 open barred windows" % model
	for model in ["icf_1a", "icf_2a", "icf_3a", "icf_cc"]:
		if not _windows(Profiles.of(model)).is_empty(): return "%s has sealed glass, drops are drawn on it" % model
	var sl: Dictionary = Profiles.of("icf_sl")
	# Measured: openings 0.60 m wide at a pitch of 0.84 m from z -7.44, 2.02-2.75 m up.
	if not _open(sl, -7.14, 2.4): return "the first window is open"
	if not _open(sl, 7.14, 2.4): return "the last window is open"
	if _open(sl, -6.72, 2.4): return "the pier between windows is paint"
	if _open(sl, 0.42, 1.9) or _open(sl, 0.42, 2.9): return "paint above and below the windows"
	if _open(sl, -9.0, 2.4): return "the door's window is glass while the door is shut"
	var u: Array = Profiles.hole_uniforms(sl, [1.0, -1.0])
	if int(u[2]) != 22 or Profiles.MAX_HOLES < 22: return "18 windows and 4 open doorways reach the shaders, got %d" % int(u[2])
	return true

func test_gutter_keeps_the_roofs_water_off_the_side():
	var heavy := _drops("icf_2a", 0.75)
	if heavy.stats.arrived != 0: return "in heavy rain no water comes over the gutter, %d drops did" % heavy.stats.arrived
	var storm := _drops("icf_2a", 1.0)
	if storm.stats.arrived == 0: return "in a cloudburst the gutter brims over along its length"
	var vb: Dictionary = Profiles.of("vb_tc_cc")
	var v := Drops.new(5.65, float(vb.height), 1200, 5)
	v.set_lean(vb.lean); v.fall = float(vb.fall); v.rain = 1.0
	for k in 600: v.step(1.0 / 30.0)
	if storm.stats.arrived * 1.5 > v.stats.arrived * 5.3 / 5.65: return "less comes over an ICF's gutter than off a Vande Bharat's roof"
	if heavy.running() * 3 > storm.running(): return "the side runs far more in a cloudburst than in heavy rain"
	if heavy.n < 100: return "the side below the gutter is wet with the rain that hits it, %d beads" % heavy.n
	return true

func test_spouts_pour_at_the_corners_from_the_gutter():
	var s := _spouts("icf_sl", 0.75)
	if s.mouths.size() != 4: return "a spout at each end of each side's gutter, got %d" % s.mouths.size()
	var g: Dictionary = Profiles.of("icf_sl").gutter
	for m: Vector3 in s.mouths:
		if absf(m.y - float(g.y)) > 0.03 or absf(absf(m.x) - float(g.x)) > 0.02: return "a spout is at the gutter's lip, got %s" % m
		if absf(m.z) > 10.6: return "a spout is on the body, not beyond its end"
	var out := PackedFloat32Array(); out.resize(s.capacity() * 20)
	var n := s.fill(out)
	var necks := 0
	for i in n:
		var o := Vector3(out[i * 20 + 3], out[i * 20 + 7], out[i * 20 + 11])
		# (The kind shares its number with the local x: game/train_body_pack.gd.)
		var kind: float = preload("res://game/train_body_pack.gd").fall_unpack_x(out[i * 20 + 16])[0]
		if kind == 1.0:
			necks += 1
			var at_mouth := false
			for m: Vector3 in s.mouths: at_mouth = at_mouth or o.is_equal_approx(m)
			if not at_mouth: return "a stream's neck starts at a spout"
		elif kind == 0.0 and absf(o.z) > 10.3:
			if o.y > float(g.y) or o.y < 2.4: return "a drop breaks off the neck below the spout, got y %.2f" % o.y
			if absf(out[i * 20 + 15] - (o.y - float(Profiles.of("icf_sl").ground))) > 0.001: return "a drop falls to the ground"
	if necks != 4: return "four streams in heavy rain, got %d" % necks
	if s.stats.landed == 0: return "the streams land on the ballast"
	return true

func test_spouts_follow_the_rain():
	var none := _spouts("icf_sl", 0.0)
	var light := _spouts("icf_sl", 0.25)
	var heavy := _spouts("icf_sl", 0.75)
	if none.stats.poured != 0: return "no rain, no stream"
	if heavy.stats.poured < light.stats.poured * 3: return "a downpour pours: %d drops against %d" % [heavy.stats.poured, light.stats.poured]
	if heavy.neck_of(0) <= light.neck_of(0) or light.neck_of(0) <= 0.0: return "the unbroken neck grows with the flow"
	if heavy.neck_of(0) > 0.8: return "a stream breaks into drops within a metre, got %.2f" % heavy.neck_of(0)
	var fast := _spouts("icf_sl", 0.75, 110.0)
	if fast.stats.landed != 0: return "no splashes under a coach running at 110 km/h"
	return true

func test_spouts_never_alike():
	var s := _spouts("icf_sl", 1.0)
	var sizes := {}
	var gaps := {}
	var last := -1.0
	for k in Spouts.RING:
		if s.drop_at[k] < -50.0: continue
		sizes[snappedf(s.drop_r[k], 0.0002)] = true
	var times := []
	for k in Spouts.RING:
		if s.drop_at[k] > -50.0: times.append(s.drop_at[k])
	times.sort()
	for t in times:
		if last >= 0.0: gaps[snappedf(t - last, 0.002)] = true
		last = t
	if sizes.size() < 6: return "a stream breaks into drops of many sizes, got %d" % sizes.size()
	if gaps.size() < 6: return "at uneven moments (a broken string, not a dotted line)"
	return true

func test_footsteps_hoods_and_overflow_drip():
	var heavy := _spouts("icf_sl", 0.75)
	var kinds := {}
	for src: Array in heavy.sources: kinds[int(src[5])] = int(kinds.get(int(src[5]), 0)) + 1
	for model in ["icf_2a", "icf_sl"]:
		var lips: Array = Profiles.of(model).get("lips", [])
		if lips.size() != 2 or absf(float(lips[0][2]) - 0.44) > 0.01 or absf(float(lips[0][3]) - 1.75) > 0.01: return "%s: the water under each doorway leaves from the footsteps' lowest tread (the shared lips)" % model
	if int(kinds.get(1, 0)) != 36: return "a window head over each open window on both sides, got %d" % int(kinds.get(1, 0))
	var ac := Spouts.new(Profiles.of("icf_2a"), 3)
	for src: Array in ac.sources:
		if int(src[5]) == 1: return "sealed AC windows have no window heads dripping"
	var hoods := 0
	var over := 0
	for k in Spouts.DRIPS:
		if heavy.drip_at[k] < -50.0: continue
		var p: Vector3 = heavy.drip_pos[k]
		if p.y < 3.0: hoods += 1
		else: over += 1
	if hoods == 0: return "in heavy rain the window heads drip"
	if over != 0: return "the gutter brims over only in a cloudburst"
	var storm := _spouts("icf_sl", 1.0)
	var zs := {}
	for k in Spouts.DRIPS:
		if storm.drip_at[k] > -50.0 and storm.drip_pos[k].y > 3.0: zs[snappedf(storm.drip_pos[k].z, 0.5)] = int(zs.get(snappedf(storm.drip_pos[k].z, 0.5), 0)) + 1
	if zs.is_empty(): return "in a cloudburst the gutter brims over"
	var most := 0
	for z in zs: most = maxi(most, zs[z])
	var total := 0
	for z in zs: total += zs[z]
	if most * zs.size() < total * 2: return "it brims over unevenly, at a few low points, not as a curtain"
	return true

func test_amrit_bharat_has_its_own_shell():
	for model in ["ab2_sl", "ab2_gs", "ab2_slrd"]:
		var shape: Dictionary = Profiles.of(model)
		if shape.is_empty(): return "%s has a shape" % model
		if shape.has("gutter") or shape.has("spouts"): return "%s: no gutter, its roof's water comes over the shoulder as on a Vande Bharat" % model
		var lip: Vector2 = Profiles.at(shape, 0.0)[0]
		var top: Vector2 = Profiles.at(shape, float(shape.height))[0]
		if absf(lip.y - 1.15) > 0.01: return "%s: the lip is the skirt's lower edge, 1.15 m up" % model
		if top.y < 3.8 or top.x > 1.35: return "%s: the strip rounds the roof's shoulder" % model
		if float(shape.z1) > 11.52: return "%s: nothing beyond the side's end (11.52 m)" % model
		if (shape.holes as Array).is_empty(): return "%s has open barred windows" % model
	# (The Amrit Bharat locomotive has its own shape, game/train_body_loco_shapes.gd, not a coach shell.)
	var loco: Dictionary = Profiles.of("ab2_wap5")
	if not loco.is_empty() and not loco.has("parts"): return "the Amrit Bharat locomotive is not a coach"
	var d := _drops("ab2_sl", 1.0, 10.0)
	if d.stats.arrived == 0: return "the roof's water arrives over the shoulder"
	return true

func test_side_below_the_gutter_runs_with_the_rain():
	# Targets (the user's supervisor, 8 December 2026): light rain scattered beads and the odd
	# runner, heavy rain runners every few tens of centimetres, a storm a streaming side.
	var light := _drops("icf_sl", 0.25)
	var heavy := _drops("icf_sl", 0.75)
	var storm := _drops("icf_sl", 1.0)
	var per_m := func(d: Drops) -> float: return d.running() / d.width * Drops.new().capacity / float(d.capacity)
	if light.running() > light.n * 0.15: return "light rain: mostly beads, %d of %d running" % [light.running(), light.n]
	if float(per_m.call(heavy)) < 50.0: return "heavy rain: runners every few tens of centimetres, %.0f a metre" % float(per_m.call(heavy))
	if float(per_m.call(storm)) < 120.0: return "a storm: a streaming side, %.0f runners a metre" % float(per_m.call(storm))
	if Water.side_catch_at([], 0.75) != Drops.SIDE_CATCH: return "a body without side_catch keeps the lab's catch"
	return true
