// The verge's fields (agent verge, docs/verge-scenery.md): the same functions of the
// absolute map position as game/verge_growth.gd hash01 / noise / fields, so the ground under
// the growth and the growth itself agree on where it is wet, dry, cleared and trodden.
#ifndef VERGE_GROUND_INC
#define VERGE_GROUND_INC
float verge_hash(int ix, int iz, int salt) {
 uint h = (uint(ix) * 0x27d4eb2du) ^ (uint(iz) * 0x165667b1u) ^ (uint(salt) * 0x9E3779B1u);
 h ^= h >> 15u; h *= 0x2c1b3c6du;
 h ^= h >> 12u; h *= 0x297a2d39u;
 h ^= h >> 15u;
 return float(h) / 4294967295.0;
}
float verge_noise(vec2 xz, float scale, int salt) {
 vec2 u = xz / scale;
 vec2 i = floor(u);
 vec2 f = u - i;
 f = f * f * (3.0 - 2.0 * f);
 int ix = int(i.x), iz = int(i.y);
 float a = verge_hash(ix, iz, salt), b = verge_hash(ix + 1, iz, salt);
 float c = verge_hash(ix, iz + 1, salt), d = verge_hash(ix + 1, iz + 1, salt);
 return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
// x wet, y dry, z cleared, w vigour (verge_growth.gd fields).
vec4 verge_fields(vec2 xz) {
 float wet = verge_noise(xz, 58.0, 11) * .7 + verge_noise(xz, 17.0, 12) * .3;
 float dry = verge_noise(xz, 93.0, 21) * .75 + verge_noise(xz, 23.0, 22) * .25;
 float cleared = verge_noise(xz, 37.0, 31) * .65 + verge_noise(xz, 11.0, 32) * .35;
 float vigour = verge_noise(xz, 29.0, 41);
 return vec4(wet, dry, cleared, vigour);
}
// The ground's cheaper reading of the same fields (no vigour; dry from its broad octave).
vec4 verge_ground_fields(vec2 xz) {
 float wet = verge_noise(xz, 58.0, 11) * .7 + verge_noise(xz, 17.0, 12) * .3;
 float dry = verge_noise(xz, 93.0, 21) * .75 + .125;
 float cleared = verge_noise(xz, 37.0, 31) * .65 + verge_noise(xz, 11.0, 32) * .35;
 return vec4(wet, dry, cleared, .5);
}
// Irregular gaps in the growth (verge_growth.gd gap_at): dark soil and litter show there.
float verge_gap(vec2 xz) { return smoothstep(.62, .80, verge_noise(xz, 6.5, 71)); }
// How wide the trodden cess path is here, metres beyond the cess shoulder (3.25 m from
// the outer track's centre): verge_growth.gd path_width.
float verge_path_width(vec2 xz) {
 float walk = verge_noise(xz, 31.0, 51) * .75 + verge_noise(xz, 7.0, 52) * .25;
 return mix(.10, 1.7, smoothstep(.48, .78, walk));
}
// What grows: 0 creepers and broad weeds, .5 grass, 1 dead grass (verge_growth.gd kind_at).
float verge_kind(vec2 xz, vec4 f, float dry) {
 float g = smoothstep(.40, .62, verge_noise(xz, 19.0, 81) - .12 * smoothstep(.55, .75, f.x));
 float k = g * .5 + smoothstep(.62, .84, f.y) * .22;
 return clamp(max(k, smoothstep(.10, .62, dry) * .98) - .18 * smoothstep(.5, .75, f.x) * dry, 0.0, 1.0);
}
#endif
