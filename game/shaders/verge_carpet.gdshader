shader_type spatial;
render_mode world_vertex_coords, diffuse_burley;
// The raised carpet of weeds beside the line (docs/ground-as-it-is.md, game/verge_carpet.gd): 2 m squares
// lying on the drawn ground, lifted by the height of what grows there. It is closed and opaque, so it
// costs no overdraw and hides the ground's own shading. Where nothing grows, and beyond FADE, it lies
// under the ground, which has the same look: no edge, no pop.
// COLOR: the ground's height at the four corners (00, 10, 11, 01) over the instance's origin.
// INSTANCE_CUSTOM: for the same corners cover (cm) + 128 * kind (0..63) + 8192 * r (5 cm).
uniform sampler2D macro_noise : filter_linear, repeat_enable;
#include "res://game/shaders/carpet.gdshaderinc"
#include "res://game/shaders/land_wet.gdshaderinc"
#include "res://game/shaders/crown_shelter.gdshaderinc"
#include "res://game/shaders/verge_ground.gdshaderinc"
const float CELL = 2.0;
const vec2 FADE = vec2(100.0, 145.0);
varying vec3 at;       // xz the place, y the growth's height over the ground here (m)
varying vec3 kind;     // x k, y broad, z patches
varying float world_y;
varying vec3 tone;
varying vec3 lie;      // the ground's own slope
varying float deep;    // 1 on the crowns of the growth .. 0 in its hollows
varying vec2 plant_wet;
varying vec2 ditch;    // x the side drain, 0 banks .. 1 its bed, y metres across the line
varying vec4 pool;     // the water standing here: x its depth over the ground (m, below 0 dry), y its supply, z the rain, w the soaked soil
vec3 corner(float v) { // cover m, k, r
 float r = floor(v / 8192.0); v -= r * 8192.0;
 float k = floor(v / 128.0);
 return vec3((v - k * 128.0) * .01, k / 63.0, r * .05);
}
// The lie of the growth: mounds of a metre or two, and leaves' own height at a coarse mip.
float mounds(vec2 xz) {
 float a = textureLod(macro_noise, xz / 9.481481 + vec2(.13, .57), 0.0).r;
 float b = textureLod(macro_noise, xz / 3.2 + vec2(.61, .07), 1.0).r;
 float c = textureLod(carpet_leaf, xz / CARPET_TILE, 5.5).a;
 return smoothstep(.25, .75, a) * .34 + smoothstep(.24, .76, b) * .24 + c * .42;
}
void vertex() {
 vec3 o = MODEL_MATRIX[3].xyz;
 vec2 f = VERTEX.xz - o.xz; // 0..2 (the instance is not turned or scaled)
 f = clamp(f / CELL, vec2(0.0), vec2(1.0));
 vec4 h = COLOR;
 // The ground's own two triangles: the flatter diagonal.
 float y;
 if (abs(h.y - h.w) < abs(h.x - h.z) - .001) {
  y = f.x + f.y < 1.0 ? h.x + (h.y - h.x) * f.x + (h.w - h.x) * f.y : h.z + (h.w - h.z) * (1.0 - f.x) + (h.y - h.z) * (1.0 - f.y);
 } else {
  y = f.x > f.y ? h.x + (h.y - h.x) * f.x + (h.z - h.y) * f.y : h.x + (h.w - h.x) * f.y + (h.z - h.w) * f.x;
 }
 vec3 c0 = corner(INSTANCE_CUSTOM.x), c1 = corner(INSTANCE_CUSTOM.y), c2 = corner(INSTANCE_CUSTOM.z), c3 = corner(INSTANCE_CUSTOM.w);
 vec3 c = mix(mix(c0, c1, f.x), mix(c3, c2, f.x), f.y);
 vec3 slope = normalize(vec3(-mix(h.y - h.x, h.z - h.w, f.y), CELL, -mix(h.w - h.x, h.z - h.y, f.x)));
 vec2 xz = o.xz + f * CELL;
 float broad = carpet_broad(macro_noise, xz), patches = carpet_patches(macro_noise, xz);
 float detail = textureLod(macro_noise, xz / 9.481481, 0.0).r;
 tone = carpet_tone(broad, patches, carpet_age(macro_noise, xz)) * mix(1.0, carpet_clump(textureLod(macro_noise, xz / 3.2 + vec2(.61, .07), 0.0).r, detail), .7);
 float tuft = textureLod(macro_noise, xz / 2.694737 + vec2(.27, .51), 0.0).r;
 float eye = distance(xz, CAMERA_POSITION_WORLD.xz);
 // The drain stays open: its banks are bare for the water in it.
 float drain = max(carpet_drain(c.z, broad, patches, detail, tuft, 0.0), carpet_drain(c.z, broad, patches, detail, tuft, 1.0));
 // The carpet goes down into it and lies thin on its bed, so its edge is leaves, never a cut line;
 // it is fuller on the lip, where the plants have the water and lean over it.
 float grown = c.x * (1.0 + .35 * smoothstep(.0, .12, drain)) * (1.0 - smoothstep(FADE.x, FADE.y, eye));
 // Its edge wanders between the squares' points.
 grown = max(0.0, grown - (1.0 - smoothstep(.0, .30, grown)) * smoothstep(.35, .7, tuft * .5 + detail * .5) * .16);
 drain *= smoothstep(.10, .22, grown);
 float full = grown;
 grown *= 1.0 - .95 * smoothstep(.05, .62, drain);
 // Grass lies lower and more even than creepers.
 float m = mounds(xz);
 float lift = grown * mix(m * 1.35, .35 + m * .6, clamp(c.y * 2.0, 0.0, 1.0));
 const float D = .3;
 vec2 dm = vec2(mounds(xz + vec2(D, 0.0)) - m, mounds(xz + vec2(0.0, D)) - m) * grown * .8 / D;
 vec3 n = normalize(slope + vec3(-dm.x, 0.0, -dm.y));
 // Under the ground where there is nothing: an edge is where it comes up through it.
 float up = lift + .025 * drain - .07 * (1.0 - smoothstep(.05, .16, full));
 // After long rain the low places stand under water (docs/wet-weather.md): the carpet lies on its
 // level there, and what grows higher stands out of it. Never on a slope, and going out at the edge.
 pool = vec4(-1.0, 0.0, 0.0, 0.0);
 ditch = vec2(drain, c.z);
 float crown = land_weather_on() ? crown_shelter(xz, CAMERA_POSITION_WORLD.xz) : 0.0;
 if (land_weather_on() && eye < FADE.y) {
  vec4 gw = land_under_crown(land_water(xz), crown);
  pool.w = gw.y;
  if (gw.z > .05 && slope.y > .97) {
   vec2 map_xz = xz + weather_water.zw;
   float hollow = verge_noise(map_xz, 58.0, 11) * .7 + verge_noise(map_xz, 17.0, 12) * .3;
   float low = land_verge_gather(broad, hollow, c.z, weather_land_raw(xz).x);
   float d = land_pool_depth(land_puddle_level(xz, low), gw.z) - (1.0 - smoothstep(.97, .99, slope.y)) * .2;
   // (Its shore uneven at a finer scale as well: the level alone ran in even round bays.)
   d += ((tuft - .5) * .09 + (detail - .5) * .05) * (1.0 - smoothstep(.10, .22, d));
   // What is soft goes under or lies on the water; grass and stems (verge_growth) stand out of it.
   lift *= 1.0 - .88 * smoothstep(.0, .12, d);
   // The drain takes the land's runoff within minutes, and its water stays below the banks.
   float fill = clamp(max(gw.z * 1.35 - .12, (gw.w - .15) * smoothstep(.05, .4, gw.y) * 1.1 + gw.z * .5), 0.0, 1.0);
   d = max(d, mix(-.12, .10, sqrt(fill)) - (1.0 - smoothstep(.0, .35, drain)) * .5);
   pool.xyz = vec3(d, gw.z, gw.w);
   // The water lies level with its shore, a finger over the drawn ground; the growth sinks into it by
   // the depth. (Raised by the depth, a pool stood up in the middle like a dune.)
   if (full > .06 && d > -.10) up = mix(up, max(lift - max(d, 0.0), 0.0) + .025, smoothstep(-.10, .0, d));
  }
 }
 VERTEX = vec3(xz.x, o.y + y, xz.y) + normalize(slope + vec3(0.0, .6, 0.0)) * up;
 NORMAL = n; lie = slope; world_y = VERTEX.y;
 at = vec3(xz.x, lift, xz.y); // (y: the growth's height, also where water covers it)
 kind = vec3(c.y, broad, patches);
 deep = clamp(m * 1.25 - .1, 0.0, 1.0) * smoothstep(.03, .2, grown) + (1.0 - smoothstep(.03, .2, grown));
 plant_wet = land_plant_wet(vec3(xz.x, 0.0, xz.y)) * (1.0 - max(crown, 0.0));
}
void fragment() {
 vec2 n;
 vec3 p = vec3(at.x, world_y, at.z);
 vec3 px = dFdx(p), py = dFdy(p);
 vec3 face = normalize(lie);
 float wobble = (kind.z - .5) * .15;
 vec2 q = carpet_at(p, face, wobble);
 bool steep = face.y <= .74 + wobble, east = abs(face.x) > abs(face.z);
 // (Far enough under water that no leaf reaches out of it, the growth's textures are not read.)
 vec4 c = vec4(.05, .05, .03, .42); n = vec2(0.0);
 if (pool.x - at.y < .10) c = carpet_growth(q, steep ? (east ? px.zy : px.xy) : px.xz, steep ? (east ? py.zy : py.xy) : py.xz, kind.x, n);
 vec3 col = c.rgb * tone;
 col *= mix(.62, 1.10, deep);
 // The drain's bed: dark damp earth and litter between what little grows there.
 float bed = smoothstep(.30, .62, ditch.x * 1.25 - c.a * .55 + (kind.z - .5) * .3);
 // Soaked, it and the foot of its banks stay dark for hours: the wet mark the falling water leaves.
 float soaked = smoothstep(.10, .45, pool.w);
 col = mix(col, vec3(.105, .072, .046) * mix(.7, 1.25, c.a) * mix(1.0, .55, soaked), bed * .9);
 col *= 1.0 - .30 * soaked * smoothstep(.12, .45, ditch.x) * (1.0 - bed);
 ALBEDO = col;
 vec3 up = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
 up = normalize(up + (steep ? (east ? vec3(0.0, -n.y, n.x) : vec3(n.x, -n.y, 0.0)) : vec3(n.x, 0.0, -n.y)) * .8);
 NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
 AO = mix(.45, 1.0, deep) * mix(.7, 1.0, smoothstep(.1, .6, c.a));
 AO_LIGHT_AFFECT = .25;
 ROUGHNESS = .82; SPECULAR = .22;
 BACKLIGHT = col * .22 * (1.0 - bed);
 if (plant_wet.x > 0.0) {
  ALBEDO = land_leaf_albedo(ALBEDO, plant_wet.x);
  ROUGHNESS = land_leaf_roughness(ROUGHNESS, plant_wet.x);
  SPECULAR = land_leaf_specular(SPECULAR, plant_wet.x);
 }
 if (pool.x > -.10) {
  // Brown water with leaves and blades out of it: what stands higher than its level shows.
  float under = pool.x - at.y - (c.a - .42) * .13;
  float shore = smoothstep(-.09, .0, under);
  float w = smoothstep(-.008, .022, under);
  ALBEDO *= mix(1.0, .58, shore);
  ALBEDO = mix(ALBEDO, land_muddy_water(0.0) * mix(.75, .42, smoothstep(.0, .10, under)), w * .92);
  ROUGHNESS = mix(ROUGHNESS, .04 + .05 * pool.z, w);
  SPECULAR = mix(SPECULAR, land_pool_mirror(at.xz, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).y, length(VERTEX)), w);
  AO = mix(AO, wet_puddle_ambient(1.0), w);
  BACKLIGHT *= 1.0 - w;
  if (w > .02) {
   float footprint = length(px.xz) + length(py.xz);
   vec2 tilt = land_pool_air(at.xz, TIME, length(VERTEX));
   if (footprint < .05) tilt += wet_ripples_at(at.xz, pool.z, TIME, footprint);
   // The drain's water runs along the line: long streaks that move.
   if (ditch.x > .2 && weather_detail >= 1.0 && footprint < .12) {
    vec2 g = vec2(dFdx(ditch.y), dFdy(ditch.y));
    float len = abs(px.x * g.y - py.x * g.x) > abs(px.z * g.y - py.z * g.x) ? at.x : at.z;
    float f = wet_noise(vec2(ditch.y * 7.0, len * 1.3 - TIME * 1.1)) - wet_noise(vec2(ditch.y * 7.0 + .7, len * 1.3 - TIME * 1.1));
    tilt += vec2(f, f) * .16 * pool.y;
   }
   NORMAL = normalize(mix(NORMAL, wet_water_normal(tilt, VIEW_MATRIX), w));
  }
 }
}
