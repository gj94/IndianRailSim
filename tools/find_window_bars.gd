extends SceneTree
## Finds the bars across the open windows of the coaches in their own meshes and writes game/window_bars_data.gd, which
## game/window_bars_rain.gd hangs the rain's drops on (docs/windshield-rain.md "Window bars"). Run again after a coach model changed:
##   <godot console> --headless --path . --script res://tools/find_window_bars.gd [-- --only=lhb_sl] [--dry]
## A bar: a connected part of the coach longer than 30 cm along it and under 4 cm thick, in the plane of the side. A window: three of
## them or more, one above the other. Its sill: the highest point of the frames round it that lies under the lowest bar.
const CabGlass := preload("res://game/cab_glass.gd")
const FOLDER := "res://assets/models/ported/"
const OUT := "res://game/window_bars_data.gd"
## Left out: what is not on the side of the coach.
const Stock := preload("res://sim/stock/ported_stock.gd")
const SIDE := 1.72 ## nothing of the side is farther out than this, but on a wide body (Stock.WIDE_HALF)
## No drops on these: R137 has none on its suburban EMU.
const WITHOUT := ["ir_emu_dmc"]
const NOT_HERE := ["BOGIE", "AXLE", "COUPL", "UNDERFLOOR", "DOOR", "SHADOW"]

func _init() -> void:
	var args := OS.get_cmdline_user_args(); var only := ""
	for a in args: if a.begins_with("--only="): only = a.trim_prefix("--only=")
	var catalog: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FOLDER + "manifest.json"))
	var found := {}
	var keys := catalog.keys(); keys.sort()
	for key: String in keys:
		if key in WITHOUT or (not only.is_empty() and key != only) or not ResourceLoader.exists(FOLDER + key + ".glb"): continue
		var model: Node3D = (load(FOLDER + key + ".glb") as PackedScene).instantiate()
		var windows := windows_of(model, side_of(key))
		model.free()
		# (A few windows only: the toilets of an AC coach, or the grilles of a locomotive.)
		if windows.size() < 10: continue
		found[key] = windows
		print("BARS %s: %d windows, %d edges; first %s" % [key, windows.size(), windows.reduce(func(n, w): return n + w.edges.size(), 0), windows[0]])
	if "--dry" in args: quit(); return
	var text := "extends RefCounted\n## The bars, lower pane edges and sills of the open windows, from the coaches' own meshes. Written by tools/find_window_bars.gd: not by hand.\n"
	text += "## A window: [side, from z, to z, sill y, sill x inside, sill x outside, edges]; an edge: [x, underside y, half its thickness (0: a pane's edge)]. Metres.\nconst WINDOWS := {\n"
	for key: String in found:
		text += "\t\"%s\": [\n" % key
		for w: Dictionary in found[key]:
			text += "\t\t[%d, %.3f, %.3f, %.3f, %.3f, %.3f, [%s]],\n" % [w.side, w.from, w.to, w.sill, w.inside, w.outside, ", ".join(w.edges.map(func(e): return "[%.3f, %.3f, %.4f]" % e))]
		text += "\t],\n"
	var file := FileAccess.open(OUT, FileAccess.WRITE); file.store_string(text + "}\n"); file.close()
	quit()

## Every connected part of the side of a coach: {lo, hi, glass, corners (three a triangle)} in the coach's frame.
static func parts_of(model: Node3D) -> Array:
	var parts := []
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null or NOT_HERE.any(func(word): return word in str(mesh.name).to_upper()): continue
		var xf := CabGlass.to_root(model, mesh)
		for s in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = xf * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(vs.size()))
			var up := PackedInt32Array(); up.resize(vs.size()); var seen := {}
			for i in vs.size():
				var at := Vector3i((vs[i] * 5000.0).round())
				if not seen.has(at): seen[at] = i
				up[i] = seen[at]
			for t in range(0, ix.size(), 3):
				var a := _top(up, ix[t])
				for k in [1, 2]:
					var b := _top(up, ix[t + k])
					if a != b: up[b] = a
			var glass := "glass" in str(mesh.mesh.surface_get_material(s).resource_name).to_lower() if mesh.mesh.surface_get_material(s) != null else false
			var of := {}
			for i in vs.size():
				var a := _top(up, i)
				if not of.has(a): of[a] = {lo = vs[i], hi = vs[i], glass = glass, corners = PackedVector3Array()}
				var part: Dictionary = of[a]
				part.lo = part.lo.min(vs[i]); part.hi = part.hi.max(vs[i])
			for i in ix: of[_top(up, i)].corners.append(vs[i])
			parts.append_array(of.values())
	return parts

static func _top(up: PackedInt32Array, i: int) -> int:
	while up[i] != i:
		up[i] = up[up[i]]; i = up[i]
	return i

## The highest point of these triangles at `z` along the coach that lies under `y`, within 20 cm; -INF: none.
static func _top_under(corners: PackedVector3Array, z: float, y: float) -> float:
	var top := -INF
	for t in range(0, corners.size(), 3):
		for k in 3:
			var a := corners[t + k]; var b := corners[t + (k + 1) % 3]
			if (a.z < z) == (b.z < z): continue
			var at := lerpf(a.y, b.y, (z - a.z) / (b.z - a.z))
			if at < y - .002 and at > y - .2: top = maxf(top, at)
	return top

static func side_of(key: String) -> float: return maxf(SIDE, float(Stock.WIDE_HALF.get(key, 0.0)) + .01)

static func windows_of(model: Node3D, side_at: float = SIDE) -> Array:
	var parts := parts_of(model); var windows := []
	var bars_from := 1.54 if side_at <= SIDE else side_at - .1 # (the luggage racks of a wide body lie within 12 cm of its side)
	for side: int in [-1, 1]:
		var bars := []; var panes := []; var frames := []
		for p: Dictionary in parts:
			var size: Vector3 = p.hi - p.lo; var near := minf(absf(p.lo.x), absf(p.hi.x)); var far := maxf(absf(p.lo.x), absf(p.hi.x))
			if signf(p.lo.x) != side or signf(p.hi.x) != side or p.lo.y < 1.8 or p.hi.y > 3.3 or size.z < .3 or size.z > 2.2 or far > side_at: continue
			if p.glass: panes.append(p)
			elif size.y < .04 and size.x < .04 and size.y > .006 and size.x > .006 and near > bars_from: bars.append(p)
			elif size.y > .3 and near > 1.45: frames.append(p)
		bars.sort_custom(func(a, b): return a.lo.z < b.lo.z)
		var from := 0
		while from < bars.size():
			var to := from; var z0: float = bars[from].lo.z; var z1: float = bars[from].hi.z
			while to < bars.size() and bars[to].lo.z < z1 - .1: z1 = maxf(z1, bars[to].hi.z); to += 1
			var here := bars.slice(from, to); from = to
			if here.size() < 3 or here.size() > 11: continue # (more: a louvre or a grille)
			var edges := []; var lowest := INF
			for b: Dictionary in here:
				lowest = minf(lowest, b.lo.y)
				# (A rail made of two parts, one in the other.)
				if edges.any(func(e): return absf(e[1] - b.lo.y) < .012 and absf(e[0] - (b.lo.x + b.hi.x) * .5) < .02): continue
				edges.append([(b.lo.x + b.hi.x) * .5, b.lo.y, (b.hi.y - b.lo.y) * .5])
			# A pane's lower edge, unless a rail holds it.
			for p: Dictionary in panes:
				if p.hi.z < z0 + .1 or p.lo.z > z1 - .1 or p.lo.y < lowest: continue
				if not edges.any(func(e): return absf(e[1] - p.lo.y) < .03 and absf(e[0] - p.lo.x) < .03): edges.append([(p.lo.x + p.hi.x) * .5, p.lo.y, 0.0])
			edges.sort_custom(func(a, b): return a[1] < b[1])
			var sill := -INF; var inside := INF; var outside := 0.0
			for f: Dictionary in frames:
				if f.lo.z > z0 + .1 or f.hi.z < z1 - .1: continue
				sill = maxf(sill, _top_under(f.corners, (z0 + z1) * .5, lowest))
			if sill == -INF: sill = lowest - .03
			for f: Dictionary in frames:
				if f.lo.z > z0 + .1 or f.hi.z < z1 - .1 or f.lo.y > sill or f.hi.y < sill: continue
				inside = minf(inside, minf(absf(f.lo.x), absf(f.hi.x))); outside = maxf(outside, maxf(absf(f.lo.x), absf(f.hi.x)))
			if outside == 0.0: inside = absf(edges[0][0]) - .06; outside = absf(edges[0][0]) + .01
			windows.append({side = side, from = z0, to = z1, sill = sill, inside = inside, outside = outside, edges = edges})
	return windows
