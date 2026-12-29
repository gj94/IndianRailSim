// The ground of the scenery tiles (geographic_ground.gdshader); with REGIONAL defined
// also the new lines' regions (geographic_ground_regional.gdshader).
global uniform float extreme_detail;
uniform sampler2D carpet_litter : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D carpet_litter_n : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_albedo : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D soil_normal : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D macro_noise : filter_linear,repeat_enable;
// The swept yards (r) and the paths to them (g) of this tile, distances: .5 at the edge, 1/8 a metre
// (game/yard_ground.gd). A tile without any has none of its own.
uniform sampler2D tile_yards : filter_linear_mipmap,repeat_disable,hint_default_black;
uniform vec2 tile_origin;
#include "res://game/shaders/extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
#include "res://game/shaders/land_wet.gdshaderinc"
#include "res://game/shaders/crown_shelter.gdshaderinc"
#include "res://game/shaders/weather_culverts.gdshaderinc"
#include "res://game/shaders/verge_ground.gdshaderinc"
#include "res://game/shaders/carpet.gdshaderinc"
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
 // UV is absolute route metres / 3.5. What is read every pixel uses the rebased metres (the
 // origin moves by 1024 m and every period here divides it): 140 km from the map's middle an
 // absolute coordinate has steps of more than a centimetre.
 vec2 abs_xz=uv*3.5;
 vec2 xz=local_xz;
 float broad=texture(macro_noise,xz/256.0).r;
 float patches=texture(macro_noise,xz/46.545455+vec2(.31,.72)).r;
 float detail=texture(macro_noise,xz/9.481481).r;
 float fine=texture(macro_noise,xz/3.2+vec2(.61,.07)).r;
 vec2 soil_uv0=xz/5.12;
 vec3 soil=texture(soil_albedo,soil_uv0).rgb;
 // Earthwork corners (alpha >= 235/255, geographic_scenery_chunk.gd
 // EARTH_ALPHA; land cover stays <= .90) carry e, linear in the slope: grown over
 // on the flat (.08 bare), bare 1:2 banks (.45), laterite face from e .35.
 const float EARTH_ALPHA=235.0/255.0;
 float earth=step(EARTH_ALPHA-.006,COLOR.a);
 float e=clamp((COLOR.a-EARTH_ALPHA)/(1.0-EARTH_ALPHA),0.0,1.0);
 float base_bare=mix(COLOR.a,mix(.06,.38,smoothstep(.0,.3,e)),earth);
 // Home-garden floor (dark green tint from geographic_scenery_chunk.gd GARDEN_FLOOR): fallen
 // leaves and shade-loving weeds under the canopy, not sunlit grass.
 float floor_shade=clamp(dot(COLOR.rgb,vec3(.299,.587,.114))/.40,.58,1.0);
 float under_canopy=(1.0-floor_shade)/.42*(1.0-earth);
 float dryness=0.0;
#ifdef REGIONAL
 dryness=clamp(region.r,0.0,1.0);
#endif
 // The railway's own land (docs/lineside-growth.md). UV2 from geographic_scenery_chunk.gd
 // _strip_at: x = signed metres from the middle of the formation, y = half its width
 // + 1000 (no data below: far tiles).
 float strip_data=clamp((UV2.y-900.0)/100.0,0.0,1.0);
 float strip_gather=0.0;
 float strip_path=0.0;  // the trodden cess path (murram): mud and water tracks in the wet
 float strip_drain=0.0; // the side drain's bed, 0 its banks .. 1 its middle
 float rank=0.0;        // the closed growth of the railway's land
 float r_out=99.0;
 float cleared=0.0,gap=0.0,edge_dirt=0.0;
 // What grows (0 creepers .. .5 grass .. 1 straw): from the verge's own fields near the line
 // (verge_ground.gdshaderinc, the same functions as game/verge_growth.gd), broader away from it.
 float kind=mix(smoothstep(.34,.60,patches*.7+detail*.3)*.5,1.0,smoothstep(.10,.62,dryness)*.98);
 if(strip_data>0.0)r_out=abs(UV2.x)-max(UV2.y-1000.0,0.0); // metres beyond the outer track centre
 // (Everything below comes to nothing beyond 50 m, and its noises are the dearest thing here.)
 if(strip_data>0.0&&r_out<50.0){
  float tuft=texture(macro_noise,xz/2.694737+vec2(.27,.51)).r;
  float width=verge_path_width(abs_xz);
  vec4 vf=verge_ground_fields(abs_xz);
  rank=(1.0-smoothstep(20.0,34.0,r_out))*strip_data*(1.0-under_canopy);
  kind=mix(kind,verge_kind(abs_xz,vf,dryness),rank);
  float edge=3.25+width+(detail-.5)*.8+(tuft-.5)*.5;
  strip_path=(1.0-smoothstep(edge-.2,edge+.3,r_out))*strip_data*mix(.3,1.0,smoothstep(.12,.6,width));
  // Cleared ground (the growth's own cleared patches: by houses, lanes, where it is cut
  // or grazed): trodden red earth between short weeds.
  cleared=smoothstep(.66,.82,vf.z+(detail-.5)*.22)*strip_data*(1.0-smoothstep(36.0,50.0,r_out));
  gap=verge_gap(abs_xz)*(1.0-smoothstep(14.0,20.0,r_out))*strip_data*(1.0-strip_path);
  strip_gather=strip_path*.45+land_verge_gather(.5,vf.x,r_out,0.0)*rank;
  // The side drain: an earth ditch about 7 m out, 0.6-1.6 m wide, wandering a little, and
  // not everywhere (silted up and grown over in stretches).
  strip_drain=carpet_drain(r_out,broad,patches,detail,tuft,step(0.0,UV2.x))*strip_data*(1.0-under_canopy);
 }
 vec2 use=textureLod(tile_yards,(abs_xz-tile_origin)/512.0,clamp(log2(max(min(length(dx_xz),length(dy_xz))*2.0,.001)),0.0,6.0)).rg;
 float yard=0.0,trod=0.0;
 if(use.r+use.g>.02){
  float rough=(fine-.5)*.07+(detail-.5)*.13;
  yard=smoothstep(.47,.53,use.r+rough);
  trod=smoothstep(.46,.52,use.g+rough*.5)*(1.0-yard);
 }
 // --- the plants ---
 vec2 plant_n;
 // (On a steep face from the side.)
 vec3 lie=normalize(world_normal);
 float dy_x=dFdx(world_y),dy_y=dFdy(world_y);
 float wobble=(patches-.5)*.15;
 bool steep=lie.y<=.74+wobble,east=abs(lie.x)>abs(lie.z);
 vec4 growth=carpet_growth(steep?(east?vec2(xz.y,world_y):vec2(xz.x,world_y)):xz,
  steep?vec2(east?dx_xz.y:dx_xz.x,dy_x):dx_xz,steep?vec2(east?dy_xz.y:dy_xz.x,dy_y):dy_xz,kind,plant_n);
 float clump=mix(carpet_clump(fine,detail),.92,smoothstep(35.0,80.0,eye_distance)*.7*dryness);
 vec3 vegetation=growth.rgb*carpet_tone(broad,patches,texture(macro_noise,xz/78.769231+vec2(.17,.43)).r)*clump;
 // The land cover's own tint (woods darker, open land paler), gently.
 vec3 land=COLOR.rgb/vec3(.30,.49,.23);
 vegetation*=mix(mix(vec3(1.0),clamp(land,vec3(.55),vec3(1.4)),.55),vec3(1.0),max(max(rank,earth),dryness));
 // Under the garden trees: fallen leaves, weeds where the light comes through.
 float litter_w=under_canopy;
#ifdef REGIONAL
 litter_w=max(litter_w,region.b);
#endif
 if(litter_w>.01){
  vec4 fallen=textureGrad(carpet_litter,xz/2.56,dx_xz/2.56,dy_xz/2.56);
  vec2 fn=textureGrad(carpet_litter_n,xz/2.56,dx_xz/2.56,dy_xz/2.56).xy*2.0-1.0;
  float open_sky=smoothstep(.44,.66,detail*.5+patches*.3+fine*.2);
  float t=smoothstep(-.18,.18,litter_w*1.25-open_sky*.75-growth.a*.35);
  vegetation=mix(vegetation*mix(1.0,.66,litter_w),fallen.rgb*mix(.62,.98,broad)*mix(.8,1.1,fine),t);
  plant_n=mix(plant_n,fn,t);
 }
 // --- the soil ---
 // Kerala coastal lowland soil is grey-beige sand under the home gardens; red
 // laterite shows in broad patches, on the railway's land and on cut faces.
 float soil_grain=dot(soil,vec3(.299,.587,.114));
 vec3 sand=vec3(.170,.145,.105)*mix(.75,1.2,clamp(soil_grain*2.2,0.0,1.0));
 float laterite_patch=smoothstep(.50,.72,broad);
 // The picture's own grain on the colours of Kerala's laterite: orange where it is fresh or trodden,
 // browner where rain and moss have been at it. (soil_mean: the picture's mean, linear.)
 const vec3 soil_mean=vec3(.130,.049,.027);
 vec3 grit=mix(vec3(soil_grain/.071),soil/soil_mean,.35);
 vec3 laterite_soil=min(grit,vec3(2.0))*mix(vec3(.160,.085,.046),vec3(.235,.112,.050),smoothstep(.35,.65,detail*.5+patches*.5));
 vec3 ground_soil=mix(sand,laterite_soil,max(laterite_patch,rank*.85));
 ground_soil*=mix(vec3(1.0),floor_shade*vec3(.78,.74,.6),under_canopy);
#ifdef REGIONAL
 vec3 red_soil=min(grit,vec3(2.0))*mix(vec3(.145,.080,.042),vec3(.205,.104,.046),smoothstep(.35,.65,detail*.5+patches*.5));
 vec3 black_soil=vec3(.060,.054,.047)*mix(.75,1.25,clamp(soil_grain*2.2,0.0,1.0));
 ground_soil=mix(ground_soil,mix(red_soil,black_soil,region.g),clamp(max(region.r,region.a)*1.4,0.0,1.0));
#endif
 // --- where it shows: the plants' own height decides, so an edge is leaves, not a blur ---
 float show=base_bare*mix(.9,.35,rank)+smoothstep(.54,.76,patches*.72+detail*.28)*mix(.34,.10,max(under_canopy,rank));
 show=max(show,cleared*mix(.35,.95,smoothstep(.3,.7,fine*.6+detail*.4))*(1.0-under_canopy*.5));
 show=max(show,gap*mix(.25,.62,fine));
#ifdef REGIONAL
 show=clamp(show+region.r*.55*smoothstep(.36,.66,patches*.34+detail*.30+fine*.36)+region.a*(.75+.25*detail),0.0,1.0);
#endif
 // Trodden murram: as the cess shoulder, browned laterite.
 vec3 murram=min(grit,vec3(2.0))*vec3(.165,.100,.058)*(.8+detail*.4);
 ground_soil=mix(ground_soil,murram,max(strip_path,cleared*.55));
 show=max(show,strip_path);
 // The side drain in dry weather: a shallow dip in the bare earth, in soft shade, broken by what has
 // fallen into it. (Among plants the carpet draws the ditch, verge_carpet.gdshader.)
 float ditch=strip_drain>0.0 ? strip_drain*strip_drain*(3.0-2.0*strip_drain)*smoothstep(.15,.65,fine*.5+detail*.5) : 0.0;
 // Weeds come up here and there even on trodden ground.
 float sprout=smoothstep(.60,.70,texture(macro_noise,xz/2.0+vec2(.43,.19)).r)*smoothstep(.40,.60,detail);
 show*=1.0-sprout*(1.0-strip_path*.8)*.75;
 if(yard+trod>0.0){
  // Swept every morning: even and pale, hardly a stone, a little sand drifted over the red.
  vec3 swept=mix(vec3(.185,.150,.106),vec3(.225,.128,.072),max(laterite_patch,.35))*mix(.86,1.10,detail)*mix(.92,1.06,clamp(soil_grain*7.0,0.0,1.0));
#ifdef REGIONAL
  swept=mix(swept,mix(red_soil,black_soil*1.5,region.g)*1.12,clamp(max(region.r,region.a)*1.4,0.0,.8));
#endif
  swept*=mix(1.0,.80,under_canopy);
  ground_soil=mix(ground_soil,swept,max(yard,trod*.8));
  show=max(show,max(yard,trod*mix(.72,1.0,fine)));
 }
 // In dry country the growth thins and yellows before the earth is bare, over a metre or two.
 float open_edge=dryness*(1.0-max(yard,trod));
 float soft=mix(.16,.46,open_edge);
 float bare=smoothstep(-soft,soft,show*1.32-.16-growth.a*.62*(1.0-show)-(fine-.5)*.3);
 vegetation=mix(vegetation,carpet_dry(vegetation,1.0)*1.12,open_edge*smoothstep(.10,.55,show)*.8);
 // Far off the leaves are too small to decide; in the dry every hollow between them showed as a dark net.
 float even=max(smoothstep(.05,.6,footprint),smoothstep(35.0,80.0,eye_distance)*.85*dryness);
 bare=mix(bare,show,even);
#ifdef REGIONAL
 float garden=smoothstep(.42,.70,texture(macro_noise,xz/73.142857+vec2(.57,.13)).r);
 // Forest floor: leaf litter and shade between the stems.
 vegetation*=mix(1.0,mix(1.0,.72,garden),region.b);
#endif
 ALBEDO=mix(vegetation*mix(.80,1.06,smoothstep(.0,.8,growth.a)),ground_soil,bare);
 ALBEDO*=1.0-ditch*.34;
 NORMAL_MAP=mix(vec3(plant_n*.5+.5,1.0),texture(soil_normal,soil_uv0).rgb,bare);
 // Laterite cut faces (vertex alpha >= .98): project the soil texture side-on
 // and add the horizontal banding of weathered laterite.
 float face=earth*smoothstep(.33,.37,e);
 float face_rock=0.0;   // the steep, bare part of a cut face
 if(face>0.0){
  vec3 ground_albedo=ALBEDO;vec3 ground_normal=NORMAL_MAP;
  // Triplanar on the two vertical planes: no swirl where the face curves.
  vec2 w=abs(world_normal.xz)+vec2(.001);w/=w.x+w.y;
  vec2 uv_x=vec2(xz.y,world_y)/2.56;
  vec2 uv_z=vec2(xz.x,world_y)/2.56;
  vec2 face_uv=w.x>w.y?uv_x:uv_z;
  vec3 rock=texture(soil_albedo,uv_x).rgb*w.x+texture(soil_albedo,uv_z).rgb*w.y;
  // The layers lie nearly level, but wander up and down by about a metre along the cut, and show faintly (laterite, not sandstone).
  float along=face_uv.x*2.56;
  float wander=texture(macro_noise,vec2(along*.0131,.31)).r-.5;
  float band=texture(macro_noise,vec2(along*.0157+.4,(world_y+wander*2.4)*.13)).r;
  // Dark water stains, only here and there where water comes over the crest, never ruler straight:
  // even stripes over level layers made a checked cloth of a whole hillside (28 December 2026).
  float seep=smoothstep(.48,.66,texture(macro_noise,vec2(along*.047+.17,world_y*.021+.63)).r);
  float streak=mix(.6,texture(macro_noise,vec2((along+wander*3.0+band*.9)*.171,world_y*.016)).r,seep);
  float rock_grain=dot(rock,vec3(.299,.587,.114));
  vec3 laterite=min(mix(vec3(rock_grain/.071),rock/soil_mean,.4),vec3(2.0))*mix(vec3(.125,.066,.038),vec3(.235,.108,.050),smoothstep(.05,.95,band))*mix(.62,1.04,smoothstep(.3,.6,streak));
  // Grass and creepers hang over the crest and gather at the foot.
  float grows=smoothstep(.5,.78,texture(macro_noise,face_uv*.31+vec2(.13,.57)).r);
  // Weight 0 at the rock line (rough grassed slope) to 1 on a steep face.
  float rock_weight=smoothstep(.35,.75,e);
  face_rock=rock_weight*face;
  // Steeper than about 45 degrees it is laterite with a little moss; what grows there are plants
  // (game/verge_growth.gd _face).
  float cover=mix(.85,grows*.30,rock_weight);
  // Its edge is leaves, as on the flat.
  cover=mix(smoothstep(.36,.62,cover+(growth.a-.45)*.40+(fine-.5)*.35),cover,smoothstep(.05,.6,footprint));
  vec3 moss=mix(vegetation*.92,mix(laterite,vec3(.050,.066,.028)*(.6+.8*fine),.75),rock_weight);
  ALBEDO=mix(laterite,moss,cover);
  NORMAL_MAP=mix(texture(soil_normal,face_uv).rgb,vec3(plant_n*.5+.5,1.0),cover);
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
 float gather=(broad-.5)*mix(.7,.5,rank)-under_canopy*.45+bare*.18*(1.0-rank)+strip_gather+trod*.35+yard*.10;
 if(extreme_detail>0.0) {
  float strength=clamp(extreme_detail,0.0,1.0);
  // Reuse the licensed mipmapped finishes at a second, close-range scale.
  // All coordinates still derive from absolute route UV, never world origin.
  float resolved=extreme_detail_filter(xz*8.0);
  // The leaves are drawn at their own size already: only the bare soil takes a second, closer scale.
  if(bare>.05){
   vec2 soil_uv=xz*.8333984375+vec2(.79,.23);
   float soil_close=dot(texture(soil_albedo,soil_uv).rgb,vec3(.299,.587,.114));
   ALBEDO*=1.0+(soil_close-.35)*.35*strength*resolved*bare;
   vec3 base_bump=NORMAL_MAP*2.0-1.0;
   base_bump.xy+=(texture(soil_normal,soil_uv).rg*2.0-1.0)*.3*strength*resolved*bare;
   NORMAL_MAP=normalize(base_bump)*.5+.5;
  }
  float breakup=fine;float grain=.5;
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
  float crown=crown_shelter(local_xz,CAMERA_POSITION_WORLD.xz);
  vec4 gw=land_under_crown(land_water(local_xz),crown);
  // The shape of the land (GROUND's topology): hollows, flats, a cutting's side drains and
  // an embankment's toe gather water; crowns, slopes and the formation shed it; `flow` is how
  // much land drains through a place (rills and gullies run fuller there).
  vec4 shape=weather_land_raw(local_xz);
  gather+=shape.x<0.0?shape.x*mix(1.0,.4,rank):shape.x; // (beside the line as the carpet: land_verge_gather)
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
  // Earth that is drawn red soaks as red earth, whatever made it red.
  red=max(red,smoothstep(.30,.60,1.0-ALBEDO.b/max(ALBEDO.r,.01))*bare);
  vec3 soil_soak=mix(vec3(.80,.79,.78),vec3(.50,.44,.40),red);
  vec3 soaked=ALBEDO*mix(vec3(.74,.78,.74),soil_soak,bare)*mix(1.0,.86,gw.y*bare);
  // Soaked through, bare earth stays deep and dark for hours after its film has gone.
  ALBEDO=mix(ALBEDO,soaked,max(wet,bare*mix(.85,.92,red)*smoothstep(.10,mix(.6,.42,red),gw.y)));
  // Not too glossy: rougher than it looks in a close-up, or every wet field turns to sky;
  // a bank or cut face seen at a grazing angle rougher still (a film on a slope is a sheen,
  // never a mirror of the sky).
  float steep_wet=smoothstep(.15,.6,length(wn.xz));
  ROUGHNESS=mix(ROUGHNESS,mix(mix(.50,mix(.42,.36,red),bare),.62,steep_wet),wet);
  SPECULAR=mix(SPECULAR,mix(mix(.36,.30,bare),.22,steep_wet),wet);
  // Mud: bare earth and the trodden path in saturated ground, soft and glossy, with water
  // lying in the foot and wheel marks along the path.
  float mud=clamp(bare*.75+strip_path+trod*.5,0.0,1.0)*smoothstep(.22,.75,gw.y)*wet*level;
  // Where water stood and has gone: a skin of silt over the bare ground and the flattened grass,
  // its edge a pale tide line.
  vec2 tide=tide_mark(land_puddle_level(local_xz,gather+mud*.35)-.03,gw)*level*(1.0-face)*near_eye;
  if(tide.x+tide.y>0.0){
   float bareish=max(bare,strip_path);
   ALBEDO=mix(ALBEDO,vec3(.215,.160,.105)*(1.0-.45*wet),clamp(tide.x*mix(.22,.45,bareish)+tide.y*mix(.18,.40,bareish),0.0,1.0));
  }
  ALBEDO*=mix(1.0,.82,mud);
  // Worked soft by the rain, its grain is under a skin of water: a sheen, in patches.
  float skin=mud*mix(.45,1.0,smoothstep(.35,.65,detail*.5+fine*.5));
  NORMAL_MAP=mix(NORMAL_MAP,vec3(.5,.5,1.0),skin*.65);
  ROUGHNESS=mix(ROUGHNESS,.15,skin);
  SPECULAR=mix(SPECULAR,.75,mud);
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
    water.x*=mix(1.0-smoothstep(.42,.72,growth.a-water.z*.45),1.0,max(bare,strip_path));
    if(water.x+water.y>0.0){
     // Under the trees the canopy keeps dripping for a while after the rain: rings in the
     // puddles there, fewer as the leaves drain (the film), none in the open.
     float drip=max(under_canopy*smoothstep(.25,.8,gw.x)*(1.0-smoothstep(.05,.35,gw.w))*.45,max(-crown,0.0)*.5);
     vec2 slope=wet_ripples_at(local_xz,max(gw.w,drip),TIME,footprint)*water.x;
     if(rank>0.0) slope+=land_pool_air(local_xz,TIME,eye_distance)*water.x*rank;
     // A soaked darker shore fading out round the water; shallow at the waterline (the bed
     // and grass show through, half a mirror), deepening inward (a part-wet rim at mid
     // roughness read as a pale halo, like a decal's edge).
     float whole=water.x*mix(.5,1.0,water.z);
     vec3 bed=ALBEDO*mix(1.0,.52,max(water.y*.75,water.x));
     // (Beside the line the colour of the carpet's water, which goes on from it.)
     ALBEDO=mix(bed,land_muddy_water(0.0)*mix(.8,mix(.75,.42,water.z),rank),mix(water.z,1.0,mix(.35,.8,rank))*water.x*smoothstep(mix(.30,.05,rank),mix(.85,.30,rank),gw.z)*mix(.75,.92,rank));
     ROUGHNESS=mix(mix(ROUGHNESS,.28,water.y),.03+.05*gw.w,whole);
     AO=min(AO,wet_puddle_ambient(water.x));
     SPECULAR=mix(SPECULAR,mix(.5,land_pool_mirror(local_xz,(INV_VIEW_MATRIX*vec4(VIEW,0.0)).y,eye_distance),rank),whole);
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
    // Its edge is leaves and lumps of earth, not a line: what grows on the lip leans over the water.
    float bank=strip_drain+edge_n-.16+(fine-.5)*.45-growth.a*.36;
    float soaked=smoothstep(.0,.35,bank)*max(wet,smoothstep(.0,.3,gw.z));
    ALBEDO*=mix(1.0,.6,soaked);
    ROUGHNESS=mix(ROUGHNESS,.30,soaked);
    // The bank's lip shades the water (it lies lower), and grass and weeds hang over it.
    float lip=smoothstep(.0,.25,bank)*(1.0-smoothstep(.25,.6,bank));
    float overhang=smoothstep(.45,.75,detail*.6+wet_noise(wet_cells(local_xz,4.0))*.4)*(1.0-smoothstep(.2,.7,bank));
    // (Never up to the growth's own edge: a muddy margin is left on both sides.)
    float low=1.0-fill*.84;
    float in_drain=smoothstep(low,low+.16,bank)*smoothstep(.12,.25,fill);
    if(in_drain>0.0){
     float downhill=dot(wn.xz,strip_along)+(wet_noise(wet_cells(local_xz,.00390625))-.5)*.02;
     vec2 run=strip_along*(downhill<0.0?-1.0:1.0);
     float middle=smoothstep(.55,.95,strip_drain);
     // The moving surface on High and up (weather_detail); still water below.
     vec4 flow=weather_detail>=1.0 ? land_runoff(local_xz,run,1.0,(.4+1.8*fill)*mix(.6,1.2,middle),TIME,footprint) : vec4(0.0);
     vec2 rings=wet_ripples_at(local_xz,gw.w,TIME,footprint);
     float foam=smoothstep(.35,.9,flow.y)*middle*smoothstep(.45,.9,fill);
     in_drain*=1.0-overhang;
     vec3 water_col=land_muddy_water(0.0)*mix(.40,.8,smoothstep(.0,.5,bank-low));
     ALBEDO=mix(ALBEDO,mix(water_col,land_muddy_water(1.0),foam*.8),in_drain)*(1.0-lip*.45);
     // Glossy but broken, and darker than the ground beside it, never a pale path: the
     // moving ripples split the sky into streaks over dark brown water.
     ROUGHNESS=mix(ROUGHNESS,mix(.05+.04*gw.w,.5,foam),in_drain);
     SPECULAR=mix(SPECULAR,.8,in_drain);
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
