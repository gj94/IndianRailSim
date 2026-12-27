extends RefCounted
## Splashes on the ground follow the drops that land (game/weather_rain.gd), and standing water
## follows the rain (game/weather_field.gd puddle_goal).
const Rain := preload("res://game/weather_rain.gd")
const Field := preload("res://game/weather_field.gd")

func test_as_many_splashes_start_as_drops_land():
	var capacity: float = Rain.SPLASHES / Rain.SPLASH_CYCLE / (PI * Rain.SPLASH_RADIUS * Rain.SPLASH_RADIUS)
	for rain in [.1, .25, .5, .75, 1.0]:
		var landing: float = Rain.landings(rain)
		var splashing: float = Rain.splash_share(rain) * capacity
		if absf(splashing - landing) > landing * .05: return "at rain %.2f %.1f splashes a square metre a second for %.1f drops landing" % [rain, splashing, landing]
	if Rain.splash_share(0.0) != 0.0: return "splashes with no rain"
	if Rain.splash_share(1.0) < .9: return "a storm leaves splash slots unused: %.2f" % Rain.splash_share(1.0)
	if Rain.landings(1.0) < Rain.landings(.5) * 2.0: return "a storm lands fewer than twice a medium rain's drops"
	return true

func test_heavier_rain_stands_deeper_on_the_ground():
	var light: float = Field.puddle_goal(.25, .85)
	var medium: float = Field.puddle_goal(.5, .8)
	var heavy: float = Field.puddle_goal(.75, .9)
	if not (light > .05 and light < medium and medium < heavy): return "standing water does not grow with the rain: %.2f %.2f %.2f" % [light, medium, heavy]
	if medium < .5: return "medium rain leaves little standing water: %.2f" % medium
	if heavy < .85: return "heavy rain does not fill the hollows: %.2f" % heavy
	if Field.puddle_goal(0.0, 1.0) != 0.0: return "puddles grow without rain"
	return true

class View:
	extends RefCounted
	var loading := true
class Game:
	extends RefCounted
	var wv := View.new()

## The collider that keeps the rain out from under roofs is taken from what is drawn: the first is
## taken behind the loading screen, before the station is there, so it is taken again as the
## screen lifts, and not again while the player stands still.
func test_the_roofs_are_taken_again_when_the_loading_screen_lifts():
	var rain = Rain.new()
	rain.game = Game.new()
	rain.field = GPUParticlesCollisionHeightField3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(rain.field)
	var eye := Vector3(100, 20, 50)
	var taken := []
	for step in 6:
		if step == 3: rain.game.wv.loading = false
		rain._field(eye, Vector3.ZERO)
		taken.append(rain.field.global_position)
	rain.field.free(); rain.free()
	if taken[0] != taken[2]: return "taken again while the scenery is still loading"
	if taken[3] == taken[2]: return "not taken again when the loading screen lifts"
	if taken[5] != taken[3]: return "taken again with nothing changed"
	return true
