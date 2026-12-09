extends RefCounted
## Context predicate shared by the input router.
static func is_free(camera) -> bool:
	# The tied camera held in place leaves the pad to the train (game/controller_camera.gd `detach`).
	return camera.mode==0 and not camera.follow and camera.get("tether_held")!=true
