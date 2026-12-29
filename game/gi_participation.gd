extends RefCounted
## Which geometry feeds the real-time global illumination (SDFGI), decided as each node
## enters the tree.
##
## SDFGI re-voxelises the static geometry in a slab whenever one of its cascades scrolls
## after the camera. From a moving cab that happens every few frames and, with every
## grass tuft, sleeper, clip and ballast stone included, it cost 8-13 ms of GPU on those
## frames (measured at 4K on the RTX 4090 Laptop, 2 December 2026): the regular frame
## spikes of the cab view. Nearly all of it was foliage: every tree and palm instance at
## full detail, 1.5 billion triangles within the cascades, as SDFGI ignores visibility
## ranges. Left out: trees, palms, shrubs and grass (their cheap shadow proxies,
## TreeShadow_*, stay in and still darken the ground under a canopy), small things,
## track parts and wires, and raised floors (below). Terrain, buildings, platform walls, canopies, bridges and trains stay
## in (a train's own geometry keeps its cab and coach interiors dim). Spikes fell from 13 ms to 0.3 ms
## and the cab view's GPU 99th percentile from 27.5 to 19.6 ms (docs/performance.md).
## Everything still receives GI; this only changes what casts it.
const SMALL_MESH := 1.5        # metres, largest side of a single mesh left out
const SMALL_INSTANCE := 2.5    # metres, largest side of one instanced (MultiMesh) item
const LEFT_OUT := ["Sleepers", "HLOD_Sleepers", "Fastenings", "HLOD_Fastenings", "Fishplates",
	"LooseGranite", "Rails", "OHE_wire", "OHE_insulator", "OHE_furniture", "Indicator_", "Lineside_",
	"Railway_platform", "Railway_station_building_floor", "Railway_station_building_roof","Railway_footbridge"]
## Raised floors (Railway_platform and the building's): with a platform's floor in, the row of light probes next below it was shut in between
## floor and ground, and every wall under a station roof took its light from that dark row up to the next one: black for
## .3 to 1.1 m above the floor, by the floor's height in the 1.33 m rows. No y scale or bias cures it (each only moves the
## heights), and without occlusion the loco cab's walls leak. Left out, the ground 1.26 m lower does the bouncing and
## the row stands in the open (docs/performance.md).
## The station building's roofs did the same to the top of the wall below them, with light in place of dark; a flat
## lid (Railway_station_light_lid, kerala_station_building.gd _lid) stands in for them.
## The footbridge (the last): deck, stairs, truss and roof stand a probe row or two apart and shut each other in. At noon
## its deck had .004 of white, .10 left out, beside .02 to .06 on a platform under its shed (Kozhikode, Kollam).

static var left_out := 0       # counted for checks
## Trees, palms, shrubs and grass are left out, their cheap shadow proxies kept.
## `--gi-trees` keeps them, for comparison.
static var leave_out_vegetation := "--gi-trees" not in OS.get_cmdline_user_args()
const VEGETATION := ["grass","verge","palm","tree","shrub","reeds","banana","rice","coconut","jackfruit","fern","colocasia","clump","mango","areca","bamboo"]

## TRAIN_GAME_GI_SHADOWS=all / none, for comparing what the shadow proxies cost.
static var _shadows := OS.get_environment("TRAIN_GAME_GI_SHADOWS")

static func install(tree: SceneTree) -> void:
	if not tree.node_added.is_connected(_added):tree.node_added.connect(_added)

static func _added(node: Node) -> void:
	if node is GeometryInstance3D:
		# The mesh is often assigned just after the node is added.
		_decide.call_deferred(node)

static func _decide(node: Node) -> void:
	if not is_instance_valid(node) or not node is GeometryInstance3D:return
	var g: GeometryInstance3D=node
	if g.gi_mode==GeometryInstance3D.GI_MODE_DISABLED:return
	if not casts(g):
		g.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
		left_out+=1

## True for geometry that should feed SDFGI.
static func casts(g: GeometryInstance3D) -> bool:
	# Trains keep the old behaviour entirely: their own geometry is what keeps a cab or
	# coach interior dim (left out, the cab walls lit up like the outside).
	var parent:=g.get_parent()
	while parent!=null:
		if str(parent.name).begins_with("Service_"):return true
		parent=parent.get_parent()
	if g is Label3D or g is SpriteBase3D:return false
	# Godot renames a node whose name a sibling already has to "@Name@12".
	var name:=str(g.name).trim_prefix("@")
	for prefix in LEFT_OUT:
		if name.begins_with(prefix):return false
	if g.get_meta("impostor",false):return false
	if leave_out_vegetation and _vegetation(g):return false
	if g is MultiMeshInstance3D:
		var mm: MultiMesh=g.multimesh
		if mm==null or mm.mesh==null:return true
		return _largest(mm.mesh.get_aabb())>=SMALL_INSTANCE
	if g is MeshInstance3D and g.mesh!=null:
		return _largest(g.mesh.get_aabb())>=SMALL_MESH
	return true

static func _vegetation(g: GeometryInstance3D) -> bool:
	var name:=str(g.name).trim_prefix("@")
	if name.begins_with("TreeShadow_") or g.get_meta("scenery_shadow",false):
		if _shadows=="all":return false
		return _shadows=="none" or g.get_meta("gi_out",false)
	if name.begins_with("GrassLOD_"):return true
	var kind:=str(g.get_meta("scenery_kind","")).to_lower()
	if kind.is_empty():return false
	for token in VEGETATION:
		if token in kind:return true
	return false

static func _largest(box: AABB) -> float:
	return maxf(box.size.x,maxf(box.size.y,box.size.z))
