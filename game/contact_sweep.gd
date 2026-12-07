extends RefCounted
## Physical contacts swept between actual axle positions, with fractional times.
var previous := []
var discontinuity := false

func reset() -> void:
	previous.clear()

## One axle's contacts between two of its positions, appended to `hits`, as
## {axle, contact, relative}. Returns false where the two positions do not join up
## (another direction, backwards, a jump to unconnected track or over 40 m): no hits.
## 5 Dec 2026: the same arithmetic as before, without building a list of segments for
## every axle every frame (most axles cross no contact in a frame).
static func _sweep(before: Dictionary, now: Dictionary, layout, delta: float, axle: int, hits: Array) -> bool:
	if before.edge==now.edge:
		if before.dir!=now.dir or (now.s-before.s)*now.dir< -.001: return false
		var a: float=before.s
		var b: float=now.s
		var distance := 0.0
		distance+=absf(b-a)
		if distance>40: return false
		if distance<.000001: return true
		# Most axles cross no contact in a frame: looked for without making a list.
		if not layout.any_within(now.edge,minf(a,b),maxf(a,b)): return true
		var travelled := 0.0
		for c in layout.between(now.edge,a,b):
			var fraction := (travelled+absf(c.s-a))/distance
			hits.append({axle=axle,contact=c,relative=(fraction-1)*delta})
		return true
	if layout.graph.exit_node(before.edge,before.dir)!=layout.graph.entry_node(now.edge,now.dir): return false
	var a1: float=before.s
	var b1: float=layout.graph.exit_s(before.edge,before.dir)
	var a2: float=layout.graph.entry_s(now.edge,now.dir)
	var b2: float=now.s
	var distance := 0.0
	distance+=absf(b1-a1)
	distance+=absf(b2-a2)
	if distance>40: return false
	if distance<.000001: return true
	var travelled := 0.0
	for c in layout.between(before.edge,a1,b1):
		var fraction := (travelled+absf(c.s-a1))/distance
		hits.append({axle=axle,contact=c,relative=(fraction-1)*delta})
	travelled+=absf(b1-a1)
	for c in layout.between(now.edge,a2,b2):
		var fraction := (travelled+absf(c.s-a2))/distance
		hits.append({axle=axle,contact=c,relative=(fraction-1)*delta})
	return true

## One axle's contacts between two of its positions, as advance() finds them.
## Nothing is kept: for looking ahead without building a sweep per axle.
static func between(before: Dictionary, now: Dictionary, layout, delta: float, axle: int) -> Array:
	var hits := []
	if not _sweep(before,now,layout,delta,axle,hits): return []
	return hits

func advance(positions: Array, layout, delta: float) -> Array:
	var hits := []
	discontinuity=false
	# The positions are never changed once made (platform_audio.gd makes new ones each
	# frame it moves): kept as they are, not copied dictionary by dictionary.
	if previous.size()!=positions.size(): previous=positions.duplicate(); return hits
	for i in positions.size():
		if not _sweep(previous[i],positions[i],layout,delta,i,hits): discontinuity=true
	previous=positions.duplicate()
	return [] if discontinuity else hits
