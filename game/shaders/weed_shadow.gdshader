shader_type spatial;
render_mode unshaded, cull_disabled;
// The shadow shape of a wild plant beside the line, drawn in as its leaves are (weed.gdshaderinc). Nothing of it is seen but its shadow.
#include "res://game/shaders/weed.gdshaderinc"
void vertex() { VERTEX=weed_shape(VERTEX,INSTANCE_CUSTOM.x); }
void fragment() { ALBEDO=vec3(0.0); }
