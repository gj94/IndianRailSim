shader_type spatial;
// What of the new passengers is cut out: loose hair, lenses, and all of whoever is fading out (passenger_figure.gdshaderinc)
render_mode cull_disabled;
#define HAIR
#define CUTS
#include "res://game/shaders/passenger_figure.gdshaderinc"
