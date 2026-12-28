// The colour of standing rice by its stage (.07 planted out .. .90 cut), shared by the field
// (kerala_paddy.gdshader) and the rows standing on it (paddy_rice.gdshader): no border shows where
// the rows end. patch, grain: 0..1, thin and thick places, and the leaves' own grain.
#ifndef PADDY_CROP_INC
#define PADDY_CROP_INC
vec3 paddy_crop(float stage, float patch, float grain) {
 if (stage < .42) return mix(vec3(.038, .090, .018), vec3(.080, .150, .032), patch * .6 + grain * .4);
 if (stage < .70) return mix(vec3(.030, .072, .016), vec3(.064, .120, .026), patch * .6 + grain * .4);
 // Ripening: green-gold, never a flat yellow.
 float ripe = smoothstep(.70, .88, stage);
 vec3 green = mix(vec3(.060, .095, .022), vec3(.10, .13, .035), patch);
 vec3 gold = mix(vec3(.15, .135, .045), vec3(.21, .17, .065), patch * .6 + grain * .4);
 return mix(green, gold, ripe * mix(.6, 1.0, patch));
}
#endif
