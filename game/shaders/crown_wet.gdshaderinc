// A crown under cloud and in the rain (docs/trees.md "Under cloud and in the rain"): the models' leaves and fronds and the
// pictures of far trees. Under cloud all light comes from the whole sky. It gets into a crown between the leaves and through
// them; the sun's share (leaf_light.gdshaderinc) is gone, and shade on shade was nearly black. A wet leaf, waxy, is hardly
// darker than a dry one there; in full sun it is (land_leaf_albedo). `film` is the plant's (land_plant.gdshaderinc).
#ifndef CROWN_WET_INC
#define CROWN_WET_INC
#include "res://game/shaders/land_plant.gdshaderinc"
// game/crown_water.gd: x how far the sky has taken over from the sun, y how wet the leaves are, z how much water the crown
// holds, w how far it has run down the trunk. All 0 on a dry sunny day.
global uniform vec4 crown_weather;
// All of this is worked out a vertex at a time (a tree at a time for the pictures): a leaf's pixel is drawn many times over.
// How wet a leaf is: behind the ground's film (`land`, at the place), the open upper leaves first, one here and one there.
// Far off the ground water map alone says it: the crowns' own state is that at the camera.
float crown_leaf_wet(vec2 land,float open,float chance,float away) {
 if(land.x<=0.0) return 0.0;
 float here=clamp(crown_weather.y*2.1-chance*.55-(1.0-open)*.55,0.0,1.0)*smoothstep(0.0,.3,land.x);
 return away<150.0 ? here : mix(here,land.x,smoothstep(150.0,400.0,away));
}
float crown_chance(vec3 at) { vec3 c=floor(at*1.4);return fract(sin(dot(c,vec3(12.9898,78.233,39.425)))*43758.5453); }
float crown_shade(float film,float cloud) { return mix(mix(1.0,.74,film),mix(1.8,1.65,film),cloud); }
// From close by one looks in between the leaves: under cloud the light there comes in from every side, and the leaves deep
// inside (`open` low) are green, not black. Nothing beyond 100 m, where a crown is seen as a whole.
float crown_inner_light(float share,float open,float cloud,float away) { return share*cloud*(1.0-open)*(1.0-smoothstep(25.0,100.0,away)); }
// The pale sheen: the bright cloud on the upper leaves only. `up` the normal's share of up, `open` how free the leaf lies.
float crown_wet_specular(float gloss,float film,float cloud,float open,float up) {
 return mix(land_leaf_specular(gloss,film),.45,film*cloud*open*open*clamp(up*1.3-.2,0.0,1.0));
}
#endif
