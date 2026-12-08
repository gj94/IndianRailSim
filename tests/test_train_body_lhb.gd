extends RefCounted
## The LHB coaches and the gj94 LHB-bodied stock (game/train_body_lhb.gd): their measured shells,
## the open windows and grilles no drop is drawn over, and the footsteps the water leaves from.
const Profiles := preload("res://game/train_body_profiles.gd")
const Lhb := preload("res://game/train_body_lhb.gd")
const Water := preload("res://game/train_body_water.gd")

const LHB := ["lhb_1a", "lhb_2a", "lhb_3a", "lhb_2s", "lhb_cc", "lhb_sl", "lhb_gs"]
const GJ94 := ["ir_humsafar_3a", "ir_tejas_cc", "ir_garibrath_3a", "ir_antyodaya_gs", "ir_eog", "ir_pantry", "ir_vistadome", "ir_ddeck"]

func test_every_lhb_coach_has_a_shape_and_the_classes_share_one_shell():
	for model: String in LHB + GJ94:
		if Profiles.of(model).is_empty(): return "%s has no shape" % model
	for model: String in LHB:
		if Profiles.of(model).section != Lhb.SHELL: return "%s is on the LHB shell" % model
	for model: String in ["ir_tejas_cc", "ir_humsafar_3a", "ir_garibrath_3a", "ir_pantry", "ir_antyodaya_gs", "ir_eog"]:
		if Profiles.of(model).section != Lhb.GJ94_SHELL: return "%s is on the gj94 LHB shell" % model
	# (Locomotives, EMUs and ICF coaches are not LHB coaches.)
	for model: String in ["ir_wap5", "ir_wdp4", "ir_emu_dmc", "icf_1a", "wap7"]:
		var s: Dictionary = Profiles.of(model)
		if not s.is_empty() and (s.section == Lhb.SHELL or s.section == Lhb.GJ94_SHELL): return "%s took an LHB coach's shape" % model
	return true

func test_the_shell_has_no_gutter_and_rounds_into_the_roof():
	for model: String in ["lhb_3a", "ir_tejas_cc", "ir_ddeck", "ir_vistadome"]:
		var shape: Dictionary = Profiles.of(model)
		var section: Array = shape.section
		var widest := 0.0
		for p: Array in section: widest = maxf(widest, float(p[1]))
		if widest > 1.66: return "%s: nothing stands out from the side like a gutter (%.3f)" % [model, widest]
		var top: Array = Profiles.at(shape, float(shape.height))
		if (top[1] as Vector2).y < 0.5: return "%s: the strip ends on the roof's shoulder, facing up" % model
		var lip: Array = Profiles.at(shape, 0.0)
		if (lip[0] as Vector2).x >= widest: return "%s: the side tucks in at its foot" % model
		if float(shape.fall) < 0.5 or float(shape.fall) > 1.5: return "%s: the lip is over the ballast, got %.2f" % [model, float(shape.fall)]
	if float(Profiles.of("lhb_3a").section[0][0]) != 1.12: return "an LHB coach's lower edge is 1.12 m up"
	if Profiles.of("ir_ddeck").section[-1][0] < Profiles.of("lhb_3a").section[-1][0] + 0.3: return "the double-decker's side is taller"
	if Profiles.of("ir_vistadome").height < Profiles.of("ir_tejas_cc").height + 0.3: return "the Vistadome's strip carries on over its glass roof"
	return true

func test_open_windows_are_holes_and_sealed_ones_are_not():
	for model: String in ["lhb_1a", "lhb_2a", "lhb_3a", "lhb_cc"]:
		for h: Array in Profiles.of(model).get("holes", []):
			if float(h[3]) < 3.5: return "%s has sealed windows: no hole at window height" % model
	for model: String in ["ir_tejas_cc", "ir_humsafar_3a", "ir_garibrath_3a", "ir_pantry", "ir_vistadome"]:
		if not Profiles.of(model).get("holes", []).is_empty(): return "%s has sealed windows" % model
	for model: String in ["lhb_sl", "lhb_gs", "lhb_2s", "ir_antyodaya_gs"]:
		var shape: Dictionary = Profiles.of(model)
		var holes: Array = shape.get("holes", [])
		if holes.size() < 10: return "%s: its open windows are holes" % model
		var area := 0.0
		for h: Array in holes:
			if h.size() != 5 or float(h[0]) >= float(h[1]) or float(h[2]) >= float(h[3]) or not int(h[4]) in [-1, 0, 1]: return "%s: a hole is z0, z1, y0, y1, side" % model
			if float(h[0]) < float(shape.z0) or float(h[1]) > float(shape.z1): return "%s: a window lies on the side" % model
			if float(h[2]) < 2.0 or float(h[3]) > 3.0: return "%s: an open window is at window height" % model
			area += (float(h[1]) - float(h[0])) * (float(h[3]) - float(h[2])) * (1.0 if int(h[4]) == 0 else 0.5)
		if area > 0.15 * (float(shape.z1) - float(shape.z0)) * float(shape.height): return "%s: most of the side holds water" % model
	if Profiles.of("ir_eog").get("holes", []).size() < 4: return "the generator car's grilles hold no drops"
	if not (Profiles.of("vb_tc_cc").get("holes", []) as Array).is_empty() or Profiles.of("vb_tc_cc").has("lips") or Profiles.of("vb_tc_cc").has("glass"): return "the Vande Bharat is as it was"
	# The Antyodaya's two sides are windowed differently: each side's own boxes.
	var sides := {}
	for h: Array in Profiles.of("ir_antyodaya_gs").holes: sides[int(h[4])] = true
	if not (sides.has(1) and sides.has(-1)): return "the Antyodaya's holes are each side's own"
	# With every door open the sleeper and the general coach still fit the shaders' boxes.
	for model: String in LHB + GJ94:
		var shape: Dictionary = Profiles.of(model)
		if (shape.get("holes", []) as Array).size() + (shape.get("doors", []) as Array).size() > Profiles.MAX_HOLES: return "%s: its holes and open doors fit MAX_HOLES" % model
	return true

func test_water_leaves_the_footsteps_under_the_doors():
	for model: String in LHB + GJ94:
		var shape: Dictionary = Profiles.of(model)
		var lips: Array = shape.get("lips", [])
		if lips.is_empty(): return "%s: the doors have footsteps" % model
		var lip: Vector2 = Profiles.at(shape, 0.0)[0]
		var lowest := 9.0
		var side := 0.0
		for p: Array in shape.section: side = maxf(side, float(p[1]))
		for l: Array in lips:
			if float(l[0]) >= float(l[1]): return "%s: a lip is z0, z1, height, half-width" % model
			if float(l[3]) < lip.x - 0.06 or float(l[3]) > side + 0.01: return "%s: the water leaves at the side, not in the air (%.2f against %.2f)" % [model, float(l[3]), side]
			if float(l[2]) <= float(shape.ground): return "%s: the water leaves above the ground" % model
			lowest = minf(lowest, float(l[2]))
		if model != "ir_ddeck" and lowest > lip.y - 0.4: return "%s: the lowest tread is well under the lip" % model
	# The double-decker's ends are higher than its middle well.
	var raised := false
	for l: Array in Profiles.of("ir_ddeck").lips:
		if float(l[2]) > 1.0: raised = true
	if not raised: return "the double-decker leaves its water at 1.1 m beyond its well"
	return true

func test_window_glass_lies_in_from_the_side():
	for model: String in LHB + GJ94:
		var shape: Dictionary = Profiles.of(model)
		var glass: Array = shape.get("glass", [])
		if glass.size() < 2 or glass.size() > 48: return "%s: its windows are glass (%d)" % [model, glass.size()]
		var inset := float(shape.get("glass_in", 0.0))
		if inset < 0.005 or inset > 0.04: return "%s: the glass lies a centimetre or few in from the side, got %.3f" % [model, inset]
		for g: Array in glass:
			if g.size() != 5 or float(g[0]) >= float(g[1]) or float(g[2]) >= float(g[3]): return "%s: a pane is z0, z1, y0, y1, side" % model
			if float(g[2]) < float(shape.section[0][0]) or float(g[3]) > float(shape.section[-1][0]): return "%s: a pane lies on the side" % model
			for h: Array in shape.get("holes", []):
				if int(h[4]) != 0 and int(g[4]) != 0 and int(h[4]) != int(g[4]): continue
				var across := minf(float(g[1]), float(h[1])) - maxf(float(g[0]), float(h[0]))
				var up := minf(float(g[3]), float(h[3])) - maxf(float(g[2]), float(h[2]))
				if across > 0.05 and up > 0.05: return "%s: glass is not open" % model
	return true

func test_drip_rails_over_the_doors():
	for model: String in LHB + GJ94:
		var shape: Dictionary = Profiles.of(model)
		var rails: Array = shape.get("rails", [])
		var doors: Array = shape.get("doors", [])
		if rails.size() != doors.size(): return "%s: a rail over every doorway" % model
		for i in rails.size():
			var r: Array = rails[i]
			var d: Array = doors[i]
			if float(r[0]) > float(d[0]) or float(r[1]) < float(d[1]): return "%s: the rail spans its doorway" % model
			if float(r[2]) < float(d[3]) or float(r[2]) > float(d[3]) + 0.15: return "%s: the rail is just over the door's head" % model
			if absf(float(r[3]) - float(shape.section[-1][1])) < 0.0 or float(r[3]) < 1.5: return "%s: the rail is at the side" % model
	if Profiles.of("vb_tc_cc").has("rails") or Profiles.of("icf_2a").has("rails"): return "only the LHB family has rails here"
	var water: Node3D = Water.new()
	water.setup("lhb_gs")
	if int(water._fall_mat.get_shader_parameter("rail_count")) != 3 or int(water._drop_mat.get_shader_parameter("rail_count")) != 3: return "both layers know the rails"
	water.free()
	return true

func test_the_view_hands_the_shaders_its_holes_and_lips():
	var water: Node3D = Water.new()
	if not water.setup("lhb_sl"): return "an LHB coach has water"
	if int(water._drop_mat.get_shader_parameter("hole_count")) != Lhb.SL_WINDOWS.size(): return "the drops know the open windows"
	water.set_doors_open(1.0, true)
	if int(water._drop_mat.get_shader_parameter("hole_count")) != Lhb.SL_WINDOWS.size() + Lhb.END_DOORS.size(): return "an open doorway is a hole"
	if int(water._fall_mat.get_shader_parameter("lip_count")) != Lhb.END_STEPS.size(): return "the falls know the footsteps"
	var lip: Vector2 = water._fall_mat.get_shader_parameter("lip")
	if int(water._drop_mat.get_shader_parameter("glass_count")) != Lhb.GLASS_SL.size(): return "the drops know the glass"
	if absf(lip.x - 1.12) > 0.01 or absf(lip.y - 1.569) > 0.01: return "the section's lip, height then half-width: %s" % lip
	water.free()
	var vb: Node3D = Water.new()
	vb.setup("vb_tc_cc")
	var none = vb._drop_mat.get_shader_parameter("glass_count")
	if none != null and int(none) != 0: return "the Vande Bharat has no glass set back"
	vb.free()
	return true

## below_body_hole() of game/shaders/train_body_holes.gdshaderinc, in GDScript.
static func _below_hole(m: Vector3, dir: Vector3, run: float, holes: Array) -> bool:
	if dir.y > -0.05: return false
	for h: Array in holes:
		var side := float(h[4]) if h.size() > 4 else 0.0
		if side != 0.0 and side * m.x <= 0.0: continue
		if m.y >= float(h[2]): continue
		var back := (float(h[2]) - m.y) / -dir.y
		if run < back: continue
		var z := m.z - dir.z * back
		if z > float(h[0]) and z < float(h[1]): return true
	return false

func test_only_water_that_came_through_an_open_window_is_hidden_below_it():
	var inc := FileAccess.get_file_as_string("res://game/shaders/train_body_holes.gdshaderinc")
	if not "bool below_body_hole(vec3 m, vec3 dir, float run)" in inc or not "if (run < back) continue;" in inc: return "the rule takes the drop's run"
	if not "INSTANCE_CUSTOM.w))" in FileAccess.get_file_as_string("res://game/shaders/train_body_drop.gdshader"): return "the drop shader hands the rule its run (path)"
	var holes: Array = Profiles.of("lhb_sl").holes
	var h: Array = holes[0]
	var under := Vector3(1.62, float(h[2]) - 0.3, (float(h[0]) + float(h[1])) * 0.5)
	if _below_hole(under, Vector3.DOWN, 0.1, holes): return "a run that formed under the window goes on"
	if not _below_hole(under, Vector3.DOWN, 0.6, holes): return "a run that came down through the window is gone below it"
	if _below_hole(Vector3(1.62, 1.6, float(h[1]) + 0.1), Vector3.DOWN, 2.0, holes): return "a run beside the window is not hidden"
	# Drops start with next to no run, and their run grows as they go: a drop's path says where
	# it came from.
	var Drops = load("res://game/train_body_drops.gd")
	var d = Drops.new(5.0, 2.5, 800, 4)
	d.rain = 1.0
	for k in 60: d.step(1.0 / 30.0)
	for i in d.n:
		if d.moving[i] == 0 and d.path[i] > 0.01 and d.vx[i] == 0.0 and d.vy[i] == 0.0 and d.trail[i] == 0.0: return "a bead that never ran has next to no path (%.3f)" % d.path[i]
	var fresh: int = d.add_drop(1.0, 1.0, 0.001)
	if fresh >= 0 and d.path[fresh] >= 0.01: return "a new drop starts within a centimetre of no run"
	return true
