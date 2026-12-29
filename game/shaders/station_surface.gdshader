shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
global uniform float extreme_detail;
uniform vec3 extreme_route_origin = vec3(0.0);
// Photographic finishes in real metres, shared across the existing station surfaces.
uniform vec4 base_color : source_color = vec4(.6,.6,.6,1);
uniform sampler2D surface_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float surface_roughness = .8;
uniform float surface_metallic = .0;
uniform int surface_kind = 0;
uniform float metres = 2.0;
#include "res://game/shaders/extreme_surface_detail.gdshaderinc"
#include "res://game/shaders/weather_wet.gdshaderinc"
#include "res://game/shaders/roof_bounce.gdshaderinc"
global uniform vec4 weather_wind;
#define PASSING_WASH
#include "res://game/shaders/weather_passing.gdshaderinc"
varying vec3 world_position;
// Standing water at a level spot as wet_puddle, for `amount` of water to stand (the ground map's
// supply here, less what the roof keeps off): x under water, y the soaked shore round it.
vec2 st_puddle(vec2 xz, float gather, float amount) {
 if(amount<=.002) return vec2(0.0);
 float n=wet_noise(wet_cells(xz,.25))*.52+wet_noise(wet_cells(xz,1.0))*.32+wet_noise(wet_cells(xz,4.0))*.16;
 float level=n+gather*.42;
 float line=puddle_line(amount);
 float soft=max(.018,fwidth(level)*1.2);
 return vec2(smoothstep(line,line+soft,level),smoothstep(line-.10,line,level));
}
// What a wet floor by a shed mirrors, as a share of the sky's light. `at`: metres across and along the platform; `ray`:
// the mirrored ray, across, up and along; the eaves stand at e0 and e1 across, the columns at `line`, every 12 m from s0.
// The roof's dark underside and, under it, the white columns with their painted bands; where the ray leaves under the
// far eave, what stands on the far side (a shed, a wall, trees: up to some 15 degrees; a guess). Heights over the floor: station_platform_civil.gd.
float shed_mirror(vec2 at, vec3 ray, float e0, float e1, float line, float s0) {
 float a=abs(ray.x)<.002 ? (ray.x<0.0 ? -.002 : .002) : ray.x;
 float leaves=((a>0.0 ? e1 : e0)-at.x)/a;
 float enters=max(((a>0.0 ? e0 : e1)-at.x)/a,0.0);
 float soft=.12+.02*min(abs(leaves),40.0);
 float roof=step(0.0,leaves)*smoothstep(4.84-soft,4.84+soft,ray.y*leaves)*(1.0-smoothstep(4.84-soft,4.84+soft,ray.y*enters));
 float seen=mix(.28+.72*smoothstep(.22,.50,ray.y),.13,roof);
 float t=(line-at.x)/a;
 float s=at.y+ray.z*t-s0;
 float off=abs(s-12.0*floor(s/12.0+.5));
 float blur=fwidth(s);
 float h=ray.y*t;
 float half_width=.10+.10*min(abs(ray.z/a),6.0);
 float column=step(0.0,t)*(1.0-smoothstep(half_width,half_width+max(blur,.03),off))*(1.0-smoothstep(4.9,5.1,h))*(1.0-smoothstep(3.0,8.0,blur));
 float paint=h<.34 ? .30 : (h<.59 || (h>.84 && h<1.09) ? .04 : .62);
 return mix(seen,paint,column);
}
varying vec3 world_normal;
// Integer lattice hash: bit-identical for shared cell corners at any
// coordinate size (sin-based hashes lose precision far from the origin).
float hash(vec2 p) {
	uvec2 q = uvec2(ivec2(floor(p + .5)) + ivec2(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u; h *= 0x846ca68bu; h ^= h >> 16u;
	return float(h) * (1.0 / 4294967295.0);
}
float noise(vec2 p) {
 vec2 i=floor(p),f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
vec3 mapped_normal(vec3 n,vec3 p,vec2 uv,vec3 bump) {
 vec3 dp1=dFdx(p),dp2=dFdy(p);
 vec2 duv1=dFdx(uv),duv2=dFdy(uv);
 vec3 p2=cross(dp2,n),p1=cross(n,dp1);
 vec3 t=p2*duv1.x+p1*duv2.x,b=p2*duv1.y+p1*duv2.y;
 float scale=inversesqrt(max(max(dot(t,t),dot(b,b)),.00000001));
 return normalize(mat3(t*scale,b*scale,n)*bump);
}
void vertex() {
 world_position=(MODEL_MATRIX*vec4(VERTEX,1)).xyz;
 world_normal=MODEL_NORMAL_MATRIX*NORMAL;
}
void fragment() {
 // Across the platform (the way UV.x grows, away from the track) in world x, z, taken before
 // any branch: the wind blows rain in under the eaves along it, water sheets back along it.
 vec3 dpx=dFdx(world_position),dpy=dFdy(world_position);
 float dax=dFdx(UV.x),day=dFdy(UV.x);
 float dbx=dFdx(UV.y),dby=dFdy(UV.y);
 float det=dpx.x*dpy.z-dpx.z*dpy.x;
 vec2 across_dir=abs(det)>1e-9 ? vec2(dax*dpy.z-day*dpx.z,dpx.x*day-dpy.x*dax)/det : vec2(1.0,0.0);
 across_dir/=max(length(across_dir),1e-6);
 vec3 surface_position=world_position;
 // Whole finish shares one stable projection, so paver bevels stay aligned
 // with the existing joints. At zero this is the exact legacy position.
 if(extreme_detail>0.0) surface_position+=extreme_route_origin;
 vec3 n=abs(normalize(world_normal));
 vec2 p=surface_position.xy;
 if(n.y>n.x && n.y>n.z) p=surface_position.xz;
 else if(n.x>n.z) p=surface_position.zy;
 // Keep a high-precision rebased projection for added close detail. Do not
 // reconstruct this by subtracting the origin from already-quantized p.
 vec2 local_p=world_position.xy;
 vec2 origin_p=extreme_route_origin.xy;
 if(n.y>n.x && n.y>n.z) { local_p=world_position.xz; origin_p=extreme_route_origin.xz; }
 else if(n.x>n.z) { local_p=world_position.zy; origin_p=extreme_route_origin.zy; }
 vec2 paver_cells=p/.30;
 if(extreme_detail>0.0) paver_cells=extreme_paver_position(local_p,origin_p);
 vec2 uv=p/metres;
 vec3 tex=texture(surface_albedo,uv).rgb;
 float grain=dot(tex,vec3(.299,.587,.114));
 vec3 paint=base_color.rgb;
 float rough=surface_roughness;
 float metal=surface_metallic;
 float age=noise(p*.19)*.65+noise(p*1.7)*.35;
 float damp=(1.0-smoothstep(.08,1.4,surface_position.y))*.28;
 float streak=noise(vec2(p.x*3.4,p.y*.14));
 float wear=0.0;
 float depth=.55;
 if(surface_kind==2) {
  // Sheet overlaps and rain tracks follow the corrugated roof's fall.
  // Generated platform sheds (UV2.x = 1, station_platform_civil._sheet): UV runs
  // down the slope and along the track, and the vertex colour is the paint.
  bool generated=UV2.x>.5;
  vec2 sheet=generated ? vec2(UV.y/.96,UV.x/2.9) : vec2(surface_position.x/.96,surface_position.z/3.2);
  float panel=hash(floor(sheet));
  float seam=1.0-smoothstep(.006,.024,min(fract(sheet.x),1.0-fract(sheet.x)));
  if(extreme_detail>0.0) {
   float aa=max(fwidth(sheet.x),.0001);
   float filtered=1.0-smoothstep(.006-aa,.024+aa,min(fract(sheet.x),1.0-fract(sheet.x)));
   seam=mix(seam,filtered*extreme_detail_filter(sheet),clamp(extreme_detail,0.0,1.0));
  }
  float runoff=noise(vec2(surface_position.x*11.0,surface_position.z*.48));
  float rust=smoothstep(.62,.82,noise(p*2.0)+seam*.23)*(.15+panel*.38);
  if(generated) {
   // One sheet colour, gently weathered: no patchwork of panel tones from above.
   runoff=noise(vec2(UV.y*7.0,UV.x*.45));
   rust=smoothstep(.74,.92,noise(p*.9)+seam*.12)*.22;
   float rib_fade=1.0-smoothstep(.015,.05,fwidth(UV.y));
   float ribs=(.5+.5*sin(UV.y*82.7))*rib_fade;
   paint=COLOR.rgb*mix(.94,1.02,panel)*mix(.90,1.02,runoff)*(1.0-ribs*.07);
  } else {
   paint*=mix(.61,1.02,panel)*mix(.73,1.04,runoff);
  }
  paint=mix(paint,vec3(.115,.051,.022),rust);
  paint*=1.0-seam*(generated ? .12 : .27);
  rough=clamp(.53+rust*.40+(1.0-runoff)*.15,.4,.96);
  metal=mix(.32,.03,rust); depth=.18;
  if(generated) { rough=clamp(rough+.12,.55,.96); metal*=.45; }
 } else if(surface_kind==1 && UV2.x>.5) {
  // Generated platform floor (station_platform_civil.floor_quad): UV = (metres
  // across, metres along the platform), UV2 = (style, shade under a shed),
  // vertex colour = the finish. Style 2: 60 cm granite or Kota stone tiles;
  // style 1: cement concrete laid in 1 m bays (grey, or red oxide).
  // Style 3: the coping's precast slabs (a metre long, no joint across), plain concrete.
  // Station dressing (game/station_dressing.gd, docs/station-dressing.md) adds:
  // style 4: red-brown interlocking pavers (the edge band of the Kerala platforms),
  // style 5: small red quarry tiles, style 6: black-and-white chequered tiles,
  // style 7: the yellow tactile strip (raised domes).
  int style=int(floor(UV2.x+.001));
  bool coping=style==3;
  float tile=coping ? 1.0 : (style==2 ? .60 : (style==5 ? .20 : (style==6 ? .40 : (style==7 ? .30 : 1.0))));
  vec2 q=UV/tile;
  if(style==4) {
   // Stretcher-bond pavers 22 x 11 cm, every other row offset by half a paver.
   q=vec2(UV.x/.11,UV.y/.22);
   q.y+=mod(floor(q.x),2.0)*.5;
   tile=.11;
  }
  vec2 edge=min(fract(q),1.0-fract(q))*tile;
  if(style==4) edge=min(fract(q),1.0-fract(q))*vec2(.11,.22);
  if(coping) edge.x=1.0;
  float aa=max(fwidth(UV.x),fwidth(UV.y));
  float joint=(1.0-smoothstep(.002+aa*.5,.008+aa,min(edge.x,edge.y)))*(1.0-smoothstep(.02,.06,aa));
  if(style>=4) joint=(1.0-smoothstep(.003+aa*.5,.010+aa,min(edge.x,edge.y)))*(1.0-smoothstep(.015,.045,aa));
  float variation=hash(floor(q));
  paint=COLOR.rgb*mix(.84,1.08,grain)*mix(style==2 ? .91 : (style==4 ? .80 : .96),1.04,variation);
  if(style==6) paint=mod(floor(q.x)+floor(q.y),2.0)>.5 ? vec3(.022,.022,.024)*mix(.9,1.1,variation) : vec3(.62,.62,.60)*mix(.92,1.04,variation);
  if(style==7) {
   // Raised domes on the tactile tiles: a light-facing ring in the albedo, filtered at range.
   vec2 dot_cell=fract(UV/.05)-.5;
   float dome=(1.0-smoothstep(.16,.24,length(dot_cell)))*(1.0-smoothstep(.006,.02,aa));
   paint*=1.0+dome*.12;
  }
  paint=mix(paint,paint*.52,joint*.7);
  // Out in the open the joints grow moss and grass in patches (Kollam's platform ends).
  float open_air=1.0-clamp(UV2.y,0.0,1.0);
  float weedy=smoothstep(.55,.75,noise(UV*vec2(.35,.22)+vec2(3.0,11.0)))*open_air;
  if(style!=6 && style!=7) paint=mix(paint,vec3(.10,.16,.05)*mix(.7,1.3,noise(UV*7.0)),joint*weedy*.85);
  if(!coping) {
   // Wear of an Indian platform: patched slabs (a lighter or darker cement in whole bays), dark
   // stains where people stand and wait, red-brown betel spit near the columns and the bins,
   // and grime gathered in the joints towards the platform's rear.
   vec2 bay=floor(UV/vec2(1.2,1.5));
   float patch_=step(style>=4 ? .985 : .95,hash(bay+vec2(17.0,3.0)));
   // A patch is the bay re-laid in grey cement, not quite square to the joints.
   vec2 in_bay=fract(UV/vec2(1.2,1.5));
   patch_*=step(.12,in_bay.x)*step(in_bay.x,.88)*step(.10,in_bay.y)*step(in_bay.y,.82+hash(bay)*.15);
   paint=mix(paint,vec3(.40,.39,.36)*mix(.9,1.1,grain),patch_*.85);
   if(style==4 || style==5) {
    // The red band's own wear: tiles fired a shade apart, some replaced in a duller or
    // browner red, a few broken out to the grey bed, dirt packed into the joints, and the
    // red worn dull and grey-brown along the line where people walk and wait.
    vec2 cell=floor(q);
    float h=hash(cell+vec2(41.0,7.0));
    paint*=mix(.82,1.10,hash(cell+vec2(3.0,29.0)));
    paint=mix(paint,paint*vec3(.80,.86,.92)+vec3(.03,.02,.01),step(.90,h));
    vec2 fq=fract(q)-.5;
    float chip=step(.975,h)*(1.0-smoothstep(.18,.30,length(fq+vec2(hash(cell)-.5,hash(cell+vec2(1.0)) -.5)*.4)));
    paint=mix(paint,vec3(.27,.26,.24)*mix(.85,1.1,grain),chip);
    float trodden=smoothstep(.35,.75,noise(UV*vec2(.6,.08)+vec2(0.0,5.0)));
    float lum=dot(paint,vec3(.3,.59,.11));
    paint=mix(paint,vec3(lum)*vec3(1.05,.95,.88),trodden*.38);
    paint=mix(paint,vec3(.09,.07,.05),joint*.45);
   }
   if(style==1 || style==2) {
    // The floor behind the bands: cement or kota stone gone grey, darker in the open, where the rain
    // and years of sweeping leave wide water stains; a third darker there than when it was laid.
    float lum=dot(paint,vec3(.3,.59,.11));
    paint=mix(paint,vec3(lum)*vec3(1.0,.985,.94),.5)*mix(.90,.60,open_air);
    float wide=noise(UV*vec2(.23,.12)+vec2(23.0,5.0))*.55+noise(UV*vec2(.75,.5)+vec2(31.0,2.0))*.45;
    paint*=1.0-smoothstep(.42,.60,wide)*mix(.14,.42,open_air);
    float brown=noise(UV*vec2(.31,.17)+vec2(3.0,47.0));
    paint*=mix(vec3(1.0),vec3(.98,.90,.78),smoothstep(.40,.75,brown)*mix(.5,1.0,open_air));
   }
   float blot=noise(UV*vec2(1.3,.9)+vec2(7.0,0.0))*.6+noise(UV*4.1)*.4;
   paint*=1.0-smoothstep(.62,.80,blot)*.22;
   vec2 spit_cell=floor(UV/.9);
   vec2 spit_at=(vec2(hash(spit_cell+vec2(5.0,1.0)),hash(spit_cell+vec2(2.0,9.0)))-.5)*.6;
   float spit=(1.0-smoothstep(.03,.09+noise(UV*14.0)*.05,length(fract(UV/.9)-.5-spit_at)))*step(.93,hash(spit_cell+vec2(11.0,4.0)));
   paint=mix(paint,vec3(.13,.040,.028),spit*.7);
   // Cast-iron drain gratings along the rear of a side platform, every 15 m.
   float code=COLOR.a-(COLOR.a>.5 ? .5 : 0.0);
   if(code>.001 && UV2.y>.5) {
    // Red-brown betel spit and grime round the foot of the shed's columns.
    float code3=code-(code>=.25 ? .25 : 0.0);
    float cw=code3*64.0;
    float col_lat=code>=.25 ? 2.02+cw : 2.02+cw*.5;
    float s0=fract(UV2.x)/.4*12.0;
    float s_c=s0+12.0*floor((UV.y-s0)/12.0+.5);
    vec2 d=vec2(UV.x-col_lat,UV.y-s_c);
    float r=length(d);
    float ring=(1.0-smoothstep(.22,.55+noise(UV*6.0)*.3,r))*step(.12,r);
    float red=ring*smoothstep(.45,.7,noise(UV*5.0+vec2(s_c,0.0)))*step(.35,hash(vec2(s_c,col_lat)));
    paint=mix(paint,vec3(.26,.06,.04),red*.7);
    paint*=1.0-ring*.18;
   }
   if(code>.001 && code<.25 && style<4) {
    float w=code*64.0;
    vec2 g=vec2(UV.x-(2.02+w-.55),mod(UV.y+7.5,15.0)-7.5);
    if(abs(g.x)<.25 && abs(g.y)<.45) {
     float rim=step(.21,abs(g.x))+step(.41,abs(g.y));
     float slot=step(.5,fract(g.y/.06+.25));
     vec3 iron=vec3(.07,.065,.06)*mix(.8,1.2,noise(UV*9.0));
     paint=mix(iron*(1.0+slot*.6),vec3(.10,.09,.08),clamp(rim,0.0,1.0));
     joint=0.0;
    }
   }
  }
  wear=(1.0-age)*.12+damp*.3; depth=.40;
 } else if(surface_kind==1) {
  vec2 cell=floor(p/.30);
  vec2 edge=min(fract(p/.30),1.0-fract(p/.30))*.30;
  float joint=1.0-smoothstep(.002,.006,min(edge.x,edge.y));
  float paver_variation=hash(cell);
  if(extreme_detail>0.0) {
   vec2 detail_edge=min(fract(paver_cells),1.0-fract(paver_cells))*.30;
   float aa=max(max(fwidth(local_p).x,fwidth(local_p).y),.0001);
   float filtered=1.0-smoothstep(.002-aa,.006+aa,min(detail_edge.x,detail_edge.y));
   joint=mix(joint,filtered*extreme_detail_filter(local_p/.30),clamp(extreme_detail,0.0,1.0));
   // The same periodic hash used by detail noise keeps neighbouring tiles
   // continuous when the bounded origin phase crosses its 4096-cell period.
   paver_variation=mix(paver_variation,extreme_hash(floor(paver_cells)),clamp(extreme_detail,0.0,1.0));
  }
  paint*=mix(.62,1.08,grain)*mix(.82,1.05,paver_variation);
  paint=mix(paint,vec3(.064,.057,.043),joint*.64);
  wear=(1.0-age)*.19; depth=.75;
 } else if(surface_kind==4) {
  paint=tex*.55; depth=.65; rough=.94;
 } else if(surface_kind==5) {
  paint*=.70; rough=.18; metal=.30; depth=.0;
 } else {
  paint*=mix(.65,1.12,grain);
  wear=damp+(1.0-age)*.14+smoothstep(.53,.82,streak)*.13;
  if(surface_kind==6) { wear*=.42; depth=.12; }
 }
 ALBEDO=paint*mix(vec3(1),vec3(.37,.34,.26),clamp(wear,0.0,.6));
 vec3 bump=texture(surface_normal,uv).rgb*2.0-1.0;
 bump.xy*=depth;
 vec3 geometric_normal=NORMAL;
 NORMAL=mapped_normal(NORMAL,VERTEX,uv,normalize(bump));
 ROUGHNESS=clamp(rough*.70+texture(surface_rough,uv).r*.30+wear*.12,.15,1.0);
 METALLIC=metal;
 SPECULAR=.32;
 if(surface_kind==1 && UV2.x>.5) {
  // Under a shed the floor sees little sky: less blue ambient and no sky
  // reflection (it read slate-blue in the shade, survey item 5).
  // The shade also takes a warm cast: real shed floors are lit by the sunlit
  // ground and walls around them, not by blue sky alone.
  float shade=clamp(UV2.y,0.0,1.0);
  // (The bounced light knows the roof itself; more than a tenth here counted its shade twice: the floor was
  // fifty times darker than in the sun, where photographs show ten to twenty.)
  AO=1.0-shade*.10;
  AO_LIGHT_AFFECT=0.0;
  ALBEDO*=mix(vec3(1.0),vec3(1.16,1.02,.80),shade);
  // Matt cement and stone: little sky sheen at the driver's grazing angle.
  SPECULAR=.20*(1.0-shade*.8);
  ROUGHNESS=clamp(ROUGHNESS+.10+shade*.08,.15,1.0);
  EMISSION=roof_bounce(ALBEDO,.8)*shade;
 }
 if(extreme_detail>0.0 && surface_kind!=5) {
  float strength=clamp(extreme_detail,0.0,1.0);
  vec3 aggregate=extreme_noise_gradient(extreme_periodic_position(local_p,origin_p,vec2(9.0)));
  vec3 pores=extreme_noise_gradient(extreme_periodic_position(local_p,origin_p,vec2(32.0))+vec2(5.2,8.9));
  float pigment=(aggregate.x-.5)*.075+(pores.x-.5)*.035;
  vec2 slope=aggregate.yz*.060+pores.yz*.028;
  float rough_delta=(aggregate.x-.5)*.09+(pores.x-.5)*.045;
  if(surface_kind==1 && UV2.x<.5) {
   // A shallow bevel gives the existing 30 cm paver joints a light-facing
   // edge, not just a painted dark grid. It is filtered before becoming thin.
   vec2 cell=fract(paver_cells);
   vec2 edge=min(cell,1.0-cell)*.30;
   vec2 outward=sign(vec2(.5)-cell);
   vec2 bevel_axis=edge.x<edge.y ? vec2(outward.x,0) : vec2(0,outward.y);
   float bevel=(1.0-smoothstep(.004,.018,min(edge.x,edge.y)))
    *extreme_detail_filter(local_p*55.0);
   slope+=bevel_axis*bevel*.20;
   rough_delta+=bevel*.055;
  } else if(surface_kind==2) {
   // Fine rolled-sheet texture only; the authored roof owns corrugation.
   vec3 rolled=extreme_noise_gradient(extreme_periodic_position(local_p,origin_p,vec2(20.0,2.5)));
   slope=rolled.yz*vec2(.034,.010);
   pigment=(aggregate.x-.5)*.035;
   rough_delta=(rolled.x-.5)*.075;
  } else if(surface_kind==6) {
   // Painted metal is smoother than masonry and never inherits concrete pits.
   slope*=.20; pigment*=.30; rough_delta*=.45;
  } else if(surface_kind==4) {
   slope*=1.25;
  }
  ALBEDO*=1.0+pigment*strength;
  bump.xy-=slope*strength;
  NORMAL=mapped_normal(geometric_normal,VERTEX,local_p/metres,normalize(bump));
  ROUGHNESS=clamp(ROUGHNESS+rough_delta*strength,.18,1.0);
 }
 if(weather_ground_any()>0.0) {
  // Rain (docs/wet-weather.md "Platforms in the rain"): soaked finishes darken, everything turns
  // glossy, water stands on level floors and rings with the raindrops, all from the ground water
  // map at this place (weather_ground: the film, the soaked material, the water to stand, the
  // rain now). A sheet's underside and the floor under a shed stay nearly dry.
  vec4 gw=weather_ground(world_position.xz);
  float rain_here=gw.a;
  vec3 wn=normalize(world_normal);
  float up=clamp(wn.y,0.0,1.0);
  float sky=smoothstep(-.35,.15,wn.y);
  bool platform_floor=surface_kind==1 && UV2.x>.5;
  // Wet as the film and the soaked stone allow, drying in patches (the open end first).
  float footprint=length(fwidth(world_position.xz));
  float soaked=weather_ground_patchy(world_position.xz,max(gw.r,gw.g*.5),0.0);
  float film_joined=platform_floor ? hard_film(gw) : film_sheet(gw); // the film joined into a sheet: gloss comes with minutes of rain
  float water_amount=platform_floor ? hard_water(gw) : gw.b;
  float gather=.05;
  float drip=0.0;          // the eaves' drip line: splashed by the falling water, last to dry
  float sheeting=0.0;      // water running over the open floor towards the coping in heavy rain
  float covered=0.0;
  float prints=0.0;
  float thrown=0.0;        // that water while it still runs as a sheet
  float wash=0.0;          // thrown over the coping by a passing train, still wet
  float shed_e0=0.0,shed_e1=0.0,shed_line=0.0;
  vec2 rings=vec2(0.0);
  float standing=0.0;      // water standing or running here, also where the floor round it is dry again
  float pool=0.0;          // round a downpipe's shoe, and its runnel to the coping
  if(platform_floor) {
   // Under a shed (UV2.y along the platform, the eaves across it from COLOR.a: the face's width
   // / 32, + .5 where the eaves have gutters, 0 on an island whose roof overhangs the copings).
   // Rain blows in past the eave the windward side: about the eave's height times the wind
   // over the drops' fall speed, more in a squall; on the lee side hardly at all.
   float shade=clamp(UV2.y,0.0,1.0);
   // COLOR.a = width / 64 (+ .25 an island, + .5 guttered eaves: station_platform_civil eaves_code()).
   float code=COLOR.a;
   bool guttered=code>.5;
   float code2=code-(guttered ? .5 : 0.0);
   bool island=code2>=.25;
   float w=(code2-(island ? .25 : 0.0))*64.0;
   float centre=2.02+w*.5;
   float half_roof=min(5.0,w+1.0)*.5;
   float e0=island ? 1.52 : centre-half_roof;
   float e1=island ? 99.0 : centre+half_roof;
   shed_e0=e0;shed_e1=island ? 2.0*w+2.52 : e1;shed_line=island ? 2.02+w : centre;
   float wind_in=dot(weather_wind.xy,across_dir);
   float gusty=.7+.6*weather_wind.z;
   // (Splash and spray off the drip line and the coping carry a metre or two in even in still
   // air.) After the rain the band dries from its inner edge as the film goes: its width
   // follows the rain now or, after, the film left (the map's .r).
   float band_drive=max(rain_here,gw.r*.8);
   // What the storm blew in stays wet as long as the film does, after a long rain further in
   // (the map's soaking as the memory of it): it dries back from the inside.
   float lingering=2.6*gw.r*gw.g*(1.0-rain_here);
   float pen_near=.4+band_drive*1.8+lingering+5.04*max(wind_in,0.0)/7.0*gusty*smoothstep(.0,.3,band_drive);
   float pen_rear=.4+band_drive*1.8+lingering*.6+5.04*max(-wind_in,0.0)/7.0*gusty*smoothstep(.0,.3,band_drive);
   float inside=smoothstep(e0+pen_near*.6,e0+pen_near*1.3+.3,UV.x)*(1.0-smoothstep(e1-pen_rear*1.3-.3,e1-pen_rear*.6,UV.x));
   covered=shade*inside;
   sky*=1.0-covered*.9;
   // The drip line off an unguttered eave: the curtain lands about half a metre out.
   if(!guttered && !island) {
    float d0=(UV.x-(e0-.45))/.5, d1=(UV.x-(e1+.45))/.5;
    drip=shade*(exp(-d0*d0)+exp(-d1*d1));
   }
   // A downpipe's shoe (two columns in three at the big stations, station_platform_civil
   // shelters()) pours onto the floor beside its column: a pool spreading round it with the
   // water standing there, and a runnel across to the coping while it pours.
   if(guttered && shade>.5) {
    float s0=fract(UV2.x)/.4*12.0;
    float s_c=s0+12.0*floor((UV.y-s0)/12.0+.5);
    float col_lat=island ? 2.02+w : centre;
    if(mod(floor(s_c+.5),36.0)>=12.0) {
     float flow_now=max(rain_here,gw.b*.4);
     float d_along=UV.y-(s_c+.65);
     float r=length(vec2(d_along*.75,UV.x-col_lat));
     pool=(1.0-smoothstep(.25,1.3+gw.b*1.4,r))*smoothstep(.02,.25,max(flow_now,gw.r*.5));
     float runnel=(1.0-smoothstep(.06,.2,abs(d_along+.12*sin(UV.x*2.7))))*(1.0-step(col_lat,UV.x))*smoothstep(.25,.6,flow_now);
     pool=max(pool,runnel*.8);
    }
   }
   // What a train threw over the coping as it ran by (game/weather_passing.gd): a ragged band wet
   // through that stands as a sheet at first, runs off, and dries over the quarter hour after.
   if(passing_state.z>.5) {
    float w0=passing_wash(world_position.xz)*(1.0-smoothstep(48.0,58.0,length(VERTEX)));
    if(w0>.01) {
     float ragged=wet_noise(wet_cells(world_position.xz,2.0))*.6+wet_noise(wet_cells(world_position.xz,8.0))*.4;
     wash=smoothstep(ragged*.62,ragged*.62+.22,w0);
     covered*=1.0-wash*.92;
     thrown=smoothstep(.45,.9,w0)*wash;
     sky=max(sky,wash);
    }
   }
   // Wet footprints carried in under the roof, fading as they dry and further in.
   float depth_in=min(UV.x-e0,e1-UV.x);
   if(gw.r>.15 && covered>.3 && depth_in>0.0 && depth_in<7.0) {
    vec2 cell=floor(vec2(UV.x/.42,UV.y/.36));
    vec2 f=fract(vec2(UV.x/.42,UV.y/.36))-.5;
    float h=wet_hash(cell+vec2(31.0,7.0));
    vec2 o=(vec2(wet_hash(cell+vec2(3.0,1.0)),wet_hash(cell+vec2(5.0,9.0)))-.5)*.4;
    float ang=(h-.5)*1.2;
    vec2 q=mat2(vec2(cos(ang),sin(ang)),vec2(-sin(ang),cos(ang)))*(f-o);
    float foot=1.0-smoothstep(.75,1.0,length(q/vec2(.13,.30)));
    prints=foot*step(h,.55)*(1.0-smoothstep(1.0,7.0,depth_in))*smoothstep(.15,.6,gw.r);
    // A luggage trolley's two wheels, wet from the open, run along under the eave and dry out within some metres.
    float run_no=floor(UV.y/23.0),into=fract(UV.y/23.0)*23.0;
    float lane=UV.x-(e0+1.1+2.2*wet_hash(vec2(run_no,51.0))+.5*sin(UV.y*.23+run_no));
    float wheel=1.0-smoothstep(.018,.018+max(.012,fwidth(UV.x)),abs(abs(lane)-.31));
    prints=max(prints,wheel*step(wet_hash(vec2(run_no,17.0)),.45)*smoothstep(0.0,.6,into)*(1.0-smoothstep(3.0,15.0,into))*smoothstep(.15,.6,gw.r)*(1.0-smoothstep(.03,.10,footprint))*.8);
   }
   // Where water stands: along the coping in the open, in the drip line, in sagging bays.
   gather=(1.0-smoothstep(2.6,3.4,UV.x))*.45-.12+drip*.3-covered*.6*(1.0-pool)+pool*.8;
   sheeting=smoothstep(.55,.9,rain_here)*smoothstep(.15,.45,water_amount)*(1.0-covered);
   sheeting=max(sheeting,thrown);
   water_amount*=1.0-covered*.85*(1.0-pool);
   water_amount=max(water_amount,wash*.62);
   gather+=wash*.12;
  } else if(surface_kind==1) {
   // Forecourt pavers: water ponds in their low spots.
   gather=.12;
  }
  // Once the rain here has stopped the sun dries the open floor first (under the roof it
  // was dry anyway), in patches: the film goes, the joints and low spots stay dark longer.
  // (As the film goes, not at the moment the rain stops: a full film is left whole.)
  float sun_dry=weather_sunlit(wn)*(1.0-smoothstep(0.0,.05,rain_here))*(1.0-covered);
  soaked=weather_ground_patchy(world_position.xz,max(gw.r*pow(min(gw.r/.85,1.0),1.3*sun_dry),gw.g*.5*(1.0-sun_dry*.33)),gather);
  soaked=max(soaked,wash*.95);
  float wet=max(soaked*sky,drip*max(gw.r,gw.g*.7))*mix(.62,1.0,up);
  // A stone floor shows its film plainly: wet from about a fifth of the map's film, fully from
  // a half (its own patchy drying above takes it back towards dry, the open end first).
  if(platform_floor) wet=max(max(wet,wet_hard_floor(world_position.xz,soaked,smoothstep(.02,.52,soaked),clamp(gather*1.2,0.0,1.0),rain_here,footprint)*sky),pool*max(gw.r,.6));
  // Footprints darken the stone; they are damp, not glossy (as wet film they shone white in the lamps).
  ALBEDO*=1.0-prints*.22*(1.0-wet);
  // Porosity: pavers and plain concrete soak (dark), granite and cement floors less,
  // painted and bare metal sheets not at all.
  float porosity=surface_kind==2 || surface_kind==5 || surface_kind==6 ? .05 : (surface_kind==4 ? .9 : .70);
  // (Polished granite and Kota stone still go visibly darker wet: the dust and the pores of
  // the joints; at .22 the platforms looked dry from a few metres.)
  if(platform_floor) porosity=UV2.x>3.5 ? .68 : (UV2.x>2.5 ? .72 : (UV2.x>1.5 ? .85 : .72));
  ALBEDO*=mix(1.0,wet_darkening(porosity),wet);
  // A wet stone floor carries a film of water that mirrors the lamps and the sky: smoother than
  // the soaked stone itself while the film lasts (the map's .r), then the gloss goes before the dark.
  // (Under the roof a mirror film showed the sky beyond the eave as flat white patches: the film
  // there is less of a mirror and the roof takes much of the sky out of it, below.)
  float film_gloss=platform_floor ? max(max(smoothstep(.2,.6,gw.r)*film_joined*(1.0-covered),wash),pool)*mix(1.0,.45,clamp(UV2.y,0.0,1.0)) : 0.0;
  float dull=platform_floor ? .42*(1.0-film_joined)*(1.0-wash) : 0.0;
  ROUGHNESS=mix(ROUGHNESS,mix(mix(.07,.30,porosity)+dull,.06,film_gloss),wet*mix(.75,1.0,up));
  SPECULAR=mix(SPECULAR,.5,wet);
  if(platform_floor) AO=min(AO,1.0-.45*clamp(UV2.y,0.0,1.0)*wet);
  if(surface_kind==2) {
   // Water runs down the corrugation valleys in threads that catch the light.
   bool generated=UV2.x>.5;
   vec2 sheet=generated ? vec2(UV.y,UV.x) : vec2(surface_position.x,surface_position.z);
   float valley=pow(.5-.5*sin(sheet.x*82.7),6.0)*(1.0-smoothstep(.01,.05,fwidth(sheet.x)));
   float thread=smoothstep(.55,.85,wet_noise(vec2(sheet.x*13.0,sheet.y*1.3-TIME*(1.2+2.6*rain_here))));
   ROUGHNESS=mix(ROUGHNESS,.03,valley*thread*wet*smoothstep(.0,.2,rain_here+gw.r*.3));
  }
  if(up>.97 && water_amount>.02 && max(sky,pool)>.3) {
   // Puddles: a platform's floor holds water along the coping, in the drip line and in
   // sagging bays; forecourt pavers and concrete in their own low spots.
   vec2 water=st_puddle(world_position.xz,gather,water_amount)*smoothstep(.3,.7,max(sky,pool));
   // Heavy rain sheets over the open floor towards the coping: a thin moving film everywhere.
   float film_run=sheeting*(1.0-water.x);
   vec2 slope=wet_ripples(world_position.xz,rain_here,TIME)*(water.x+(1.0-water.x)*(.18*wet+.5*sheeting));
   // A train going by: its pulse runs out across the water and its slipstream shivers it and
   // drives the film along and away from the edge.
   if(passing_any()) {
    float push=passing_push(world_position.xz);
    float near_eye=1.0-smoothstep(.04,.16,length(fwidth(world_position.xz)));
    slope+=passing_water_slope(world_position.xz)*(water.x+(1.0-water.x)*.45*wet)*mix(.12,1.0,near_eye);
    ROUGHNESS=mix(ROUGHNESS,min(ROUGHNESS+.10,.3),push*water.x);
   }
   rings=slope;standing=max(water.x,film_run);
   if(film_run>0.0) {
    float streak=wet_noise(vec2(UV.y*2.3,UV.x*1.1+TIME*1.1))*.6+wet_noise(vec2(UV.y*7.0,UV.x*3.0+TIME*2.3))*.4;
    slope+=-across_dir*(streak-.5)*(.12+.10*thrown)*film_run;
    // Thrown water stands in lenses and runs back over the coping in tongues between them.
    if(thrown>0.0) {
     float lens=wet_noise(world_position.xz*3.1+vec2(TIME*.05))*.6+wet_noise(world_position.xz*11.0-across_dir*TIME*.5)*.4;
     float body=smoothstep(.42,.58,lens)*thrown;
     ALBEDO*=1.0-.28*body;
    }
    ROUGHNESS=mix(ROUGHNESS,.05,film_run);
   }
   // A shallow pool is a dark mirror with a darker wet margin, never paler than the floor round it.
   ALBEDO*=mix(1.0,.42,water.y*.45+water.x*.55)*(1.0-pool*.25);
   // An hour of rain brings the dirt out of the joints: the water stands grey-brown.
   ALBEDO=mix(ALBEDO,vec3(.095,.080,.060),water.x*smoothstep(.5,.95,gw.b)*.45);
   ROUGHNESS=mix(ROUGHNESS,.025+.05*rain_here,water.x);
   AO=min(AO,wet_puddle_ambient(water.x));
   // Under the roof a pool mirrors the dark roof, not the sky's radiance (a downpipe's pool by a
   // column read as a pale spill).
   AO=min(AO,1.0-.75*covered*water.x);
   SPECULAR=mix(SPECULAR,.5,max(water.x,film_run));
   NORMAL=normalize(mix(NORMAL,wet_water_normal(vec2(0.0),VIEW_MATRIX),water.x)+(VIEW_MATRIX*vec4(-slope.x,0.0,-slope.y,0.0)).xyz);
  }
  // A wet floor mirrors the shed over it, not the open sky (which stood in pools under the eave as white
  // patches by day). The renderer takes the sky's reflection down with SPECULAR; AO does not reach it.
  float mirrors=max(wet,standing);
  if(platform_floor && up>.97 && mirrors>.02) {
   vec2 along_dir=abs(det)>1e-9 ? vec2(dbx*dpy.z-dby*dpx.z,dpx.x*dby-dpy.x*dbx)/det : vec2(0.0,1.0);
   along_dir/=max(length(along_dir),1e-6);
   vec3 ray=reflect(normalize((INV_VIEW_MATRIX*vec4(VERTEX,0.0)).xyz),normalize(vec3(-rings.x*.5,1.0,-rings.y*.5)));
   ray.y=max(ray.y,.004);
   float mirrored=mix(1.0,shed_mirror(UV,vec3(dot(ray.xz,across_dir),ray.y,dot(ray.xz,along_dir)),shed_e0,shed_e1,shed_line,fract(UV2.x)/.4*12.0),clamp(UV2.y,0.0,1.0));
   mirrored*=wet_standing(world_position,ray,mix(.07,.02,standing));
   SPECULAR=mix(SPECULAR,wet_mirror_specular(SPECULAR,mirrored),mirrors);
  }
  // The water going down leaves its dirt and tide lines on the stone.
  if(platform_floor && up>.97) {
   vec2 tide=tide_mark(wet_puddle_level(world_position.xz,gather),gw)*(1.0-covered);
   ALBEDO=mix(ALBEDO,ALBEDO*vec3(.80,.73,.62),tide.x*.75);
   ALBEDO=mix(ALBEDO,vec3(.13,.105,.075),tide.y*.45);
  }
  // The lamps and signals in the wet (weather_reflections.gd).
  // (Only where there is a film to mirror them: after rain the soil stays damp for hours.)
  if(wet>.02) EMISSION+=wet*wet_light_reflections(VERTEX,NORMAL,VIEW_MATRIX,ROUGHNESS);
  // A downpour's burst drops stand over the open floor as a thin haze: pale towards the far end.
  if(platform_floor && up>.97) {
   float haze=wet_splash_haze(world_position.xz,rain_here,dot((VIEW_MATRIX*vec4(0.0,1.0,0.0,0.0)).xyz,VIEW),TIME)*(1.0-covered);
   ALBEDO=mix(ALBEDO,WET_HAZE_ALBEDO,haze);
   ROUGHNESS=mix(ROUGHNESS,1.0,haze);
   EMISSION*=1.0-haze;
  }
 }
}
