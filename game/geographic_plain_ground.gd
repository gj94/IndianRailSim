extends RefCounted
## Plain ground for a 512 m tile whose scenery build failed (docs/map-edges.md): the
## same 8 m terrain lattice from the elevation (railway formation and earthworks
## included, through geo.ground_at), no features, no planting. A tile that never
## appears leaves its neighbours' edges and the railway's banks standing as walls
## over the distant relief; this keeps the ground continuous. On a builder thread.
const MeshBuilder := preload("res://game/geographic_mesh.gd")

static func build(chunk, key: Vector2i) -> Dictionary:
	chunk.origin=Vector3(key.x*512,0,key.y*512)
	chunk.root=Node3D.new()
	chunk.root.name="PlainGround_%d_%d" % [key.x,key.y]
	chunk.batch=MeshBuilder.new()
	chunk.mask=PackedByteArray()
	chunk.flora={}
	chunk.tile_features=[]
	chunk._terrain(512,64,false)
	chunk.batch.finish(chunk.root,chunk.materials,"Landscape")
	return {node=chunk.root,origin=chunk.origin}
