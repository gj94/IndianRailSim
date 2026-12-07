extends RefCounted
## Mapped OSM `highway=steps` that climb to a raised footway or road deck
## (footway overbridges). Drawn as concrete stair flights with railings, from
## the deck end down to the ground. Steps between two ground points are left to
## the terrain, as before. Presentation only; the simulation never reads it.
const RISE_ANGLE:=deg_to_rad(36.0) # comfortable public stair pitch
const MAX_ANGLE:=deg_to_rad(42.0)  # steeper mapped flights fold into doglegs
const MIN_RISE:=1.5                # lower ends are ordinary sloping paths
const WIDTH:=1.8
const TREAD_RISE:=.18
const JOIN:=.35                    # metres: a deck end shares the step's end node

## Height of any profiled (raised) way at `p` (absolute plan metres), or -INF.
static func deck_height(profiles,p: Vector2,skip: String="") -> float:
	var best:=-INF
	for item in profiles.cells.get(Vector2i(floori(p.x/profiles.CELL),floori(p.y/profiles.CELL)),[]):
		if item.way==skip:continue
		var t:=clampf((p-item.a).dot(item.b-item.a)/maxf(.000001,item.a.distance_squared_to(item.b)),0,1)
		if p.distance_squared_to(item.a.lerp(item.b,t))<=JOIN*JOIN:
			best=maxf(best,lerpf(item.ya,item.yb,t))
	return best

## Stair flights as [top, bottom] 3D pairs (local metres) for one mapped line.
## `top`/`bottom` carry the end heights; `line` runs from the top end.
static func flights(line: Array[Vector3],top: float,bottom: float) -> Array:
	var rise:=top-bottom
	var run:=0.0
	for i in range(1,line.size()):run+=Vector2(line[i].x-line[i-1].x,line[i].z-line[i-1].z).length()
	var result:=[]
	if run>=rise/tan(MAX_ANGLE):
		# One flight along the mapped line, rising evenly with distance.
		var done:=0.0
		for i in range(1,line.size()):
			var length:=Vector2(line[i].x-line[i-1].x,line[i].z-line[i-1].z).length()
			if length<.01:continue
			var a:=line[i-1];var b:=line[i]
			a.y=lerpf(top,bottom,done/run);done+=length;b.y=lerpf(top,bottom,done/run)
			result.append([a,b])
		return result
	# Too short for its height (a stair tower mapped as a stub): fold the flight
	# into doglegs along the mapped direction, each turning on a landing.
	var start:=line[0];var finish:=line[-1]
	var axis:=Vector3(finish.x-start.x,0,finish.z-start.z)
	if axis.length_squared()<.01:axis=Vector3(1,0,0)
	axis=axis.normalized()
	var side:=axis.cross(Vector3.UP).normalized()*(WIDTH+.3)
	var needed:=rise/tan(RISE_ANGLE)
	var leg:=clampf(run,3.0,needed)
	var count:=ceili(needed/leg-.001)
	leg=needed/count
	var at:=start;at.y=top
	for k in count:
		var direction:=axis if k%2==0 else -axis
		var next:=at+direction*leg
		next.y=top-rise*(k+1)/count
		result.append([at,next])
		at=next+side
	return result

static func draw(c,feature: Dictionary) -> void:
	var profiles=c.geo.road_profiles
	if profiles==null:return
	var offset:=Vector2(c.origin.x,c.origin.z)
	for raw in c._lines(feature.geometry):
		if raw.size()<2:continue
		var line: Array[Vector3]=[]
		for q in raw:line.append(Vector3(q[0],0,q[1]))
		var ends:=[line[0],line[-1]]
		var heights:=[]
		var grounds:=[]
		for p: Vector3 in ends:
			var ground: float=c._ground(p.x,p.z)+.07
			grounds.append(ground)
			heights.append(maxf(ground,deck_height(profiles,Vector2(p.x,p.z)+offset,feature.id)))
		var top_index:=0 if heights[0]>=heights[1] else 1
		var top: float=heights[top_index]
		var bottom: float=heights[1-top_index]
		if top-bottom<MIN_RISE or top-grounds[top_index]<MIN_RISE:continue
		if not c._corridor(ends[top_index].x,ends[top_index].z):continue
		if top_index==1:line.reverse()
		var pieces:=flights(line,top,bottom)
		for i in pieces.size():
			_flight(c,pieces[i][0],pieces[i][1])
			if i<pieces.size()-1:_landing(c,pieces[i][1],pieces[i+1][0])

static func _flight(c,a: Vector3,b: Vector3) -> void:
	var plan:=Vector3(b.x-a.x,0,b.z-a.z)
	var length:=plan.length()
	if length<.05:return
	var along:=plan/length
	var basis:=Basis.looking_at(along)
	var rise:=a.y-b.y
	var count:=maxi(1,ceili(absf(rise)/TREAD_RISE))
	var tread:=length/count
	# Treads: each a block whose top is its step, down to the sloping waist.
	for k in count:
		var y:=a.y-rise*(k+1)/count
		var centre:=a+along*tread*(k+.5)
		centre.y=y-.12
		c.batch.box("concrete",centre,Vector3(WIDTH,.24,tread+.02),Color.WHITE,basis)
	# Sloping waist slab carrying the treads, so the flight is solid from below.
	var low:=Vector3.DOWN*.38
	c.batch.beam("concrete",a+low,b+low,WIDTH,Color.WHITE,.3)
	# Handrails on both sides, posts every few metres.
	var right:=along.cross(Vector3.UP)*(WIDTH*.5-.05)
	for s in [-1,1]:
		var ra: Vector3=a+right*s+Vector3.UP*.95;var rb: Vector3=b+right*s+Vector3.UP*.95
		c.batch.beam("metal",ra,rb,.05)
		var posts:=maxi(1,ceili(length/2.5))
		for k in posts+1:
			var p: Vector3=a.lerp(b,k/float(posts))+right*s
			c.batch.beam("metal",p,p+Vector3.UP*.95,.05)
	# A column under the low end of a raised flight (dogleg landings sit on it).
	var column_top:=b+low+Vector3.DOWN*.15
	var ground: float=c._ground(b.x,b.z)-.3
	if column_top.y-ground>.6:
		c.batch.box("concrete",Vector3(b.x,(column_top.y+ground)*.5,b.z),Vector3(.5,column_top.y-ground,.5),Color.WHITE,basis)

static func _landing(c,a: Vector3,b: Vector3) -> void:
	# Turning platform joining the foot of one dogleg flight to the next.
	var centre:=(a+b)*.5
	var across:=Vector3(b.x-a.x,0,b.z-a.z)
	var basis:=Basis.looking_at(across.normalized().cross(Vector3.UP)) if across.length_squared()>.01 else Basis.IDENTITY
	c.batch.box("concrete",centre+Vector3.DOWN*.15,Vector3(across.length()+WIDTH,.3,WIDTH),Color.WHITE,basis)
