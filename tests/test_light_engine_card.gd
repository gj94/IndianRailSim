extends RefCounted
## A light engine in the service browser: no passengers, no ride, no empty rake (29 Dec 2026).
const Launch := preload("res://game/launch.gd")

func test_only_the_engines_without_a_train_count_as_light():
	for stock: String in Launch.STOCK:
		if Launch.light_engine({stock = stock}) != ("light engine" in str(Launch.STOCK[stock])): return "%s is taken wrongly" % stock
	return true
