extends RefCounted
## Fills a MultiMesh in one call (24 December 2026, docs/open-trackside-data.md "Frames that stood still").
## Every set_instance_transform and set_instance_custom_data from a builder thread is a command of its
## own in the renderer's queue. A wooded tile sent tens of thousands of them, and the frames in
## which they were worked off were 10-15 ms late.
const WIDTH := 16 # floats an instance: three rows of the transform, then the custom data

static func pack(poses: Array,customs: PackedColorArray) -> PackedFloat32Array:
	var out:=PackedFloat32Array();out.resize(poses.size()*WIDTH)
	var i:=0;var n:=0
	for pose: Transform3D in poses:
		var x:=pose.basis.x;var y:=pose.basis.y;var z:=pose.basis.z;var o:=pose.origin;var c:=customs[n]
		out[i]=x.x;out[i+1]=y.x;out[i+2]=z.x;out[i+3]=o.x
		out[i+4]=x.y;out[i+5]=y.y;out[i+6]=z.y;out[i+7]=o.y
		out[i+8]=x.z;out[i+9]=y.z;out[i+10]=z.z;out[i+11]=o.z
		out[i+12]=c.r;out[i+13]=c.g;out[i+14]=c.b;out[i+15]=c.a
		i+=WIDTH;n+=1
	return out

## A new MultiMesh of `mesh` at `poses` with the custom data beside them.
static func make(mesh: Mesh,poses: Array,customs: PackedColorArray) -> MultiMesh:
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
	mm.mesh=mesh;mm.instance_count=poses.size()
	if not poses.is_empty():mm.buffer=pack(poses,customs)
	return mm

## Empties a pool that is then written one instance at a time (sparks, arcs). A MultiMesh filled
## only by `buffer=` has no copy on this side of the graphics card: the first
## set_instance_transform on it makes the renderer finish every frame under way and read the
## whole batch back, one frame in the drive 20 ms late (26 December 2026, docs/smooth-steps.md).
## One single write before the first `buffer=` makes the copy while there is nothing to read.
static func blank(mm: MultiMesh,floats: PackedFloat32Array) -> void:
	mm.set_instance_transform(0,Transform3D())
	mm.buffer=floats

## The seed scenery shaders vary a plant by (its place in the world), as .r of its custom data.
static func seeds(poses: Array,origin: Vector3) -> PackedColorArray:
	var out:=PackedColorArray();out.resize(poses.size())
	for i in poses.size():
		var p: Vector3=origin+poses[i].origin
		out[i]=Color(float(posmod(roundi(p.x*17+p.z*31),127))/126.0,.5,.5,1)
	return out
