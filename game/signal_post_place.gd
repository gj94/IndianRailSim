extends RefCounted
## Where each signal's head stands and what carries it, by Indian Railways practice
## (docs/signal-siting.md). A signal stands on the LEFT of the line it applies to, or above
## it (IRSEM 2021 para 7.1.5(b)); one on the right carries an arrow pointing to its line
## (7.1.5(c)); bracketed posts and gantries carry heads where posts do not fit (IRISET S1
## 7.15, Railway Board letter of 12.12.2023). Each signal gets one placement, in this order:
##   "left"     a post SIDE metres to the left of its road, clear of every track by CLEAR;
##   "tall"     a post TALL_SIDE to the left in a narrower six-foot, the head LIFT higher;
##   "gantry"   same-direction signals side by side across parallel roads, one of them with
##              no room for a left post: one gantry spans the roads and every head of the
##              group hangs from it to the left of its own road, in the six-foot;
##   "right"    a signal standing alone with no room on its left: a post (plain or tall) on
##              its right, with the arrow marker pointing to its road (IRSEM drawing 19-D10);
##   "bracket"  a signal alone with room for neither: its head hangs to the left of its road
##              from an arm off a post at the nearest clear place;
##   "cramped"  none of these fits: the place with the most room, head lifted (the surveys
##              count these; none on today's map).
## A signal's place on the railway (edge, s) is sealed simulation data; only where its post
## and head are drawn is decided here. Deterministic: the result does not depend on the
## order of the signals' dictionary. Runs once on a pool thread (geographic_world.gd).
##
## Heights are over the graph's track reference; the rail top is 0.5 m above it. The head
## (game/signal_asset.gd) is a 1.01 m wide backplate whose foot is 4.535 m up (4.04 m over
## rail) on a post. The gauge (docs/lineside-clearance.md): 2.36 m from any track centre up
## to 4.42 m over rail, 1.7 m from there to 4.8 m; the schedule of dimensions asks 1.6 m from
## 4.61 m to 6.25 m.
const SIDE := 2.9          # a left (or right) post's centre from its road: 2.36 + half the backplate
const CLEAR := 2.9         # ... and from every other track
const TALL_SIDE := 2.65    # a tall post: only the post and its ladder (0.25 m) are under 4.42 m
const LIFT := .5           # a tall post's head: its foot 4.535 m over rail (IRSEM drawing 22-D4: 4550 mm)
const HANG := 1.0          # a hung head (gantry, bracket): its foot 5.04 m over rail (IRSEM sketch: 4.8 m),
                           # its number plate and arrow under it kept above 4.42 m
const HUNG_SIDE := 2.9     # a hung head stands at most this far left of its road...
const HUNG_CLEAR := 2.1    # ... and at least this far from every track centre (1.6 m + half the plate)
const HUNG_NEARER := .5    # ... and this much nearer its own road than any other where there is room
const UPRIGHT_CLEAR := 2.9 # a gantry upright or bracket post from every track centre
const UPRIGHT_GAP := 1.25  # an upright beyond the outermost head
const REACH := 12.0        # how far out a place is looked for
const SPAN_MAX := 40.0     # the longest gantry (RDSO's standard gantry spans four tracks)
const APART := 1.2         # no two heads, posts or uprights nearer than this in plan
const GROUP_ALONG := 12.0  # signals of one gantry stand within this along their roads...
const GROUP_ACROSS := 12.5 # ... and this across them of a signal that needs it
const TOLERANCE := .02
const STEP := .05
const CELL := 8.0
const SPACING := 2.0
## The beam of a gantry or bracket, over the graph's track reference: its underside 7.6 m
## over rail, 0.7 m over the catenary at a support (6.6 m; game/geographic_ohe_layout.gd
## CONTACT + SYSTEM) and 0.4 m over it at an overlap. Behind the heads (away from the
## approaching train), from BEAM_FRONT to BEAM_BACK along the road.
const BEAM_SOFFIT := 8.1
const BEAM_DEPTH := .9
const BEAM_FRONT := .3
const BEAM_BACK := 1.0

## Every track's centre line sampled each SPACING metres, in CELL squares, for
## `nearest`. Built once for a railway (about 300,000 samples for Kerala).
static func index(graph) -> Dictionary:
	var xs := PackedFloat32Array(); var zs := PackedFloat32Array(); var owner := PackedInt32Array()
	var names := []
	var cells := {}
	var ids: Array = graph.edges.keys()
	ids.sort()
	for id: String in ids:
		var edge: Dictionary = graph.edges[id]
		var number := names.size(); names.append(id)
		var length: float = edge.length
		var count := maxi(1, ceili(length / SPACING))
		for i in count + 1:
			var p: Vector3 = graph.position(id, length * i / count)
			var cell := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
			if not cells.has(cell): cells[cell] = PackedInt32Array()
			cells[cell].append(xs.size())
			xs.append(p.x); zs.append(p.z); owner.append(number)
	var number_of := {}
	for i in names.size(): number_of[names[i]] = i
	return {xs = xs, zs = zs, owner = owner, cells = cells, number_of = number_of, names = names}

## The point `lateral` metres to the left of the signal's track at its place (negative: right).
static func at(graph, sig: Dictionary, lateral: float) -> Vector3:
	var forward: Vector3 = graph.tangent(sig.edge, sig.s, sig.dir)
	return graph.position(sig.edge, sig.s) + Vector3.UP.cross(forward).normalized() * lateral

## The place by the plain rule (a left post).
static func plain(graph, sig: Dictionary) -> Vector3:
	return at(graph, sig, SIDE)

## The signal's track point, its forward (the way trains it reads to run) and its left.
static func frame(graph, sig: Dictionary) -> Dictionary:
	var f: Vector3 = graph.tangent(sig.edge, sig.s, sig.dir)
	f.y = 0.0; f = f.normalized()
	return {p = graph.position(sig.edge, sig.s), f = f, l = Vector3.UP.cross(f).normalized()}

static func _point(fr: Dictionary, lateral: float, along: float = 0.0) -> Vector3:
	return fr.p + fr.l * lateral + fr.f * along

## Metres from `point` to the nearest track centre line other than track number `own`
## (-1: every track; INF when none is within about a cell). Measured to the line between
## neighbouring samples, not to the samples (2 m apart, they read up to 0.17 m long at 2.9 m).
static func nearest(idx: Dictionary, point: Vector3, own: int = -1) -> float:
	var xs: PackedFloat32Array = idx.xs; var zs: PackedFloat32Array = idx.zs; var owner: PackedInt32Array = idx.owner
	var cell := Vector2i(floori(point.x / CELL), floori(point.z / CELL))
	var p := Vector2(point.x, point.z)
	var best := INF
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var found = idx.cells.get(cell + Vector2i(dx, dz))
			if found == null: continue
			for i: int in found:
				if owner[i] == own: continue
				var d := p.distance_squared_to(Vector2(xs[i], zs[i]))
				for j in [i - 1, i + 1]:
					if j < 0 or j >= owner.size() or owner[j] != owner[i]: continue
					d = minf(d, p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, Vector2(xs[i], zs[i]), Vector2(xs[j], zs[j]))))
				if d < best: best = d
	return sqrt(best)

## Metres from `point` to the nearest centre line of a track other than the signal's own.
static func nearest_other(_graph, idx: Dictionary, sig: Dictionary, point: Vector3) -> float:
	return nearest(idx, point, idx.number_of.get(sig.edge, -1))

## The least room at a place across the frame, over the length a post (with its head in
## front and its ladder behind) or an upright takes along the road: where roads converge
## the room 0.6 m along is not the room at the post (TCR_OLR_U0-H's ladder, 7 Dec 2026).
const POST_ALONG := [-.25, 0.0, .3, .6]
const UPRIGHT_ALONG := [.3, .65, 1.0]
static func _room(idx: Dictionary, fr: Dictionary, lateral: float, own: int, alongs: Array = POST_ALONG, along: float = 0.0) -> float:
	var least := INF
	for a: float in alongs: least = minf(least, nearest(idx, _point(fr, lateral, along + a), own))
	return least

## A post on one side (`side` 1 left, -1 right): {lateral, lift} or {} where none fits.
static func _post(idx: Dictionary, fr: Dictionary, own: int, side: float) -> Dictionary:
	if _room(idx, fr, side * SIDE, own) >= CLEAR - TOLERANCE: return {lateral = side * SIDE, lift = 0.0}
	if _room(idx, fr, side * TALL_SIDE, own) >= TALL_SIDE - TOLERANCE: return {lateral = side * TALL_SIDE, lift = LIFT}
	return {}

## The places a hung head may take on one side of its road (`side` 1 left, -1 right), signed
## metres, best first. On the left as far out as HUNG_SIDE while HUNG_NEARER nearer its own
## road than any other (an open side: HUNG_SIDE), then nearer in, down to HUNG_CLEAR where it
## is still no nearer another road. On the right (with the arrow) as near its road as
## HUNG_CLEAR first: the six-foot's other half is its neighbour's own place on the left.
static func _hangs(idx: Dictionary, fr: Dictionary, own: int, side: float) -> Array:
	var good := []; var fair := []
	var count := roundi((HUNG_SIDE - HUNG_CLEAR) / STEP)
	for k in count + 1:
		var h := HUNG_SIDE - k * STEP
		var gap := _room(idx, fr, side * h, own)
		if gap >= h + HUNG_NEARER: good.append(side * h)
		elif gap >= maxf(h, HUNG_CLEAR) - TOLERANCE: fair.append(side * h)
	if side > 0.0:
		fair.reverse()
		return good + fair
	var all := good + fair
	all.sort_custom(func(a, b): return absf(a) < absf(b))
	return all

## Every signal's placement: {sid: {kind, head: Vector2(lateral, along), lift, post, arrow,
## [lead], [structure]}}. `head`: the head's centre, metres to the left of the signal's road
## (negative: right) and along it (positive: the way trains run), from the signal's place.
## `post`: the head stands on its own post (else it hangs from a beam). `arrow`: 1 when the
## head carries the arrow marker pointing left to its road (a right-hand signal). `lead`: the
## signal whose node builds the gantry the head hangs from. `structure` (on a gantry's lead
## and on a bracket): {kind, uprights: [x...], from, to}: the uprights and the beam's ends,
## metres to the left of this signal's head across its road (game/signal_mount.gd).
static func placements(graph, idx: Dictionary, signals: Dictionary) -> Dictionary:
	var ids: Array = signals.keys()
	ids.sort()
	var frames := {}; var own := {}; var left := {}; var right := {}
	for sid: String in ids:
		frames[sid] = frame(graph, signals[sid])
		own[sid] = idx.number_of.get(signals[sid].edge, -1)
		left[sid] = _post(idx, frames[sid], own[sid], 1.0)
		right[sid] = _post(idx, frames[sid], own[sid], -1.0)
	var near := _neighbours(ids, frames)
	var out := {}
	var taken := {}
	# Same-direction signals side by side where one has no room on its left: posts when each
	# has a left post, or one alone stands on its right with the arrow; else one gantry.
	for group: Array in _groups(ids, frames, left, near):
		var order := _across(group, frames)
		var posts := _group_posts(order, frames, left, right, taken)
		if posts.is_empty(): posts = _gantry(idx, order, frames, own, left, taken, ids)
		for sid: String in posts: out[sid] = posts[sid]
	# Everything else: a left post; else a post on the right with the arrow; else a bracket.
	var later := []
	for sid: String in ids:
		if out.has(sid): continue
		if left[sid].is_empty() or not _free(taken, _point(frames[sid], left[sid].lateral)): later.append(sid); continue
		out[sid] = _place_post(taken, frames[sid], left[sid], 0.0)
	for sid: String in later:
		var fr: Dictionary = frames[sid]
		if not right[sid].is_empty() and _free(taken, _point(fr, right[sid].lateral)):
			out[sid] = _place_post(taken, fr, right[sid], 1.0)
			continue
		var bracket := _bracket(idx, fr, own[sid], taken, sid)
		out[sid] = bracket if not bracket.is_empty() else _cramped(idx, fr, own[sid], taken)
	return out

static func _place_post(taken: Dictionary, fr: Dictionary, post: Dictionary, arrow: float) -> Dictionary:
	_take(taken, _point(fr, post.lateral))
	var kind := "right" if arrow != 0.0 else ("left" if post.lift == 0.0 else "tall")
	return {kind = kind, head = Vector2(post.lateral, 0), lift = post.lift, post = true, arrow = arrow}

## A group's signals from the left-most road to the right-most (as its first signal's
## driver sees them).
static func _across(group: Array, frames: Dictionary) -> Array:
	var fl: Dictionary = frames[group[0]]
	var order := group.duplicate()
	order.sort_custom(func(a, b):
		var la: float = (frames[a].p - fl.p).dot(fl.l); var lb: float = (frames[b].p - fl.p).dot(fl.l)
		return la > lb if not is_equal_approx(la, lb) else a < b)
	return order

## A group on posts, left to right: each takes its left post, else its right one (with the
## arrow) where that is free. {} when a signal has neither, or more than one stands on the
## right: a gantry reads more plainly than several arrows among one station's starters.
static func _group_posts(order: Array, frames: Dictionary, left: Dictionary, right: Dictionary, taken: Dictionary) -> Dictionary:
	var local := {}
	var chosen := {}
	var arrows := 0
	for sid: String in order:
		var fr: Dictionary = frames[sid]
		var pick := {}
		var arrow := 0.0
		if not left[sid].is_empty() and _free(taken, _point(fr, left[sid].lateral)) and _free(local, _point(fr, left[sid].lateral)): pick = left[sid]
		elif not right[sid].is_empty() and _free(taken, _point(fr, right[sid].lateral)) and _free(local, _point(fr, right[sid].lateral)):
			pick = right[sid]; arrow = 1.0; arrows += 1
		if pick.is_empty() or arrows > 1: return {}
		_take(local, _point(fr, pick.lateral))
		chosen[sid] = [pick, arrow]
	var out := {}
	for sid: String in order: out[sid] = _place_post(taken, frames[sid], chosen[sid][0], chosen[sid][1])
	return out

## Same-direction signals near each other: {sid: [sid...]} within GROUP_ALONG along and
## GROUP_ACROSS across (in the first's frame).
static func _neighbours(ids: Array, frames: Dictionary) -> Dictionary:
	var cells := {}
	for sid: String in ids:
		var p: Vector3 = frames[sid].p
		var c := Vector2i(floori(p.x / 16.0), floori(p.z / 16.0))
		if not cells.has(c): cells[c] = []
		cells[c].append(sid)
	var out := {}
	for sid: String in ids:
		var fr: Dictionary = frames[sid]
		var c := Vector2i(floori(fr.p.x / 16.0), floori(fr.p.z / 16.0))
		var list := []
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for other: String in cells.get(c + Vector2i(dx, dz), []):
					if other == sid: continue
					var o: Dictionary = frames[other]
					if (o.f as Vector3).dot(fr.f) < .9: continue
					var d: Vector3 = o.p - fr.p
					if absf(d.dot(fr.f)) <= GROUP_ALONG and absf(d.dot(fr.l)) <= GROUP_ACROSS: list.append(other)
		list.sort()
		out[sid] = list
	return out

## Groups (lists of ids, sorted, in order of their first) for gantries: each signal with no
## room for a left post with its same-direction neighbours; groups sharing a signal merge.
static func _groups(ids: Array, frames: Dictionary, left: Dictionary, near: Dictionary) -> Array:
	var parent := {}
	for sid: String in ids: parent[sid] = sid
	var find := func(x: String) -> String:
		while parent[x] != x: x = parent[x]
		return x
	for sid: String in ids:
		if not left[sid].is_empty(): continue
		for other: String in near[sid]:
			var a: String = find.call(sid); var b: String = find.call(other)
			if a == b: continue
			if a < b: parent[b] = a
			else: parent[a] = b
	var groups := {}
	for sid: String in ids:
		var root: String = find.call(sid)
		if not groups.has(root): groups[root] = []
		groups[root].append(sid)
	var out := []
	var roots: Array = groups.keys()
	roots.sort()
	for root: String in roots:
		var group: Array = groups[root]
		if group.size() < 2: continue
		group.sort()
		out.append(group)
	return out

## One gantry for a group (`order`: left to right): {sid: placement}, or {} where it does not
## fit (a head with no room, no place for an upright, too long a span). Its heads hang on the
## line of one beam, square across the first signal's road (by id) at its place; that signal
## carries the structure. Left to right, each head takes its left place (in the six-foot or
## the open side), else, where that six-foot is too narrow or its neighbour's head is there,
## its right place with the arrow.
static func _gantry(idx: Dictionary, order: Array, frames: Dictionary, own: Dictionary, left: Dictionary, taken: Dictionary, ids: Array) -> Dictionary:
	var lead: String = order[0]
	for sid: String in order: lead = sid if sid < lead else lead
	var fl: Dictionary = frames[lead]
	var local := {}
	var heads := {}
	var lo := INF; var hi := -INF
	for sid: String in order:
		var fr: Dictionary = frames[sid]
		var found := {}
		for side: float in [1.0, -1.0]:
			for h: float in _hangs(idx, fr, own[sid], side):
				# Onto the beam's line: the head's along-offset on its own road.
				var at := _point(fr, h)
				var along: float = -(at - fl.p).dot(fl.f) / maxf(.5, (fr.f as Vector3).dot(fl.f))
				at = _point(fr, h, along)
				if not _free(taken, at) or not _free(local, at): continue
				if _room(idx, fr, h, own[sid], POST_ALONG, along) < maxf(HUNG_CLEAR, absf(h)) - TOLERANCE: continue
				found = {lateral = h, along = along, at = at}
				break
			if not found.is_empty(): break
		if found.is_empty(): return {}
		_take(local, found.at)
		heads[sid] = found
		var across: float = (found.at - fl.p).dot(fl.l)
		var road: float = (_point(fr, 0.0, found.along) - fl.p).dot(fl.l)
		lo = minf(lo, minf(across, road)); hi = maxf(hi, maxf(across, road))
	# Places other signals' posts would take, kept clear of the uprights.
	var others := {}
	for sid: String in ids:
		if heads.has(sid) or left[sid].is_empty(): continue
		var p := _point(frames[sid], left[sid].lateral)
		if p.distance_to(fl.p) < 60.0: _take(others, p)
	var up_left := _upright(idx, fl, hi, 1.0, taken, others)
	var up_right := _upright(idx, fl, lo, -1.0, taken, others)
	if is_nan(up_left) or is_nan(up_right) or up_left - up_right > SPAN_MAX: return {}
	var out := {}
	for sid: String in order:
		var head: Dictionary = heads[sid]
		_take(taken, head.at)
		out[sid] = {kind = "gantry", head = Vector2(head.lateral, head.along), lift = HANG, post = false,
			arrow = 1.0 if head.lateral < 0.0 else 0.0, lead = lead}
	_take(taken, _point(fl, up_left)); _take(taken, _point(fl, up_right))
	var x0: float = heads[lead].lateral
	out[lead].structure = {kind = "gantry", uprights = [up_left - x0, up_right - x0], from = up_right - x0, to = up_left - x0}
	return out

## The nearest place for an upright beyond `edge` (metres across the frame) on `side`, clear
## of every track and of other posts; NAN where none is within REACH.
static func _upright(idx: Dictionary, fr: Dictionary, edge: float, side: float, taken: Dictionary, others: Dictionary) -> float:
	var d := UPRIGHT_GAP
	while d <= REACH:
		var u := edge + side * d
		var p := _point(fr, u)
		if _room(idx, fr, u, -1, UPRIGHT_ALONG) >= UPRIGHT_CLEAR - TOLERANCE and _free(taken, p) and _free(others, p): return u
		d += .25
	return NAN

## A bracket: the head hangs to the left of its road (else to its right, with the arrow)
## from an arm off a post at the nearest place clear of every track and of other posts. An
## arm longer than CANTILEVER (over several roads) becomes a signal bridge for the one head,
## an upright each side, as the overhead line's own portals beyond 6.5 m
## (game/geographic_ohe_layout.gd MAX_CANTILEVER_REACH).
const CANTILEVER := 6.5
static func _bracket(idx: Dictionary, fr: Dictionary, own: int, taken: Dictionary, sid: String) -> Dictionary:
	for side: float in [1.0, -1.0]:
		for h: float in _hangs(idx, fr, own, side):
			var head := _point(fr, h)
			if not _free(taken, head): continue
			var best := NAN
			var d := UPRIGHT_GAP
			while d <= REACH and is_nan(best):
				for u: float in [h + side * d, h - side * d]:
					var p := _point(fr, u)
					if _room(idx, fr, u, -1, UPRIGHT_ALONG) >= UPRIGHT_CLEAR - TOLERANCE and _free(taken, p): best = u; break
				d += .25
			var arrow := 1.0 if side < 0.0 else 0.0
			if is_nan(best) or absf(best - h) > CANTILEVER:
				var up_left := _upright(idx, fr, maxf(h, 0.0), 1.0, taken, {})
				var up_right := _upright(idx, fr, minf(h, 0.0), -1.0, taken, {})
				if not is_nan(up_left) and not is_nan(up_right) and up_left - up_right <= SPAN_MAX:
					_take(taken, head); _take(taken, _point(fr, up_left)); _take(taken, _point(fr, up_right))
					return {kind = "gantry", head = Vector2(h, 0), lift = HANG, post = false, arrow = arrow, lead = sid,
						structure = {kind = "gantry", uprights = [up_left - h, up_right - h], from = up_right - h, to = up_left - h}}
			if is_nan(best): continue
			_take(taken, head); _take(taken, _point(fr, best))
			var x := best - h
			return {kind = "bracket", head = Vector2(h, 0), lift = HANG, post = false, arrow = arrow,
				structure = {kind = "bracket", uprights = [x], from = minf(x, -.6), to = maxf(x, .6)}}
	return {}

## Where nothing fits: the post with the most room within REACH, its head lifted.
static func _cramped(idx: Dictionary, fr: Dictionary, own: int, taken: Dictionary) -> Dictionary:
	var best := SIDE; var room := -1.0
	var d := TALL_SIDE
	while d <= REACH + .001:
		for side: float in [1.0, -1.0]:
			var p := _point(fr, side * d)
			if not _free(taken, p): continue
			var gap := _room(idx, fr, side * d, own)
			if gap > room: room = gap; best = side * d
		d += .25
	_take(taken, _point(fr, best))
	return {kind = "cramped", head = Vector2(best, 0), lift = LIFT, post = true, arrow = 1.0 if best < 0.0 else 0.0, room = room}

## Places taken (heads, posts, uprights), in 4 m squares.
const TAKEN_CELL := 4.0
static func _take(taken: Dictionary, point: Vector3) -> void:
	var cell := Vector2i(floori(point.x / TAKEN_CELL), floori(point.z / TAKEN_CELL))
	if not taken.has(cell): taken[cell] = []
	taken[cell].append(Vector2(point.x, point.z))

static func _free(taken: Dictionary, point: Vector3) -> bool:
	var p := Vector2(point.x, point.z)
	var cell := Vector2i(floori(p.x / TAKEN_CELL), floori(p.y / TAKEN_CELL))
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for q: Vector2 in taken.get(cell + Vector2i(dx, dz), []):
				if p.distance_to(q) < APART: return false
	return true

## The absolute place of a placement's head centre (on the ground under it).
static func head_at(graph, sig: Dictionary, place: Dictionary) -> Vector3:
	var fr := frame(graph, sig)
	return _point(fr, place.head.x, place.head.y)

## The placement a signal takes where none was worked out (a railway without the streamer's
## pool thread): the plain left post.
static func fallback() -> Dictionary:
	return {kind = "left", head = Vector2(SIDE, 0), lift = 0.0, post = true, arrow = 0.0}
