// How much of the rain the crowns keep off the ground at a place (game/crown_shelter.gd, docs/trees.md "The earth under a
// crown"). `scene_xz` as weather_ground() takes it, `eye_xz` = CAMERA_POSITION_WORLD.xz.
//   1   dry under a full crown: the first rain stays in the leaves
//   0   open sky, or the crown lets through what falls on it
//  -1   the rain is over and the crown still drips
// Near the camera only: whole to 26 m, none from 42 m. No texture is read while everything is dry or farther off.
#ifndef CROWN_SHELTER_INC
#define CROWN_SHELTER_INC
global uniform sampler2D crown_shelter_map : filter_linear, repeat_disable, hint_default_black;
global uniform vec4 crown_shelter_frame;   // the map's corner in the scene, 1 / its size, how much a crown keeps off now
float crown_shelter(vec2 scene_xz, vec2 eye_xz) {
 if(crown_shelter_frame.w==0.0) return 0.0;
 vec2 away=scene_xz-eye_xz;float far=dot(away,away);
 if(far>1764.0) return 0.0;
 return textureLod(crown_shelter_map,(scene_xz-crown_shelter_frame.xy)*crown_shelter_frame.z,0.0).r*crown_shelter_frame.w*(1.0-smoothstep(676.0,1764.0,far));
}
#endif
