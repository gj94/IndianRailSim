// House weathering (docs/house-weathering.md): monsoon wear drawn over every building
// that uses scenery_architecture.gdshader (houses, shops, mapped buildings, towns).
// No textures of its own and no geometry: rain streaks under storeys, eaves and sills,
// algae on the damp (north and low) faces, a dark plinth and rising damp, faded and
// patched paint, flaking plaster, mossy and blackened roof tiles, rusty tin.
// house_wear 0 is the old look exactly (TRAIN_GAME_NO_HOUSE_WEAR=1, scenery_library.gd).
// Needs hash(vec2) and noise(vec2) from the including shader.
uniform float house_wear = 1.0;

// A small fixed value from the building's seed, 0..1.
float hw_pick(float seed,float salt) { return fract(sin(seed*91.17+salt*17.31)*43758.5453); }

// Value noise in four octaves, 0..1: ragged edges instead of round blots.
float hw_fbm(vec2 q) {
 return noise(q)*.5+noise(q*2.07+vec2(5.3,1.7))*.25+noise(q*4.13+vec2(1.1,8.9))*.15+noise(q*8.31+vec2(3.7,2.2))*.10;
}

// The four materials that are plaster or concrete (painted walls, shop-house
// distemper, mapped buildings, foundations).
bool hw_plastered(int category) { return category==1 || category==10 || category==11; }

// Rain on the buildings (agent wetqa, 10 Dec 2026; as kerala_station_building.gdshader does
// for the stations, docs/wet-weather.md): from the ground water map at the wall (the film, how
// long it has soaked, the rain now). Before this the houses, shops, mapped buildings, gang huts
// and lineside cabinets stayed dry and matte beside soaked ground. Lime plaster and old clay
// tile drink the rain and go dark, paint and tin hardly; plastered walls wet in runs below
// every storey line and eave that lengthen and widen with the soaking, roofs and terraces wet
// all over, soffits stay dry, the foot of a wall darkens in the splash band while it pours.
// Glossier while the film lasts. Nothing in dry weather (a uniform branch).
#include "res://game/shaders/weather_ground.gdshaderinc"
void house_wet(int category,vec3 p,vec3 n,float h,inout vec3 albedo,inout float rough) {
 if(weather_ground_any()<=0.0) return;
 vec4 gw=weather_ground(p.xz);
 float film=max(gw.r,gw.g*.55);
 if(film<=.002 && gw.a<=.002) return;
 float top=clamp(n.y,0.0,1.0);
 float underside=1.0-smoothstep(-.6,-.2,n.y);
 bool plaster=hw_plastered(category);
 float porosity=plaster ? .80 : (category==2 ? .60 : (category==3 ? .05 : (category==9 ? .55 : .40)));
 float soaked=weather_ground_patchy(p.xz,film,0.0);
 float sheltered=1.0,held=0.0;
 if(plaster && top<.5) {
  vec2 side=normalize(vec2(-n.z,n.x)+vec2(.0001));
  float along=dot(p.xz,side);
  float column=noise(vec2(along*2.3,p.y*.12))*.7+noise(vec2(along*7.1,p.y*.4))*.3;
  float runs=smoothstep(mix(.72,.38,gw.g),mix(.86,.62,gw.g),column);
  sheltered=mix(.35,1.0,runs);
  held=wall_held(gw,runs)*(1.0-underside)*(1.0-top); // the runs are the last to go: dark, no shine
 }
 float wet=soaked*(1.0-underside)*mix(sheltered,1.0,top);
 if(h>-50.0 && top<.3) wet=max(wet,(1.0-smoothstep(.15,.75,h))*max(gw.a*1.2,gw.r*.6)*(1.0-underside));
 wet=clamp(wet,0.0,1.0);
 albedo*=mix(1.0,mix(.86,.48,porosity),max(wet,held));
 rough=mix(rough,mix(.10,.40,porosity),wet);
}

// albedo and roughness of a surface, worn. p: world position; n: world normal;
// h: height above the building's floor (metres, < -50 when unknown);
// seed: the building's own 0..1; storey: storey height (m); mpp: metres per pixel
// (house_mpp(world position) in the fragment), so detail finer than the pixels fades to
// its average instead of sparkling in the distance.
float house_mpp(vec3 p) { return max(length(dFdx(p)),length(dFdy(p))); }
// keep: how much of the wear this building shows (1 all; the drawn houses' newer ones less).
void house_weather_by(float keep,int category,vec3 p,vec3 n,float h,float seed,float storey,float mpp,inout vec3 albedo,inout float rough) {
 float k=min(house_wear,1.0)*keep;
 if(k<=0.0 || category==4) return;
 // house_wear 2 (TRAIN_GAME_HOUSE_WEAR=debug): flat colours by category, to see what is covered.
 if(house_wear>1.5) {
  albedo=category==2 ? vec3(0,1,0) : (category==3 ? vec3(0,0,1) : (category==9 ? vec3(1,1,0) : (category==11 ? vec3(1,0,1) : vec3(1,0,0))));
  return;
 }
 bool vertical=abs(n.y)<.55;
 vec2 side=normalize(vec2(-n.z,n.x)+vec2(.0001));
 // Along the face (metres), so streaks stay vertical on any wall orientation.
 float along=vertical ? dot(p.xz,side) : p.x+p.z*.37;
 float y=p.y;
 bool known=h>-50.0;
 // Below the nearest storey line, eave or slab edge above (m).
 float below=mod((known ? 3.28-h : 3.28-y),storey);
 // The damp faces: north (map -z) and the shaded lower walls.
 float north=clamp(-n.z,0.0,1.0);
 float age=mix(.45,1.0,hw_pick(seed,1.0));
 float fine=1.0-smoothstep(.012,.045,mpp); // flakes, lichen, hairline runs (about 10 cm)
 float mid=1.0-smoothstep(.04,.13,mpp);    // streak lanes, single tiles (25-30 cm)
 if(hw_plastered(category)) {
  if(vertical) {
   // Paint: faded towards chalky grey by sun and rain, a few repainted patches.
   float fade=mix(.25,.75,hw_pick(seed,2.0))*k;
   float lum=dot(albedo,vec3(.30,.59,.11));
   albedo=mix(albedo,vec3(lum)*vec3(1.05,1.03,.98),fade*.50)*(1.0+fade*.05);
   // Road dust and soot over everything, more on older buildings: no wall stays clean.
   albedo=mix(albedo,albedo*vec3(.78,.76,.70),age*.65*k);
   vec2 q=vec2(along,y);
   // (Each skip below only leaves out work whose weight is exactly zero there: the
   // picture is the same, the noise is not paid for. perf agent, 10 Dec 2026.)
   if(hw_pick(seed,3.0)>=.35) {
    float patch_=smoothstep(.56,.62,hw_fbm(q*.38+seed*37.0));
    albedo*=mix(vec3(1.0),vec3(1.07,1.05,1.02)+vec3(0.0,.015,.03)*hw_pick(seed,4.0),patch_*.85*k);
   }
   // Plaster gone: grey cement and a dark edge where paint flaked off, ragged
   // (several octaves), in the parts of the wall that are worst.
   // Only painted walls flake (a bare dark plinth or cement wall has nothing to lose).
   // Skipped where the pixels are too coarse to show it (the GPU branch is coherent).
   float flake=0.0,rim=0.0;
   if(fine>0.0 && lum>.22) {
    float worst=smoothstep(.50,.72,hw_fbm(q*.27+seed*5.0));
    float flake_field=hw_fbm(q*5.2+seed*11.0)+worst*.07;
    flake=smoothstep(.715,.73,flake_field)*smoothstep(.22,.42,lum)*fine;
    rim=(smoothstep(.70,.715,flake_field)-smoothstep(.715,.73,flake_field))*smoothstep(.22,.42,lum)*fine;
    albedo=mix(albedo,vec3(.50,.49,.45)*(.85+.3*noise(q*9.0)),flake*.80*age*k);
   }
   // Distemper never goes on evenly: broad brush-to-brush unevenness.
   albedo*=mix(1.0,mix(.90,1.06,hw_fbm(q*vec2(.9,.6)+seed*3.0)),k);
   albedo*=1.0-max(rim,0.0)*.30*k;
   // Rain streaks: hang from every storey line, eave and sill, each its own length,
   // narrow and uneven (two widths of runs).
   float lane=floor(along*4.0);
   float reach=mix(.35,2.7,hash(vec2(lane,floor(seed*977.0))))*age;
   // Past the mid distance the lanes are their average (.30): no noise for them there.
   float band=.30;
   if(mid>0.0) {
    band=smoothstep(.52,.76,noise(vec2(along*4.0,y*.12+seed*9.0)));
    if(fine>0.0) band=max(band,smoothstep(.62,.80,noise(vec2(along*11.0,y*.25+seed*3.0)))*.8*fine);
    band=mix(.30,band,mid);
   }
   reach=mix(1.2*age,reach,mid);
   float hang=(1.0-smoothstep(0.0,reach,below+(mid>0.0 ? noise(vec2(along*6.0,seed))*.3*mid : 0.0)))*band;
   // ... and from each window sill (about a metre above the storey's floor).
   hang=max(hang,band*.65*(1.0-smoothstep(.04,1.2,mod(.97-(known ? h : y),storey))));
   // A dark damp line right under each slab or chajja, and below it a grey curtain of
   // old runs that fades down the wall (most of the facade's grime from afar).
   float eave=(1.0-smoothstep(.0,.30,below))*.50;
   float curtain=(1.0-smoothstep(0.0,mix(.9,2.2,age),below))*(.35+.65*noise(vec2(along*1.3,seed*17.0)))*.62;
   float streak=clamp(hang*.85+eave+curtain,0.0,1.0)*k;
   albedo=mix(albedo,albedo*vec3(.26,.27,.23),streak);
   // Algae: black-green colonies, most on damp north and low faces, ragged edged.
   float damp_face=.35+.65*north;
   float low=known ? 1.0-smoothstep(.2,2.4,h) : .35;
   // Grown up from the ground and down along the rain runs, not floating mid-wall.
   // (none on the upper walls of faces that do not look north)
   float grows=clamp(low*.9+north*.35,0.0,1.0);
   float algae=0.0;
   if(grows>0.0) {
    float colony=hw_fbm(q*vec2(1.1,.45)+seed*23.0);
    algae=smoothstep(.50,.66,colony+low*.25-.06)*grows*damp_face*age*k;
    albedo=mix(albedo,vec3(.16,.19,.12)*(.8+.4*noise(q*5.0)),algae*.66);
   }
   if(known) {
    // Rising damp with a ragged tide line, then the dark plinth band and splash mud.
    float tide=mix(.45,1.25,noise(vec2(along*.9,seed*41.0)))*age;
    float rising=1.0-smoothstep(tide-.25,tide,h);
    albedo=mix(albedo,albedo*vec3(.52,.53,.46),rising*.75*k);
    float plinth=1.0-smoothstep(.40,.47,h);
    albedo=mix(albedo,vec3(.20,.21,.18)*(.8+.4*noise(vec2(along,y)*3.0)),plinth*.62*k);
    float splash=1.0-smoothstep(.0,.30,h);
    albedo=mix(albedo,vec3(.36,.27,.19),splash*.45*k);
    rough=mix(rough,1.0,(rising*.5+plinth*.3)*k);
   }
   rough=mix(rough,.95,(streak+algae)*.4);
  } else if(n.y>0.0) {
   // Flat concrete tops (terraces, parapet copings, sunshades): blackened by monsoon mould.
   float mould=smoothstep(.30,.75,noise(p.xz*.35+seed*13.0)*.7+noise(p.xz*1.9)*.3);
   albedo=mix(albedo,vec3(.07,.075,.06)*(.8+.5*noise(p.xz*4.0)),(.45+.50*mould)*max(age,.7)*k);
   rough=mix(rough,.97,.6*k);
  } else {
   // Soffits of slabs and sunshades: damp and dark.
   albedo*=mix(1.0,.62,k);
  }
 } else if(category==2) {
  // Clay tiles: each tile its own fired colour, the whole roof darkened with age,
  // black moss running down the slope and grey-green lichen spots.
  // Along the eave on a slope (so moss runs straight down it); world x/z on the flat.
  if(length(n.xz)>.15) along=dot(p.xz,side);
  vec2 tile=vec2(floor(along*3.4),floor(y*4.6));
  float t=mix(.5,hash(tile+vec2(floor(seed*311.0),17.0)),mid);
  albedo*=mix(1.0,mix(.70,1.18,t),k);
  albedo=mix(albedo,albedo*vec3(.78,.62,.55),step(.82,t)*.7*k);
  // Fired clay goes from orange to a dull brown-red in a few monsoons, then darker.
  // (Strong in albedo: after the tone mapping a 20 % darker albedo reads as 8 %.)
  // A clean roof in the sun reads about (.64,.50,.43) on screen, an old one about
  // (.47,.24,.20) (the user's video): the green and blue have to go most.
  float darken=mix(.65,1.0,hw_pick(seed,5.0));
  // Darker and duller together: a darkened orange alone only turns redder.
  float clay=dot(albedo,vec3(.30,.59,.11));
  vec3 old=mix(albedo*vec3(.50,.30,.26),vec3(clay)*vec3(.62,.45,.40),.38);
  albedo=mix(albedo,old,darken*k);
  float run=smoothstep(.46,.78,noise(vec2(along*1.9,y*.35+seed*7.0)));
  float blot=smoothstep(.50,.72,hw_fbm(vec2(along,y)*.55+seed*29.0));
  float moss=clamp(run*.6+blot*.7,0.0,1.0)*age*(.60+.40*north);
  albedo=mix(albedo,vec3(.075,.075,.06),moss*.66*k);
  float lichen=fine>0.0 ? smoothstep(.71,.73,hw_fbm(vec2(along,y)*11.0+seed*3.0))*age*fine : 0.0;
  albedo=mix(albedo,vec3(.13,.13,.10),lichen*.35*k);
  rough=mix(rough,.97,(moss*.5+.2)*k);
 } else if(category==3) {
  // Tin and steel: rust breaking through paint, darker runs below fixings.
  float rust=smoothstep(.55,.82,noise(vec2(along,y)*1.2+seed*19.0)*.7+noise(vec2(along*6.0,y*.6))*.3)*age;
  albedo=mix(albedo,vec3(.34,.17,.08)*(.8+.4*noise(vec2(along,y)*7.0)),rust*.62*k);
  rough=mix(rough,.9,rust*.7*k);
 } else if(category==9) {
  // Timber: silvered by sun where exposed, dark at the foot.
  float grey=hw_pick(seed,6.0)*.45*k;
  float lum=dot(albedo,vec3(.33));
  albedo=mix(albedo,vec3(lum*1.15)*vec3(.95,.93,.88),grey);
  if(known) albedo*=1.0-(1.0-smoothstep(.0,.6,h))*.35*k;
 }
 house_wet(category,p,n,h,albedo,rough);
}

void house_weather(int category,vec3 p,vec3 n,float h,float seed,float storey,float mpp,inout vec3 albedo,inout float rough) {
 house_weather_by(1.0,category,p,n,h,seed,storey,mpp,albedo,rough);
}

// Window grills: Kerala windows are barred (painted steel, every 11-12 cm, a
// cross-rail at a third and two thirds). Returns how much of the pixel is bar.
float house_grill(vec2 uv,float storey_y,float seed) {
 if(house_wear<=0.0) return 0.0;
 float bars=smoothstep(.80,.88,fract(uv.x/.115));
 float rails=1.0-smoothstep(.012,.03,abs(mod(storey_y,3.15)-1.62));
 return clamp(max(bars,rails)*step(.25,hw_pick(seed,7.0)),0.0,1.0)*house_wear;
}
