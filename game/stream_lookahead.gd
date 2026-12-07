extends RefCounted
## Presentation prediction follows the geographic alignment, never sets points or authority.
const STEP := 768.0

## How far ahead of the train scenery is prepared: LEAD_SECONDS of travel at the speed the
## train has or will soon have (FLOOR_SPEED when it stands or has just started), so chunks
## trickle in well before they are needed (4 Dec 2026; before, 7 s of travel: about 1 km
## at line speed and one tile when leaving a stop). Detail is collected within 1.15 km and
## stations within 2 km of each point, so a station starts loading about 4 km out.
const LEAD_SECONDS := 45.0
const FLOOR_SPEED := 15.0
static func distance(speed: float, scale: int, maximum: float) -> float:
	if scale<1:return 0.0
	return minf(maximum,STEP+maxf(speed,FLOOR_SPEED)*float(scale)*LEAD_SECONDS)

static func position(route: Dictionary, chainage: float) -> Vector3:
	var c: Array=route.chainage
	var low:=0;var high:=c.size()-1
	while high-low>1:
		var mid: int=(low+high)/2
		if float(c[mid])<=chainage:low=mid
		else:high=mid
	var a: Array=route.alignment[low];var b: Array=route.alignment[high]
	var blend:=clampf((chainage-float(c[low]))/maxf(.001,float(c[high])-float(c[low])),0,1)
	return Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),blend)

static func points(route: Dictionary, edge: Dictionary, head_s: float, direction: int, ahead: float) -> Array[Vector3]:
	var result: Array[Vector3]=[]
	if ahead<=0 or not edge.has("chainage_start") or not route.has("chainage") or route.chainage.size()<2:return result
	var start:=lerpf(edge.chainage_start,edge.chainage_end,clampf(head_s/maxf(.001,edge.length),0,1))
	var travel:=signf(float(edge.chainage_end)-float(edge.chainage_start))*direction
	if travel==0:return result
	var last:=start
	# Each line has its own chainage axis: stay on this one...
	var low: float=float(route.chainage[0]);var high: float=float(route.chainage[-1])
	var split: int=int(route.get("line_start",0))
	var axis: Array=_axis_range(route,start)
	if not axis.is_empty():
		low=float(route.chainage[axis[0]]);high=float(route.chainage[axis[1]])
		if axis[0]>0:split=axis[0]
	elif split>0:
		if start>=float(route.chainage[split])-20000.0:low=float(route.chainage[split])
		else:high=float(route.chainage[split-1])
	for i in range(1,ceili(ahead/STEP)+1):
		var wanted: float=start+travel*minf(i*STEP,ahead)
		var next:=clampf(wanted,low,high)
		if absf(next-last)<1:
			# ...and where the second line ends at a junction, look on along the
			# coast line towards the station it joins.
			if split>0 and low>float(route.chainage[0]) and not route.get("frames",[]).is_empty() and route.frames[0].has("north") and low<float(route.frames[0].base)+float(route.frames[0].length):
				var frame: Dictionary=route.frames[0]
				var over: float=absf(wanted-next)
				result.append(position(route,(float(frame.south) if travel>0 else float(frame.north))+over))
				continue
			break
		result.append(position(route,next));last=next
	return result

## With further lines (route.axis_starts): the first and last alignment index of
## the axis a chainage lies on; [] for the coast and Kottayam lines alone.
static func _axis_range(route: Dictionary, s: float) -> Array:
	var starts: Array=route.get("axis_starts",[])
	if starts.is_empty():return []
	var k: int=preload("res://sim/line_frames.gd").slot(s)
	if k==0:return [0,int(starts[0][1])-1]
	for i in starts.size():
		if int(starts[i][0])==k:return [int(starts[i][1]),(int(starts[i+1][1]) if i+1<starts.size() else route.chainage.size())-1]
	return []
