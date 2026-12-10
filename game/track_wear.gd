extends RefCounted
## Track wear (docs/track-wear.md): how used, fouled and weedy each road of the
## permanent way looks. Rendering only, never geometry: the bed, sleepers and rails
## keep every vertex where track_view.gd puts it (and every joint, gap, point and
## contact where track_contacts.gd puts it); this file only chooses the numbers the
## track shaders read from vertex and instance colours:
##   bed (ballast)  COLOR = (use, standing, switch grease, 1), UV2 = (chainage, road seed)
##   sleepers       COLOR = (tone, use, per-sleeper seed, standing*.6 | 1 on slide chairs)
##   rails          COLOR = (running-surface mask, use, standing, 1)
## Everything is a pure function of the road's own read-only data (its id, speed
## limit and chainage), so the worker threads that build chunks share nothing and a
## chunk built twice looks the same. TRAIN_GAME_NO_TRACK_WEAR=1 turns it all off
## (the old colours, and the shaders' `track_wear` uniform at 0).

static func on() -> bool:
	return OS.get_environment("TRAIN_GAME_NO_TRACK_WEAR")!="1"

## How much traffic the road carries, 0 (dead siding, rusty) to 1 (running line,
## bright rail heads, clean ballast). From the road's line speed: running lines are
## 60 km/h and over, crossovers 30, loops 35, ladders 25, depot and siding roads 15.
static func use_of(eid: String, edge: Dictionary) -> float:
	if "DEPOT" in eid or "SIDING" in eid or "YARD" in eid or "STABL" in eid:return .08
	var kmh: float=float(edge.get("speed_limit",100.0/3.6))*3.6
	if kmh>=58.0:return 1.0
	if kmh>=34.0:return .42 # loops: used for crossings and overtakes, rails half bright
	if kmh>=28.0:return .62 # crossovers: short and used a lot
	if kmh>=20.0:return .30 # ladders into loops and yards
	return .10

## True for a platform road (`<CODE>_P<n>`).
static func platform_road(eid: String) -> bool:
	var at:=eid.rfind("_P")
	if at<0 or at+2>=eid.length():return false
	return eid.substr(at+2).is_valid_int()

## Where trains stand (0..1): the middle of a platform road, where every stopping
## train waits with its brakes on and drips oil; and the last 300 m into a station
## from the running line, where they brake for it.
static func standing(eid: String, edge: Dictionary, s: float) -> float:
	var length: float=float(edge.get("length",0.0))
	if length<=0.0:return 0.0
	if platform_road(eid):
		var from_middle:=absf(s-length*.5)
		return 1.0-smoothstep(260.0,430.0,from_middle)
	var a: String=str(edge.get("a",""))
	var b: String=str(edge.get("b",""))
	var near:=INF
	if a.ends_with("_LM") or a.ends_with("_RM"):near=minf(near,s)
	if b.ends_with("_LM") or b.ends_with("_RM"):near=minf(near,length-s)
	if is_inf(near):return 0.0
	return .35*(1.0-smoothstep(120.0,300.0,near))

## The route chainage at `s` (metres; the road's own s where it has none).
static func chainage(edge: Dictionary, s: float) -> float:
	if not edge.has("chainage_start") or not edge.has("chainage_end"):return s
	var length: float=float(edge.get("length",0.0))
	if length<=0.0:return float(edge.chainage_start)
	return lerpf(float(edge.chainage_start),float(edge.chainage_end),s/length)

## A per-road number in 0..1 (stable across runs: String.hash is deterministic).
static func road_seed(eid: String) -> float:
	return float(eid.hash() & 0xffff)/65536.0

## A per-position number in 0..1 from the road and a distance along it.
## (String hashes of neighbouring numbers share their low bits, so mix an integer:
## a run of five renewed sleepers in a row gave that away.)
static func seed_at(eid: String, s: float) -> float:
	var x: int = (eid.hash() ^ (roundi(s*100.0)*0x9E3779B1)) & 0xffffffff
	x ^= x>>16
	x = (x*0x7feb352d) & 0xffffffff
	x ^= x>>15
	x = (x*0x846ca68b) & 0xffffffff
	x ^= x>>16
	return float(x & 0xffff)/65536.0

## Grease and dirt round a switch: from 3 m ahead of the toe to 2 m past the heel.
static func switch_grease(p: Dictionary) -> float:
	if not p.get("shared",false):return 0.0
	var d: float=float(p.get("node_distance",0.0))
	var toe: float=float(p.get("toe",0.0))
	var heel: float=float(p.get("heel",0.0))
	if heel<=toe:return 0.0
	return smoothstep(toe-3.0,toe-.5,d)*(1.0-smoothstep(heel,heel+2.0,d))

static func bed_color(eid: String, edge: Dictionary, p: Dictionary) -> Color:
	return Color(use_of(eid,edge),standing(eid,edge,p.s),switch_grease(p),1.0)

static func rail_color(mask: float, use: float, stand: float) -> Color:
	return Color(mask,use,stand,1.0)

## A sleeper's instance colour: its tone (as before), the road's use, its own seed
## and either how much trains stand over it (<=.6) or 1 for a slide-chair bearer.
static func sleeper_color(tone: float, eid: String, edge: Dictionary, p: Dictionary) -> Color:
	var slide:=switch_grease(p)>.5 and float(p.get("node_distance",0.0))<=float(p.get("heel",0.0))
	return Color(tone,use_of(eid,edge),seed_at(eid,p.s),1.0 if slide else standing(eid,edge,p.s)*.6)
