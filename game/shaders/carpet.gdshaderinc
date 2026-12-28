// The closed verge's own surface (docs/ground-as-it-is.md): a layer of creepers and weeds, one of
// grass and one of fallen leaves, photographed from modelled plants (tools/blender/scenery_carpet.py,
// 3.2 m square). The ground (geographic_ground.gdshaderinc), the raised carpet (verge_carpet.gdshader)
// and the plants on it (verge_growth.gdshader) take their colour from here, so none has a border.
// All coordinates are rebased world metres: the origin moves by 1024 m, and every period divides it.
#ifndef CARPET_INC
#define CARPET_INC
uniform sampler2D carpet_leaf : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D carpet_leaf_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D carpet_grass : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D carpet_grass_n : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
const float CARPET_TILE = 2.56; // (drawn at four fifths: Kerala's creepers have leaves of 4-6 cm)
// The broad noises of the land, periods 256, 46.5, 9.5 m (of macro_noise).
float carpet_broad(sampler2D noise, vec2 xz) { return textureLod(noise, xz / 256.0, 0.0).r; }
float carpet_patches(sampler2D noise, vec2 xz) { return textureLod(noise, xz / 46.545455 + vec2(.31, .72), 0.0).r; }
// Stretches of 10 to 20 m (period 78.8 m).
float carpet_age(sampler2D noise, vec2 xz) { return textureLod(noise, xz / 78.769231 + vec2(.17, .43), 0.0).r; }
// How one stretch differs from the next over 10 to 40 m: dark blue-green creeper, fresh green, pale seeding
// grass, brown where it has been cut or has died off. Measured against the user's own film: the verge there
// has red .83 to .89 and blue .53 to .61 of its green (sRGB).
vec3 carpet_tone(float broad, float patches, float age) {
 vec3 t = mix(vec3(.60, .70, .86), vec3(.98, .92, 1.02), smoothstep(.30, .62, patches * .55 + age * .45));
 t = mix(t, vec3(1.22, 1.06, 1.42), smoothstep(.58, .74, age) * .8);
 t = mix(t, vec3(1.16, .78, .98), smoothstep(.42, .28, age) * smoothstep(.40, .60, patches) * .85);
 return t * mix(.82, 1.08, smoothstep(.25, .75, broad));
}
// Clumps of a hand to a metre, lighter crowns and darker hollows between: a closed growth is never one
// even green. fine, detail: macro_noise at periods 3.2 and 9.5 m.
float carpet_clump(float fine, float detail) { return mix(.60, 1.16, smoothstep(.34, .66, fine * .62 + detail * .38)); }
// Green to straw: k 0 creepers, .5 grass, 1 dead grass.
vec3 carpet_dry(vec3 c, float k) {
 float s = clamp(k * 2.0 - 1.0, 0.0, 1.0);
 float l = dot(c, vec3(.299, .587, .114));
 return mix(c, vec3(.52, .405, .20) * (l / (l + .20)), s * .94);
}
// Where the picture lies on a slope: from above, on a steep face from the side, or its leaves would be
// drawn out into streaks. p the place, n its normal in the world, wobble breaks the seam.
vec2 carpet_at(vec3 p, vec3 n, float wobble) {
 if (n.y > .74 + wobble) return p.xz;
 return abs(n.x) > abs(n.z) ? vec2(p.z, p.y) : p.xy;
}
// The growth from above at a place: colour, and its height (0..1) in a; `n` its normal, xy only.
// The leaves on top stand in the light, dark lies between them: a depth, not a print (each picture's mean stays).
// gx, gy: the derivatives of xz (it is read inside branches).
vec4 carpet_growth(vec2 xz, vec2 gx, vec2 gy, float k, out vec2 n) {
 // From 3 to 6 cm a pixel on a leaf is smaller than one: its normals are even, and not read.
 float near = 1.0 - smoothstep(.03, .06, max(length(gx), length(gy)));
 vec2 uv = xz / CARPET_TILE; gx /= CARPET_TILE; gy /= CARPET_TILE;
 float g = clamp(k * 2.0, 0.0, 1.0);
 vec4 c = vec4(0.0), l = vec4(0.0); n = vec2(0.0);
 // The taller plant covers the other. Below .13 it can only be the leaf, above .78 only the grass.
 vec2 uv2, gx2, gy2;
 if (g > .13) { // (turned and a little larger, so the two never repeat together)
  uv2 = vec2(uv.y, -uv.x) + vec2(.37, .11); gx2 = vec2(gx.y, -gx.x); gy2 = vec2(gy.y, -gy.x);
  c = textureGrad(carpet_grass, uv2, gx2, gy2);
  c.a = c.a * 1.6; c.rgb *= mix(.46, 1.28, smoothstep(.12, .62, c.a));
 }
 if (g < .78) {
  l = textureGrad(carpet_leaf, uv, gx, gy); l.rgb *= mix(.36, 1.22, smoothstep(.25, .82, l.a));
 }
 float t = g <= .13 ? 0.0 : (g >= .78 ? 1.0 : smoothstep(-.22, .22, (c.a * .55 + g * 1.5) - (l.a * .6 + (1.0 - g) * 1.5)));
 c = mix(l, c, t);
 if (near > 0.0) {
  if (t < .5) n = (textureGrad(carpet_leaf_n, uv, gx, gy).xy * 2.0 - 1.0) * near * (1.0 - t);
  else { vec2 m = textureGrad(carpet_grass_n, uv2, gx2, gy2).xy * 2.0 - 1.0; n = vec2(m.y, -m.x) * near * t; }
 }
 c.rgb = carpet_dry(c.rgb, k);
 return c;
}
// The earth side drain about 7 m out (as the ground draws it): 0 its banks .. 1 its middle.
float carpet_drain(float r, float broad, float patches, float detail, float tuft, float side) {
 float walk = mix(patches, 1.0 - patches * .55 - broad * .45, side) + (detail - .5) * .25;
 float w = mix(.26, .66, tuft * .6 + detail * .4);
 float c = 7.0 + (broad - .5) * 1.6 + (patches - .5) * 1.3;
 return (1.0 - smoothstep(w * .45, w, abs(r - c))) * smoothstep(.30, .42, walk * .6 + patches * .4);
}
#endif
