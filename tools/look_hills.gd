extends "res://tools/look.gd"
## tools/look.gd with the game's default "Distant hills" view: the 45 km far clip
## and the long humid haze of game/graphics_options.gd (Budget.haze(..., true)),
## so the distant hills, the Palakkad gap's dry plain and its wind turbines
## (game/wind_turbines.gd) show as they do in play. Same arguments as look.gd.
##
##   <godot> --path . --resolution 1600x900 --script res://tools/look_hills.gd -- --at=<place> [options]

func _frame(place: Dictionary, view: String) -> bool:
	var framed: bool = super(place, view)
	var haze: Dictionary = preload("res://game/railway_render_budget.gd").haze(Budget.VIEW_DISTANCE, true)
	cam.far = haze.far
	for node: Node in root.find_children("*", "WorldEnvironment", true, false):
		var env: Environment = (node as WorldEnvironment).environment
		var weather: Vector2 = preload("res://game/weather.gd").haze_range(haze, "clear")
		env.fog_depth_begin = weather.x; env.fog_depth_end = weather.y
		env.fog_depth_curve = haze.curve; env.fog_density = haze.density
	return framed
