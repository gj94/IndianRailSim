extends RefCounted
## Data-only files with a checksum, verified temporary write and previous backup.
const Snapshot := preload("res://sim/world_snapshot.gd")
# A completed 100-service day retains passenger exchange records for every rake.
# Kerala Round the Clock (356 services, up to 80 trains at once) reaches 83 MB
# unpacked at its busiest; 160 MB leaves room for a longer day or a busier save.
const MAX_BYTES := 160*1024*1024
const MAGIC := "TRAINGAME-SAVE-1\n"
const MANUAL := ["quick","1","2","3","4","5"]
const AUTO := ["auto1","auto2","auto3"]
const SLOTS := ["quick","1","2","3","4","5","auto1","auto2","auto3"]
static func label(slot: String) -> String:
	return "Quick save" if slot=="quick" else ("Recovery "+slot.trim_prefix("auto") if slot in AUTO else "Slot "+slot)
func next_auto() -> String:
	var chosen: String=AUTO[0];var oldest:="9999"
	for slot in AUTO:
		var saved:=summary_of(path(slot))
		if not saved.ok:return slot
		var when: String=saved.summary.get("saved_at","")
		if when<oldest:oldest=when;chosen=slot
	return chosen
var directory := "user://saves"

func _init(root: String="user://saves") -> void:
	directory=root

func path(slot: String, backup: bool=false) -> String:
	return directory.path_join("save-"+slot+".tgs"+(".bak" if backup else "")) if slot in SLOTS else ""

func read_slot(slot: String, backup: bool=false) -> Dictionary:
	if slot not in SLOTS:return Snapshot.error("Unknown save slot")
	return read_file(path(slot,backup))

func read_file(file_path: String) -> Dictionary:
	var f:=FileAccess.open(file_path,FileAccess.READ)
	if f==null:return Snapshot.error("No readable save in this slot")
	if f.get_length()>MAX_BYTES or f.get_length()<MAGIC.length()+65:return Snapshot.error("Save is incomplete or too large")
	if f.get_line()+"\n"!=MAGIC:return Snapshot.error("Unrecognised save file")
	var expected:=f.get_line()
	var bytes:=f.get_buffer(f.get_length()-f.get_position());f.close()
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(bytes)
	if expected!=hash.finish().hex_encode():return Snapshot.error("Save checksum failed; try the previous backup")
	# Object decoding is disabled: a save can never instantiate scripts/resources.
	var data=bytes_to_var(bytes)
	if not data is Dictionary or not data.get("checkpoint") is Dictionary or not data.get("summary") is Dictionary:return Snapshot.error("Invalid save contents")
	return {ok=true,reason="",data=data}

## A save's summary without reading the save. A journey's save is about 80 MB, and the Save
## and Load pages read, checked and decoded every slot and its backup to show nine lines (the
## user, 9 Dec 2026: "are saves not indexed?"). Beside each save sits `<file>.idx`: its summary
## with the save's size and time. An index that matches its file answers at once; otherwise the
## save is read in full (as a load always is) and its index written.
func index_path(file_path: String) -> String:
	return file_path+".idx"

func _indexed(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path) or not FileAccess.file_exists(index_path(file_path)):return {}
	var parsed=JSON.parse_string(FileAccess.get_file_as_string(index_path(file_path)))
	if not parsed is Dictionary or not parsed.get("summary") is Dictionary:return {}
	var f:=FileAccess.open(file_path,FileAccess.READ)
	if f==null:return {}
	var size:=f.get_length();f.close()
	if int(parsed.get("size",-1))!=size or int(parsed.get("modified",-1))!=int(FileAccess.get_modified_time(file_path)):return {}
	return parsed.summary

func _write_index(file_path: String,summary: Dictionary) -> void:
	var f:=FileAccess.open(file_path,FileAccess.READ)
	if f==null:return
	var size:=f.get_length();f.close()
	var out:=FileAccess.open(index_path(file_path),FileAccess.WRITE)
	if out==null:return
	out.store_string(JSON.stringify({size=size,modified=int(FileAccess.get_modified_time(file_path)),summary=summary}));out.close()

## {ok, reason, summary}: from the index when it matches the file, else from the save itself.
func summary_of(file_path: String) -> Dictionary:
	var known:=_indexed(file_path)
	if not known.is_empty():return {ok=true,reason="",summary=known}
	var saved:=read_file(file_path)
	if not saved.ok:return {ok=false,reason=saved.reason,summary={}}
	_write_index(file_path,saved.data.summary)
	return {ok=true,reason="",summary=saved.data.summary}

func write_slot(slot: String, checkpoint: Dictionary, summary: Dictionary) -> Dictionary:
	if slot not in SLOTS:return Snapshot.error("Unknown save slot")
	var err:=DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	if err!=OK:return Snapshot.error("Cannot create the saves folder: "+error_string(err))
	var bytes:=var_to_bytes({checkpoint=checkpoint,summary=summary})
	if bytes.size()>MAX_BYTES-128:return Snapshot.error("Save exceeds the file size limit")
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(bytes)
	var target:=path(slot);var temp:=target+".tmp"
	var f:=FileAccess.open(temp,FileAccess.WRITE)
	if f==null:return Snapshot.error("Cannot write the save: "+error_string(FileAccess.get_open_error()))
	f.store_string(MAGIC+hash.finish().hex_encode()+"\n");f.store_buffer(bytes);f.flush()
	err=f.get_error();f.close()
	if err!=OK or not read_file(temp).ok:return Snapshot.error("Save could not be verified; previous save retained")
	# Never rotate a corrupt primary over the recoverable backup.
	# (Read in full, whatever its index says: a save damaged without a change of size or time
	# must not replace its backup. The index only spares the listing.)
	var previous:=_indexed(target)
	if FileAccess.file_exists(target) and read_file(target).ok:
		err=DirAccess.copy_absolute(target,path(slot,true))
		if err!=OK:return Snapshot.error("Cannot keep the previous save; existing slot retained")
		if previous.is_empty():DirAccess.remove_absolute(index_path(path(slot,true)))
		else:_write_index(path(slot,true),previous)
	err=DirAccess.rename_absolute(temp,target)
	if err!=OK:return Snapshot.error("Cannot replace this slot: "+error_string(err)+". Previous save retained")
	_write_index(target,summary)
	return {ok=true,reason="",path=target}

func slots() -> Array:
	var result:=[]
	for slot in SLOTS:
		var saved:=summary_of(path(slot));var backup:=summary_of(path(slot,true))
		result.append({id=slot,exists=FileAccess.file_exists(path(slot)),ok=saved.ok,reason=saved.reason,
			summary=saved.summary,backup=backup.ok,backup_summary=backup.summary})
	return result
