shader_type spatial;
// The new passengers' heads: skin, eyes, the closed part of the hair; nothing is cut out (passenger_figure.gdshaderinc)
render_mode cull_back;
#define HAIR
#include "res://game/shaders/passenger_figure.gdshaderinc"
