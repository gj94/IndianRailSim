// The ground of the scenery tiles (geographic_ground.gdshader); with REGIONAL defined
// also the new lines' regions (geographic_ground_regional.gdshader).
global uniform float extreme_detail;
uniform sampler2D grass_albedo : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grass_normal : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_albedo : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_normal : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D macro_noise : filter_linear,repeat_enable;
#include "extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
varying vec3 world_normal;
varying vec2 local_xz; // rebased world metres: puddles and ripples (weather_wet.gdshaderinc)
varying float world_y;
varying float eye_distance;
#ifdef REGIONAL
// The new lines (game/regional_flora.gd, docs/regional-scenery.md), per vertex:
// r dry grass, g black-cotton soil share (else red soil), b forest floor, a fallow.
varying vec4 region;
#endif
void vertex(){
#ifdef REGIONAL
 region=CUSTOM0;
#endif
 world_normal=normalize((MODEL_MATRIX*vec4(NORMAL,0.0)).xyz);
 vec3 world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 world_y=world.y;
 local_xz=world.xz;
 eye_distance=length(world.xz-CAMERA_POSITION_WORLD.xz);
}
void fragment(){
 vec2 uv=UV;
 // UV is absolute route metres / 3.5: no seams or swimming on origin rebases.
 float broad=texture(macro_noise,uv/82.0).r;
 float patches=texture(macro_noise,uv/13.0+vec2(.31,.72)).r;
 float detail=texture(macro_noise,uv/2.7).r;
 vec3 grass=mix(texture(grass_albedo,uv).rgb,texture(grass_albedo,uv*.237+vec2(.43,.18)).rgb,.32);
 vec3 soil=texture(soil_albedo,uv*.7).rgb;
 // Earthwork corners (alpha >= 235/255, geographic_scenery_chunk.gd
 // EARTH_ALPHA; land cover stays <= .90) carry e, linear in the slope: grass
 // on the flat (.08 bare), bare 1:2 banks (.45), laterite face from e .35.
 const float EARTH_ALPHA=235.0/255.0;
 float earth=step(EARTH_ALPHA-.006,COLOR.a);
 float e=clamp((COLOR.a-EARTH_ALPHA)/(1.0-EARTH_ALPHA),0.0,1.0);
 float base_bare=mix(COLOR.a,mix(.08,.45,smoothstep(.0,.3,e)),earth);
 float bare=clamp(base_bare+smoothstep(.54,.76,patches*.78+detail*.22)*.52,0.0,1.0);
 vec3 vegetation=grass*COLOR.rgb*mix(.66,1.19,broad);
 vegetation*=mix(vec3(.69,.93,.69),vec3(1.10,.97,.69),smoothstep(.28,.76,patches));
 // Less lawn, more tropical ground: muted, darker greens with leaf litter and
 // dry blades breaking up the colour (26 Nov 2026: "too cartoony").
 float litter=smoothstep(.45,.75,detail*.55+patches*.45);
 vegetation=mix(vegetation,vec3(dot(vegetation,vec3(.299,.587,.114))),.24)*.86;
 vegetation=mix(vegetation,vegetation*vec3(1.18,.96,.66),litter*.45);
 // Home-garden floor (dark green tint from geographic_scenery_chunk.gd
 // GARDEN_FLOOR): shaded understorey and litter under the canopy, not sunlit
 // lawn or straw. Open land, the railway strip and earthworks keep the above.
 float floor_shade=clamp(dot(COLOR.rgb,vec3(.299,.587,.114))/.40,.58,1.0);
 float under_canopy=(1.0-floor_shade)/.42*(1.0-earth);
 vec3 understorey=grass*COLOR.rgb*vec3(.9,1.0,.72)*mix(.72,1.08,broad)*mix(.85,1.05,detail);
 vegetation=mix(vegetation,understorey,under_canopy*.85);
 // Kerala coastal lowland soil is grey-beige sand under the home gardens; red
 // laterite shows only in occasional broad patches (and on cut faces below).
 // Using the laterite texture's luminance keeps its grain without red blotches.
 float soil_grain=dot(soil,vec3(.299,.587,.114));
 vec3 sand=vec3(.155,.140,.110)*mix(.8,1.15,clamp(soil_grain*2.2,0.0,1.0));
 float laterite_patch=smoothstep(.62,.80,broad);
 vec3 ground_soil=mix(sand,soil*vec3(.39,.35,.27)*1.15,laterite_patch);
 // Bare garden ground is shaded leaf litter, not sunlit sand.
 ground_soil*=mix(vec3(1.0),floor_shade*vec3(.78,.74,.6),under_canopy);
 // Fewer sunlit bald patches in the shade: litter and moss instead.
 bare=mix(bare,base_bare+smoothstep(.54,.76,patches*.78+detail*.22)*.22,under_canopy);
 // Shaded garden floor: dark leaf litter and moss in irregular clumps.
 float garden=smoothstep(.42,.70,texture(macro_noise,uv/21.0+vec2(.57,.13)).r);
 vegetation=mix(vegetation,mix(vec3(.050,.046,.028),vec3(.085,.070,.042),detail),garden*mix(.45,.7,under_canopy));
#ifdef REGIONAL
 // Dry country: pale, yellowing grass in drifts, more bare ground between;
 // red soil, with black-cotton soil in broad patches (Tamil Nadu side).
 float lum_v=dot(vegetation,vec3(.299,.587,.114));
 vec3 straw=vec3(lum_v)*vec3(1.62,1.30,.66)*1.3;
 float drift=smoothstep(.30,.72,patches*.7+detail*.3);
 vegetation=mix(vegetation,mix(mix(vegetation,straw,.55),straw,drift),region.r*.9);
 bare=clamp(bare+region.r*.22*smoothstep(.40,.75,patches*.8+detail*.2)+region.a*(.75+.25*detail),0.0,1.0);
 vec3 red_soil=soil*vec3(.48,.35,.26)*1.25;
 vec3 black_soil=vec3(.060,.054,.047)*mix(.75,1.25,clamp(soil_grain*2.2,0.0,1.0));
 ground_soil=mix(ground_soil,mix(red_soil,black_soil,region.g),clamp(max(region.r,region.a)*1.4,0.0,1.0));
 // Forest floor: leaf litter and shade between the stems.
 vec3 leaf_litter=mix(vec3(.085,.062,.036),vec3(.15,.11,.062),detail)*mix(.8,1.1,broad);
 vegetation=mix(vegetation,leaf_litter,region.b*mix(.35,.75,garden));
#endif
 // The railway's own land (docs/lineside-growth.md). UV2 from geographic_scenery_chunk.gd
 // _strip_at: x = signed metres from the middle of the formation, y = half its width
 // + 1000 (no data below: far tiles). Real Kerala lineside is rank grass and weeds to
 // the ballast toe, never lawn: darker, uneven, yellowing in places, with dark clumps;
 // and a worn red-earth path beside the ballast, wide where people walk, ragged
 // elsewhere (track_shoulder.gdshader draws the first metre of it).
 float strip_data=clamp((UV2.y-900.0)/100.0,0.0,1.0);
 float strip_gather=0.0;
 if(strip_data>0.0){
  float r=abs(UV2.x)-max(UV2.y-1000.0,0.0); // metres beyond the outer track centre
  float side=step(0.0,UV2.x);
  // Each side its own walked width, from the 45 m and 290 m noise already sampled.
  float walk=mix(patches,1.0-patches*.55-broad*.45,side)+(detail-.5)*.25;
  float tuft=texture(macro_noise,uv*1.3+vec2(.27,.51)).r;
  float width=mix(.15,2.9,smoothstep(.36,.68,walk));
  float edge=3.25+width+(detail-.5)*1.1+(tuft-.5)*.5;
  float path=(1.0-smoothstep(edge-.2,edge+.3,r))*strip_data;
  float rank=(1.0-smoothstep(16.0,30.0,r))*strip_data*(1.0-under_canopy);
  // Rank growth: deep shade inside the clumps, yellowing and straw in drifts.
  float dry=smoothstep(.52,.78,patches*.6+detail*.4);
  float clump=smoothstep(.38,.70,tuft*.7+detail*.3);
  float lum=dot(vegetation,vec3(.299,.587,.114));
  vec3 rank_green=mix(vegetation,vec3(lum),.22)*vec3(.64,.73,.46);
  rank_green=mix(rank_green,vec3(lum)*vec3(1.25,1.02,.55),dry*.75);
  rank_green*=mix(1.05,.50,clump);
  vegetation=mix(vegetation,rank_green,rank);
  bare=mix(bare,bare*.3,rank);
  // Trodden murram: as the cess shoulder, browned laterite.
  float g=dot(soil,vec3(.3,.59,.11));
  vec3 murram=mix(vec3(g),soil,.30)*vec3(.62,.53,.44)*(.85+detail*.3);
  ground_soil=mix(ground_soil,murram,path);
  bare=max(bare,path);
  // The cess path and the side drain a few metres out hold water in the monsoon.
  strip_gather=path*.45+(smoothstep(4.5,6.0,r)-smoothstep(8.0,10.5,r))*.55*strip_data;
 }
 ALBEDO=mix(vegetation,ground_soil,bare);
 NORMAL_MAP=mix(texture(grass_normal,uv).rgb,texture(soil_normal,uv*.7).rgb,bare);
 // Laterite cut faces (vertex alpha >= .98): project the soil texture side-on
 // and add the horizontal banding of weathered laterite.
 float face=earth*smoothstep(.33,.37,e);
 if(face>0.0){
  vec3 ground_albedo=ALBEDO;vec3 ground_normal=NORMAL_MAP;
  // Triplanar on the two vertical planes: no swirl where the face curves.
  vec2 w=abs(world_normal.xz)+vec2(.001);w/=w.x+w.y;
  vec2 uv_x=vec2(uv.y*3.5,world_y)/2.6;
  vec2 uv_z=vec2(uv.x*3.5,world_y)/2.6;
  vec2 face_uv=w.x>w.y?uv_x:uv_z;
  vec3 rock=texture(soil_albedo,uv_x).rgb*w.x+texture(soil_albedo,uv_z).rgb*w.y;
  float band=texture(macro_noise,vec2(face_uv.x*.04,world_y*.21)).r;
  // Dark vertical water staining and paler weathered patches.
  float streak=texture(macro_noise,vec2(face_uv.x*.55,world_y*.012)).r;
  vec3 laterite=rock*COLOR.rgb*mix(.7,1.12,band)*mix(.62,1.0,smoothstep(.3,.6,streak))*1.15;
  laterite=mix(laterite,vec3(dot(laterite,vec3(.33))),.18);
  // Grass and creepers hang over the crest and gather at the foot.
  float growth=smoothstep(.5,.78,texture(macro_noise,face_uv*.31+vec2(.13,.57)).r);
  // Weight 0 at the rock line (rough grassed slope) to 1 on a steep face.
  float rock_weight=smoothstep(.35,.75,e);
  float cover=mix(.85,growth*.55,rock_weight);
  ALBEDO=mix(laterite,vegetation*.8,cover);
  NORMAL_MAP=mix(texture(soil_normal,face_uv).rgb,texture(grass_normal,face_uv).rgb,cover);
  // A narrow (per-pixel) blend at the rock line, not a hard cut.
  ALBEDO=mix(ground_albedo,ALBEDO,face);
  NORMAL_MAP=mix(ground_normal,NORMAL_MAP,face);
  bare=mix(bare,1.0-cover,face);
 }
 // Past the sun-shadow range the ground is lit evenly and reads as lawn. Mottle
 // it with canopy shade at the scale of tree clumps until the far canopy takes over.
 float mid=smoothstep(110.0,240.0,eye_distance)*(1.0-smoothstep(700.0,1400.0,eye_distance));
 if(mid>0.0){
  float shade=smoothstep(.40,.72,texture(macro_noise,uv/9.0+vec2(.21,.83)).r*.65+broad*.35);
  ALBEDO*=1.0-mid*shade*.38;
 }
 // Beyond the planted band, read the land as home-garden canopy seen from afar,
 // matching the distant-hills colours (game/geographic_horizon.gd).
 float canopy=smoothstep(700.0,1800.0,eye_distance)*(1.0-bare);
 if(canopy>0.0){
  float clumps=texture(macro_noise,uv/74.0+vec2(.71,.29)).r;
  vec3 crowns=vec3(.075,.14,.045)*mix(.72,1.2,clumps)*mix(.85,1.1,broad);
#ifdef REGIONAL
  // Dry, open country seen from afar: olive scrub over pale ground, not garden canopy.
  crowns=mix(crowns,mix(vec3(.19,.17,.10),vec3(.11,.12,.06),clumps),region.r*(1.0-region.b)*.8);
#endif
  ALBEDO=mix(ALBEDO,crowns,canopy*.85);
 }
 NORMAL_MAP_DEPTH=.65;
 ROUGHNESS=mix(.94,.84,bare);
 SPECULAR=.15;
 // Where water would stand (the railway's cess and side drains, trodden paths, open low
 // ground), for the wet block at the end.
 float gather=(broad-.5)*.7-under_canopy*.45+bare*.18+strip_gather;
 if(extreme_detail>0.0) {
  float strength=clamp(extreme_detail,0.0,1.0);
  // Reuse the licensed mipmapped finishes at a second, close-range scale.
  // All coordinates still derive from absolute route UV, never world origin.
  float resolved=extreme_detail_filter(uv*3.5*8.0);
  vec2 grass_uv=uv*3.73+vec2(.37,.61);
  vec2 soil_uv=uv*2.91+vec2(.79,.23);
  vec3 close_albedo=mix(texture(grass_albedo,grass_uv).rgb,
   texture(soil_albedo,soil_uv).rgb,bare);
  float grain=dot(close_albedo,vec3(.299,.587,.114));
  float breakup=texture(macro_noise,uv*.83+vec2(.11,.59)).r;
  ALBEDO*=1.0+(grain-.5)*.15*strength*resolved;
  vec3 base_bump=NORMAL_MAP*2.0-1.0;
  vec3 fine_bump=mix(texture(grass_normal,grass_uv).rgb,
   texture(soil_normal,soil_uv).rgb,bare)*2.0-1.0;
  base_bump.xy+=fine_bump.xy*.24*strength*resolved;
  NORMAL_MAP=normalize(base_bump)*.5+.5;
  NORMAL_MAP_DEPTH+=.16*strength*resolved;
  // Dry laterite remains rough; this is aggregate/leaf variation, not wetness.
  float dry_rough=clamp(mix(.95,.87,bare)+(breakup-.5)*.08
   +(grain-.5)*.10*resolved,.79,.99);
  ROUGHNESS=mix(ROUGHNESS,dry_rough,strength);
 }
 if(weather_wetness>0.0){
  // Monsoon (docs/wet-weather.md): soaked laterite and sand go dark, grass blades
  // glisten; water stands in the cess, the side drains, on paths and in open low
  // ground, mirrors the sky and rings with the rain. Slopes and cut faces only run wet.
  float level=smoothstep(.975,.995,normalize(world_normal).y);
  ALBEDO*=mix(1.0,mix(.70,.50,bare),weather_wetness);
  ROUGHNESS=mix(ROUGHNESS,mix(.50,.30,bare),weather_wetness);
  SPECULAR=mix(SPECULAR,.40,weather_wetness);
  if(weather_water.x>0.0 && level>0.0){
   vec2 water=wet_puddle(local_xz,gather,vec2(1.0))*level*(1.0-face);
   // Water among the grass: the blades break the surface, so a meadow floods as a
   // patchwork, not a mirror.
   water.x*=mix(smoothstep(.25,.65,detail),1.0,bare);
   vec2 slope=wet_ripples(local_xz,weather_water.y,TIME)*water.x;
   ALBEDO*=mix(1.0,.55,water.y*.5+water.x*.5);
   ROUGHNESS=mix(ROUGHNESS,.03+.05*weather_water.y,water.x);
   AO=min(AO,wet_puddle_ambient(water.x));
   SPECULAR=mix(SPECULAR,.5,water.x);
   NORMAL_MAP=mix(NORMAL_MAP,vec3(.5,.5,1.0),water.x);
   NORMAL=normalize(mix(NORMAL,wet_water_normal(vec2(0.0),VIEW_MATRIX),water.x)+(VIEW_MATRIX*vec4(-slope.x,0.0,-slope.y,0.0)).xyz);
  }
  // Lamps and signals in the wet ground and its puddles (weather_reflections.gd).
  if(eye_distance<400.0) EMISSION=weather_wetness*wet_light_reflections(VERTEX,wet_mapped_normal(NORMAL,TANGENT,BINORMAL,NORMAL_MAP,NORMAL_MAP_DEPTH),VIEW_MATRIX,ROUGHNESS);
 }
}
