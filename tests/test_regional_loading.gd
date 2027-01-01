extends RefCounted
## The new lines' scenery data read up front (docs/regional-loading.md).
const Warmup := preload("res://game/regional_warmup.gd")
const Regions := preload("res://game/scenery_regions.gd")
const Towns := preload("res://game/tamil_towns.gd")

class FarGeo:
	func nearest_rail(_x: float,_z: float) -> Dictionary:return {distance=INF}
class FarChunk:
	var origin:=Vector3(1e6,0,1e6)
	var geo:=FarGeo.new()

func test_warm_reads_the_regions_once_and_answers_as_before():
	preload("res://sim/layouts/kerala_coast.gd").todays_railway(false) # the new lines on
	Warmup.warm()
	var began:=Time.get_ticks_usec()
	var cbe:=Regions.tamil_nadu(72864,-114405)
	var coast:=Regions.tamil_nadu(-17000,-2600)
	if Time.get_ticks_usec()-began>20000:return "the regions were read again after the warm-up"
	if cbe<.99:return "Coimbatore is not Tamil Nadu after the warm-up: %f" % cbe
	return true if coast==0.0 else "the coast counted as Tamil Nadu"

func test_pool_warm_up_finishes_and_is_waited_for():
	Warmup.start()
	var began:=Time.get_ticks_msec()
	while Warmup._task>=0 and Time.get_ticks_msec()-began<5000:
		if preload("res://game/pool_job.gd").is_task_completed(Warmup._task):Warmup._join()
		OS.delay_msec(5)
	return true if Warmup._task<0 else "the warm-up task did not finish"

func test_rail_direction_beyond_the_distance_field_is_quiet():
	# Both distances INF: no direction, and no "cannot be normalized" warning.
	var along:=Towns._rail_along(FarChunk.new(),Vector2(10,10))
	return true if along==Vector2.ZERO else "direction %s" % along
