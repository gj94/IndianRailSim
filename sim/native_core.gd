extends RefCounted
## Loads the railcore GDExtension and hands RailWorld's track to its RailTrack
## class (tools/native/railcore). It is on everywhere, packaged or from the project
## folder, unless told not to: `--script-core` after `--`, or TRAIN_GAME_NATIVE_CORE=0.
## `--native-core-verify` or TRAIN_GAME_NATIVE_CORE=verify also checks every native
## answer against the script.
const EXTENSION := "res://tools/native/railcore/railcore.gdextension"
const LIBRARY := "res://.local/native_bin/railcore.dll"
static var _checked := false
static var _available := false


static func requested() -> bool:
	var arguments := OS.get_cmdline_user_args()
	var setting := OS.get_environment("TRAIN_GAME_NATIVE_CORE")
	if "--script-core" in arguments or setting == "0":
		return false
	# The native core is the default everywhere, from the project folder too (the user,
	# 7 December 2026: "DX12 + Native core always", after a source run on the script
	# simulation stuttered once a second). Where the library is missing the railway
	# falls back to the script path by itself (RailWorld).
	return true


## Where a packaged game finds the extension: beside its executable.
static func packaged() -> String:
	return OS.get_executable_path().get_base_dir().path_join("railcore.gdextension")


static func verify_requested() -> bool:
	return "--native-core-verify" in OS.get_cmdline_user_args() or OS.get_environment("TRAIN_GAME_NATIVE_CORE") == "verify"


## True when the RailTrack class can be used. Reports once when it cannot.
static func available() -> bool:
	if _checked:
		return _available
	_checked = true
	# The editor's import registers the extension for the project when the
	# library exists; a bare script run may have to load it here.
	if not ClassDB.class_exists(&"RailTrack"):
		if FileAccess.file_exists(LIBRARY):
			GDExtensionManager.load_extension(EXTENSION)
		else:
			# A packaged game has no project folder: the build puts the library
			# and its description beside the executable.
			if FileAccess.file_exists(packaged()):
				GDExtensionManager.load_extension(packaged())
	_available = ClassDB.class_exists(&"RailTrack") and ClassDB.can_instantiate(&"RailTrack")
	if not _available:
		push_error("Native core requested, but the railcore extension is not built (tools/native/railcore/build.bat). Using the script path.")
	return _available


## True when the scenery's native classes (RailGround, RailClear) answer. Asked on hot
## paths, so settled once; `scenery_off` lets a test ask the script instead.
static var _scenery := -1
static var scenery_off := false
static func scenery() -> bool:
	if _scenery < 0:
		_scenery = 1 if requested() and available() and ClassDB.class_exists(&"RailGround") else 0
	return _scenery == 1 and not scenery_off


## Number that changes when the track or the signal list changes size.
static func topology(w) -> int:
	return ((((w.graph.nodes.size() * 1000003 + w.graph.edges.size()) * 1000003 + w.graph.switches.size()) * 1000003 + w.signals.size()) * 1000003
		+ w.single_line_sections.size()) * 1000003 + w.automatic_signals.size()


## A RailTrack holding the static track of `w`. Signal state, occupancy and
## claims are synchronised by RailWorld afterwards.
static func build(w) -> RefCounted:
	var core: RefCounted = ClassDB.instantiate(&"RailTrack")
	var g: TrackGraph = w.graph
	var node_at := {}
	for id in g.nodes:
		node_at[id] = node_at.size()
	var edge_at := {}
	var ids := PackedStringArray()
	var a := PackedInt32Array(); var b := PackedInt32Array(); var allowed := PackedInt32Array()
	var lengths := PackedFloat64Array(); var speeds := PackedFloat64Array(); var hashes := PackedInt64Array()
	for id in g.edges:
		var e: Dictionary = g.edges[id]
		edge_at[id] = ids.size()
		ids.append(id)
		a.append(node_at[e.a]); b.append(node_at[e.b])
		lengths.append(float(e.length)); speeds.append(float(e.speed_limit))
		allowed.append(int(e.allowed_dir)); hashes.append(str(id).hash())
	core.set_edges(ids, a, b, lengths, speeds, allowed, hashes)
	var offsets := PackedInt32Array([0]); var node_edges := PackedInt32Array()
	for id in g.nodes:
		for e in g.nodes[id].edges:
			node_edges.append(edge_at[e])
		offsets.append(node_edges.size())
	core.set_nodes(offsets, node_edges)
	var point_ids := PackedStringArray(); var point_nodes := PackedInt32Array()
	var trunk := PackedInt32Array(); var normal := PackedInt32Array(); var reverse := PackedInt32Array()
	var states: Array = []; var clearances := PackedFloat64Array()
	for id in g.switches:
		var sw: Dictionary = g.switches[id]
		point_ids.append(id); point_nodes.append(node_at[id])
		trunk.append(edge_at[sw.trunk]); normal.append(edge_at[sw.normal]); reverse.append(edge_at[sw.reverse])
		states.append(sw); clearances.append(float(sw.clearance))
	core.set_points(point_ids, point_nodes, trunk, normal, reverse, clearances, states)
	var signal_at := {}
	var signal_ids := PackedStringArray(); var signal_edges := PackedInt32Array(); var signal_dirs := PackedInt32Array()
	var signal_s := PackedFloat64Array(); var signal_hashes := PackedInt64Array()
	for id in w.signals:
		var sig: Dictionary = w.signals[id]
		signal_at[id] = signal_ids.size()
		signal_ids.append(id); signal_edges.append(edge_at[sig.edge]); signal_dirs.append(int(sig.dir))
		signal_s.append(float(sig.s)); signal_hashes.append(str(sig.id).hash())
	var order := PackedInt32Array()
	for key in w._signals_on:
		for id in w._signals_on[key]:
			order.append(signal_at[id])
	core.set_signals(signal_ids, signal_edges, signal_dirs, signal_s, signal_hashes, order)
	# Single-line sections and automatic block signals, for the route index.
	var section_at := {}
	var names := PackedStringArray(); var edge_sections := PackedInt32Array()
	edge_sections.resize(ids.size()); edge_sections.fill(-1)
	for edge in w.single_line_sections:
		var section: String = w.single_line_sections[edge]
		if section.is_empty() or not edge_at.has(edge):
			continue
		if not section_at.has(section):
			section_at[section] = names.size()
			names.append(section)
		edge_sections[edge_at[edge]] = section_at[section]
	var automatic := PackedInt32Array()
	for id in w.automatic_signals:
		if signal_at.has(id):
			automatic.append(signal_at[id])
	core.set_sections(names, edge_sections, automatic)
	return core
