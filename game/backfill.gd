extends RefCounted
## The earth behind the walls at bridge ends (bridge_end_banks.gd) and beside sunk roads (subway_works.gd). The land's 2 m
## grid keeps back from a wall, so a sheet of ground lies over the metres behind it. It is drawn as the land itself: the
## same surface of the tile, with the land's own tint, dryness and place beside the line, and it ends in the drawn ground
## with that ground's height and slope, so that no edge shows. On the worker that builds the tile. Render only.
const Ends := preload("res://game/bridge_end_banks.gd")
const Subways := preload("res://game/subway_works.gd")
const Shore := preload("res://game/geographic_shore_cells.gd")
const TILE := 512.0
const CELL := 32.0
const FALL := 1.6        # metres out for one down beyond the flat part
const FARTHEST := 5.0    # m beyond the flat part where the sheet must have come to the ground
const SKIRT := 1.4       # m past the wall's two ends
const SUNK := .05        # its rim lies this far in the ground

## `roads`: the walls beside sunk roads are drawn in this tile too.
static func draw(c, roads: bool) -> void:
	var corner := Vector2(c.origin.x, c.origin.z); var seen := {}; var bins := Ends.bins()
	for x in range(floori(corner.x / CELL), floori(corner.x / CELL) + 16):
		for z in range(floori(corner.y / CELL), floori(corner.y / CELL) + 16):
			for end: Dictionary in bins.get(Vector2i(x, z), []):
				if seen.has(end.chain) and seen[end.chain].has(end.at): continue
				seen.get_or_add(end.chain, {})[end.at] = true
				for line: Array in at_end(end): sheet(c, line)
	if roads:
		for line: Array in beside_roads(Vector2i(roundi(corner.x / TILE), roundi(corner.y / TILE)), c.geo.ground_at): sheet(c, line)

## The lines behind a bridge end's walls: [[{at, back: away from the wall, from, to: metres behind the face, level}, ...], ...].
static func at_end(end: Dictionary) -> Array:
	var out := []; var walls := []
	for k in 2:
		var side = end.sides[k]; var s := -1.0 if k == 0 else 1.0
		if side != null: walls.append([s * float(side[0]), s * (float(side[0]) + float(side[2])), side[5]])
	for wall: Array in end.walls: walls.append([wall[0], wall[1], wall[3]])
	for wall: Array in walls:
		var line := []; var heights: Array = wall[2]
		for i in heights.size():
			line.append({at = end.at + end.r * lerpf(wall[0], wall[1], float(i) / (heights.size() - 1)), back = end.u, from = .3, to = Ends.BEHIND + 1.0, level = maxf(float(heights[i][0]), float(heights[i][1]) + .1) + .05})
		out.append(line)
	return out

## The lines behind the high walls of a tile's sunk roads.
static func beside_roads(tile: Vector2i, ground: Callable) -> Array:
	var out := []
	for row: Dictionary in Subways.tiles().get(tile, []):
		var line := []
		for w: Dictionary in Subways.walls(row, Subways.Banks.works(), ground):
			var a := Vector2(w.a.x, w.a.z)
			if not line.is_empty() and (w.low or (line[-1].at as Vector2).distance_to(a) > .05): out.append(line); line = []
			if w.low: continue
			for k in 2:
				if k == 0 and not line.is_empty(): continue
				var top: Vector3 = w.b if k == 1 else w.a
				line.append({at = Vector2(top.x, top.z), back = w.sides[k], from = .4, to = Subways.BEHIND, level = maxf(w.back[k], top.y - Subways.OVER - .3) + .06})
		if not line.is_empty(): out.append(line)
	return out

## The sheet's points: columns along the wall, with one more past each end, by six rows away from it.
static func points(c, line: Array) -> Array:
	var origin := Vector2(c.origin.x, c.origin.z); var out := []; var last := line.size() - 1
	for i in range(-1, line.size() + 1):
		var k: Dictionary = line[clampi(i, 0, last)]; var at: Vector2 = k.at - origin; var past := i < 0 or i > last
		if past: at += ((k.at as Vector2) - line[1 if i < 0 else last - 1].at).normalized() * SKIRT
		var level: float = k.level - c.origin.y; var column := []
		# So far that it comes down at 1 in FALL or gentler.
		var reach := .8
		while reach < FARTHEST and level - drawn(c, at + k.back * (float(k.to) + reach)) > reach / FALL: reach += .6
		for row in 6:
			var t := maxf(0.0, (row - 2) / 3.0)
			var p: Vector2 = at + k.back * (lerpf(k.from, k.to, minf(row / 2.0, 1.0)) + reach * t)
			var land := drawn(c, p) - SUNK
			column.append(Vector3(p.x, land if past or row == 5 else lerpf(maxf(level, land), land, smoothstep(0.0, 1.0, t)), p.y))
		out.append(column)
	return out

static func sheet(c, line: Array) -> void:
	if line.size() < 2: return
	var grid := points(c, line); var normals := []; var tints := []; var wide := grid.size() - 1
	if c._earth_normals == null: c._earth_normals = preload("res://game/geographic_terrain_normals.gd").new(c._ground, 2.0)
	for i in grid.size():
		normals.append([]); tints.append([])
		for j in 6:
			var p: Vector3 = grid[i][j]; var q := Vector2(p.x, p.z)
			var n: Vector3 = (grid[mini(i + 1, wide)][j] - grid[maxi(i - 1, 0)][j]).cross(grid[i][mini(j + 1, 5)] - grid[i][maxi(j - 1, 0)]).normalized()
			if n.y < 0.0: n = -n
			# The rim has the ground's own light and colour; the flat part is grown over.
			var rim := 1.0 if i == 0 or i == wide else maxf(0.0, (j - 2) / 3.0)
			normals[i].append(n.lerp(c._earth_normals.at(q), rim).normalized())
			tints[i].append(c.earthwork_tint(n).lerp(tint(c, q), rim))
	for i in wide:
		for j in 5:
			var ring := [[i, j], [i + 1, j], [i + 1, j + 1], [i, j + 1]]
			var middle: Vector3 = (grid[i][j] + grid[i + 1][j + 1]) * .5
			if middle.x < 0.0 or middle.z < 0.0 or middle.x >= TILE or middle.z >= TILE: continue
			if (grid[i + 1][j + 1] - grid[i][j]).cross(grid[i][j + 1] - grid[i + 1][j]).y > 0.0: ring.reverse()
			var at := PackedVector3Array(); var n := PackedVector3Array(); var colours := PackedColorArray(); var uvs := []
			for k: Array in ring:
				var p: Vector3 = grid[k[0]][k[1]]
				at.append(p); n.append(normals[k[0]][k[1]]); colours.append(tints[k[0]][k[1]]); uvs.append(Vector2(p.x + c.origin.x, p.z + c.origin.z) / 3.5)
			c._ground_quad(at, n, colours, uvs)

## The land's colour there, as geographic_scenery_chunk.gd _shore_cell gives it.
static func tint(c, p: Vector2) -> Color:
	var support = c.geo.get("formation_support")
	if c.land_tints.is_empty() or support != null and support.earth_cells.has(Vector2i(floori((c.origin.x + p.x) / 8), floori((c.origin.z + p.y) / 8))): return c.earthwork_tint(c._tint_normal(p))
	return c._land_tint_at(p)

## The height of the land as it is drawn: in triangles over the 2 m or 8 m grid.
static func drawn(c, p: Vector2) -> float:
	var start := (p / 8.0).floor() * 8.0; var wide := 2.0 if Shore.refined(c, start) else 8.0
	var a := (p / wide).floor() * wide; var f := (p - a) / wide
	var h := [c._ground(a.x, a.y), c._ground(a.x + wide, a.y), c._ground(a.x + wide, a.y + wide), c._ground(a.x, a.y + wide)]
	if wide == 2.0 and absf(h[1] - h[3]) < absf(h[0] - h[2]) - .001:   # split along the flatter diagonal (geographic_shore_cells.gd)
		return h[0] + (h[1] - h[0]) * f.x + (h[3] - h[0]) * f.y if f.x + f.y < 1.0 else h[2] + (h[3] - h[2]) * (1.0 - f.x) + (h[1] - h[2]) * (1.0 - f.y)
	return h[0] + (h[1] - h[0]) * f.x + (h[2] - h[1]) * f.y if f.x > f.y else h[0] + (h[2] - h[3]) * f.x + (h[3] - h[0]) * f.y
