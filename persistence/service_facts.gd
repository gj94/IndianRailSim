extends RefCounted
## Per-service facts of the installed day's AI-run baseline, made by
## tools/service-traffic.mjs from the day's normal run: how much traffic each
## service meets (crossings and overtakes it takes part in) and, for a service whose
## rake comes out of a depot, that depot road and when the rake appeared on it.
## Optional: an older day without the file, or a stale one, gives {} and the service
## browser then offers neither the count sorts nor depot starts.
const FILE:="service-traffic.json"
const COUNTS:=["traffic","crossings","overtakes","overtaken"]

## The file beside a day's starts folder (data/timetables/<day>/service-traffic.json).
static func path(starts_directory: String) -> String:
	return starts_directory.get_base_dir().path_join(FILE)

## Facts by service id, or {} when missing or not made for this catalogue.
static func catalogue(starts_directory: String) -> Dictionary:
	var file:=path(starts_directory)
	if not FileAccess.file_exists(file):return {}
	return validate(JSON.parse_string(FileAccess.get_file_as_string(file)),FileAccess.get_sha256(starts_directory.path_join("catalogue.json")))

static func validate(data,source_hash: String) -> Dictionary:
	if not data is Dictionary or data.get("version")!=1 or data.get("start_sha256")!=source_hash or not data.get("services") is Dictionary:return {}
	var result:={}
	for id in data.services:
		var row=data.services[id]
		if not (id is String or id is StringName) or not row is Dictionary:return {}
		var clean:={}
		for key in COUNTS:
			var value=row.get(key)
			if not (value is float or value is int) or not is_finite(value) or value<0:return {}
			clean[key]=int(value)
		if clean.traffic!=clean.crossings+clean.overtakes+clean.overtaken:return {}
		var depot=row.get("depot")
		if depot!=null:
			if not depot is Dictionary or not depot.get("road") is String or not depot.get("platform") is String:return {}
			if not (depot.get("spawned") is float or depot.get("spawned") is int) or not is_finite(depot.spawned) or depot.spawned<0:return {}
			clean.depot={road=depot.road,platform=depot.platform,spawned=float(depot.spawned)}
		result[str(id)]=clean
	return result
