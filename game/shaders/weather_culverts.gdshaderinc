// CULVERTS NEAR THE CAMERA (9 Dec 2026, the WATER work; game/weather_water_culverts.gd keeps them,
// game/weather_water.gd publishes the 12 mouths nearest the camera twice a second).
// Rows 3 and 4 of the global `weather_lights` (game/weather_reflections.gd set_row; one sampler
// fewer on every material than a texture of its own):
//   row 3, column i: xyz the mouth (scene coordinates, rebased: x, the ground height there, z),
//                    w the drop from the rail top to that ground (m); w <= 0 ends the list
//   row 4, column i: xy the way water leaves the mouth (unit, scene x z: away from the line at
//                    the outlet, towards the culvert at the inlet), z 1 the outlet (lower mouth),
//                    0 the inlet
// int culvert_count()                 how many are in the list
// vec4 culvert_mouth(int i), vec4 culvert_way(int i)   the two texels
// float culvert_near(vec2 scene_xz, out int which)     metres to the nearest mouth (1e6 none)
// A side drain ending at a culvert: run it to the inlet's mouth; the outfall stream (the water
// shader, KIND_STREAM) leaves the outlet along its way.
#ifndef WEATHER_CULVERTS_INC
#define WEATHER_CULVERTS_INC
#include "res://game/shaders/weather_wet.gdshaderinc"
const int CULVERTS = 12;
vec4 culvert_mouth(int i) { return texelFetch(weather_lights, ivec2(i, 3), 0); }
vec4 culvert_way(int i) { return texelFetch(weather_lights, ivec2(i, 4), 0); }
int culvert_count() {
 for (int i = 0; i < CULVERTS; i++) { if (culvert_mouth(i).w <= 0.0) return i; }
 return CULVERTS;
}
float culvert_near(vec2 xz, out int which) {
 float best = 1e6; which = -1;
 for (int i = 0; i < CULVERTS; i++) {
  vec4 m = culvert_mouth(i);
  if (m.w <= 0.0) break;
  float d = distance(xz, m.xz);
  if (d < best) { best = d; which = i; }
 }
 return best;
}
#endif
