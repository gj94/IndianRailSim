shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Open water (docs/wet-weather.md "Rivers, backwaters and the sea"): geographic_water.gdshaderinc.
#include "res://game/shaders/geographic_water.gdshaderinc"
