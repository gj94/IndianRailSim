extends RefCounted
## The floor carried on to the station building's wall (game/station_apron.gd): never over a track, only behind
## the platform's own edge, and there where the slot was.
const Apron := preload("res://game/station_apron.gd")
const Kit := preload("res://tests/test_station_life_kit.gd")

func test_the_floor_reaches_the_wall_and_no_track() -> Variant:
	var w: RailWorld = Kit.new()._w()
	var stations := 0
	for station: Dictionary in w.stations:
		var pieces: Array = Apron.pieces(w, station)
		if not pieces.is_empty(): stations += 1
		for piece: Dictionary in pieces:
			for end: Array in [[piece.from, piece.far0], [piece.to, piece.far1]]:
				if float(end[1]) < float(piece.near) - .01 or float(end[1]) > float(piece.near) + Apron.MOST + .1: return "%s: the floor ends %.2f m out, the platform at %.2f" % [station.code, end[1], piece.near]
				var away: Vector3 = w.graph.tangent(piece.edge, end[0], 1).cross(Vector3.UP) * float(piece.side)
				var p: Vector3 = w.graph.position(piece.edge, end[0]) + away * float(end[1])
				for road: String in station.platform_tracks:
					var s: float = preload("res://game/station_platform_bands.gd").closest_s(w.graph, road, p)
					var q: Vector3 = w.graph.position(road, s)
					if Vector2(q.x - p.x, q.z - p.z).length() < 2.0: return "%s: the floor lies on %s" % [station.code, road]
	if stations < 120: return "only %d stations have a floor to the wall" % stations
	return true
