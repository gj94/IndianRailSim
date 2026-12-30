shader_type spatial;
// The new passengers on foot along the roads (game/road_life.gd), heads and outfits alike: the traffic's steps are ten a second, and
// between them whoever walks is carried on (ROAD in passenger_figure.gdshaderinc).
render_mode cull_back;
#define HAIR
#define ROAD
#include "res://game/shaders/passenger_figure.gdshaderinc"
