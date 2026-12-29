extends RefCounted
## Small baked grids in vehicle space. No render or railway simulation dependency.
var data: Dictionary
var origin: Vector2
var step: float
var width: int
var height: int
var _rooms := [[],[]]                              # the connected parts found so far, standing / crouching
var _room_of := [PackedInt32Array(),PackedInt32Array()] # for each cell, which of them it is in, counted from 1
var _exit_cache := {}
# The same grids for the loops over many cells: getting up asked some 40,000 cells through their
# rows of text and stood still for a tenth of a second.
var _open := [PackedByteArray(),PackedByteArray()] # 49 ("1") where one can stand / crouch
var _floor := PackedInt32Array()                   # millimetres

func _init(profile: Dictionary = {}) -> void:
	if profile.is_empty(): return
	data = profile
	origin = Vector2(data.origin[0],data.origin[1])
	step = data.step
	width = data.width
	height = data.standing.size()

func cell(point: Vector2) -> Vector2i:
	return Vector2i(floori((point.x-origin.x)/step),floori((point.y-origin.y)/step))

func center(index: Vector2i) -> Vector2:
	return origin+(Vector2(index)+Vector2(.5,.5))*step

func valid(index: Vector2i, crouched: bool = false) -> bool:
	if index.x<0 or index.y<0 or index.x>=width or index.y>=height: return false
	return str(data.crouching[index.y] if crouched else data.standing[index.y])[index.x]=="1"

func allowed(point: Vector2, crouched: bool = false) -> bool:
	return valid(cell(point),crouched)

func _grid(crouched: bool) -> PackedByteArray:
	var kind := 1 if crouched else 0
	if _open[kind].is_empty():
		var made := PackedByteArray()
		for row in data.crouching if crouched else data.standing: made.append_array(str(row).to_ascii_buffer())
		_open[kind]=made
	return _open[kind]

func _floors() -> PackedInt32Array:
	if _floor.is_empty():
		for row in data.floor_mm: _floor.append_array(PackedInt32Array(row))
	return _floor

## The cells no farther than `reach` from a point, in both directions, as [x from, x to, y from, y to[.
func _around(point: Vector2, reach: float) -> PackedInt32Array:
	if is_inf(reach): return PackedInt32Array([0,width,0,height])
	var low := cell(point-Vector2(reach,reach)); var high := cell(point+Vector2(reach,reach))
	return PackedInt32Array([clampi(low.x,0,width),clampi(high.x+1,0,width),clampi(low.y,0,height),clampi(high.y+1,0,height)])

func floor_height(point: Vector2) -> float:
	var index := cell(point)
	if index.x<0 or index.y<0 or index.x>=width or index.y>=height: return 0
	return float(data.floor_mm[index.y][index.x])*.001

func nearest(point: Vector2, crouched: bool = false, maximum: float = INF, minimum_cells: int = 0) -> Dictionary:
	var best := maximum*maximum
	var found := {}
	var open := _grid(crouched)
	var span := _around(point,maximum)
	for y in range(span[2],span[3]):
		for x in range(span[0],span[1]):
			if open[y*width+x]!=49: continue
			var p := center(Vector2i(x,y))
			var distance := p.distance_squared_to(point)
			if distance<best:
				if minimum_cells>0 and component(p,true).size()<minimum_cells: continue
				best=distance
				found={point=p,distance=sqrt(distance)}
	return found

func move(point: Vector2, displacement: Vector2, crouched: bool = false) -> Vector2:
	# Sweep in sub-cell steps, including after a long frame. Slide along obstacles.
	if not allowed(point,crouched): return point
	var count := maxi(1,ceili(displacement.length()/(step*.35)))
	var increment := displacement/float(count)
	var p := point
	for i in count:
		var candidate := p+increment
		if reachable_step(p,candidate,crouched):
			p=candidate
		else:
			candidate=p+Vector2(increment.x,0)
			if reachable_step(p,candidate,crouched): p=candidate
			candidate=p+Vector2(0,increment.y)
			if reachable_step(p,candidate,crouched): p=candidate
	return p

func reachable_step(a: Vector2, b: Vector2, crouched: bool) -> bool:
	if not allowed(b,crouched) or absf(floor_height(b)-floor_height(a))>.21: return false
	# A diagonal may not cut the blocked corner of a partition or chair.
	return allowed(Vector2(a.x,b.y),crouched) and allowed(Vector2(b.x,a.y),crouched)

func component(point: Vector2, crouched: bool = false) -> Array[Vector2i]:
	var start := cell(point)
	var result: Array[Vector2i] = []
	if not valid(start,crouched): return result
	var kind := 1 if crouched else 0
	var known := _room(start,crouched)
	if known>0: return _rooms[kind][known-1]
	var open := _grid(crouched)
	var floors := _floors()
	var visited: PackedInt32Array = _room_of[kind]
	_room_of[kind]=PackedInt32Array() # (held here alone while it is filled: no copy)
	if visited.is_empty(): visited.resize(width*height)
	var number: int = _rooms[kind].size()+1
	var queue := PackedInt32Array([start.y*width+start.x])
	visited[queue[0]]=number
	var cursor := 0
	while cursor<queue.size():
		var at := queue[cursor]
		cursor+=1
		var x := at%width
		for side in 4: # left, right, up, down
			var next := at
			match side:
				0:
					if x==0: continue
					next-=1
				1:
					if x==width-1: continue
					next+=1
				2: next-=width
				3: next+=width
			if next<0 or next>=visited.size() or visited[next]!=0 or open[next]!=49: continue
			if absf(float(floors[next])*.001-float(floors[at])*.001)>.21: continue
			visited[next]=number
			queue.append(next)
	for at in queue: result.append(Vector2i(at%width,at/width))
	_room_of[kind]=visited
	_rooms[kind].append(result)
	return result

func _room(index: Vector2i, crouched: bool) -> int:
	if index.x<0 or index.y<0 or index.x>=width or index.y>=height: return 0
	var rooms: PackedInt32Array = _room_of[1 if crouched else 0]
	return 0 if rooms.is_empty() else rooms[index.y*width+index.x]

func room_exits(point: Vector2) -> Array:
	var cells := component(point,true)
	if cells.is_empty(): return []
	if _exit_cache.has(cells[0]): return _exit_cache[cells[0]]
	var here := _room(cells[0],true)
	var exits := []
	var open := _grid(true)
	# Pockets between seats lead nowhere; a unit's small cab does.
	var enough := 20 if data.has("cab_from") else 40
	for direction in [-1,1]:
		var best := -INF
		var edge := point
		for index in cells:
			var p := center(index)
			var score: float = p.y*direction-absf(p.x)*.03
			if score>best: best=score;edge=p
		var bridge := {}
		var distance := 1.1
		var span := _around(edge,distance)
		for y in range(span[2],span[3]):
			for x in range(span[0],span[1]):
				var index := Vector2i(x,y)
				if open[y*width+x]!=49 or _room(index,true)==here: continue
				var p := center(index)
				if (p.y-edge.y)*direction<.12 or absf(p.x-edge.x)>.55: continue
				var d := p.distance_to(edge)
				if d<distance and component(p,true).size()>enough:
					distance=d;bridge={point=p}
		exits.append({point=edge,direction=direction,bridge=bridge})
	# Side compartment door headers come from the source model, not arbitrary walls.
	for hint in data.get("side_doors",[]):
		var door := Vector2(hint[0],hint[1])
		var sides := []
		for sign_dir in [-1,1]:
			var found := {}
			var best := .85
			var span := _around(door,best)
			for y in range(span[2],span[3]):
				for x in range(span[0],span[1]):
					var index := Vector2i(x,y)
					if open[y*width+x]!=49: continue
					var p := center(index)
					if (p.x-door.x)*sign_dir<.18: continue
					if p.distance_to(door)<best and component(p,true).size()>40:
						best=p.distance_to(door);found={point=p}
			sides.append(found)
		if sides[0].is_empty() or sides[1].is_empty(): continue
		for i in 2:
			if _room(cell(sides[i].point),true)==here and _room(cell(sides[1-i].point),true)!=here:
				exits.append({point=sides[i].point,direction=0,bridge=sides[1-i]})
	_exit_cache[cells[0]]=exits
	return exits

func end_point(point: Vector2, direction: int) -> Dictionary:
	var cells := component(point,true)
	var best := -INF
	var result := {}
	for index in cells:
		var p := center(index)
		var score := p.y*direction-absf(p.x)*.06
		if score>best:
			best=score
			result={point=p}
	return result
