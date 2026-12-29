extends RefCounted
## sim/way_out.gd `_search`: few positions, and never another answer. Random single lines crowded with trains,
## each asked the plain way too: every road for itself, every position followed, no limit.
const WayOut := preload("res://sim/way_out.gd")

## 4 to 9 stations of 2 to 4 roads, some of which only one direction can use; trains on their roads and on the sections.
static func _line(rng: RandomNumberGenerator) -> Array:
	var n := rng.randi_range(4, 9)
	var size := []; var on := {1: [], -1: []}; var taken := []; var ways := []
	for s in n:
		var r := rng.randi_range(2, 4); var all := (1 << r) - 1
		size.append(all); taken.append(0); ways.append(0)
		for dir in [1, -1]: on[dir].append(all if rng.randf() < .6 else all & ~(1 << rng.randi_range(0, r - 1)))
	var trains := []
	for i in rng.randi_range(5, 14):
		var dir := 1 if rng.randf() < .5 else -1
		var at := rng.randi_range(0, n - 1)
		var steps := []; var running: int = at - 1 if dir == 1 else at
		var out: bool = rng.randf() < .15 and running >= 0 and running < n - 1 and ways[running] & (2 if dir == 1 else 1) == 0
		if out:
			ways[running] |= 1 if dir == 1 else 2
			steps.append([-1, 0, at, on[dir][at]])
		var last := (n - 1 if dir == 1 else 0) if rng.randf() < .7 else rng.randi_range(mini(at, n - 1 if dir == 1 else 0), maxi(at, n - 1 if dir == 1 else 0))
		var k := at
		while k != last: steps.append([k if dir == 1 else k - 1, 2 if dir == 1 else 1, k + dir, on[dir][k + dir]]); k += dir
		if steps.is_empty(): continue
		if out: trains.append(["T%d" % i, -1, 0, running, 1 if dir == 1 else 2, steps, 0]); continue
		var free: int = size[at] & ~taken[at]
		if free == 0: continue
		taken[at] |= free & -free
		trains.append(["T%d" % i, at, free & -free, -1, 0, steps, 0])
	var part := {stations = {}, sections = {}}
	for s in n: part.stations[s] = s; part.sections[s] = s
	return [part, trains]

## 1: an order; 0: none; -1: too many positions to tell the plain way.
static func _plain(part: Dictionary, first: Array) -> int:
	var open := [first]; var seen := {}
	while not open.is_empty():
		if seen.size() > 6000: return -1
		var trains: Array = open.pop_back()
		var held := WayOut._held(part, trains)
		for i: int in trains.size():
			var row: Array = trains[i]; var step: Array = row[5][row[6]]
			if step[0] >= 0 and held[1][step[0]] & step[1] != 0: continue
			for bit in 4:
				var road := 1 << bit
				if step[3] & road == 0 or held[0][step[2]] & road != 0: continue
				var after := trains.duplicate()
				after[i] = [row[0], step[2], road, -1, 0, row[5], row[6] + 1]
				if row[6] + 1 == row[5].size(): after.remove_at(i)
				if after.is_empty(): return 1
				var key := after.map(func(r): return [r[0], r[2], r[6]])
				if not seen.has(key): seen[key] = true; open.append(after)
	return 0

func test_the_search_never_gives_another_answer():
	var rng := RandomNumberGenerator.new(); rng.seed = 27
	var none := 0; var some := 0; var most := 0
	for i in 500:
		var line := _line(rng)
		var left: Array = WayOut._run_out(line[0], line[1])
		if left.is_empty(): continue
		var seen := {}
		var found := WayOut._search(line[0], left, seen)
		most = maxi(most, seen.size())
		if seen.size() >= WayOut.MAX_POSITIONS: return "gave up on line %d with %d trains" % [i, left.size()]
		var truth := _plain(line[0], left)
		if truth < 0: continue
		if found != (truth == 1): return "line %d: %s, the plain way says %s" % [i, "an order" if found else "none", "there is one" if truth == 1 else "none"]
		if found: some += 1
		else: none += 1
	return true if some > 20 and none > 20 else "%d with an order, %d without: the test shows little" % [some, none]

## The question of seed 200 on the dense Nilambur branch (tools/loops_lockup.gd) that was given up at 400
## positions: ten trains, seven stations; there is an order. Asked again it is answered from what was found.
const NILAMBUR := [["S0",-1,0,0,2,[[-1,0,1,3],[1,1,2,3],[2,1,3,3],[3,1,4,21],[4,2,6,1]],0],
	["S1",4,1,-1,0,[[3,2,3,3],[2,2,2,3],[1,2,1,3],[0,2,0,9]],0],
	["X3",-1,0,3,1,[[-1,0,3,3],[2,2,2,3],[1,2,1,3],[0,2,0,9]],0],
	["X4",6,2,-1,0,[[4,1,4,1],[3,2,3,3],[2,2,2,3],[1,2,1,3],[0,2,0,9]],0],
	["S5",0,1,-1,0,[[0,1,1,3],[1,1,2,3],[2,1,3,3],[3,1,4,1],[4,2,6,1]],0],
	["S6",4,16,-1,0,[[3,2,3,3],[2,2,2,3],[1,2,1,3],[0,2,0,9]],0],
	["X7",0,8,-1,0,[[0,1,1,3],[1,1,2,3],[2,1,3,3],[3,1,4,1],[4,2,6,1]],0],
	["X9",-1,0,0,2,[[-1,0,1,3],[1,1,2,3],[2,1,3,3],[3,1,4,1],[4,2,6,1]],0],
	["X10",-1,0,4,2,[[-1,0,4,5],[3,2,3,3],[2,2,2,3],[1,2,1,3],[0,2,0,9]],0],
	["X11",-1,0,1,2,[[-1,0,2,3],[2,1,3,3],[3,1,4,5],[4,2,6,1]],0]]
func test_the_dense_nilambur_question_is_answered():
	var way_out := WayOut.new()
	var part := {key = "NIL", stations = {}, sections = {}}
	for s in 7: part.stations[s] = s
	for s in 6: part.sections[s] = s
	if not way_out._order(part, NILAMBUR): return "no order, but there is one"
	if way_out.stats.given_up > 0 or way_out.stats.longest > 150: return "%d positions, given up %d" % [way_out.stats.longest, way_out.stats.given_up]
	return true

## A long answer, yes or no, is the same the second time, with the same trains named, and searched once.
func test_a_long_answer_is_kept():
	var rng := RandomNumberGenerator.new(); rng.seed = 27
	var kept := 0
	for i in 400:
		var line := _line(rng)
		line[0].key = "line %d" % i
		var way_out := WayOut.new()
		var first := way_out._order(line[0], line[1]); var stuck := way_out._stuck.duplicate()
		way_out._stuck = []; way_out.stats.longest = 0
		if way_out._long.is_empty(): continue
		kept += 1
		if way_out._order(line[0], line[1]) != first or way_out._stuck != stuck: return "line %d is answered otherwise the second time" % i
		if way_out.stats.longest > 0: return "line %d was searched again" % i
	return true if kept > 0 else "no long answer: the test shows nothing"
