extends RefCounted
## Fingerprints only inputs that define the prepared railway; presentation is free
## to change without replaying the timetable.
## The prepared day's seal (docs/day-seal.md, tools/lib/day-seal.mjs): its railway
## data must be as the day was made; its simulation sources as made or as last
## resealed by replay (tools/reseal-day.mjs, which also seals native()).
const ROOTS:=["res://sim","res://data/routes/kerala_coast"]
const NATIVE:="res://tools/native/railcore"
static func digest(path: String) -> String:
	return FileAccess.get_sha256(path) if path.ends_with(".bin") else FileAccess.get_file_as_string(path).replace("\r\n","\n").sha256_text()
static func collect() -> Dictionary:
	var result:={}
	for path in ROOTS:_walk(path,result)
	return result
static func _walk(path: String,result: Dictionary,extensions:=["gd","json","bin","csv"]) -> void:
	var dir:=DirAccess.open(path)
	for name in dir.get_files():
		if name.get_extension() in extensions:result[path.path_join(name).trim_prefix("res://")]=digest(path.path_join(name))
	for name in dir.get_directories():_walk(path.path_join(name),result,extensions)
## Every sealed input of a prepared day: collect() and its timetable pack (a
## project-relative path, as the day's catalogues list it).
static func sealed(pack: String="") -> Dictionary:
	var result:=collect()
	if not pack.is_empty():result[pack]=digest("res://"+pack)
	return result
## The native core's sources: a change there needs a reseal like a sim/ change.
static func native() -> Dictionary:
	var result:={}
	_walk(NATIVE.path_join("src"),result,["cpp","h","hpp","c"])
	result[NATIVE.path_join("CMakeLists.txt").trim_prefix("res://")]=digest(NATIVE.path_join("CMakeLists.txt"))
	return result
## One digest for a whole {path: sha} listing: SHA-256 of "path sha\n" lines in
## path order. tools/lib/day-seal.mjs makes the same (reseals check they agree).
static func listing_digest(sources: Dictionary) -> String:
	var keys:=sources.keys();keys.sort()
	var lines:=PackedStringArray()
	for key in keys:lines.append("%s %s\n"%[key,sources[key]])
	return "".join(lines).sha256_text()
