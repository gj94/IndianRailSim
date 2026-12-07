extends SceneTree
## Mount the release read-only from a minimal audit project; never launch gameplay.
##   mkdir .local/pack-audit (an empty project.godot inside), then
##   <godot console> --headless --path .local/pack-audit --script <absolute path to this file>
##       -- <absolute path to the release's TrainGame.pck>
##          [<absolute path to the project the release was built from>]
## With the project given, every route's map data on disk must be in the release: R106 and
## R107 shipped without the new lines' elevation tiles (`.bin` files are packed only if
## export_presets.cfg names them), and the railway stood on walls over a sea-level plain.
func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or not ProjectSettings.load_resource_pack(args[0]):printerr("Pack mount failed");quit(1);return
	if FileAccess.file_exists("res://pack-index.json"):
		var index=JSON.parse_string(FileAccess.get_file_as_string("res://pack-index.json"))
		if not index is Dictionary or index.get("format")!=1:printerr("Invalid split-pack index");quit(1);return
		for relative in index.packs:
			if not ProjectSettings.load_resource_pack(args[0].get_base_dir().path_join(relative),false):
				printerr("Split pack mount failed: "+relative);quit(1);return
	for path in ["game/launch.tscn","game/launch.gd","game/launch_timeline.tscn","game/launch_timeline.gd","game/day_night.gd","game/audio_menu.gd","persistence/operating_days.gd","persistence/service_starts.gd","persistence/railway_times.gd"]:
		if not ResourceLoader.exists("res://"+path):printerr("Missing resource: "+path);quit(1);return
	# The days the packaged game offers (persistence/operating_days.gd from the pack itself).
	var Days=load("res://persistence/operating_days.gd")
	for day in Days.DAYS:
		var counts:=[]
		for base in [str(day.starts)+"/",str(day.times)+"/"]:
			var data=JSON.parse_string(FileAccess.get_file_as_string(base+"catalogue.json"))
			if not data is Dictionary or not data.get("complete",false):printerr("Incomplete packaged catalogue: "+base);quit(1);return
			var rows: Array=data.services if base.begins_with(str(day.starts)) else data.states
			for row in rows:
				if FileAccess.get_sha256(base+row.file)!=row.sha256:printerr("Packaged state differs or is missing: "+base+row.file);quit(1);return
			counts.append(rows.size())
		if counts[0]!=int(day.count) or counts[1]<100:printerr("Prepared states missing for "+str(day.name));quit(1);return
		print("%s: %d service starts, %d time states verified." % [day.name,counts[0],counts[1]])
	if args.size()>1:
		var routes: String=str(args[1]).path_join("data/routes")
		var counted:=0
		for root in DirAccess.get_directories_at(routes):
			for part in [["elevation",".bin"],["tiles",".json"]]:
				var folder: String=routes.path_join(root).path_join(part[0])
				if not DirAccess.dir_exists_absolute(folder):continue
				for name in DirAccess.get_files_at(folder):
					if not name.ends_with(part[1]):continue
					if not FileAccess.file_exists("res://data/routes/%s/%s/%s" % [root,part[0],name]):
						printerr("Map data missing from the release: data/routes/%s/%s/%s (add the folder to export_presets.cfg include_filter)" % [root,part[0],name]);quit(1);return
					counted+=1
		print("Map data: %d elevation and scenery tiles of %d routes are all in the release." % [counted,DirAccess.get_directories_at(routes).size()])
	print("Prepared pack audit passed. Launch/night/mixer resources verified. Gameplay not launched.");quit()
