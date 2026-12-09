extends RefCounted
## The air over the land (game/weather_air.gd): its pure parts and its switches.
const Air := preload("res://game/weather_air.gd")

func test_zenith_light_follows_the_sun() -> Variant:
	var noon := Air.zenith_light(70.0, .94)
	var dusk := Air.zenith_light(-3.0, -.05)
	var night := Air.zenith_light(-20.0, -.34)
	if not (noon > dusk and dusk > night): return "zenith light noon %.3f dusk %.3f night %.3f" % [noon, dusk, night]
	if night > .02: return "night zenith too bright: %.3f" % night
	return true

func test_horizon_sky_greys_under_a_dark_deck() -> Variant:
	var clear := Air.horizon_sky(45.0, .7, 0.0, 0.0, 0.0)
	var deck := Air.horizon_sky(45.0, .7, 1.0, 0.0, 0.0)
	var dark := Air.horizon_sky(45.0, .7, 1.0, .9, 0.0)
	# The clear horizon is bluish; the deck grey; a dark deck darker (but its low shafts lift it).
	if not (clear.z > clear.x): return "clear horizon not bluish: %s" % clear
	if absf(deck.x - deck.z) > .08: return "deck not grey: %s" % deck
	if not (dark.length() < deck.length()): return "dark deck %s not darker than deck %s" % [dark, deck]
	return true

func test_hand_over_on_by_default_and_released_only_by_the_driver() -> Variant:
	if not Air.hand_over: return "hand_over should be on by default (9 Dec 2026)"
	if Air.haze_released and not Air.owns_rain: return "haze released while the veil does not own the rain"
	return true
