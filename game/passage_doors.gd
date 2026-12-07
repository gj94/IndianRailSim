extends RefCounted
## Openable interior passage doors (Vande Bharat saloon-to-vestibule sliding
## glass doors). Geometry comes from the baked open-passage boxes, in carriage
## space: x across, y up, z along the car. Door state belongs to the walker; this
## file only answers where the doors are and whether a step is blocked.
const Gangway := preload("res://game/gangway_connection.gd")
const SLIDE := .86        # leaf travel into the bulkhead pocket (+x side)
const BODY := .16         # walker body radius used by the baked grids
const BAND := .19         # half-depth of the doorway a closed leaf occupies
const OPEN_TIME := 1.1
const CLOSE_TIME := 1.4
static var _cache := {}

## [{z, half, lo: Vector3, hi: Vector3}] for a carriage model, ordered by z.
static func doors(model: String) -> Array:
	if _cache.has(model):return _cache[model]
	var out:=[]
	var profile: Dictionary=Gangway.load_profiles().get(model,{})
	for box in profile.get("open_doors",[]):
		if not box.parts.any(func(p):return str(p).contains("saloon_clear_sliding_glass")):continue
		var lo:=Vector3(box.lo[0],box.lo[1],box.lo[2])
		var hi:=Vector3(box.hi[0],box.hi[1],box.hi[2])
		out.append({z=(lo.z+hi.z)*.5,half=(hi.x-lo.x)*.5,lo=lo,hi=hi})
	out.sort_custom(func(a,b):return a.z<b.z)
	_cache[model]=out
	return out

## True when the baked discard box is a WC/service door that should stay drawn.
static func keep_drawn(box: Dictionary) -> bool:
	return box.get("parts",[]).any(func(p):return str(p).contains("service_removable_closed_door"))

## Left edge of the leaf (it slides toward +x) for an open amount 0..1.
static func leaf_edge(door: Dictionary, amount: float) -> float:
	return -door.half+SLIDE*clampf(amount,0,1)

## A step from a to b is blocked by this door at the given open amount. Moving
## away from the leaf is always allowed, so nobody is trapped in a doorway.
static func blocks(door: Dictionary, amount: float, a: Vector2, b: Vector2) -> bool:
	if absf(b.x)>door.half+.15:return false
	var db: float=absf(b.y-door.z)
	if db>=BAND or db>absf(a.y-door.z):return false
	return b.x+BODY>leaf_edge(door,amount)

## The walker stands inside the doorway, so the door must not close on them.
static func occupied(door: Dictionary, p: Vector2) -> bool:
	return absf(p.x)<door.half+.1 and absf(p.y-door.z)<BAND+.08

## Index of the door the walker is looking at within reach, or -1.
static func facing(list: Array, p: Vector2, forward: Vector2, reach: float=1.6) -> int:
	var best:=reach
	var found:=-1
	for i in list.size():
		var d: Dictionary=list[i]
		if absf(p.x)>d.half+.6:continue
		var to:=Vector2(0,d.z)-p
		var distance:=to.length()
		if distance>=best:continue
		if distance>.35 and forward.dot(to.normalized())<.55:continue
		best=distance;found=i
	return found
