shader_type spatial;
// The new passengers as people beside the line (game/line_life.gd): heads and outfits alike, moved by line_people.gdshaderinc.
render_mode cull_back;
#define HAIR
#define LINE
#include "res://game/shaders/passenger_figure.gdshaderinc"
