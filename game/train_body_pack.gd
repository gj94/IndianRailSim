extends RefCounted
## How the water's MultiMesh instances carry where they are in their node's own frame, for the
## shaders' body frame (game/shaders/train_body_holes.gdshaderinc body_frame_from). On this
## renderer NODE_POSITION_WORLD inside a MultiMesh is each instance's own position, not the
## node's (found 9 December 2026: every drop was taken to be at the frame's origin, so holes,
## glass, lips and the far-side fade went wrong), and nothing else gives a shader the node's
## origin; so each instance carries its local position, packed into numbers it had spare.
##
## The falling water (game/shaders/train_body_fall.gdshader), INSTANCE_CUSTOM:
##   x = kind + 4 * round((local x + 20) * 500)   (kind 0..3; local x to 2 mm)
##   y = floor((local y + 2) * 1000) + seed * 0.999 (local y to 1 mm, the seed 0..1)
##   z = the neck's length (m), as before
##   w = local z (m)
## The drops (game/shaders/train_body_drop.gdshader): COLOR.b = the drop's way as an angle
## (atan2 of its up and along parts; was the two parts), COLOR.a = local z; INSTANCE_CUSTOM:
##   x = round((local x + 20) * 500) * 8 + the radius in mm (below 8)
##   y = local y (the stretch, which it held, is COLOR.g / (radius * Drops.VISUAL))
##   z, w as before (the seed with the side's slope; the path run).

static func fall_custom_x(kind: float, local_x: float) -> float:
	return kind + 4.0 * roundf((local_x + 20.0) * 500.0)

static func fall_custom_y(local_y: float, seed: float) -> float:
	return floorf((local_y + 2.0) * 1000.0) + clampf(seed, 0.0, 1.0) * 0.999

static func drop_custom_x(local_x: float, radius_m: float) -> float:
	return roundf((local_x + 20.0) * 500.0) * 8.0 + minf(radius_m * 1000.0, 7.99)

## The same unpacked, as the shaders do (for tests): [kind, local x], [local y, seed], [local x, radius m].
static func fall_unpack_x(v: float) -> Array:
	return [fposmod(v, 4.0), floorf(v / 4.0) / 500.0 - 20.0]

static func fall_unpack_y(v: float) -> Array:
	return [floorf(v) / 1000.0 - 2.0, (v - floorf(v)) / 0.999]

static func drop_unpack_x(v: float) -> Array:
	return [floorf(v / 8.0) / 500.0 - 20.0, fposmod(v, 8.0) / 1000.0]
