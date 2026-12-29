extends RefCounted
## The steel under the platform sheds (docs/station-life.md, "Sheds from below"). The roof, its height, eaves and
## column places are station_platform_civil.gd's; this is what holds it up, in three kinds that photographs of
## southern stations show:
##   strut   twin columns with long slender struts out to the eaves, the sheet on purlins (Ernakulam, Shoranur)
##   lattice a lattice girder from column to column, light trusses across, trussed purlins (Dindigul, Tirunelveli)
##   haunch  a big open wedge either side of the column's head (Karunagappalli, Kayamkulam, Haripad)
## Columns: two channels with plates between (batten) or lacing (lace), or a plain box; the foot in the station's
## colour. Where no photograph says which, it follows from the station's code.
const TIE := 6.30          # station_platform_civil.gd
const FLOOR := 1.26
const Dressing := preload("res://game/station_dressing.gd")
const WHITE := Color(.80, .82, .80)
const BLUE := Color(.07, .15, .45)
## Seen in photographs (docs/station-life-plan.md): [frame, column, foot colour or null].
const SEEN := {
	"ERS": ["strut", "batten", BLUE], "SRR": ["strut", "lace", BLUE], "PVU": ["strut", "lace", Color(.30, .17, .09)],
	"DG": ["lattice", "batten", Color(.08, .42, .50)], "TEN": ["lattice", "batten", null], "ALLP": ["lattice", "batten", Color(.05, .05, .06)],
	"CLT": ["lattice", "box", Color(.20, .45, .70)], "KPY": ["haunch", "batten", null], "KYJ": ["haunch", "box", null],
	"HAD": ["haunch", "box", null], "CGY": ["haunch", "box", BLUE]}
static var _off := OS.get_environment("TRAIN_GAME_OLD_SHEDS") == "1"

static func on() -> bool: return Dressing.on() and not _off

## [frame, column, foot colour, "bands" for the black and white foot, or null].
static func kind(station: Dictionary, tier: String) -> Array:
	var code := String(station.get("code", ""))
	if SEEN.has(code): return SEEN[code]
	var frames := {"major": ["strut", "lattice", "lattice"], "town": ["strut", "lattice", "haunch"], "small": ["strut", "haunch", "haunch"]}
	var frame: String = frames.get(tier, ["haunch", "haunch", "strut"])[Dressing._pick(station, "shed frame", 3)]
	var column: String = (["batten", "lace", "batten"] if frame != "haunch" else ["box", "batten", "box"])[Dressing._pick(station, "shed column", 3)]
	var foot = [BLUE, "bands", BLUE, Color(.36, .10, .07), "bands", null, Color(.05, .05, .06), Color(.28, .30, .31)][Dressing._pick(station, "shed foot", 8)]
	return [frame, column, foot]

static func column(batch, centre: Vector3, top: float, basis: Basis, how: Array) -> void:
	var up := Vector3.UP
	batch.box("concrete", centre + up * (FLOOR + .14), Vector3(.40, .28, .40), Color.WHITE, basis)
	var white: Color = Dressing.lin(WHITE)
	var foot = how[2]
	var line := FLOOR + (1.15 if foot is Color else .34)
	var paint: Color = Dressing.lin(foot) if foot is Color else white
	if how[1] == "box":
		batch.box("furniture", centre + up * ((line + top) * .5), Vector3(.20, top - line, .20), white, basis)
		if foot is Color: batch.box("furniture", centre + up * ((FLOOR + .28 + line) * .5), Vector3(.204, line - FLOOR - .28, .204), paint, basis)
	else:
		# Two channels, seen edge on along the platform, with plates or lacing on both faces.
		for x: float in [-.085, .085]:
			batch.box("furniture", centre + basis.x * x + up * ((line + top) * .5), Vector3(.05, top - line, .16), white, basis)
			if line > FLOOR + .5: batch.box("furniture", centre + basis.x * x + up * ((FLOOR + .28 + line) * .5), Vector3(.052, line - FLOOR - .28, .162), paint, basis)
		var y := FLOOR + .42; var flip := 1.0
		var pitch := .62 if how[1] == "batten" else .30
		while y < top - .2:
			var tone := paint if y < line else white
			for z: float in [-.078, .078]:
				var at := centre + basis.z * z
				if how[1] == "batten": batch.box(Dressing.UNSHADOWED, at + up * y, Vector3(.20, .16, .012), tone, basis)
				else: batch.beam(Dressing.UNSHADOWED, at - basis.x * .08 * flip + up * (y - .15), at + basis.x * .08 * flip + up * (y + .15), .035, tone, .02)
			flip = -flip; y += pitch
	if foot is String:
		batch.box("furniture", centre + up * (FLOOR + .31), Vector3(.215, .06, .215), Dressing.lin(Color(.30, .15, .08)), basis)
		for i in 3: batch.box("furniture", centre + up * (FLOOR + .34 + .25 * i + .125), Vector3(.224, .25, .212), Dressing.lin(Color(.06, .06, .06) if i % 2 == 0 else Color(.90, .90, .88)), basis)

## What stands at a column across the platform, in place of the plain truss. `r` points away from the first face's track;
## the roof reaches `half` metres this side of the column and `beyond` the other (station_platform_civil.gd roof_share()).
static func across(batch, centre: Vector3, r: Vector3, f: Vector3, half: float, beyond: float, profile: Array, truss: Color, how: Array) -> void:
	var up := Vector3.UP
	var roof := func(x: float, under: float) -> Vector3: return centre + r * x + up * (TIE + _rise_at(profile, x) - under)
	# The rafter under the sheet, always.
	for j in profile.size() - 1:
		batch.beam("furniture", roof.call(profile[j].x, .08), roof.call(profile[j + 1].x, .08), .08, truss, .13)
	match how[0]:
		"strut":
			for sign: float in [-1.0, 1.0]:
				var far := (beyond if sign > 0.0 else half) * .84
				batch.beam("furniture", centre + r * sign * .09 + up * (TIE - 1.85), roof.call(sign * far, .12), .075, truss, .075)
				batch.beam(Dressing.UNSHADOWED, centre + r * sign * (.09 + far) * .5 + up * lerpf(TIE - 1.85, TIE, .5), roof.call(sign * far * .5, .1), .05, truss)
			batch.box("furniture", centre + up * (TIE - 1.85), Vector3(.30, .26, .20), truss, Basis.looking_at(f))
			batch.beam("furniture", centre - r * (half - .25) + up * (TIE - .06), centre + r * (beyond - .25) + up * (TIE - .06), .05, truss, .06)
		"lattice":
			batch.beam("furniture", centre - r * (half - .2) + up * (TIE - .06), centre + r * (beyond - .2) + up * (TIE - .06), .08, truss, .10)
			_web(batch, centre, r, half, beyond, roof, truss)
			for sign: float in [-1.0, 1.0]: _gusset(batch, centre + r * sign * .1 + up * (TIE - .10), r * sign, f, .55, .50, truss)
		_:
			# The wedge: a deep foot at the column, a point at two thirds of the way to the eave, open between plates.
			for sign: float in [-1.0, 1.0]:
				var far := (beyond if sign > 0.0 else half) * .74
				var low := centre + r * sign * .1 + up * (TIE - .85)
				var tip: Vector3 = roof.call(sign * far, .14)
				batch.beam("furniture", low, tip, .10, truss, .12)
				for z: float in [-.055, .055]:
					var was := 0.0
					for t: float in [.16, .40, .64, .86]:
						# Upright plates; the openings between them grow narrower towards the point.
						var a := low.lerp(tip, t); var b: Vector3 = roof.call(sign * lerpf(.1, far, t), .10)
						batch.beam(Dressing.UNSHADOWED, a + f * z, b + f * z, .11 if was == 0.0 else .07, truss, .012)
						was = t
				_gusset(batch, centre + r * sign * .1 + up * (TIE - .06), r * sign, f, .42, .80, truss)
			batch.beam("furniture", centre - r * (half - .25) + up * (TIE - .06), centre + r * (beyond - .25) + up * (TIE - .06), .05, truss, .06)

## A triangular plate at the column's head: `out` along the roof, `down` along the column.
static func _gusset(batch, corner: Vector3, along: Vector3, f: Vector3, out: float, down: float, colour: Color) -> void:
	for z: float in [-.012, .012]:
		batch.triangle(Dressing.UNSHADOWED, corner + f * z, corner + along * out + f * z, corner - Vector3.UP * down + f * z, f * signf(z), colour)

static func _web(batch, centre: Vector3, r: Vector3, half: float, beyond: float, roof: Callable, colour: Color) -> void:
	var n := maxi(4, roundi((half + beyond) / 1.1)); var foot := false
	for i in range(1, n):
		var x0 := lerpf(-half + .25, beyond - .25, float(i - 1) / (n - 1)); var x1 := lerpf(-half + .25, beyond - .25, float(i) / (n - 1))
		var low := func(x: float) -> Vector3: return centre + r * x + Vector3.UP * (TIE - .06)
		if foot: batch.beam(Dressing.UNSHADOWED, low.call(x0), roof.call(x1, .12), .035, colour)
		else: batch.beam(Dressing.UNSHADOWED, roof.call(x0, .12), low.call(x1), .035, colour)
		foot = not foot

## Along the shed between two samples of its line: purlins under the sheet, the girder over the column line, conduits.
static func along(batch, A: Dictionary, B: Dictionary, half: float, rise: float, profile: Array, truss: Color, how: Array) -> void:
	var up := Vector3.UP; var small: String = Dressing.UNSHADOWED
	var n := maxi(1, roundi((half - .3) / 1.05))
	for sign: float in [-1.0, 1.0]:
		for i in range(1, n):
			var x := sign * (half - .3) * i / n
			var h: float = _rise_at(profile, x)
			batch.beam(small, A.p + A.r * (x * A.share if x > 0.0 else x) + up * (TIE + h - .05), B.p + B.r * (x * B.share if x > 0.0 else x) + up * (TIE + h - .05), .05, truss, .09)
	if how[0] == "lattice":
		# Between the runner at the tie and the beam under the ridge.
		for i in 6:
			var a0: Vector3 = A.p.lerp(B.p, i / 6.0); var a1: Vector3 = A.p.lerp(B.p, (i + 1) / 6.0)
			var low := up * (TIE - .02); var high := up * (TIE + rise - .12)
			batch.beam(small, a0 + (low if i % 2 == 0 else high), a1 + (high if i % 2 == 0 else low), .04, truss)
	# Two conduits beside the column line, a cable slung between.
	var grey: Color = Dressing.lin(Color(.55, .57, .56)); var dark: Color = Dressing.lin(Color(.05, .05, .055))
	for row: Array in [[.17, -.17, grey, .028], [.22, -.17, grey, .02], [-.19, -.20, dark, .022]]:
		batch.beam(small, A.p + A.r * row[0] + up * (TIE + row[1]), B.p + B.r * row[0] + up * (TIE + row[1]), row[3], row[2])

## The roof's height over TIE at x metres from the column line (station_platform_civil.gd's own rule).
static func _rise_at(profile: Array, x: float) -> float:
	for j in profile.size() - 1:
		if x >= profile[j].x - .001 and x <= profile[j + 1].x + .001: return lerpf(profile[j].y, profile[j + 1].y, (x - profile[j].x) / maxf(profile[j + 1].x - profile[j].x, .001))
	return 0.0
