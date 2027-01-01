extends RefCounted
## The game takes up to 1024 services in one world (sim/service_pack.gd MAX_SERVICES):
## saves and service files beyond the old 256 load; one more than the limit is refused.
const Snapshot := preload("res://sim/world_snapshot.gd")
const Pack := preload("res://sim/service_pack.gd")
const Traffic := preload("res://sim/layouts/traffic_service.gd")

func _init() -> void:preload("res://sim/layouts/kerala_coast.gd").mapped_roads_requests+=1
func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE:preload("res://sim/layouts/kerala_coast.gd").mapped_roads_requests-=1

## A real checkpoint, its service list padded with stored copies up to `count`.
func _checkpoint(count: int) -> Dictionary:
	var saved:=Snapshot.capture(Traffic.build())
	var stored: Dictionary={}
	for entry: Dictionary in saved.trains:
		if entry.lifecycle!="active":stored=entry;break
	if stored.is_empty():stored=saved.trains[-1]
	var i:=0
	while saved.trains.size()<count:
		var copy: Dictionary=stored.duplicate(true)
		copy.id="CAP%04d" % i;copy.lifecycle="stored";i+=1
		saved.trains.append(copy)
	return saved

func test_the_limit_is_1024():
	if Pack.MAX_SERVICES!=1024:return "MAX_SERVICES is %d" % Pack.MAX_SERVICES
	return true

func test_a_save_with_1024_services_loads():
	var result:=Snapshot.restore(_checkpoint(1024))
	if not result.ok:return result.reason
	return true if result.world.trains.size()==1024 else "Loaded %d" % result.world.trains.size()

func test_one_more_than_the_limit_is_refused():
	var result:=Snapshot.restore(_checkpoint(1025))
	return true if (not result.ok and "service list" in result.reason) else "1025 services: %s" % result.reason

func test_a_service_file_beyond_the_limit_is_refused():
	var pack:=Pack.defaults()
	var one: Dictionary=pack.services[0]
	pack.services=[]
	for i in Pack.MAX_SERVICES+1:
		var copy: Dictionary=one.duplicate(true);copy.id="S%04d" % i;pack.services.append(copy)
	var result:=Pack.build(pack)
	return true if (not result.ok and str(Pack.MAX_SERVICES) in result.reason) else "Reason: %s" % result.reason
