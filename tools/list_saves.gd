extends SceneTree
## Prints what each save slot holds (read only).
func _initialize() -> void:
	var store = preload("res://persistence/save_store.gd").new()
	for slot in store.slots():
		if not slot.exists: continue
		for backup in [false, true]:
			if not (slot.backup if backup else slot.ok): continue
			var info: Dictionary = slot.backup_summary if backup else slot.summary
			print("SAVE ", slot.id, " backup" if backup else "", " | ", info.get("title", ""), " | ", info.get("service", ""), " | day ", info.get("day", ""), " ", info.get("clock", ""), " | ", info.get("control", ""), " | saved ", info.get("saved_at", ""), " | ", info.get("checkpoint", info.get("reason", "")))
	quit()
