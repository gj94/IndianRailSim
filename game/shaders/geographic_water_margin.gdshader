shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The flood margins round open water's shores (game/geographic_water_surface.gd).
#define WATER_MARGIN
#include "res://game/shaders/geographic_water.gdshaderinc"
