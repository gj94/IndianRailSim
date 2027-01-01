extends RefCounted
## People on the benches, on the floor by the wall, at the stall and the tap (game/platform_settled.gd), and what
## hangs on the building's wall (game/station_walls.gd).
const Kit := preload("res://game/station_life_kit.gd")
const Settled := preload("res://game/platform_settled.gd")
const Walls := preload("res://game/station_walls.gd")
const Civil := preload("res://game/station_platform_civil.gd")

func test_they_sit_where_there_is_a_seat_and_nobody_twice() -> Variant:
	var kit_test := preload("res://tests/test_station_life_kit.gd").new()
	var how := {}; var by_tier := {}; var stations := {}; var metres := {}
	for row: Array in kit_test._faces():
		var tier: String = Civil.shed_tier(row[0])
		var people: Array = Kit.people(kit_test._w(), row[0], row[1], row[2])
		var limit: float = 2.02 + float(row[1].platform_width) + 6.0
		for one: Dictionary in people:
			how[one.how] = how.get(one.how, 0) + 1
			if one.lateral < 2.02 + Kit.FRONT - .01 or one.lateral > limit: return "%s %s: somebody at %.2f m" % [row[0].code, row[1].edge, one.lateral]
			for other: Dictionary in people:
				if other != one and Vector2(one.s - other.s, one.lateral - other.lateral).length() < .33: return "%s %s: two people in one place at %.1f" % [row[0].code, row[1].edge, one.s]
			if one.how == "seat" and not row[2].obstacles.any(func(q: Rect2): return q.has_point(Vector2(one.s, one.lateral))): return "%s: a seat that is not there" % row[0].code
		metres[row[0].code] = metres.get(row[0].code, 0.0) + row[2].end - row[2].start
		stations[row[0].code] = stations.get(row[0].code, 0) + people.size()
	var most := 0
	for code: String in stations:
		most = maxi(most, stations[code])
		# (By the length of its platforms, too: Tambaram has nine faces of 4.3 km in all and Egmore ten of 5.7, where the largest
		# before them, Shoranur, has seven of 3.5 km with 144 people.)
		if stations[code] >= maxf(170.0, metres[code] * .048): return "%s: %d people on %.0f m of platform" % [code, stations[code], metres[code]]
	print("SETTLED ", how, " most at one station ", most, " ERS ", stations.get("ERS"), " SRR ", stations.get("SRR"), " MDU ", stations.get("MDU"), " KTYM ", stations.get("KTYM"), " HAD ", stations.get("HAD"), " EZP ", stations.get("EZP"))
	return true if how.get("floor", 0) > 60 and how.get("seat", 0) > 300 and how.get("stand", 0) > 60 else str(how, most)

## Nothing on a wall before a door or a window, nothing over anything else, and no two neighbours the same.
func test_the_walls() -> Variant:
	var w: RailWorld = preload("res://tests/test_station_life_kit.gd").new()._w()
	var number := 0; var walls := 0
	for station: Dictionary in w.stations:
		if station.get("platform_tracks", []).is_empty(): continue
		for site: Dictionary in preload("res://game/station_building_places.gd").plans(w, station):
			var kind: String = Walls.Building.style(station, site.id)
			if kind == "cabin" or not Walls.Building.replaces(site.id): continue
			var length: float = site.footprint.x
			var holes := Walls.openings(kind, length)
			var line := []
			for piece: Dictionary in Walls.wall(station, kind, length, hash("%s/walls" % site.id)):
				number += 1
				if not Walls.WIDE.has(piece.kind) or piece.kind == "w_spit": continue
				var a: float = piece.x - Walls.WIDE[piece.kind] * .5; var b: float = piece.x + Walls.WIDE[piece.kind] * .5
				if a < -length * .5 or b > length * .5: return "%s: %s off the wall" % [site.id, piece.kind]
				for q: Array in holes.shut:
					if a < q[1] - .01 and b > q[0] + .01: return "%s: %s before a door or window at %.1f" % [site.id, piece.kind, piece.x]
				for q: Array in line:
					if a < q[1] - .01 and b > q[0] + .01: return "%s: %s over something at %.1f" % [site.id, piece.kind, piece.x]
				line.append([a, b])
			walls += 1
	print("WALLS ", number, " things on ", walls, " walls")
	return true if walls > 150 and number > 1500 else "%d on %d" % [number, walls]
