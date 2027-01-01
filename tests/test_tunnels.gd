extends RefCounted
## Render-only tunnels (game/geographic_tunnels.gd, data/terrain/tunnels.json).
const Tunnels := preload("res://game/geographic_tunnels.gd")
const Earthworks := preload("res://game/geographic_earthworks.gd")

func test_thannivila_is_recorded_between_nemom_and_balaramapuram():
	var t := Tunnels.at(218000.0)
	if t.is_empty(): return "Thannivila Tunnel missing"
	# Nemom km 213.9, Balaramapuram km 219.4; the real bore is 200 m.
	if not (t.start > 213900.0 and t.end < 219400.0 and absf(t.end - t.start - 200.0) < 15.0): return "Bad tunnel extent"
	# OSM maps six railway tunnels between Thiruvananthapuram and Nagercoil.
	return true if Tunnels.all().size() == 6 else "Expected six OSM tunnels, got %d" % Tunnels.all().size()

func test_hill_covers_the_bore_but_portal_approaches_stay_cut():
	var rail := {height = 40.15, distance = 0.0, bridge = false, s = 218040.0}
	# Inside: ground stays well above the crown even where the DEM is low.
	var inside := Earthworks.grade(44.0, rail, 14)
	if inside < 40.0 + Tunnels.CROWN + 1.0: return "Bore not covered: " + str(inside)
	# The approach cutting in front of the portal stays at formation level.
	rail.s = 217930.0
	if absf(Earthworks.grade(60.0, rail, 14) - 40.0) > .01: return "Approach cutting filled in"
	# Away from tunnels nothing changes.
	rail.s = 100000.0
	return absf(Earthworks.grade(60.0, rail, 14) - 40.0) < .01

func test_no_overhead_masts_inside_the_bore():
	return not Tunnels.at(218040.0, 4.0).is_empty() and Tunnels.at(200000.0, 4.0).is_empty()
