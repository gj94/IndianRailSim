extends RefCounted
## The Save and Load pages list the slots from each save's small index, not by reading every
## 80 MB save (persistence/save_store.gd `summary_of`, the user, 9 December 2026).
const Store := preload("res://persistence/save_store.gd")

func _store() -> Store:
	var root := "user://test-save-index"
	var absolute := ProjectSettings.globalize_path(root)
	DirAccess.make_dir_recursive_absolute(absolute)
	for file in DirAccess.get_files_at(absolute): DirAccess.remove_absolute(absolute.path_join(file))
	return Store.new(root)

func test_the_slots_are_listed_from_their_indexes():
	var store := _store()
	if not store.write_slot("1", {a = 1}, {service = "K1", saved_at = "2026-12-09 10:00:00"}).ok: return "first save failed"
	if not store.write_slot("1", {a = 2}, {service = "K2", saved_at = "2026-12-09 11:00:00"}).ok: return "second save failed"
	if not FileAccess.file_exists(store.index_path(store.path("1"))): return "no index beside the save"
	if not FileAccess.file_exists(store.index_path(store.path("1", true))): return "no index beside the backup"
	var row: Dictionary = store.slots().filter(func(r): return r.id == "1")[0]
	if not (row.ok and row.summary.service == "K2" and row.backup and row.backup_summary.service == "K1"): return "the list does not show the save and its backup: %s" % [row]
	# The index answers alone: the same bytes count and time, other contents.
	var path := store.path("1")
	var stamp := FileAccess.get_modified_time(path)
	var size := FileAccess.open(path, FileAccess.READ).get_length()
	var junk := PackedByteArray(); junk.resize(size)
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_buffer(junk); f.close()
	if FileAccess.get_modified_time(path) == stamp:
		if not store.summary_of(path).ok: return "an index that matches its file was not used"
	if store.read_slot("1").ok: return "a load did not check the save itself"
	return true

func test_an_index_that_does_not_match_its_save_is_not_believed():
	var store := _store()
	store.write_slot("2", {a = 1}, {service = "K1", saved_at = "2026-12-09 10:00:00"})
	var path := store.path("2")
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_string("not a save"); f.close()
	var listed: Dictionary = store.slots().filter(func(r): return r.id == "2")[0]
	if listed.ok: return "a save changed after its index was written is still listed as readable"
	# A save with no index (made before R122) is read once and indexed.
	store.write_slot("3", {a = 1}, {service = "K3", saved_at = "2026-12-09 12:00:00"})
	DirAccess.remove_absolute(ProjectSettings.globalize_path(store.index_path(store.path("3"))))
	var old: Dictionary = store.slots().filter(func(r): return r.id == "3")[0]
	if not (old.ok and old.summary.service == "K3"): return "a save without an index is not listed"
	return true if FileAccess.file_exists(store.index_path(store.path("3"))) else "a save read in full was not indexed"
