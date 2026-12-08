extends RefCounted
## Rain water on the multiple units (MEMU, DEMU, EMU) and on the Vande Bharat's nose
## (game/train_body_units.gd): their measured sides, gutters, openings, door thresholds and the
## cab front's own strip. No window needed.
const Drops := preload("res://game/train_body_drops.gd")
const Profiles := preload("res://game/train_body_profiles.gd")
const Water := preload("res://game/train_body_water.gd")

func _side(model: String, rain: float, kmh: float, seconds: float = 20.0) -> Drops:
	var shape: Dictionary = Profiles.of(model)
	var d := Drops.new((float(shape.z1) - float(shape.z0)) / 4.0, float(shape.height), 1200, 5)
	d.set_lean(shape.lean)
	d.fall = float(shape.fall)
	d.roof_share = float(shape.get("roof_share", -1.0))
	d.gutter = shape.has("strip")
	d.rain = rain
	d.air_along = kmh / 3.6
	for k in int(seconds * 30.0): d.step(1.0 / 30.0)
	return d

func _front(model: String, rain: float, kmh: float, seconds: float = 20.0) -> Drops:
	var shape: Dictionary = Profiles.front_of(model)
	var widest := 0.0
	for row: Array in shape.plan: widest = maxf(widest, float(row[1]))
	var d := Drops.new(widest * 2.0, float(shape.height), 800, 9)
	d.set_lean(shape.lean)
	d.fall = float(shape.fall)
	d.wrap = false
	d.roof_share = float(shape.get("roof_share", 1.0))
	d.rain = rain
	var head := kmh / 3.6
	d.air_on = head
	d.air_up = head * Water.FRONT_UP
	d.spread = head * Water.FRONT_SPREAD
	for k in int(seconds * 30.0): d.step(1.0 / 30.0)
	return d

func test_units_have_measured_sides():
	for model: String in ["ir_memu_dmc", "ir_demu_dpc", "ir_emu_dmc"]:
		var shape: Dictionary = Profiles.of(model)
		if shape.is_empty(): return model + " has a measured side"
		var lip: Vector2 = Profiles.at(shape, 0.0)[0]
		var top: Vector2 = Profiles.at(shape, float(shape.height))[0]
		if lip.y < 0.95 or lip.y > 1.1: return "%s: the lip is the side's lower edge about 1.0 m up, got %.2f" % [model, lip.y]
		if top.y > 3.25: return "%s: the strip stops at the cantrail's rain strip, got %.2f" % [model, top.y]
		var out := 1.84 if model == "ir_emu_dmc" else 1.63
		if absf(lip.x - out) > 0.01: return "%s: the side is %.2f m out, got %.3f" % [model, out, lip.x]
		if float(shape.z0) < -10.7 or float(shape.z1) > 10.7: return model + ": nothing beyond the ends of the body"
		if Profiles.front_of(model).is_empty(): return model + " has a cab front"
	return true

func test_the_vande_bharat_cars_share_the_measured_side():
	var base: Dictionary = Profiles.of("vb_tc_cc")
	for model: String in ["vb_mc", "vb_mc2", "vb_tc_ec", "vb_ndtc_ec", "vb_ndtc_ec2"]:
		var shape: Dictionary = Profiles.of(model)
		if shape.is_empty() or shape.section != base.section or shape.z0 != base.z0 or shape.z1 != base.z1:
			return model + " is measured as the vb_tc_cc side (the same lower edge, straight and doors)"
		if shape.has("front"): return model + " has no nose"
	return true

func test_the_rain_strip_keeps_the_roofs_water_off_the_side_till_a_cloudburst():
	var open := _side("vb_tc_cc", 1.0, 0.0)
	var heavy := _side("ir_memu_dmc", 0.75, 0.0)
	var storm := _side("ir_memu_dmc", 1.0, 0.0)
	if heavy.stats.arrived != 0: return "in heavy rain the strip takes all the roof's water, %d came over" % heavy.stats.arrived
	if storm.stats.arrived == 0: return "in a cloudburst some brims over the strip"
	if storm.stats.arrived * 1.5 > open.stats.arrived * (storm.width / open.width): return "less comes over than off a Vande Bharat's roof"
	if storm.running() == 0 or storm.stats.fell == 0: return "the side still runs and drips in a downpour"
	return true

func test_holes_glass_and_doors_are_the_standard_ones():
	for model: String in ["ir_memu_dmc", "ir_demu_dpc", "ir_emu_dmc"]:
		var shape: Dictionary = Profiles.of(model)
		for key: String in ["holes", "glass"]:
			for b: Array in shape[key]:
				if b.size() < 5 or b.size() > 6 or b[0] >= b[1] or b[2] >= b[3]: return "%s: a %s box is [z0, z1, y0, y1, side]" % [model, key]
				if b[0] < -11.0 or b[1] > 11.0 or b[2] < 1.0 or b[3] > 3.3: return "%s: a %s box lies on the side" % [model, key]
		if shape.holes.size() < 7 or shape.glass.size() < 7: return "%s: open window halves and glass panes" % model
		if float(shape.glass_in) < 0.02 or float(shape.glass_in) > 0.06: return "%s: the panes lie a few centimetres in" % model
		if shape.holes.size() + shape.get("doors", []).size() > Profiles.MAX_HOLES: return model + ": the shaders take them all"
		if shape.has("openings") or shape.has("doorways"): return model + ": no keys of its own for what the standard has"
	if Profiles.of("ir_memu_dmc").doors.size() != 2: return "a MEMU car has two doorways a side"
	var demu_grilles := 0
	for b: Array in Profiles.of("ir_demu_dpc").holes:
		if b[3] - b[2] > 1.0 and b[1] - b[0] > 1.2: demu_grilles += 1
	if demu_grilles != 4: return "the DEMU's four radiator grilles are holes, got %d" % demu_grilles
	var emu_doorways := 0
	for b: Array in Profiles.of("ir_emu_dmc").holes:
		if b[3] - b[2] > 1.8: emu_doorways += 1
	if emu_doorways != 3: return "the EMU's three doorways stand open, got %d" % emu_doorways
	return true

func test_a_tail_ends_at_a_panes_edge():
	var drop := FileAccess.get_file_as_string("res://game/shaders/train_body_drop.gdshader")
	if not "on_body_glass(" in drop or not "!= (on_glass > 0.5)) discard" in drop: return "a running drop's tail ends at a pane's edge"
	return true

func test_door_thresholds_lie_under_the_doorways():
	for model: String in ["ir_memu_dmc", "ir_demu_dpc"]:
		var shape: Dictionary = Profiles.of(model)
		for k in shape.doors.size():
			var door: Array = shape.doors[k]
			var lip: Array = shape.lips[k]
			if lip[0] != door[0] or lip[1] != door[1]: return model + ": a threshold under each doorway"
			if lip[2] < float(shape.section[0][0]) or lip[2] > door[2]: return model + ": the step is between the lower edge and the doorway"
	return true

func test_the_front_strip_lies_on_the_face():
	for model: String in ["ir_memu_dmc", "ir_demu_dpc", "ir_emu_dmc", "vb_dtc"]:
		var shape: Dictionary = Profiles.front_of(model)
		if shape.is_empty(): return model + " has a front"
		var d := _front(model, 1.0, 0.0, 6.0)
		var out := PackedFloat32Array(); out.resize(d.capacity * 20)
		var count := Water.fill_drops(d, shape, out)
		var drawn := 0
		for i in count:
			var o := Vector3(out[i * 20 + 3], out[i * 20 + 7], out[i * 20 + 11])
			if o == Vector3.ZERO: continue
			drawn += 1
			# Back into the model's frame: x across, z ahead.
			var across := o.z - d.width * 0.5
			var z := -o.x
			# (The buffer is packed: find the face at the drop's own height.)
			var face := 0.0
			var rows: Array = shape.section
			for k in rows.size() - 1:
				if o.y <= float(rows[k + 1][0]) or k == rows.size() - 2:
					face = lerpf(float(rows[k][1]), float(rows[k + 1][1]), clampf((o.y - float(rows[k][0])) / maxf(float(rows[k + 1][0]) - float(rows[k][0]), 0.001), 0.0, 1.0))
					break
			var back := Profiles.recede(shape, o.y, across)
			if back < 0.0: back = maxf(Profiles.recede(shape, o.y - 0.02, across), Profiles.recede(shape, o.y + 0.02, across))
			if back < 0.0: return "%s: a drop beyond the face's edge" % model
			if absf(z - (-(face - maxf(back, 0.0)))) > 0.03: return "%s: a drop off the face" % model
		if drawn < 20: return "%s: the front wets in a downpour, %d drops" % [model, drawn]
	return true

func test_a_front_runs_down_at_a_stand_and_is_driven_up_at_speed():
	var up := func(d: Drops) -> float:
		var sum := 0.0; var count := 0
		for i in d.n:
			if d.moving[i] == 0: continue
			sum += signf(d.vy[i]); count += 1
		return sum / maxf(count, 1)
	var stand := _front("vb_dtc", 1.0, 0.0)
	var fast := _front("vb_dtc", 1.0, 130.0)
	if up.call(stand) > -0.8: return "at a stand the water runs down the nose, got %.2f" % up.call(stand)
	if up.call(fast) < 0.3: return "at 130 km/h it is driven up the windscreen, got %.2f" % up.call(fast)
	if fast.stats.flung == 0: return "at speed water leaves the nose round its edges or as spray"
	if stand.stats.fell == 0: return "at a stand it drips from the nose's lower edge"
	return true

func test_the_vande_bharat_side_is_unchanged():
	var d := Drops.new(5.65, 2.7, 400, 3)
	if d.roof_share >= 0.0 or d.gutter or not d.wrap or d.air_up != 0.0 or d.spread != 0.0: return "a side strip as before unless its entry says otherwise"
	var shape: Dictionary = Profiles.of("vb_tc_cc")
	if shape.has("roof_share") or shape.has("holes") and not shape.holes.is_empty() or shape.has("front"): return "the Vande Bharat coach's entry is as measured before"
	return true

func test_the_rain_strip_sheds_at_its_spouts_and_brims_over_in_a_cloudburst():
	const Gutter := preload("res://game/train_body_gutter.gd")
	var shape: Dictionary = Profiles.of("ir_memu_dmc")
	var runs := {}
	for rain: float in [0.0, 0.5, 1.0]:
		var g := Gutter.new(shape.strip, float(shape.z0), float(shape.z1), float(shape.ground))
		g.rain = rain
		for k in 150: g.step(1.0 / 30.0)
		runs[rain] = g
	if runs[0.0].stats.spouted + runs[0.0].stats.brimmed != 0: return "no rain, nothing shed"
	if runs[0.5].stats.spouted == 0 or runs[0.5].stats.brimmed != 0: return "steady rain sheds at the spouts only"
	if runs[1.0].stats.brimmed == 0: return "a cloudburst brims over along the car"
	if runs[1.0].stats.spouted < runs[0.5].stats.spouted * 2: return "a downpour sheds much more"
	var g: Gutter = runs[1.0]
	var out := PackedFloat32Array(); out.resize((Gutter.FALLS + Gutter.SPLASHES) * 20)
	var n := g.fill(out)
	if n == 0: return "water in flight from the strip"
	var places := {}
	for i in n:
		if preload("res://game/train_body_pack.gd").fall_unpack_x(out[i * 20 + 16])[0] > 1.5: continue
		if absf(out[i * 20 + 7] - g.height) > 0.001 or out[i * 20 + 3] < g.out: return "it falls from the strip's edge, outside the side"
		places[snappedf(out[i * 20 + 11], 0.25)] = true
	if places.size() < 6: return "it falls at many places along the car, got %d" % places.size()
	# Broken strings, never rods: no point sheds faster than a drop every 15 ms.
	return true

func test_the_game_says_which_cab_fronts_are_outer_ends():
	var w := Water.new()
	if not w.setup("ir_memu_dmc"): return "a MEMU car has water"
	var front_nodes := 0
	for node in w.get_children():
		if str(node.name).begins_with("Front"): front_nodes += 1
	w.set_front(false)
	var shown := false
	for node in w.get_children():
		if str(node.name).begins_with("Front") and node.visible: shown = true
	var ok: bool = front_nodes == 2 and not shown and not w.front_shown
	w.release()
	w.free()
	return true if ok else "set_front(false) hides an inner cab end's water"

func test_a_turned_car_opens_its_doors_on_its_models_other_side():
	var w := Water.new()
	w.setup("ir_memu_dmc")
	var falls: MultiMeshInstance3D = null
	for node in w.get_children():
		if str(node.name) == "FallsR0": falls = node
	var turned: ShaderMaterial = w.turned_material(falls)
	var ok := turned != null and turned != falls.material_override
	w.set_doors_open(1.0, true)
	var own: ShaderMaterial = falls.material_override
	var own_sides: PackedFloat32Array = own.get_shader_parameter("hole_side")
	var turned_sides: PackedFloat32Array = turned.get_shader_parameter("hole_side")
	var n: int = own.get_shader_parameter("hole_count")
	if n != int(turned.get_shader_parameter("hole_count")): ok = false
	# (The doorways come after the holes: on the +x side for the car, the -x side for the turned one.)
	if ok and not (own_sides[n - 1] > 0.0 and turned_sides[n - 1] < 0.0): ok = false
	w.night = 0.7
	w._sync_turned()
	if ok and turned.get_shader_parameter("lip_height") != own.get_shader_parameter("lip_height"): ok = false
	w.release()
	w.free()
	return true if ok else "a turned car's material opens the doorways on its model's other side, and keeps the rest in step"

## The shaders' body frame (train_body_holes.gdshaderinc body_frame_from) in GDScript: a node's
## world axes (normalised, as MODEL_MATRIX's), an instance's world and local positions, body_place.
static func _frame_from(axes: Basis, inst_world: Vector3, inst_local: Vector3, place: Vector2) -> Transform3D:
	var rows := Basis(axes.x.normalized(), axes.y.normalized(), axes.z.normalized()).transposed()
	var a := Basis(Vector3(place.x, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)) * rows
	var t := Vector3(place.x * inst_local.x, inst_local.y, inst_local.z + place.y) - a * inst_world
	return Transform3D(a, t)

func test_the_body_frame_comes_from_each_instance_for_both_sides_and_a_turned_car():
	const Pack := preload("res://game/train_body_pack.gd")
	# A car somewhere in the world, and the same car turned round further on.
	var cars := [Transform3D(Basis(Vector3.UP, 0.3), Vector3(12.0, 0.4, -50.0)), Transform3D(Basis(Vector3.UP, 0.3 + PI), Vector3(20.0, 0.4, -30.0))]
	for car: Transform3D in cars:
		for side: float in [1.0, -1.0]:
			# A tile node as train_body_water.gd places it: mirrored for -x, at its start along the car.
			var z0 := -5.21
			var node := car * Transform3D(Basis.from_scale(Vector3(side, 1, 1)), Vector3(0, 0, z0))
			var local := Vector3(1.66, 1.4, 2.3)   # an instance, in the node's own frame
			var world := node * local
			# Through the packing, as the shader reads it back.
			var lx: float = Pack.fall_unpack_x(Pack.fall_custom_x(2.0, local.x))[1]
			var ly: float = Pack.fall_unpack_y(Pack.fall_custom_y(local.y, 0.37))[0]
			var frame := _frame_from(node.basis, world, Vector3(lx, ly, local.z), Vector2(side, z0))
			var m := frame * world
			var want := Vector3(side * local.x, local.y, local.z + z0)
			if m.distance_to(want) > 0.005: return "an instance on the %s side is at %s in the model, got %s" % ["+x" if side > 0.0 else "-x", want, m]
			# Another point (the camera beside this side, then on the other side under the body).
			var eye_here := car * Vector3(side * 5.0, 1.0, 0.0)
			var eye_far := car * Vector3(-side * 5.0, 0.6, 0.0)
			var here: float = (frame * eye_here).x * signf(m.x)
			var far: float = (frame * eye_far).x * signf(m.x)
			# The fall shader's far-side fade: smoothstep(-1.9, -1.4, camera's x times the side).
			if smoothstep(-1.9, -1.4, here) < 0.99: return "water on the %s side is seen from that side" % ["+x" if side > 0.0 else "-x"]
			if smoothstep(-1.9, -1.4, far) > 0.01: return "water on the %s side is hidden from the other side" % ["+x" if side > 0.0 else "-x"]
	return true

func test_the_instances_carry_their_local_position():
	const Pack := preload("res://game/train_body_pack.gd")
	for v: Vector3 in [Vector3(1.66, 1.02, 5.2), Vector3(-1.4, -0.19, -10.6), Vector3(10.7, 3.9, 0.0)]:
		for kind: float in [0.0, 1.0, 2.0, 3.0]:
			var x: Array = Pack.fall_unpack_x(Pack.fall_custom_x(kind, v.x))
			var y: Array = Pack.fall_unpack_y(Pack.fall_custom_y(v.y, 0.618))
			if x[0] != kind or absf(x[1] - v.x) > 0.002 or absf(y[0] - v.y) > 0.0011 or absf(y[1] - 0.618) > 0.002: return "a fall's kind, seed and local position come back"
		var d: Array = Pack.drop_unpack_x(Pack.drop_custom_x(v.x, 0.0031))
		if absf(d[0] - v.x) > 0.002 or absf(d[1] - 0.0031) > 0.00002: return "a drop's radius and local x come back"
	# fill_drops: the stretch from the drawn length and radius, the way from its angle.
	var shape: Dictionary = Profiles.of("ir_memu_dmc")
	var dd := _side("ir_memu_dmc", 1.0, 0.0, 6.0)
	var out := PackedFloat32Array(); out.resize(dd.capacity * 20)
	var n := Water.fill_drops(dd, shape, out)
	for i in n:
		var o := Vector3(out[i * 20 + 3], out[i * 20 + 7], out[i * 20 + 11])
		var lx: float = Pack.drop_unpack_x(out[i * 20 + 16])[0]
		if absf(lx - o.x) > 0.002 or absf(out[i * 20 + 17] - o.y) > 1e-4 or absf(out[i * 20 + 15] - o.z) > 1e-4: return "a drop carries its local position"
	return true
