extends SceneTree
## Prints the road-traffic lanes (game/road_traffic_lanes.gd) built round one place, and
## why mapped roads there got none. Headless, about 30 s:
##   <godot> --headless --path . --script res://tools/probe_traffic_lanes.gd -- --at=lc#137 [--radius=120]
## --at: lc#<n> (data/terrain/level_crossings.json) or xz:<x>,<z>.
const Lanes := preload("res://game/road_traffic_lanes.gd")
const Gates := preload("res://game/level_crossing_view.gd")

func _initialize() -> void:
	var args:={}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
	var at:=Vector2.ZERO
	var text: String=str(args.get("at","lc#137"))
	if text.begins_with("lc#"):
		var all:=Gates.jobs().filter(func(j):return j.item=="level_crossing")
		var job: Dictionary=all[text.trim_prefix("lc#").to_int()]
		at=Vector2(job.point.x,job.point.z)
		print("PROBE %s %s way %s width %.1f gates %s" % [text,job.id,job.get("way",""),job.width,job.get("gates",[])])
	else:
		var xz:=text.trim_prefix("xz:").split(",")
		at=Vector2(xz[0].to_float(),xz[1].to_float())
	var radius: float=float(args.get("radius","120"))
	var began:=Time.get_ticks_msec()
	var world:=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var geo=preload("res://game/geographic_data.gd").new(world.scenery.route)
	geo.install_railway(world)
	geo.station_sites=preload("res://game/coastal_station_sites.gd").build(world,geo)
	geo.road_reservations=preload("res://game/geographic_road_reservations.gd").new(world,geo.station_sites)
	geo.road_profiles=preload("res://game/geographic_road_profiles.gd").new()
	print("PROBE route data in %d ms" % (Time.get_ticks_msec()-began))
	var key:=Vector2i(floori(at.x/512.0),floori(at.y/512.0))
	var t0:=Time.get_ticks_msec()
	var result:=Lanes.build(geo,key,true)
	print("PROBE tile %s: %d pieces in %d ms" % [key,result.pieces.size(),Time.get_ticks_msec()-t0])
	var origin:=Vector2(key.x*512.0,key.y*512.0)
	for piece: Dictionary in result.pieces:
		for lane: Dictionary in piece.lanes:
			var pts: PackedVector3Array=lane.pts
			var near:=INF
			for p in pts:near=minf(near,(Vector2(p.x,p.z)+origin).distance_to(at))
			if near>radius:continue
			var a:=Vector2(pts[0].x,pts[0].z)+origin;var b:=Vector2(pts[-1].x,pts[-1].z)+origin
			print("  %s cls %d w %.1f  %s -> %s  (%d pts, nearest %.0f m)  from %s%s to %s%s  y %.2f..%.2f  stops %s" % [piece.way,piece.cls,piece.width,
				(a-at).round(),(b-at).round(),pts.size(),near,lane.from,"J" if lane.from_junction else "",lane.to,"J" if lane.to_junction else "",pts[0].y,pts[-1].y,lane.stops])
	for cut: Dictionary in result.cuts:
		if (cut.at as Vector2).distance_to(at)<=radius:print("  cut %s at %s: %s" % [cut.way,((cut.at as Vector2)-at).round(),cut.why])
	# Mapped roads near the place, for comparison.
	var tile: Dictionary=geo.tile(key)
	for f: Dictionary in tile.get("features",[]):
		if f.kind!="road":continue
		var lines: Array=f.geometry.coordinates if f.geometry.type=="MultiLineString" else [f.geometry.coordinates]
		var near:=INF
		for line in lines:
			for p in line:near=minf(near,(Vector2(p[0],p[1])+origin).distance_to(at))
		if near<=radius:print("  mapped %s %s nearest %.0f m" % [f.id,f.tags.get("highway",""),near])
	quit()
