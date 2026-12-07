extends RefCounted
## Kilometres as each line counts them, for the lineside plates (kilometre posts, overhead
## mast numbers, gradient posts) and the kilometre in a traffic event's text.
##
## Indian Railways counts kilometres along each line from that line's own datum: the coast
## line from Ernakulam (north of it the axis runs below zero and the posts count outwards),
## the Kottayam line on from Ernakulam, the Palakkad line from Shoranur, a branch from its
## junction (Nilambur from Shoranur, Guruvayur from Punkunnam), a chord from its first
## cabin. The line files give each line's datum as `km_offset` (metres: the line's
## kilometre at its own chainage 0; world.scenery.lines carries it with each line's `base`).
## A ghat leg (line B through the Walayar ghat: a split on its own axis) counts on from its
## host line's kilometre where it leaves it, along its own length (it is longer than the
## stretch of line A it runs beside, as a real deviation is).
##
## `lines`: world.scenery.lines (or Kerala.merged(): [line] + extras). Read-only data, safe
## on builder threads. With no further lines every function is the coast's: identity.

## Every axis beyond the coast: {lo, hi, datum, group, id}. `group`: slot x 1000 (the
## Kottayam line keeps 1000, as before the several-lines map), a key no coast kilometre
## number reaches.
static func axes(lines: Array) -> Array:
	var out:=[]
	for line: Dictionary in lines:
		var base:=float(line.base)
		var slot:=int(line.get("slot",roundi(base/400000.0)))
		var datum:=base-float(line.get("km_offset",0.0))
		out.append({lo=base-20000.0,hi=base+float(line.get("length",360000.0))+20000.0,datum=datum,group=slot*1000,id=str(line.get("id",""))})
		for split in line.get("splits",[]):
			var leg_base:=float(split.base)
			# The host's kilometre at the divergence (metres) is diverge - datum.
			out.append({lo=leg_base-20000.0,hi=leg_base+float(split.length)+20000.0,
				datum=leg_base-(float(split.diverge)-datum),group=int(split.slot)*1000,id="%s:%d" % [str(line.get("id","")),int(split.slot)]})
	return out

## The axis a chainage is on, or {} on the coast.
static func axis(axes_list: Array, chain: float) -> Dictionary:
	var best:={}
	for a: Dictionary in axes_list:
		if chain>=float(a.lo) and chain<float(a.hi) and (best.is_empty() or float(a.lo)>float(best.lo)):best=a
	return best

## Kilometre-post datum (the chainage of the line's kilometre 0) and group of a chainage.
static func datum(axes_list: Array, chain: float) -> float:
	var a:=axis(axes_list,chain)
	return 0.0 if a.is_empty() else float(a.datum)

static func group(axes_list: Array, chain: float) -> int:
	var a:=axis(axes_list,chain)
	return 0 if a.is_empty() else int(a.group)

## Metres along the line from its own datum; north of Ernakulam the coast counts outwards.
static func route_metres(axes_list: Array, chain: float) -> float:
	return absf(chain-datum(axes_list,chain))

## The line's id ("" for the coast; "palakkad:7" for a ghat leg).
static func line_id(axes_list: Array, chain: float) -> String:
	var a:=axis(axes_list,chain)
	return "" if a.is_empty() else str(a.id)
