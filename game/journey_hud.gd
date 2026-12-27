extends RefCounted
## Presentation only: journey estimates remain in simulation time.
static func text(progress: Dictionary) -> String:
	var pax: Dictionary=progress.get("passengers",{})
	if pax.get("phase","") in ["opening","exchange","closing"]:return "%s · %d aboard · %s · %.0f s" % [progress.get("current","Platform"),pax.onboard,pax.phase,pax.seconds]
	if not progress.get("scheduled",false): return "No scheduled stops"
	if progress.get("complete",false): return progress.get("depot_status","All scheduled stops completed")
	var station: String=progress.get("next_name","Next stop")
	if progress.get("missed",false): return station+" · Stop missed · F12 for options"
	var distance: float=progress.get("distance_m",INF)
	var seconds: float=progress.get("estimated_seconds",INF)
	if not is_finite(distance) or not is_finite(seconds): return station+" · Awaiting route"
	var metres: String=str(maxi(0,roundi(distance)))
	# Readable metre grouping, including long express legs.
	var grouped:=""
	for i in metres.length():
		if i>0 and (metres.length()-i)%3==0: grouped+=","
		grouped+=metres[i]
	var estimate:="<1 min" if seconds<60 else "~%d min" % ceili(seconds/60)
	if not str(progress.get("held","")).is_empty(): return "%s · %s m · %s" % [station,grouped,progress.held] # (game/journey_estimate.gd)
	if not progress.get("waiting","").is_empty(): estimate+=" + signal wait"
	return "%s · %s m · %s" % [station,grouped,estimate]

## The same information in pieces, for the journey card: the station it is about,
## and what to say about it.
static func parts(progress: Dictionary) -> Dictionary:
	var pax: Dictionary=progress.get("passengers",{})
	if pax.get("phase","") in ["opening","exchange","closing"]:
		var doing: String={"opening":"Doors opening","exchange":"Passengers boarding","closing":"Doors closing"}[pax.phase]
		return {station=str(progress.get("current","Platform")),detail="%s · %d aboard · %.0f s" % [doing,pax.onboard,pax.seconds],label="AT"}
	if not progress.get("scheduled",false):return {station="",detail="No scheduled stops",label=""}
	if progress.get("complete",false):return {station="",detail=str(progress.get("depot_status","All scheduled stops completed")),label=""}
	var station: String=progress.get("next_name","Next stop")
	if progress.get("missed",false):return {station=station,detail="Stop missed · F12 for options",label="MISSED",warn=true}
	var distance: float=progress.get("distance_m",INF)
	var seconds: float=progress.get("estimated_seconds",INF)
	if not is_finite(distance) or not is_finite(seconds):return {station=station,detail="Awaiting route",label="NEXT STOP"}
	var metres:=maxi(0,roundi(distance))
	var far:="%d m" % metres if metres<2000 else "%.1f km" % (metres/1000.0)
	if not str(progress.get("held","")).is_empty():return {station=station,detail="%s · %s" % [far,progress.held],label="NEXT STOP"}
	var estimate:="under a minute" if seconds<60 else "about %d min" % ceili(seconds/60)
	if not progress.get("waiting","").is_empty():estimate+=" + signal wait"
	return {station=station,detail="%s · %s" % [far,estimate],label="NEXT STOP"}
