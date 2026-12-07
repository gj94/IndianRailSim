// Wet weather on surfaces (docs/wet-weather.md, night of 7-8 Dec 2026). Presentation only.
// game/weather_wet.gd writes both globals each frame from game/weather_state.gd:
//   weather_wetness  how wet surfaces are, 0 dry .. 1 soaked
//   weather_water    x standing water 0..1 (puddles), y rain rate 0..1 (ripples),
//                    zw the floating origin's x and z (metres, a multiple of 1024)
// Callers test weather_wetness > 0 first (a uniform branch), so clear weather costs nothing.
// Every pattern is in world metres plus the origin's phase: puddles stay where they are
// when the origin moves, and no 300 km coordinate ever reaches the GPU.
#ifndef WEATHER_WET_INC
#define WEATHER_WET_INC
global uniform float weather_wetness;
global uniform vec4 weather_water;

// Cells of `per_metre` a metre at a local (rebased) position. per_metre * 1024 must be a
// whole number, so the origin's phase is exact; the hash repeats every 4096 cells.
vec2 wet_cells(vec2 local_xz, float per_metre) {
 return local_xz*per_metre+mod(weather_water.zw*per_metre,vec2(4096.0));
}
float wet_hash(vec2 cell) {
 vec3 p=fract(vec3(mod(cell,vec2(4096.0)).xyx)*.1031);
 p+=dot(p,p.yzx+33.33);
 return fract((p.x+p.y)*p.z);
}
float wet_noise(vec2 p) {
 vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(wet_hash(i),wet_hash(i+vec2(1,0)),f.x),mix(wet_hash(i+vec2(0,1)),wet_hash(i+vec2(1)),f.x),f.y);
}

// How much darker a soaked finish is: water fills the pores and the light scatters
// inside (porosity 0: paint, metal, glazed tile .. 1: soil, laterite, raw concrete).
float wet_darkening(float porosity) { return mix(.86,.48,porosity); }

// Standing water at a level spot, 0 dry .. 1 under water; .y is the soaked shore round it.
// `gather` (about -1..1) is how readily water stands there: a platform's back edge, a
// road's verge, the cess, a pothole (+); a crown or a slope (-). `stretch` scales the
// pattern along local x (long puddles in ruts and drains: < 1). Puddles grow with
// weather_water.x: none below about .1, the low spots first, wide sheets in a storm.
vec2 wet_puddle(vec2 xz, float gather, vec2 stretch) {
 float amount=weather_water.x;
 if(amount<=.002) return vec2(0.0);
 vec2 p=xz*stretch;
 float n=wet_noise(wet_cells(p,.25))*.52+wet_noise(wet_cells(p,1.0))*.32+wet_noise(wet_cells(p,4.0))*.16;
 float level=n+gather*.42;
 float line=mix(1.12,.50,sqrt(amount));
 float soft=max(.018,fwidth(level)*1.2);
 return vec2(smoothstep(line,line+soft,level),smoothstep(line-.10,line,level));
}

// Raindrop rings on standing water: the slope (world x, z) to tilt the water's normal by.
// Two staggered layers of cells, each with one drop at its own place and moment; more
// cells carry drops as the rain gets heavier. Faded out before the rings get thinner than
// a pixel (beyond about 15-20 m the water keeps only a little extra roughness).
vec2 wet_ripples(vec2 xz, float rain, float time) {
 vec2 slope=vec2(0.0);
 if(rain<=.002) return slope;
 for(int layer=0;layer<2;layer++){
  float per_metre=layer==0?3.0:4.0;
  vec2 q=wet_cells(xz,per_metre)+(layer==0?vec2(0.0):vec2(.5,.31));
  float fade=1.0-smoothstep(.05,.16,length(fwidth(q)));
  if(fade<=0.0) break;
  vec2 cell=floor(q),f=fract(q);
  float h=wet_hash(cell+float(layer)*vec2(41.0,7.0));
  float busy=wet_hash(cell.yx+vec2(13.0,29.0));
  float period=mix(1.10,.55,rain);
  float age=fract(time/period+h*11.0);
  // A drop lands in this cell this cycle only when the rain is heavy enough.
  if(busy>rain*1.15+.08) continue;
  vec2 centre=vec2(.28)+.44*vec2(h,fract(h*7.13));
  vec2 d=f-centre;float r=max(length(d),.0001);
  float x=(r-age*.40)*34.0;
  float wave=sin(x*1.7)*exp(-x*x*.18);
  float strength=(1.0-age)*(1.0-age)*fade;
  slope+=d/r*wave*strength*.34;
 }
 return slope;
}

// A horizontal water surface's normal in view space, tilted by ripple slopes.
vec3 wet_water_normal(vec2 slope, mat4 view_matrix) {
 return normalize((view_matrix*vec4(-slope.x,1.0,-slope.y,0.0)).xyz);
}

// A normal map applied to a view-space normal, as the renderer will (for the reflections
// below, which are worked out before it applies NORMAL_MAP).
vec3 wet_mapped_normal(vec3 n, vec3 tangent, vec3 binormal, vec3 map, float depth) {
 vec2 xy=(map.xy*2.0-1.0)*depth;
 return normalize(n+tangent*xy.x+binormal*xy.y);
}

// The lamps, lit signal lenses and train lamps near the camera (game/weather_reflections.gd),
// most of them without a light of their own, reflected in a wet surface: row 0 of
// weather_lights is each one's position (world, rebased; w = its radius, 0 ends the list),
// row 1 its radiance; row 2 x is how dark the night is (0 day .. 1). A GGX lobe over the source's disc, so a puddle shows a sharp image,
// wet asphalt the long streaks of a night street and ballast a scatter of glints; the
// streaks stretch towards the eye at grazing angles by themselves. Added as emission.
global uniform sampler2D weather_lights : filter_nearest, repeat_disable, hint_default_black;
const int WET_LIGHTS = 16;
float wet_night() { return texelFetch(weather_lights,ivec2(0,2),0).r; }
// Puddles at night: the blurred bounce light (SDFGI) and fog-lit sky a renderer gives a
// mirror read as a grey film on black water. Damp the ambient they reflect, so they stay
// dark and the lamps (wet_light_reflections) show in them.
float wet_puddle_ambient(float water) { return 1.0-water*.65*wet_night(); }
vec3 wet_light_reflections(vec3 view_pos, vec3 view_normal, mat4 view_matrix, float roughness) {
 vec3 v=normalize(-view_pos);
 float nv=max(dot(view_normal,v),.03);
 float a=max(roughness*roughness,.0016);
 float a2=a*a;
 vec3 sum=vec3(0.0);
 for(int i=0;i<WET_LIGHTS;i++){
  vec4 p=texelFetch(weather_lights,ivec2(i,0),0);
  if(p.w<=0.0) break;
  vec3 l=(view_matrix*vec4(p.xyz,1.0)).xyz-view_pos;
  float d2=max(dot(l,l),.25);
  l*=inversesqrt(d2);
  if(dot(view_normal,l)<=0.0) continue;
  vec3 h=normalize(l+v);
  float nh=max(dot(view_normal,h),0.0);
  float k=nh*nh*(a2-1.0)+1.0;
  float lobe=a2/(PI*k*k);
  float fresnel=.02+.98*pow(1.0-max(dot(h,v),0.0),5.0);
  float disc=PI*p.w*p.w/d2;
  sum+=texelFetch(weather_lights,ivec2(i,1),0).rgb*min(lobe*disc/(4.0*nv),1.0)*fresnel;
 }
 return sum;
}
#endif
