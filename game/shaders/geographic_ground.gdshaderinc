// The ground of the scenery tiles (geographic_ground.gdshader); with REGIONAL defined
// also the new lines' regions (geographic_ground_regional.gdshader).
global uniform float extreme_detail;
uniform sampler2D grass_albedo : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grass_normal : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_albedo : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_normal : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D macro_noise : filter_linear,repeat_enable;
#include "res://game/shaders/extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
#include "res://game/shaders/land_wet.gdshaderinc"
#include "res://game/shaders/weather_culverts.gdshaderinc"
#include "res://game/shaders/verge_ground.gdshaderinc"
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
 // Derivatives for the weather below, taken before any branch: a pixel's size in metres,
 // and the way along the railway strip (perpendicular to the gradient of UV2.x, the signed
 // metres across it) for water running in the side drains.
 vec2 dx_xz=dFdx(local_xz),dy_xz=dFdy(local_xz);
 float footprint=length(dx_xz)+length(dy_xz);
 float du_x=dFdx(UV2.x),du_y=dFdy(UV2.x);
 float jac=dx_xz.x*dy_xz.y-dx_xz.y*dy_xz.x;
 vec2 strip_grad=abs(jac)>1e-12 ? vec2(du_x*dy_xz.y-dx_xz.y*du_y,dx_xz.x*du_y-du_x*dy_xz.x)/jac : vec2(1.0,0.0);
 vec2 strip_along=normalize(vec2(-strip_grad.y,strip_grad.x)+vec2(1e-6,0.0));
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
 float strip_path=0.0;  // the trodden cess path (murram): mud and water tracks in the wet
 float strip_drain=0.0; // the side drain's bed, 0 its banks .. 1 its middle
 if(strip_data>0.0){
  float r=abs(UV2.x)-max(UV2.y-1000.0,0.0); // metres beyond the outer track centre
  float side=step(0.0,UV2.x);
  // Each side its own walked width, from the 45 m and 290 m noise already sampled.
  float walk=mix(patches,1.0-patches*.55-broad*.45,side)+(detail-.5)*.25;
  float tuft=texture(macro_noise,uv*1.3+vec2(.27,.51)).r;
  // The verge's fields at this place (verge_ground.gdshaderinc, the same as the growth's
  // own in game/verge_growth.gd): the path's width, wet hollows, dry and cleared ground.
  vec2 abs_xz=uv*3.5;
  float width=verge_path_width(abs_xz);
  vec4 vf=verge_ground_fields(abs_xz);
  // The verge's own touches (shade under the growth, cleared red earth) only where its
  // growth stands: not in the new lines' dry country, which keeps its look.
  float verge_k=1.0;
#ifdef REGIONAL
  verge_k=1.0-clamp(max(region.r,region.a)*1.4,0.0,1.0);
#endif
  float edge=3.25+width+(detail-.5)*.8+(tuft-.5)*.5;
  float path=(1.0-smoothstep(edge-.2,edge+.3,r))*strip_data;
  float rank=(1.0-smoothstep(28.0,46.0,r))*strip_data*(1.0-under_canopy);
  // Rank growth: deep shade inside the clumps, yellowing and straw in drifts.
  // (verge: the dry stretches and wet hollows of the growth itself, and a finer break-up
  // at the scale of the clumps' feet and the gaps between them, so no lawn grain shows.)
  float dry=max(smoothstep(.52,.78,patches*.6+detail*.4)*.55,smoothstep(.56,.80,vf.y));
  float clump=smoothstep(.34,.66,tuft*.7+detail*.3);
  float fine=texture(macro_noise,uv*4.3+vec2(.61,.07)).r;
  float wet_hollow=smoothstep(.56,.78,vf.x);
  float lum=dot(vegetation,vec3(.299,.587,.114));
  vec3 rank_green=mix(vegetation,vec3(lum),.12)*vec3(.66,.84,.48);
  rank_green=mix(rank_green,rank_green*vec3(.74,.96,.84),wet_hollow);
  rank_green=mix(rank_green,vec3(lum)*vec3(1.25,1.02,.55),dry*.5);
  // Under and between the growth's clumps (to the boundary) the ground is in their shade.
  rank_green*=mix(1.0-.4*verge_k,1.0,smoothstep(9.0,16.0,r));
  rank_green*=mix(1.08,.55,clump)*mix(.78,1.12,fine);
  vegetation=mix(vegetation,rank_green,rank);
  bare=mix(bare,bare*.3,rank);
  // Trodden murram: as the cess shoulder, browned laterite.
  float g=dot(soil,vec3(.3,.59,.11));
  vec3 murram=mix(vec3(g),soil,.30)*vec3(.62,.53,.44)*(.85+detail*.3);
  ground_soil=mix(ground_soil,murram,path);
  bare=max(bare,path);
  // Cleared ground (the growth's own cleared patches: by houses, lanes, where it is cut
  // or grazed): trodden red earth and leaf litter between short weeds.
  float cleared=smoothstep(.60,.80,vf.z+(detail-.5)*.22)*strip_data*(1.0-smoothstep(36.0,50.0,r))*verge_k;
  ground_soil=mix(ground_soil,mix(murram,murram*vec3(.80,.72,.60),fine),cleared*.8);
  bare=max(bare,cleared*mix(.25,.90,smoothstep(.3,.7,fine*.6+detail*.4))*(1.0-under_canopy*.5));
  // The growth's own gaps (to the boundary): dark damp soil and leaf litter between clumps.
  float gap=verge_gap(abs_xz)*(1.0-smoothstep(11.0,16.0,r))*strip_data*verge_k*(1.0-path);
  ground_soil=mix(ground_soil,mix(vec3(.055,.045,.032),vec3(.11,.085,.055),fine),gap);
  bare=max(bare,gap*mix(.45,.85,fine));
  // The cess path and the side drain a few metres out hold water in the monsoon, and so
  // do the verge's wet hollows.
  strip_gather=path*.45+(smoothstep(4.5,6.0,r)-smoothstep(8.0,10.5,r))*.55*strip_data+wet_hollow*.12*rank;
  strip_path=path;
  // The side drain: an earth ditch about 7 m out, 0.6-1.6 m wide, wandering a little, and
  // not everywhere (silted up and grassed over in stretches).
  float ditch_w=mix(.18,.55,tuft*.6+detail*.4);
  float ditch_c=7.0+(broad-.5)*1.6+(patches-.5)*1.3;
  strip_drain=(1.0-smoothstep(ditch_w*.45,ditch_w,abs(r-ditch_c)))*smoothstep(.30,.42,walk*.6+patches*.4)*strip_data*(1.0-under_canopy);
 }
 ALBEDO=mix(vegetation,ground_soil,bare);
 NORMAL_MAP=mix(texture(grass_normal,uv).rgb,texture(soil_normal,uv*.7).rgb,bare);
 // Laterite cut faces (vertex alpha >= .98): project the soil texture side-on
 // and add the horizontal banding of weathered laterite.
 float face=earth*smoothstep(.33,.37,e);
 float face_rock=0.0;   // the steep, bare part of a cut face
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
  face_rock=rock_weight*face;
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
 if(weather_ground_any()>0.0){
  // The land in the rain (docs/wet-weather.md "The land in the rain"), from the ground
  // water map at this place: x the film, y the soil's saturation, z the water there is to
  // stand or run, w the rain now. A shower's edge crosses the land as a front (darkening
  // with the first drops, soaked behind); laterite soaks a deep red-brown, sand darkens a
  // little, grass takes a sheen; bare earth and paths go to glossy mud; water stands in
  // hollows, the cess and the side drains, which fill and run brown; sheets and threads run
  // down banks and cut faces in heavy rain; afterwards it dries in patches, crowns first.
  vec4 gw=land_water(local_xz);
  // The shape of the land (GROUND's topology): hollows, flats, a cutting's side drains and
  // an embankment's toe gather water; crowns, slopes and the formation shed it; `flow` is how
  // much land drains through a place (rills and gullies run fuller there).
  vec4 shape=weather_land_raw(local_xz);
  gather+=shape.x;
  vec3 wn=normalize(world_normal);
  float level=smoothstep(.975,.995,wn.y);
  float near_eye=1.0-smoothstep(260.0,420.0,eye_distance);
  // Drying sun-side first once the rain here has stopped (GROUND's weather_sun).
  float wet=land_wetness(local_xz,gw,gather-1.2*weather_sunlit(wn)*(1.0-smoothstep(0.0,.05,gw.w)),footprint);
  // Red earth (laterite patches, the murram path, cut faces) soaks dark and deep; grey
  // coastal sand only a little; grass darker with a sheen on the blades.
  float red=clamp(max(max(laterite_patch,strip_path),face),0.0,1.0);
#ifdef REGIONAL
  red=max(red,clamp(max(region.r,region.a)*1.4,0.0,1.0));
#endif
  vec3 soil_soak=mix(vec3(.80,.79,.78),vec3(.50,.44,.40),red);
  vec3 soaked=ALBEDO*mix(vec3(.74,.78,.74),soil_soak,bare)*mix(1.0,.86,gw.y*bare);
  ALBEDO=mix(ALBEDO,soaked,wet);
  // Not too glossy: rougher than it looks in a close-up, or every wet field turns to sky;
  // a bank or cut face seen at a grazing angle rougher still (a film on a slope is a sheen,
  // never a mirror of the sky).
  float steep_wet=smoothstep(.15,.6,length(wn.xz));
  ROUGHNESS=mix(ROUGHNESS,mix(mix(.50,mix(.42,.36,red),bare),.62,steep_wet),wet);
  SPECULAR=mix(SPECULAR,mix(mix(.36,.30,bare),.22,steep_wet),wet);
  // Mud: bare earth and the trodden path in saturated ground, soft and glossy, with water
  // lying in the foot and wheel marks along the path.
  float mud=clamp(bare*.6+strip_path,0.0,1.0)*smoothstep(.30,.80,gw.y)*wet*level;
  // Where water stood and has gone: a skin of silt over the bare ground and the flattened grass,
  // its edge a pale tide line.
  vec2 tide=tide_mark(land_puddle_level(local_xz,gather+mud*.35)-.03,gw)*level*(1.0-face)*near_eye;
  if(tide.x+tide.y>0.0){
   float bareish=max(bare,strip_path);
   ALBEDO=mix(ALBEDO,vec3(.215,.160,.105)*(1.0-.45*wet),clamp(tide.x*mix(.22,.45,bareish)+tide.y*mix(.18,.40,bareish),0.0,1.0));
  }
  ALBEDO*=mix(1.0,.82,mud);
  ROUGHNESS=mix(ROUGHNESS,.16,mud*.85);
  SPECULAR=mix(SPECULAR,.5,mud);
  float water_now=0.0; // standing or running water here (for the lamps' reflections)
  if((gw.z>.002 || gw.w>.2) && near_eye>0.0){
   float slope_s=length(wn.xz);
   // Standing water: hollows, the cess, paths (mud tracks), open low ground; nothing on
   // slopes or cut faces. Turbid brown where much water stands.
   if(level>0.0){
    float g=gather+mud*.35;
    vec3 water=land_puddle_depth(local_xz,g,gw.z)*level*(1.0-face);
    // Water among the grass: the blades break the surface, so a meadow floods as a
    // patchwork, not a mirror.
    water.x*=mix(smoothstep(.25,.65,detail),1.0,max(bare,strip_path));
    if(water.x+water.y>0.0){
     // Under the trees the canopy keeps dripping for a while after the rain: rings in the
     // puddles there, fewer as the leaves drain (the film), none in the open.
     float drip=under_canopy*smoothstep(.25,.8,gw.x)*(1.0-smoothstep(.05,.35,gw.w))*.45;
     vec2 slope=wet_ripples_at(local_xz,max(gw.w,drip),TIME,footprint)*water.x;
     // A soaked darker shore fading out round the water; shallow at the waterline (the bed
     // and grass show through, half a mirror), deepening inward (a part-wet rim at mid
     // roughness read as a pale halo, like a decal's edge).
     float whole=water.x*mix(.5,1.0,water.z);
     vec3 bed=ALBEDO*mix(1.0,.52,max(water.y*.75,water.x));
     ALBEDO=mix(bed,land_muddy_water(0.0)*.8,mix(water.z,1.0,.35)*water.x*smoothstep(.30,.85,gw.z)*.75);
     ROUGHNESS=mix(mix(ROUGHNESS,.28,water.y),.03+.05*gw.w,whole);
     AO=min(AO,wet_puddle_ambient(water.x));
     SPECULAR=mix(SPECULAR,.5,whole);
     NORMAL_MAP=mix(NORMAL_MAP,vec3(.5,.5,1.0),whole);
     NORMAL=normalize(mix(NORMAL,wet_water_normal(vec2(0.0),VIEW_MATRIX),whole)+(VIEW_MATRIX*vec4(-slope.x,0.0,-slope.y,0.0)).xyz);
     water_now=water.x;
    }
   }
   // The side drain fills and runs: brown water along the railway, faster and fuller with
   // the supply, froth where it surges; it keeps running for a while after the rain.
   float drain_fill=clamp(max(gw.z*1.35-.12,(gw.w-.15)*smoothstep(.05,.4,gw.y)*1.1+gw.z*.5),0.0,1.0);
   if(strip_drain>0.0 && wn.y>.94){
    // The drain: damp, its bed is dark glossy mud; filling, a soaked darker margin on both
    // banks, then water lying lower than them (darker towards the banks, under their lip),
    // running and rippled, catching the sky, faster and frothier down its middle, with
    // flecks of foam and debris riding it.
    // A drain takes the runoff of its catchment within minutes of heavy rain on wet ground,
    // and drains away over the hour after (the standing water).
    float fill=drain_fill;
    float edge_n=wet_noise(wet_cells(local_xz,.5))*.25;
    float bank=strip_drain+edge_n-.12;
    float soaked=smoothstep(.0,.35,bank)*max(wet,smoothstep(.0,.3,gw.z));
    ALBEDO*=mix(1.0,.6,soaked);
    ROUGHNESS=mix(ROUGHNESS,.30,soaked);
    // The bank's lip shades the water (it lies lower), and grass and weeds hang over it.
    float lip=smoothstep(.0,.25,bank)*(1.0-smoothstep(.25,.6,bank));
    float overhang=smoothstep(.45,.75,detail*.6+wet_noise(wet_cells(local_xz,4.0))*.4)*(1.0-smoothstep(.2,.7,bank));
    float in_drain=smoothstep(1.0-fill,1.0-fill+.12,bank)*smoothstep(.12,.25,fill);
    if(in_drain>0.0){
     float downhill=dot(wn.xz,strip_along)+(wet_noise(wet_cells(local_xz,.00390625))-.5)*.02;
     vec2 run=strip_along*(downhill<0.0?-1.0:1.0);
     float middle=smoothstep(.55,.95,strip_drain);
     // The moving surface on High and up (weather_detail); still water below.
     vec4 flow=weather_detail>=1.0 ? land_runoff(local_xz,run,1.0,(.4+1.8*fill)*mix(.6,1.2,middle),TIME,footprint) : vec4(0.0);
     vec2 rings=wet_ripples_at(local_xz,gw.w,TIME,footprint);
     float foam=smoothstep(.35,.9,flow.y)*middle*smoothstep(.45,.9,fill);
     in_drain*=1.0-overhang;
     vec3 water_col=land_muddy_water(0.0)*mix(.40,.8,smoothstep(.0,.6,bank-(1.0-fill)));
     ALBEDO=mix(ALBEDO,mix(water_col,land_muddy_water(1.0),foam*.8),in_drain)*(1.0-lip*.45);
     // Glossy but broken, and darker than the ground beside it, never a pale path: the
     // moving ripples split the sky into streaks over dark brown water.
     ROUGHNESS=mix(ROUGHNESS,mix(.05+.04*gw.w,.5,foam),in_drain);
     SPECULAR=mix(SPECULAR,.26,in_drain);
     AO=min(min(AO,wet_puddle_ambient(in_drain)),1.0-lip*.5);
     NORMAL_MAP=mix(NORMAL_MAP,vec3(.5,.5,1.0),in_drain);
     vec2 tilt=(flow.zw*(1.4+1.2*middle)+rings)*in_drain;
     NORMAL=normalize(mix(NORMAL,wet_water_normal(vec2(0.0),VIEW_MATRIX),in_drain)+(VIEW_MATRIX*vec4(-tilt.x,0.0,-tilt.y,0.0)).xyz);
     water_now=max(water_now,in_drain);
    } else if(fill>0.0 || gw.y>.4) {
     // Only damp: the bed is mud.
     float bed=smoothstep(.3,.7,bank)*max(wet,gw.y);
     ALBEDO*=mix(1.0,.8,bed);
     ROUGHNESS=mix(ROUGHNESS,.2,bed);
    }
   }
   // A culvert's inlet (WATER's list of mouths near the camera): the drain's water gathers
   // and pours in, a churning brown pool round the mouth with foam, pulled towards it.
   if(weather_detail>=1.0 && strip_data>0.0 && eye_distance<150.0 && drain_fill>.15){
    int which;
    float d=culvert_near(local_xz,which);
    if(which>=0 && d<3.0 && culvert_way(which).z<.5){
     float pool=(1.0-smoothstep(1.2,2.8,d))*smoothstep(.15,.4,drain_fill);
     vec2 to=normalize(culvert_mouth(which).xz-local_xz+vec2(1e-4));
     vec4 f=land_runoff(local_xz,to,1.0,1.5+2.5*drain_fill,TIME,footprint);
     float churn=clamp(smoothstep(.3,.8,f.y)+(1.0-smoothstep(.3,1.4,d))*.6,0.0,1.0);
     ALBEDO=mix(ALBEDO,mix(land_muddy_water(0.0)*.7,land_muddy_water(1.0)*1.25,churn),pool);
     ROUGHNESS=mix(ROUGHNESS,mix(.08,.55,churn),pool);
     SPECULAR=mix(SPECULAR,.3,pool);
     vec2 tilt=f.zw*2.0*pool;
     NORMAL=normalize(mix(NORMAL,wet_water_normal(vec2(0.0),VIEW_MATRIX),pool)+(VIEW_MATRIX*vec4(-tilt.x,0.0,-tilt.y,0.0)).xyz);
     water_now=max(water_now,pool);
    }
   }
   // Sheets and threads running down banks, embankments and slopes in heavy rain (brown
   // where they thicken), fading out beyond about 250 m.
   if(slope_s>.12 && face<.5 && weather_detail>=1.0){
    // Grass holds the water back: threads through it, a sheet only over bare earth.
    float runs=max(smoothstep(.25,.85,gw.z)*mix(.25,1.0,smoothstep(0.0,.45,gw.w)),smoothstep(.45,1.0,gw.w)*smoothstep(.15,.6,gw.y)*.8)*smoothstep(.12,.40,slope_s)*mix(.45,1.0,bare)*mix(.7,1.5,shape.y);
    if(runs>.002){
     vec4 ro=land_runoff(local_xz,wn.xz/slope_s,runs,.8+2.4*slope_s,TIME,footprint);
     float wv=ro.x*(1.0-smoothstep(160.0,280.0,eye_distance));
     ALBEDO=mix(ALBEDO,mix(ALBEDO*.62,land_muddy_water(ro.y),smoothstep(.45,1.0,runs)*.7),wv);
     ROUGHNESS=mix(ROUGHNESS,mix(.34,.16,ro.x*ro.x),wv);
     SPECULAR=mix(SPECULAR,.30,wv);
     NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(-ro.z,0.0,-ro.w,0.0)).xyz*wv);
     water_now=max(water_now,wv*.6);
    }
   }
   // Cut faces: seeps and threads coming down the laterite in sheets in a downpour,
   // running on for a while after (the soil drains through the face).
   // High: faces within about 80 m; Epic out to 200 m (weather_detail).
   float face_reach=mix(80.0,200.0,clamp((weather_detail-1.0)*2.0,0.0,1.0));
   if(face_rock>0.0 && eye_distance<face_reach && weather_detail>=1.0){
    // Cut faces: water comes down the laterite along the fall line in wandering threads that
    // join and split, darker wet streaks with a thin glossy core, more where the land above
    // feeds it (flow), joined into a sheet in a downpour; it runs on for a while after.
    // A face runs within minutes of heavy rain (its own and the crest's runoff), and on for
    // a while after as the soaked ground above drains through it.
    float pours=max(smoothstep(.25,.85,gw.w)*mix(.55,1.0,smoothstep(.05,.4,gw.y)),smoothstep(.12,.6,gw.z))*face_rock*mix(.75,1.3,shape.y);
    vec4 fw=land_face_flow(local_xz,world_y,wn,pours,TIME,footprint);
    float fade=1.0-smoothstep(face_reach*.6,face_reach,eye_distance);
    float streak=fw.x*fade, core=fw.y*fade;
    ALBEDO*=mix(1.0,.52,streak);
    ALBEDO=mix(ALBEDO,land_muddy_water(.45),fw.z*core*.3);
    ALBEDO*=mix(1.0,.85,core);
    ROUGHNESS=mix(mix(ROUGHNESS,.42,streak),.22,core);
    SPECULAR=mix(mix(SPECULAR,.26,streak),.32,core);
    // Close by, the cores are crisp: the sky caught in a thin moving film.
    float core_close=core*(1.0-smoothstep(10.0,25.0,eye_distance));
    ROUGHNESS=mix(ROUGHNESS,.08,core_close);
    SPECULAR=mix(SPECULAR,.48,core_close);
    vec2 side=normalize(vec2(-wn.z,wn.x)+vec2(1e-5));
    NORMAL=normalize(NORMAL+(VIEW_MATRIX*vec4(side.x*fw.w,0.0,side.y*fw.w,0.0)).xyz*core*.6);
    water_now=max(water_now,streak*.6);
   }
  }
  // Lamps and signals in the wet ground and its puddles (weather_reflections.gd).
  if(eye_distance<400.0) EMISSION=max(wet,water_now)*wet_light_reflections(VERTEX,wet_mapped_normal(NORMAL,TANGENT,BINORMAL,NORMAL_MAP,NORMAL_MAP_DEPTH),VIEW_MATRIX,ROUGHNESS);
 }
}
