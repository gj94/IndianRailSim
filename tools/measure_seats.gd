extends SceneTree
## Where cushion, backrest, floor and side wall are at every passenger's seat mark, for all coach types: rays
## through the coach models. `--write` makes assets/models/passengers/seats.json, by which people are drawn on their
## cushion and against their backrest (game/passenger_motion.gd seat_fit); without it a table to read. A changed coach
## model or seat plan needs `--write` again.
## <godot> --headless --path . --script res://tools/measure_seats.gd [-- icf_gs,vb_tc_cc]
## A line a coach and kind of seat: distances in metres from the middle of the hips of somebody sitting there.
const HIP := Vector3(0, .528, .038)
func _initialize() -> void:
	if "--write" in OS.get_cmdline_user_args(): write(); quit(); return
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json"))
	var only := OS.get_cmdline_user_args()
	for id: String in all:
		if not all[id].has("passengers") or (all[id].passengers as Array).is_empty(): continue
		if not only.is_empty() and not id in only[0].split(","): continue
		var path := "res://assets/models/ported/%s.glb" % id
		if not ResourceLoader.exists(path): print(id, " has no model"); continue
		var scene: Node = (load(path) as PackedScene).instantiate(); var parts := []
		for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var x := Transform3D.IDENTITY; var up: Node = n
			while up is Node3D: x = (up as Node3D).transform * x; up = up.get_parent()
			var tm := n.mesh.generate_triangle_mesh()
			if tm: parts.append([tm, x.affine_inverse(), x * n.mesh.get_aabb()])
		var kinds := {}
		for s: Dictionary in all[id].passengers:
			var at := Vector3(s.position[0], s.position[1], s.position[2]); var pose := Transform3D(Basis.looking_at(Vector3(s.forward[0], 0, s.forward[2]).normalized()), at)
			var key := "x %+.1f" % (pose.basis.inverse() * at).x if absf(s.forward[2]) > .5 else "along"
			if not kinds.has(key): kinds[key] = []
			if kinds[key].size() < 8: kinds[key].append(pose)
		print("SEAT ", id)
		for key: String in kinds:
			var m := {}
			for pose: Transform3D in kinds[key]:
				for h in [.15, .3, .45, .6, .75]: note(m, "back%d" % int(h * 100), cast(parts, pose, HIP + Vector3(0, h, -.02), Vector3(0, 0, 1), 1.0))
				note(m, "seat", cast(parts, pose, HIP + Vector3(0, .25, -.05), Vector3.DOWN, 1.0) - .25)
				note(m, "seatfront", cast(parts, pose, HIP + Vector3(0, .25, -.30), Vector3.DOWN, 1.0) - .25)
				note(m, "floor", HIP.y - cast(parts, pose, HIP + Vector3(0, -.1, -.50), Vector3.DOWN, 1.5) - .1)
				note(m, "ahead", cast(parts, pose, HIP + Vector3(0, -.15, -.42), Vector3.FORWARD, 1.5) + .42)
				for side in [-1, 1]:
					for h in [.1, .2, .3, .5, .7]: note(m, "%s%d" % ["L" if side < 0 else "R", int(h * 100)], cast(parts, pose, HIP + Vector3(0, h, -.12), Vector3(side, 0, 0), 1.2))
			var line := "  %-7s" % key
			for k: String in m:
				var v: Array = m[k]; v.sort(); line += " %s %s" % [k, ("%.2f" % v[v.size() / 2]) if v[v.size() / 2] < 5 else "-"]
			print(line)
		scene.free()
	quit()
func note(m: Dictionary, k: String, v: float) -> void:
	if not m.has(k): m[k] = []
	m[k].append(v)
func cast(parts: Array, pose: Transform3D, from: Vector3, dir: Vector3, far: float) -> float:
	var a := pose * from; var d := pose.basis * dir; var best := 9.0; var seg := AABB(a, Vector3.ZERO).expand(a + d * far)
	for p: Array in parts:
		if not (p[2] as AABB).grow(.01).intersects(seg.grow(.001)): continue
		var hit: Dictionary = (p[0] as TriangleMesh).intersect_segment(p[1] * a, p[1] * (a + d * far))
		if not hit.is_empty(): best = minf(best, a.distance_to((p[1] as Transform3D).affine_inverse() * (hit.position as Vector3)))
	return best

## Who sits is modelled for a cushion this high above their soles, pressed in a little, and a backrest that far behind
## the middle of their hip joints at shoulder-blade height (poses.py LEAN).
const CUSHION := .455
const BACKREST := .16
const BLADES := .40
## .. and beside a window: its wall below the sill this far from the middle of the seat.
const WALL := .30
func write() -> void:
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/models/ported/manifest.json")); var out := {}
	for id: String in all:
		if (all[id].get("passengers", []) as Array).is_empty() or not ResourceLoader.exists("res://assets/models/ported/%s.glb" % id): continue
		var scene: Node = (load("res://assets/models/ported/%s.glb" % id) as PackedScene).instantiate(); var parts := []
		for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			var x := Transform3D.IDENTITY; var up: Node = n
			while up is Node3D: x = (up as Node3D).transform * x; up = up.get_parent()
			var tm := n.mesh.generate_triangle_mesh()
			if tm: parts.append([tm, x.affine_inverse(), x * n.mesh.get_aabb()])
		scene.free(); var rows := []; var lost := []; var ups := {}; var fits := []; _floor = car_floor(parts, all[id].passengers[0].position[1])
		for i in (all[id].passengers as Array).size():
			var s: Dictionary = all[id].passengers[i]; var pose := Transform3D(Basis.looking_at(Vector3(s.forward[0], 0, s.forward[2]).normalized()), Vector3(s.position[0], s.position[1], s.position[2]))
			var fit := fit_seat(parts, pose)
			if fit.is_empty(): lost.append(i); rows.append([0, 0, 0, 0, 0, 0]); fits.append(null); continue     # (up, back, to their right, window -1 left 1 right 0 none, 2 and -2 if open, armrests, floor under the soles)
			rows.append(row_of(fit)); fits.append(pose * Vector3(fit.aside, 0, HIP.z + fit.back))
			var key := "up %+.2f back %+.2f aside %+.2f window %d arms %d, feet over floor %+.2f" % [fit.up, fit.back, fit.aside, fit.window, fit.arms, fit.up - fit.floor]; ups[key] = ups.get(key, 0) + 1
		# Room for the shoulder at the wall is not taken from the neighbour (2S: 43 cm a person).
		for i in fits.size():
			if fits[i] == null or rows[i][3] == 0: continue
			var s: Dictionary = all[id].passengers[i]; var right := Transform3D(Basis.looking_at(Vector3(s.forward[0], 0, s.forward[2]).normalized())).basis.x
			for k in 8:
				if absf(rows[i][2]) < .01 or not range(fits.size()).any(func(j): return j != i and fits[j] != null and fits[i].distance_to(fits[j]) < .419): break
				var step := signf(rows[i][2]) * .01; rows[i][2] = snappedf(rows[i][2] - step, .005); fits[i] -= right * step
		# Marks with no seat under them (the units' run along the walls, their benches stand across): the nearest place on a real one
		# where nobody sits yet, and rather beside or opposite somebody than on a bench of one's own (company()). Written behind the rest: turn in quarters, and how far to go, in the mark's frame.
		var nowhere := []; var sitting := []
		for i: int in lost:
			var s: Dictionary = all[id].passengers[i]; var mark := Transform3D(Basis.looking_at(Vector3(s.forward[0], 0, s.forward[2]).normalized()), Vector3(s.position[0], s.position[1], s.position[2]))
			var best := {}; var near := 9.0; var alone := i % 7 == 5; var faced := i / 2 % 2 == 1     # (every second rather opposite than beside)
			for quarter in [0, 1, 2, 3]:
				for x: float in [1.18, .68] if absf(mark.origin.x) > .4 else [1.18, .68, -.68, -1.18]:
					for dz: float in [-3.0, -2.4, -1.8, -1.2, -.6, 0.0, .6, 1.2, 1.8, 2.4, 3.0]:
						var there := Transform3D(mark.basis * Basis(Vector3.UP, quarter * PI * .5), Vector3((x if mark.origin.x >= 0.0 else -x), mark.origin.y, mark.origin.z + dz))
						if absf(there.basis.z.z) < .9: continue     # (no coach has seats along its walls)
						var fit := fit_seat(parts, there)
						if fit.is_empty(): continue
						var hips: Vector3 = there * Vector3(fit.aside, 0, HIP.z + fit.back); var far := Vector2(hips.x - mark.origin.x, hips.z - mark.origin.z).length()
						if far > 3.4 or fits.any(func(p): return p != null and Vector2(p.x - hips.x, p.z - hips.z).length() < .44): continue
						var cost := far + company(hips, -there.basis.z.z, sitting, faced) * (1.0 if alone else -1.0)
						if cost >= near: continue
						near = cost; best = {quarter = quarter, there = there, fit = fit, hips = hips}
			if best.is_empty(): nowhere.append(i); rows[i] = []; continue     # (no seat at all: nobody is drawn there)
			# Knees between the knees of who sits opposite: a hand's breadth towards the aisle, away from the sill.
			if sitting.any(func(p): return opposite(p, [best.hips, -best.there.basis.z.z], .1)):
				var aisle := -signf(best.hips.x) * .12; best.hips.x += aisle; best.fit.aside += aisle * signf(best.there.basis.x.x); best.fit.window = 0
			var go: Vector3 = mark.affine_inverse() * best.there.origin
			rows[i] = row_of(best.fit) + [best.quarter, snappedf(go.x, .005), snappedf(go.z, .005)]; fits[i] = best.hips; sitting.append([best.hips, -best.there.basis.z.z]); ups["moved"] = ups.get("moved", 0) + 1
		lost = nowhere
		# Who has somebody's knees before theirs keeps the feet back (passenger_motion.gd sits_as): 2 more in the armrests' number.
		var all_there := []
		for i in rows.size():
			if rows[i].is_empty() or fits[i] == null: all_there.append(null); continue
			var way := Basis.looking_at(Vector3(all[id].passengers[i].forward[0], 0, all[id].passengers[i].forward[2]).normalized()) * Basis(Vector3.UP, (rows[i][6] if rows[i].size() > 6 else 0) * PI * .5)
			all_there.append([fits[i], -way.z.z])
		for i in rows.size():
			if all_there[i] != null and all_there.any(func(p): return p != null and opposite(all_there[i], p, .3)): rows[i][4] += 2
		out[id] = rows; print("FIT ", id, " ", ups, "" if lost.is_empty() else "  NO SEAT at marks %s" % str(lost))
	var f := FileAccess.open("res://assets/models/passengers/seats.json", FileAccess.WRITE); f.store_string(JSON.stringify(out)); f.close()
## What a place is worth for the people round it, in metres one would go for it: somebody beside, somebody opposite; a bay of four is full.
func company(hips: Vector3, faces: float, sitting: Array, faced: bool) -> float:
	var beside := 0; var opposite := 0
	for p: Array in sitting:
		var d: Vector3 = p[0] - hips
		if signf(p[0].x) != signf(hips.x): continue
		if p[1] * faces > 0.0: beside += int(absf(d.z) < .2 and absf(d.x) < .75)
		else: opposite += int(d.z * faces > .8 and d.z * faces < 2.1)
	return 0.0 if beside + opposite >= 4 or beside >= 2 else (.8 if faced else 1.6) * float(beside > 0) + (2.2 if faced else .8) * float(opposite > 0)
func opposite(a: Array, b: Array, aside: float) -> bool: return a[1] * b[1] < -.8 and absf(a[0].x - b[0].x) < aside and (b[0].z - a[0].z) * a[1] > .5 and (b[0].z - a[0].z) * a[1] < 1.2
func row_of(fit: Dictionary) -> Array: return [snappedf(fit.up, .005), snappedf(fit.back, .005), snappedf(fit.aside, .005), fit.window, fit.arms, snappedf(clampf(fit.up - fit.floor, -.1, .1), .005)]
## The floor before a seat. Not one ray: footrests, bars and bags of the seat ahead stand on it; the lowest level most rays of a row reach.
func floor_at(parts: Array, pose: Transform3D, z: float) -> float:
	var low := 9.0
	for dz: float in [-.12, -.06, 0.0, .06, .12, .18]:
		var row := []
		for x: float in [-.14, 0.0, .14]: row.append(1.15 - cast(parts, pose, Vector3(x, 1.15, z + dz), Vector3.DOWN, 1.5))
		row.sort()
		if row[1] > -.3: low = minf(low, row[1])
	return low
## The floor of a car is flat: the height most rays from knee height find, all along it (car space), near `y`, where its
## marks are. (Before a single seat footrests, frames and seams hide it.)
var _floor := 9.0
func car_floor(parts: Array, y: float) -> float:
	var found := {}
	for k in 600:
		var x := lerpf(-1.2, 1.2, fposmod(k * .618034, 1.0)); var z := -7.0 + 14.0 * k / 600.0
		var at := y + .28 - cast(parts, Transform3D.IDENTITY, Vector3(x, y + .28, z), Vector3.DOWN, .6)
		if at > y - .3: at = snappedf(at, .005); found[at] = found.get(at, 0) + 1
	var best := y; var most := 0
	for at: float in found: if found[at] > most: most = found[at]; best = at
	return best
## Single seats: how far beside the mark the middle of its backrest is, 0 on benches (a backrest wider than one person).
func middle(parts: Array, pose: Transform3D) -> float:
	var best := 0.0; var near := 9.0
	for h: float in [.80, .72]:
		var from := -9.0
		for k in range(-28, 30):
			var x := k * .02; var there := k < 29 and cast(parts, pose, Vector3(x, h, HIP.z - .20), Vector3(0, 0, 1), .85) < .85
			if there and from < -8.0: from = x
			elif not there and from > -8.0:
				var wide := x - from; var mid := (x + from - .02) * .5
				if from > -.55 and k < 29 and wide > .34 and wide < .58 and absf(mid) < near and absf(mid) < .30: near = absf(mid); best = mid
				from = -9.0
		if near < 9.0: return best
	return INF
func fit_seat(parts: Array, mark: Transform3D) -> Dictionary:
	var mid := middle(parts, mark); var single := mid < INF; var pose := mark.translated_local(Vector3(mid if single else 0.0, 0, 0))
	# The cushion nearest to the mark that has a backrest behind it.
	var best := {}; var near := 9.0
	for k in range(-14, 11):
		var z := HIP.z + k * .05; var top := 1.15 - cast(parts, pose, Vector3(0, 1.15, z), Vector3.DOWN, 1.4)
		if top < .32 or top > .56: continue
		var plane := cast(parts, pose, Vector3(0, top + BLADES, z), Vector3(0, 0, 1), .75)
		if plane > .75 or plane < .10: continue
		var back := z + plane - HIP.z - BACKREST
		if absf(1.15 - cast(parts, pose, Vector3(0, 1.15, HIP.z + back), Vector3.DOWN, 1.4) - top) > .06: continue     # (that was the back of the next seat: no cushion under the hips)
		if absf(back) < near - .02:
			near = absf(back); var floor_y := floor_at(parts, pose, z + plane - .85)
			best = {up = top - CUSHION, back = back, floor = clampf(floor_y, -.2, .2) if floor_y < .25 else 0.0}
	if best.is_empty(): return best
	if absf(_floor - mark.origin.y) < .25: best.floor = _floor - mark.origin.y
	# The wall under a window, close enough for an elbow on the sill; is the window over it open?; armrests on both sides.
	best.window = 0; best.aside = 0.0; var arms := 0
	for side in [-1, 1]:
		var from := Vector3(0, best.up, HIP.z + best.back - .15); var low := cast(parts, pose, from + Vector3(0, .65, 0), Vector3(side, 0, 0), .6); var rest := cast(parts, pose, from + Vector3(0, .70, 0), Vector3(side, 0, 0), .6)
		if rest < .28 and (low > rest + .02): arms += 1
		if low < .45 and best.window == 0:
			var high := 9.0
			for h in [.95, 1.05, 1.2]: high = minf(high, cast(parts, pose, from + Vector3(0, h, 0), Vector3(side, 0, 0), .6))
			best.window = side * (1 if high < .5 else 2); best.aside = side * clampf(low - WALL, -.07, .07)
	if single: best.aside = snappedf(mid, .005)
	best.arms = 1 if arms == 2 or (arms == 1 and best.window != 0) else 0
	return best
