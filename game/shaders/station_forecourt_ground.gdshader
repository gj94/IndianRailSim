// The ground round a station (game/station_forecourt.gd, docs/station-forecourt.md): a thin
// draped skin over the terrain where the scenery keeps out of the station site, in place of
// the lawn. Per vertex: COLOR r tar, g packed red earth and gravel, b weeds and rank grass,
// a a concrete apron; UV absolute map metres (mod 4096, so patterns never move); UV2.x how
// much of the skin covers the ground (its edge breaks up into the lawn), UV2.y a seed.
// Tar with worn, crumbling edges, repair patches and potholes that hold water; red earth
// with gravel, tyre-darkened lanes and oil stains where vehicles stand; weeds dark and
// clumped; concrete in slabs. In the rain it darkens, the potholes and hollows fill.
shader_type spatial;
render_mode diffuse_burley;
#include "res://game/shaders/land_wet.gdshaderinc"
uniform sampler2D soil_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_pos;

float fc_hash(vec2 p) {
 // Integer lattice hash (exact in 32 bits: no sine precision trouble at large coordinates).
 uvec2 q = uvec2(ivec2(mod(p, 4096.0)));
 uint h = q.x * 1597334677u ^ q.y * 3812015801u;
 h = (h ^ (h >> 16u)) * 2246822519u;
 h ^= h >> 13u;
 return float(h & 16777215u) / 16777215.0;
}
float fc_noise(vec2 p) {
 vec2 i = floor(p), f = fract(p);
 f = f * f * (3.0 - 2.0 * f);
 return mix(mix(fc_hash(i), fc_hash(i + vec2(1.0, 0.0)), f.x), mix(fc_hash(i + vec2(0.0, 1.0)), fc_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
 // Drawn a hair nearer the eye than the terrain it lies on (no fighting with the ground's
 // own triangles): 0.12 % of the distance, 2.4 mm at 2 m, 12 cm at 100 m.
 vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
 view.xyz *= .9988;
 POSITION = PROJECTION_MATRIX * view;
}

// The time by way of a function: read in fragment() or vertex() itself, the engine takes everything drawn with this for
// moving, and every lamp with a shadow in whose reach it lies draws that shadow anew in every frame (docs/performance.md).
float clock_now() { return TIME; }
void fragment() {
 vec2 p = UV;
 vec2 dx = dFdx(world_pos.xz), dy = dFdy(world_pos.xz);
 float footprint = length(dx) + length(dy);
 float broad = fc_noise(p * .11 + UV2.y * 17.0);
 float mid = fc_noise(p * .47 + 3.1);
 float fine = fc_noise(p * 2.3 + 7.7);
 // The skin's edge: ragged, never a ruled line against the lawn.
 float cover = UV2.x;
 if (cover < .999 && cover * 1.35 - .2 < mid * .55 + fine * .45) discard;
 vec4 w = COLOR;
 // Tar crumbles at its edges into gravel and earth; concrete chips; weeds come in drifts.
 float tar = w.r * smoothstep(.30, .55, w.r + (mid - .5) * .55 + (fine - .5) * .25);
 float concrete = w.a * smoothstep(.25, .50, w.a + (fine - .5) * .25);
 float weeds = w.b * smoothstep(.25, .62, w.b + (broad - .5) * .5 + (mid - .5) * .35);
 weeds *= 1.0 - max(tar, concrete);
 // Packed red earth: the laterite soil, browned and trodden, gravel scattered in it,
 // darker lanes where wheels run, oil stains where vehicles stand.
 vec3 soil = texture(soil_albedo, p * .31).rgb;
 float lum = dot(soil, vec3(.3, .59, .11));
 // The laterite texture's pale pebbles read as white tiles at this scale: take only its grain,
 // on a packed red-brown earth colour.
 float grain = clamp(lum / .22, .70, 1.20);
 vec3 earth = vec3(.150, .082, .052) * grain * mix(.80, 1.12, broad) * mix(.90, 1.06, fine);
 // Gravel: soft grey-brown grit in patches (no hard-edged cells: they read as white tiles).
 float stones = smoothstep(.62, .82, fc_noise(p * 5.3 + 3.0)) * smoothstep(.40, .65, fc_noise(p * .9 + 11.0));
 earth = mix(earth, vec3(.17, .15, .13) * mix(.85, 1.15, fine), stones * .45 + w.g * .12 * smoothstep(.55, .8, mid));
 float lanes = smoothstep(.58, .74, fc_noise(p * vec2(.9, .25) + 5.0));
 earth *= mix(1.0, .74, lanes * w.g);
 float oil = smoothstep(.83, .90, fc_noise(p * .8 + 21.0)) * w.g;
 earth = mix(earth, vec3(.05, .045, .04), oil * .75);
 // Tar: faded grey-black, patched, potholed.
 vec3 asphalt = texture(asphalt_albedo, p * .22).rgb;
 asphalt = mix(asphalt, vec3(dot(asphalt, vec3(.3, .59, .11))), .5) * vec3(.80, .80, .82);
 float patch = smoothstep(.62, .68, fc_noise(p * .35 + 31.0));
 asphalt *= mix(1.0, .62, patch);
 asphalt *= mix(.88, 1.10, broad);
 float pothole = smoothstep(.73, .79, fc_noise(p * .62 + 41.0)) * tar;
 vec3 hole = mix(earth, vec3(.30, .28, .25), .5) * .62;
 asphalt = mix(asphalt, hole, smoothstep(.0, .3, pothole));
 // Crumbled edge: a ring of loose chips and dark earth where the tar gives out.
 float crumble = (1.0 - smoothstep(.0, .25, abs(tar - .5))) * w.r;
 // Concrete apron in slabs with dark joints, stained.
 vec2 slab = fract(p / vec2(1.8, 1.2));
 float joint = max(1.0 - smoothstep(.0, .025, min(slab.x, 1.0 - slab.x)), 1.0 - smoothstep(.0, .035, min(slab.y, 1.0 - slab.y)));
 vec3 cement = vec3(.30, .29, .27) * mix(.82, 1.06, mid) * mix(1.0, .55, joint);
 cement = mix(cement, cement * vec3(.75, .78, .70), smoothstep(.6, .9, fine) * .5);
 // Weeds and rank grass on the ground: dark, clumped, yellowing in drifts.
 vec3 grass = texture(grass_albedo, p * .29).rgb;
 vec3 rank = mix(vec3(dot(grass, vec3(.3, .59, .11))), grass, .75) * vec3(.46, .60, .32);
 rank = mix(rank, rank * vec3(1.18, 1.0, .62), smoothstep(.60, .90, broad) * .35);
 rank *= mix(.55, 1.08, smoothstep(.3, .7, fine * .6 + mid * .4));
 vec3 albedo = earth;
 albedo = mix(albedo, asphalt, tar);
 albedo = mix(albedo, albedo * .8 + vec3(.02), crumble * .6);
 albedo = mix(albedo, cement, concrete);
 albedo = mix(albedo, rank, weeds);
 ALBEDO = albedo;
 vec3 nm_soil = texture(soil_normal, p * .31).rgb;
 vec3 nm_tar = texture(asphalt_normal, p * .22).rgb;
 NORMAL_MAP = mix(mix(nm_soil, nm_tar, tar), vec3(.5, .5, 1.0), concrete * .6);
 // Gentle relief only: the laterite map's big stones caught the low sun as pale tiles.
 NORMAL_MAP_DEPTH = mix(.25, .6, tar);
 ROUGHNESS = mix(mix(mix(.94, .84, tar), .86, concrete), .9, weeds);
 SPECULAR = mix(.08, .2, max(tar, concrete));
 // In the rain: everything darkens; water stands in the potholes, the tyre lanes and the
 // low corners of the red earth, and on tar in shallow sheets.
 if (weather_ground_any() > 0.0) {
  vec4 gw = land_water(world_pos.xz);
  // Water stands in the potholes and the deepest wheel lanes, not over the whole yard.
  float gather = pothole * 1.8 + lanes * w.g * .35 + (broad - .5) * .3 - weeds * .6 - concrete * .3 - .45;
  float wet = land_wetness(world_pos.xz, gw, gather, footprint);
  vec3 soak = mix(vec3(.62, .55, .50), vec3(.55, .56, .58), max(tar, concrete));
  ALBEDO = mix(ALBEDO, ALBEDO * soak, wet);
  ROUGHNESS = mix(ROUGHNESS, mix(.45, .30, tar), wet * (1.0 - weeds * .6));
  SPECULAR = mix(SPECULAR, .38, wet);
  if (gw.z > .03 && footprint < 2.0) {
   vec3 water = land_puddle_depth(world_pos.xz, gather, gw.z) * (1.0 - weeds * .8);
   float whole = water.x * mix(.5, 1.0, water.z);
   if (whole > 0.0) {
    vec2 rings = wet_ripples_at(world_pos.xz, gw.w, clock_now(), footprint) * water.x;
    ALBEDO = mix(ALBEDO * mix(1.0, .55, water.y), land_muddy_water(0.0) * .8, water.z * .45);
    ROUGHNESS = mix(ROUGHNESS, .03 + .05 * gw.w, whole);
    SPECULAR = mix(SPECULAR, .5, whole);
    NORMAL_MAP = mix(NORMAL_MAP, vec3(.5, .5, 1.0), whole);
    NORMAL = normalize(mix(NORMAL, wet_water_normal(vec2(0.0), VIEW_MATRIX), whole) + (VIEW_MATRIX * vec4(-rings.x, 0.0, -rings.y, 0.0)).xyz);
    AO = min(AO, wet_puddle_ambient(water.x));
   }
  }
  EMISSION = wet * wet_light_reflections(VERTEX, wet_mapped_normal(NORMAL, TANGENT, BINORMAL, NORMAL_MAP, NORMAL_MAP_DEPTH), VIEW_MATRIX, ROUGHNESS);
 }
}
