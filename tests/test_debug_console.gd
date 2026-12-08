extends RefCounted
## The development console (game/debug_console.gd): its text without a game, and the freeze
## that stops the game with no menu.
const Console := preload("res://game/debug_console.gd")
const WeatherState := preload("res://game/weather_state.gd")

class FakeHud:
	var modal := ""
class FakeGame:
	var paused := false
	var hud := FakeHud.new()
	var cam = null
	var benchmarking := false
	func _set_paused(value: bool) -> void: paused = value

func test_the_text_gives_the_rain_as_it_is_now():
	var c = Console.new()
	var kept := WeatherState.rain
	WeatherState.rain = .37
	var text := "\n".join(c.lines())
	WeatherState.rain = kept
	c.free()
	if not "0.37" in text: return "the rain rate is not in the text: " + text.substr(0, 200)
	if not "wetness" in text or not "wind" in text or not "fps" in text: return "wetness, wind or the frame is missing"
	return true

func test_freeze_stops_the_game_without_a_menu_and_lets_it_run_again():
	var c = Console.new()
	var g := FakeGame.new()
	c.game = g
	if not c.toggle_freeze() or not g.paused or not c.frozen: c.free(); return "the freeze did not stop the game"
	if not g.hud.modal.is_empty(): c.free(); return "a menu came up with the freeze"
	if not c.toggle_freeze() or g.paused or c.frozen: c.free(); return "the same key did not let it run again"
	# Paused by its own menu: the freeze key leaves it alone.
	g.paused = true; g.hud.modal = "pause"
	if c.toggle_freeze() or c.frozen: c.free(); return "the freeze took over a game paused by its menu"
	c.free()
	return true
