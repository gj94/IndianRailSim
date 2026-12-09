extends "res://tools/weather_look.gd"
## When a storm of a weather-field preset comes to a place (for pictures of it approaching,
## docs/weather.md "The air over the land"). Headless: samples the field round the place every
## few minutes and prints, for each time, how far the nearest storm-dark rain is and its bearing.
##
##   <godot> --headless --path . --script res://tools/weather_air_find.gd -- --at=<place> [--preset=severe] [--seed=777] [--from=10:00] [--to=23:00] [--step=5] [--bow]
## --bow: instead, the rain opposite the sun (a rainbow's chance): the sun's height, the most rain
##        2-15 km away on the side away from the sun, and the cloud over the camera.
const Field := preload("res://game/weather_field.gd")

func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:args[a.get_slice("=",0).trim_prefix("--")]=a.substr(a.find("=")+1)
		elif a.begins_with("--"):args[a.trim_prefix("--")]=true
	world=preload("res://sim/layouts/kerala_coast.gd").build(true)
	var place:=_place(str(args.get("at","KYJ")))
	if place.is_empty():printerr("AIRFIND unknown place");quit(2);return
	var eye:=Vector2(place.point.x,place.point.z)
	var field=Field.make(str(args.get("preset","severe")),int(args.get("seed","777")))
	var t0:=_clock(str(args.get("from","10:00")));var t1:=_clock(str(args.get("to","23:00")))
	var step:=float(args.get("step","5"))*60.0
	print("AIRFIND %s eye (%.0f, %.0f)" % [place.tag,eye.x,eye.y])
	var t:=t0
	if args.has("bow"):
		while t<=t1:
			var sun: Vector3=preload("res://sim/daylight.gd").sample(t).sun
			var away:=-Vector2(sun.x,sun.z).normalized()
			var most:=0.0;var at_km:=0
			for km in range(2,16):
				var r:=float(field.sample(eye+away*km*1000.0,t).rain)
				if r>most:most=r;at_km=km
			var here2: Dictionary=field.sample(eye,t)
			print("AIRFIND %02d:%02d sun %.0f deg | rain opposite %.2f at %d km | here rain %.2f cloud %.2f cover %.2f" % [int(t/3600.0),int(fmod(t,3600.0)/60.0),rad_to_deg(asin(sun.y)),most,at_km,float(here2.rain),float(here2.cloud),float(here2.cover)])
			t+=step
		quit();return
	while t<=t1:
		var here: Dictionary=field.sample(eye,t)
		var best:=INF;var best_b:=0.0;var best_rain:=0.0
		for k in 36:
			var b:=TAU*k/36.0
			for km in range(0,31):
				var sm: Dictionary=field.sample(eye+Vector2(sin(b),cos(b))*km*1000.0,t)
				if float(sm.rain)>.45 and float(sm.get("gloom",0.0))>.25:
					if km<best:best=km;best_b=b;best_rain=float(sm.rain)
					break
		print("AIRFIND %02d:%02d here rain %.2f gloom %.2f cloud %.2f | storm %s km at %.0f deg" % [int(t/3600.0),int(fmod(t,3600.0)/60.0),float(here.rain),float(here.get("gloom",0.0)),float(here.cloud),str(best) if best<INF else "-",rad_to_deg(best_b)])
		t+=step
	quit()
