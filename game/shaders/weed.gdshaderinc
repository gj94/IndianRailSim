// The wild plants beside the line (docs/track-edges.md; game/tree_models.gd gives a kind its dresses, weeds.json).
// One model stands for up to eight plants in one batch. Which one rides in the ratio of its two level scales
// (track_edges.gd DRESS). Every plant is also drawn in here and there, never out: its room to the track and the lines of sight hold.
#ifndef WEED_INC
#define WEED_INC
uniform float weed_warp = 1.0;
int weed_dress_of(mat4 model) { return int(clamp(round((length(model[2].xyz)/length(model[0].xyz)-.80)/.05),0.0,7.0)); }
vec3 weed_shape(vec3 v,float own) {
 float a=atan(v.z,v.x);float out_here=min(length(v.xz)*3.0,1.0);
 float in_by=.19-.11*sin(2.0*a+own*41.0)-.08*sin(3.0*a+own*67.0);
 float down=.10-.10*sin(a+own*83.0)*out_here;
 return vec3(v.xz*(1.0-in_by*weed_warp),v.y*(1.0-down*weed_warp)).xzy;
}
#endif
