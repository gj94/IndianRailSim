extends RefCounted
## Fit a recognisable place-of-worship model inside a mapped OSM footprint.
## Kind comes from building=temple/church/mosque (or religion/amenity tags);
## any polygon is accepted via its longest-edge oriented bounding rectangle.
const MODELS := {hindu=["kerala_temple","kerala_shrine"], christian=["kerala_church"], muslim=["kerala_mosque"]}
const KINDS := ["kerala_temple","kerala_shrine","kerala_church","kerala_mosque"]

static func faith(tags: Dictionary) -> String:
	var b: String=tags.get("building","")
	if b in ["temple","shrine"]:return "hindu"
	if b in ["church","chapel","cathedral"]:return "christian"
	if b=="mosque":return "muslim"
	if b=="religious" or tags.get("amenity","")=="place_of_worship":
		return {hindu="hindu",christian="christian",muslim="muslim"}.get(tags.get("religion",""),"")
	return ""

static func fit(ring: PackedVector2Array, tags: Dictionary, manifest: Dictionary, frontage := Vector2.ZERO) -> Dictionary:
	if ring.size()<3:return {}
	# Prefer the model whose natural size matches: a shrine, not a shrunken compound.
	var chosen: Dictionary={}
	for kind in MODELS.get(faith(tags),[]):
		if not manifest.has(kind):continue
		var placed:=_fit(kind,ring,manifest[kind],frontage)
		if not placed.is_empty() and (chosen.is_empty() or placed.cost<chosen.cost):chosen=placed
	return chosen

static func _fit(kind: String, ring: PackedVector2Array, data: Dictionary, frontage: Vector2) -> Dictionary:
	var longest:=Vector2.RIGHT;var best_len:=0.0
	for i in ring.size():
		var e:=ring[(i+1)%ring.size()]-ring[i]
		if e.length()>best_len:best_len=e.length();longest=e.normalized()
	var centre:=Vector2.ZERO
	for p in ring:centre+=p
	centre/=ring.size()
	var across:=Vector2(-longest.y,longest.x)
	var lo:=Vector2(INF,INF);var hi:=Vector2(-INF,-INF)
	for p in ring:
		var local:=Vector2((p-centre).dot(longest),(p-centre).dot(across))
		lo=lo.min(local);hi=hi.max(local)
	var size:=hi-lo
	var middle:=centre+longest*(lo.x+hi.x)*.5+across*(lo.y+hi.y)*.5
	var source:=Vector3(data.godot_size[0],data.godot_size[1],data.godot_size[2])
	var best: Dictionary={};var score:=INF
	for turn in 4:
		var axis:=longest.rotated(turn*PI*.5)
		var cross_axis:=Vector2(-axis.y,axis.x)
		var sx: float=((size.x if turn%2==0 else size.y)-.3)/source.x
		var sz: float=((size.y if turn%2==0 else size.x)-.3)/source.z
		# A long mapped compound keeps the model's proportions and leaves yard
		# around it, rather than stretching a dome or nave out of shape.
		sx=minf(sx,sz*1.5);sz=minf(sz,sx*1.5)
		if minf(sx,sz)<.42 or maxf(sx,sz)>2.6:continue
		var cost:=absf(log(sx/sz))+absf(log(sqrt(sx*sz)))*2.0
		if not frontage.is_zero_approx():cost+=(1.0-(-cross_axis).dot(frontage.normalized()))*1.5
		if cost>=score:continue
		var basis:=Basis(Vector3(axis.x,0,axis.y),Vector3.UP,Vector3(cross_axis.x,0,cross_axis.y))
		# Height follows plan size, within limits, so a chapel is not a cathedral.
		var scale:=Vector3(sx,clampf(sqrt(sx*sz),.6,1.35),sz)
		var local_centre:=Vector3((data.godot_min[0]+data.godot_max[0])*.5,0,(data.godot_min[2]+data.godot_max[2])*.5)
		var position:=Vector3(middle.x,0,middle.y)-basis*(local_centre*scale)
		best={kind=kind,position=position,angle=atan2(-axis.y,axis.x),scale=scale,front=-cross_axis,landmark=true,cost=cost};score=cost
	return best
