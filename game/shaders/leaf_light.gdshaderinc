// How the sun lights a leaf of the trees built by tools/blender/trees (docs/trees.md "Light").
// A leaf lets about as much light through as it throws back, yellower. Godot's own BACKLIGHT cannot say so in the
// shade: it goes with the shadow map, so a leaf behind another got nothing of the sun and a crown was black below.
// Inside a real crown the light goes from leaf to leaf: `crown_glow` is that share of the sun, where the shadow map says none.
// BACKLIGHT holds the share that passes (the renderer multiplies all of it by ALBEDO afterwards: no colour in it).
#ifndef LEAF_LIGHT_INC
#define LEAF_LIGHT_INC
uniform float crown_glow = .23;
uniform float crown_forward = 4.5;
varying float leaf_open; // how open to the sky the place is, 0..1
const vec3 LEAF_THROUGH = vec3(1.12,1.10,.55);
void light() {
 float facing=dot(NORMAL,LIGHT);
 vec3 lit=(vec3(max(facing,0.0))+BACKLIGHT*max(-facing,0.0))*ATTENUATION;
 // Leaves send most of what comes through them straight on: against the sun a crown glows towards the eye.
 // (Less with the sun straight behind: there the crown is thickest between the two.)
 float against=max(-dot(VIEW,LIGHT),0.0);
 if(LIGHT_IS_DIRECTIONAL) lit+=vec3(1.0,1.12,.55)*crown_glow*(1.0+crown_forward*against*(1.0-.45*against))*(1.0-ATTENUATION)*mix(.55,1.0,leaf_open)*(.8+.2*facing);
 DIFFUSE_LIGHT+=lit*LIGHT_COLOR/PI;
 // GGX, short: a leaf's cuticle. Half of what a flat leaf would throw back: these are cupped and ribbed, and with the sun behind
 // the camera whole boughs were pale grey, like dead leaves.
 float nh=max(dot(NORMAL,normalize(LIGHT+VIEW)),0.0);
 float a=ROUGHNESS*ROUGHNESS;
 float d=a/(nh*nh*(a*a-1.0)+1.0);
 SPECULAR_LIGHT+=d*d/PI*.01*SPECULAR_AMOUNT*max(facing,0.0)*ATTENUATION*LIGHT_COLOR;
}
#endif
