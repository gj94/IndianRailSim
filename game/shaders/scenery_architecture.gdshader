shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Material category lives in vertex alpha; every building stays one draw surface.
uniform sampler2D wall_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D aged_wall : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D aged_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool instanced_palette = true;
// Houses (game/building_impostors.gd house material): Kerala's painted walls,
// pink, sky blue, mint, yellow, cream and peach, not pastel grey-beige.
uniform bool house_palette = false;
uniform float window_night = 0.0;
uniform float window_occupancy = .7;
varying vec3 local_pos;
varying vec3 local_normal;
varying vec3 world_pos;
varying vec4 variation;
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
#include "res://game/shaders/house_wear.gdshaderinc"
#include "res://game/shaders/world_motion.gdshaderinc" // agent motion (docs/world-motion.md): nothing unless the material opts in
uniform vec4 cloth_line = vec4(0.0); // a washing line in the model: x from, x to, its height at the posts, its dip (m); none by default
uniform vec2 cloth_line_z = vec2(0.0, .3); // where that line runs: the model's z, and how far either side its cloth can hang
uniform vec4 cloth_rock = vec4(0.0); // a big umbrella in the model: its pole's x and z, the height its canopy starts, its radius (m); none by default
// --- the drawn houses (game/house_styles.gd, docs/houses.md) ---------------------------
// Categories 5 (a wall with its windows), 6 (stone cladding and laterite blocks), 7 (ribbed
// roofing sheet), 12 (one window), 14 (an open shop front) and 13 (a painted wall that knows its height). 5, 6 and 13
// carry in UV.x 256 for each building's slot plus a coordinate, as category 11 does.
// One window: w.x runs 0..panes (whole numbers are its mullions), w.y 0..1 upwards. kind:
// 0 painted grille over glass, 1 timber shutters, 2 wide modern glass.
void house_window(vec2 w,float seed,float kind,float mpp,inout vec3 paint,inout float rough,inout float metal,inout vec3 light,float eye) {
 float pick=fract(seed*17.31+.13);
 vec3 frame_paint=pick<.34 ? vec3(.62,.61,.56) : (pick<.62 ? vec3(.17,.095,.05) : (pick<.80 ? vec3(.06,.065,.07) : vec3(.13,.27,.27)));
 if(kind>.5 && kind<1.5) frame_paint=pick<.6 ? vec3(.20,.11,.06) : (pick<.85 ? vec3(.12,.26,.22) : vec3(.42,.40,.34));
 if(kind>1.5) frame_paint=pick<.6 ? vec3(.05,.052,.055) : vec3(.66,.66,.63);
 float fx=min(fract(w.x),1.0-fract(w.x)),fy=min(w.y,1.0-w.y);
 float frame=max(1.0-smoothstep(.06,.09,fx),1.0-smoothstep(.030,.045,fy));
 float transom=kind<1.5 && pick<.55 ? 1.0-smoothstep(.014,.026,abs(w.y-.74)) : 0.0;
 frame=max(frame,transom);
 float cell=hash(vec2(floor(w.x)+3.0,floor(seed*997.0)));
 // The room: dark, darker below its reveal, a paler band where the sky stands in the glass.
 vec3 room=mix(vec3(.020,.026,.028),vec3(.085,.105,.115),smoothstep(.15,.95,w.y+cell*.25))*mix(.55,1.0,1.0-smoothstep(.80,1.0,w.y));
 float curtain=step(fract(seed*7.7),.45)*step(.5-abs(fract(w.x)-.5),mix(.12,.45,cell));
 vec3 cloth=mix(vec3(.46,.43,.36),mix(vec3(.38,.20,.17),vec3(.22,.32,.36),step(.5,fract(seed*3.9))),step(.6,fract(seed*5.1)));
 room=mix(room,cloth*(.62+.20*sin(w.x*46.0)*(1.0-smoothstep(.01,.03,mpp))),curtain*.8);
 float lamp=fract(seed*61.7+.31);
 float lit=window_night*smoothstep(seed-.055,seed+.055,window_occupancy);
 if(window_night>0.0) lit*=wm_window_on(window_night,fract(lamp*5.3+seed*3.1))/window_night;
 lit*=step(.28,lamp)*mix(.8,1.25,fract(lamp*7.31));
 vec3 warmth=wm_window_light(mix(vec3(1.0,.64,.30),vec3(.86,1.02,1.2),step(.5,fract(seed*5.71+lamp*3.17))),lamp,seed,eye);
 light=warmth*lit*2.6*mix(1.0,.55,curtain);
 rough=.16; metal=.12;
 float leaves=0.0;
 if(kind>.5 && kind<1.5) {
  // Timber leaves: about half stand shut, planked and framed.
  leaves=step(cell,.52);
  float plank=mix(.90,smoothstep(.0,.10,fract(w.x*5.0))*.25+.75,1.0-smoothstep(.008,.02,mpp));
  room=mix(room,frame_paint*plank*mix(.85,1.1,cell),leaves);
  light*=1.0-leaves; rough=mix(rough,.8,leaves);
 }
 if(kind<1.5) {
  float close_by=1.0-smoothstep(.008,.024,mpp);
  float bars=max(smoothstep(.74,.84,fract(w.x*5.2)),1.0-smoothstep(.010,.020,abs(fract(w.y*3.0+.5)-.5)*.33));
  bars=mix(.20,bars,close_by)*(1.0-leaves);
  room=mix(room,frame_paint*.8,bars);
  light*=1.0-bars*.85;
 }
 paint=mix(room,frame_paint,frame);
 light*=1.0-frame;
 rough=mix(rough,.6,frame);
}
// An open shop front (category 14, game/shop_styles.gd) looked into: a room 2.6 m high and
// 3 m deep behind the wall, its shelves drawn by trade, a counter in front. w: metres across,
// metres up; way: the eye's direction along the wall, up and inwards. After closing time (and
// before opening) its rolling shutter is down.
vec3 shop_goods(vec2 at,int trade,float seed,float fine) {
 // Shelf height, width of one thing, how colourful, how full.
 vec4 kind=vec4(.40,.13,.55,.90);
 vec3 base=vec3(.34,.26,.16);
 if(trade==1) { kind=vec4(.36,.22,.25,.70); base=vec3(.40,.26,.13); }
 else if(trade==2) { kind=vec4(.30,.42,.85,.96); base=vec3(.42,.38,.33); }
 else if(trade==3) { kind=vec4(.26,.09,.28,.92); base=vec3(.50,.54,.54); }
 else if(trade==4) { kind=vec4(.46,.20,.40,.70); base=vec3(.44,.50,.56); }
 else if(trade==5) { kind=vec4(.42,.16,.45,.75); base=vec3(.22,.21,.20); }
 else if(trade==6) { kind=vec4(.30,.14,.12,.80); base=vec3(.46,.10,.09); }
 else if(trade==7) { kind=vec4(.80,1.10,.12,.45); base=vec3(.46,.50,.48); }
 else if(trade==8) { kind=vec4(1.30,.60,.14,.30); base=vec3(.54,.52,.44); }
 else if(trade==9) { kind=vec4(.34,.40,.65,.80); base=vec3(.28,.28,.20); }
 float row=floor(at.y/kind.x),up=fract(at.y/kind.x);
 float item=floor(at.x/kind.y+hash(vec2(row,seed*91.0))*.7);
 float pick=hash(vec2(item,row+floor(seed*811.0)));
 vec3 hue=.10+.55*vec3(hash(vec2(item*3.0,row+5.0)),hash(vec2(item*3.0+1.0,row+17.0)),hash(vec2(item*3.0+2.0,row+29.0)));
 if(trade==6) hue=vec3(.72,.50,.14);
 vec3 thing=mix(vec3(dot(hue,vec3(.33))),hue,kind.z);
 float there=step(pick,kind.w)*step(up,mix(.55,.88,fract(pick*7.7)));
 vec3 shelf=mix(base*.45,thing,there);
 shelf=mix(shelf,base,step(.93,up));
 return mix(mix(base*.45,vec3(dot(hue,vec3(.33)))*.8+base*.2,.6),shelf,fine);
}
void house_shop(vec2 w,float wide,int trade,float seed,vec3 way,float mpp,inout vec3 paint,inout float rough,inout float metal,inout vec3 light) {
 float open_=smoothstep(seed*.20+.44,seed*.20+.47,window_occupancy);
 float fine=1.0-smoothstep(.03,.10,mpp);
 // Where the look meets the room.
 float depth=3.0,go=depth/max(way.z,.05);
 float side=way.x>0.0 ? (wide-w.x)/max(way.x,.0001) : w.x/max(-way.x,.0001);
 float level=way.y>0.0 ? (2.6-w.y)/max(way.y,.0001) : w.y/max(-way.y,.0001);
 vec3 inside; float far_=1.0,reach=go;
 if(level<go && level<side) {
  reach=level;
  vec2 q=vec2(w.x+way.x*level,way.z*level); far_=q.y/depth;
  if(way.y>0.0) inside=vec3(.42)+2.2*step(abs(q.y-1.1),.05)*step(abs(q.x-wide*.5),.65);
  else inside=fract(seed*5.3)<.5 ? vec3(.24,.17,.13) : vec3(.26,.25,.23);
 } else if(side<go) { reach=side; vec2 q=vec2(way.z*side,w.y+way.y*side); far_=q.x/depth; inside=shop_goods(q,trade,seed+.37,fine)*.8; }
 else { vec2 q=w+way.xy*go; inside=shop_goods(q,trade,seed,fine); }
 float c=.75/max(way.z,.05); vec2 k=w+way.xy*c;
 if(trade!=8 && k.y<.98 && k.x>.25 && k.x<wide*.70 && k.y>0.0) {
  far_=.2; reach=c;
  bool glass=trade==1 || trade==6 || trade==4 || trade==3;
  inside=k.y>.93 ? vec3(.44,.42,.38) : (glass ? mix(vec3(.10,.12,.13),shop_goods(k+vec2(3.0,.1),trade,seed+.61,fine),.6) : mix(vec3(.26,.15,.08),vec3(.40,.42,.44),step(.5,fract(seed*7.3))));
 }
 // One tube under the ceiling, 1.1 m in: the light falls off to the corners, the floor and the back.
 vec3 to_lamp=vec3(w+way.xy*reach,way.z*reach)-vec3(wide*.5,2.45,1.1); to_lamp.x=max(abs(to_lamp.x)-.6,0.0);
 float fall=1.0/(.50+.95*dot(to_lamp,to_lamp));
 vec3 lamp_=mix(vec3(.90,1.0,1.10),vec3(1.0,.74,.44),step(.72,fract(seed*3.7)));
 paint=inside*mix(.46,.07,far_)*mix(.55,1.0,smoothstep(2.7,1.4,w.y));
 light=inside*lamp_*fall*(window_night*1.5+.10)*open_;
 rough=.8; metal=0.0;
 // The rolling shutter: ribbed steel, painted on most.
 vec3 steel=fract(seed*9.7)<.45 ? vec3(.40,.42,.43) : (fract(seed*9.7)<.65 ? vec3(.10,.22,.34) : (fract(seed*9.7)<.85 ? vec3(.12,.28,.20) : vec3(.40,.12,.08)));
 float rib=mix(.92,.72+.36*abs(fract(w.y/.085)-.5)*2.0,1.0-smoothstep(.015,.045,mpp));
 float down=max(1.0-open_,step(2.42,w.y)); // rolled up under the lintel by day
 paint=mix(paint,steel*rib,down); light*=1.0-down;
 rough=mix(rough,.5,down); metal=.25*down;
}
vec3 mapped_normal(vec3 n,vec3 p,vec2 uv,vec3 bump) {
 vec3 p2=cross(dFdy(p),n),p1=cross(n,dFdx(p));
 vec2 a=dFdx(uv),b=dFdy(uv);
 vec3 t=p2*a.x+p1*b.x,bt=p2*a.y+p1*b.y;
 float scale=inversesqrt(max(max(dot(t,t),dot(bt,bt)),.00000001));
 return normalize(mat3(t*scale,bt*scale,n)*bump);
}
void vertex() {
 local_pos=VERTEX; local_normal=NORMAL;
 world_pos=(MODEL_MATRIX*vec4(VERTEX,1)).xyz;
 world_normal=normalize((MODEL_MATRIX*vec4(NORMAL,0)).xyz);
 variation=INSTANCE_CUSTOM;
 // Washing on a line (agent motion, docs/world-motion.md): only a material given a line
 // (game/world_motion.gd dress_village) moves, and only its plain cloth (category 0) under
 // that line. The line runs along the model's x at z = 0; the cloth swings across it.
 if(world_motion>0.0 && cloth_line.y>cloth_line.x) {
  float line_t=clamp((VERTEX.x-cloth_line.x)/(cloth_line.y-cloth_line.x),0.0,1.0);
  float drop=cloth_line.z-cloth_line.w*4.0*line_t*(1.0-line_t)-VERTEX.y;
  if(COLOR.a<.03 && abs(VERTEX.z-cloth_line_z.x)<cloth_line_z.y && drop>.02 && VERTEX.y>.3 && abs(VERTEX.x-.5*(cloth_line.x+cloth_line.y))<.5*(cloth_line.y-cloth_line.x))
   VERTEX+=wm_model(MODEL_MATRIX,wm_cloth_hang(world_pos,normalize(MODEL_MATRIX[2].xyz),clamp(drop/1.1,0.0,1.0),fract(variation.x+VERTEX.x*.03),1.1)*wm_near(world_pos,CAMERA_POSITION_WORLD,90.0,130.0));
 }
 // A seller's big umbrella rocks on its pole: the canopy (plain cloth above cloth_rock.z, within
 // its radius of the pole) tips a few degrees with the gusts, its downwind side lowest.
 if(world_motion>0.0 && cloth_rock.w>0.0 && COLOR.a<.03 && VERTEX.y>cloth_rock.z) {
  vec2 rock_off=VERTEX.xz-cloth_rock.xy;
  if(dot(rock_off,rock_off)<cloth_rock.w*cloth_rock.w) {
   vec4 rock_wind=wm_wind();
   vec3 rock_way=wm_model(MODEL_MATRIX,vec3(rock_wind.x,0.0,rock_wind.y)/max(length(rock_wind.xy),.05));
   float rock_tip=(min(length(rock_wind.xy)*.012,.09)+.045*wm_activity(rock_wind)*sin(rock_wind.w*2.3+variation.x*40.0))*wm_near(world_pos,CAMERA_POSITION_WORLD,90.0,130.0);
   VERTEX.y-=rock_tip*dot(rock_off,rock_way.xz)+.5*rock_tip*dot(rock_off,vec2(-rock_way.z,rock_way.x))*sin(rock_wind.w*1.7+variation.x*23.0);
  }
 }
}
void fragment() {
 int category=int(floor(COLOR.a*15.0+.5));
 // Mapped buildings' walls (category 11) are plain walls when the wear is off.
 if(category==11 && house_wear<=0.0) category=1;
 // The building's own seed and the height above its floor, for the weathering.
 float wear_seed=instanced_palette ? variation.x : hash(floor(world_pos.xz/11.0));
 float wear_height=instanced_palette ? local_pos.y : -100.0;
 if(category==11 || category==5 || category==13 || category==6) { wear_seed=fract(floor(UV.x/256.0)*.6180339); wear_height=UV.y; }
 int wear_as=category; // what house_wear.gdshaderinc weathers it as
 // Slots 1-12: painted within a few years; 13-40: some monsoons old; 41 on: flats.
 float slot_=floor(UV.x/256.0);
 // A boundary wall along the line (game/railway_walls.gd): UV.x counts down from its coping.
 bool boundary=slot_>99.5 && (category==13 || category==6);
 float keep=category==13 || category==5 ? (slot_<12.5 ? .22 : (slot_<40.5 ? .34+.42*fract(slot_*.381966) : .40)) : (category==6 || category==7 ? .75 : 1.0);
 vec3 n=abs(normalize(local_normal));
 vec2 uv=local_pos.xy;
 if(n.y>n.x && n.y>n.z) uv=local_pos.xz;
 else if(n.x>n.z) uv=local_pos.zy;
 vec3 paint=COLOR.rgb;
 float rough=.85,metal=0.0,weather=.16;
 vec3 normal=vec3(.5,.5,1);
 float normal_depth=.35;
 if(category==1) {
  float style=floor(variation.x*6.0);
  vec3 tint=vec3(1);
  if(style<1.0) tint=vec3(.74,.87,.96);
  else if(style<2.0) tint=vec3(.94,.74,.74);
  else if(style<3.0) tint=vec3(.77,.93,.72);
  else if(style<4.0) tint=vec3(.92,.86,.69);
  else if(style<5.0) tint=vec3(.82,.79,.93);
  if(!instanced_palette) tint=vec3(1.0);
  vec3 texture_colour=texture(wall_albedo,uv/2.0).rgb;
  float exposed=smoothstep(.42,.66,noise(uv*.45+variation.x*19.0));
  exposed*=smoothstep(.42,.78,variation.x)*(1.0-smoothstep(2.0,5.0,local_pos.y));
  texture_colour=mix(texture_colour,texture(aged_wall,uv/3.4).rgb,exposed*.83);
  if(house_palette) {
   // Distemper colour over the plaster grain; the model's own shading
   // (plinth bands, darker returns) is kept through its vertex brightness.
   vec3 kerala=vec3(.86,.81,.68);
   if(style<1.0) kerala=vec3(.46,.64,.80);
   else if(style<2.0) kerala=vec3(.84,.50,.57);
   else if(style<3.0) kerala=vec3(.56,.77,.47);
   else if(style<4.0) kerala=vec3(.88,.74,.36);
   else if(style>=5.0) kerala=vec3(.88,.60,.40);
   float grain=dot(texture_colour,vec3(.333));
   paint=kerala*(.50+.65*grain)*clamp(dot(COLOR.rgb,vec3(.333))/.72,.35,1.15);
  } else paint*=texture_colour*tint*.85;
  normal=mix(texture(wall_normal,uv/2.0).rgb,texture(aged_normal,uv/3.4).rgb,exposed);
  normal_depth=.8;
  rough=texture(wall_rough,uv/2.0).r*.9;
  weather=.65;
 } else if(category==2) {
  paint*=texture(roof_albedo,uv/1.15).rgb;
  normal=texture(roof_normal,uv/1.15).rgb;
  rough=texture(roof_rough,uv/1.15).r;
  weather=.20;
 } else if(category==3) {
  metal=.36; rough=.55; weather=.35;
  paint*=mix(.68,1.02,noise(uv*vec2(3.1,.2)));
 } else if(category==4) {
	 float home_seed=instanced_palette ? variation.x : COLOR.r;
	 if(!instanced_palette) paint=vec3(.10,.17,.18);
	 float lit=window_night*smoothstep(home_seed-.055,home_seed+.055,window_occupancy);
	 // Room by room (3.2 m across, a storey high): about a quarter dark, the rest at
	 // their own level, and each lit room a cool-white tube or a warm bulb, about
	 // half and half as Kerala homes and shops show at night.
	 float lamp=hash(floor(vec2(uv.x/3.2,local_pos.y/3.15))+vec2(floor(home_seed*997.0),613.0));
	 if(window_night>0.0) lit*=wm_window_on(window_night,fract(lamp*5.3+home_seed*3.1))/window_night; // rooms come on a few at a time at dusk (docs/world-motion.md)
	 lit*=step(.28,lamp)*mix(.8,1.25,fract(lamp*7.31));
	 float cool=step(.5,fract(home_seed*5.71+lamp*3.17));
	 vec3 warmth=mix(vec3(1.0,.64,.30),vec3(.86,1.02,1.2),cool);
	 warmth=wm_window_light(warmth,lamp,home_seed,length(VERTEX)); // a television in some rooms, a failing tube light in a few
	 EMISSION=warmth*lit*2.8;
  metal=.16; rough=.20; weather=.04;
  float room=hash(floor(vec2(uv.x/1.6,local_pos.y/3.15)));
  paint*=mix(.15,.57,room);
  // Dark backing and uneven blinds give windows depth, without transparent sorting.
  float blind=step(.58,room)*smoothstep(.38,.5,fract(local_pos.y/3.15));
  paint=mix(paint,vec3(.21,.18,.12)*(.75+.25*sin(uv.x*68.0)),blind*.66);
  // Some windows behind closed timber shutters, varnished or painted, planked.
  float closed=step(hash(floor(vec2(uv.x/3.2,local_pos.y/3.15))+vec2(41.0,floor(home_seed*331.0))),.17*house_wear);
  vec3 leaf=mix(vec3(.26,.15,.075),vec3(.17,.30,.28),step(.55,fract(home_seed*9.1)));
  paint=mix(paint,leaf*(.82+.18*step(.5,fract(uv.x/.17))),closed);
  EMISSION*=1.0-closed;
  // Barred windows (house_wear.gdshaderinc): the bars cut the lit room at night too.
  float grill=house_grill(uv,local_pos.y,home_seed);
  // Bars finer than the pixels: their average cover instead of a moire.
  grill=mix(.18*house_wear*step(.25,hw_pick(home_seed,7.0)),grill,1.0-smoothstep(.008,.025,house_mpp(world_pos)));
  vec3 grill_paint=mix(vec3(.11,.12,.11),vec3(.20,.31,.33),step(.6,fract(home_seed*3.3)));
  paint=mix(paint,grill_paint,grill);
  EMISSION*=1.0-grill*.9;
 } else if(category==11) {
  // A mapped building's wall (geographic_scenery_chunk.gd, house_wear.gd): UV.x is
  // 256 per building plus the window-column coordinate (whole numbers on the column
  // lines), UV.y the height above its floor. An exposed concrete frame of columns and
  // floor beams, painted plaster between, brick infill left bare on some.
  float u=mod(UV.x,256.0),v=UV.y;
  float style=floor(wear_seed*9.0);
  vec3 wall=vec3(.84,.82,.74);
  if(style<1.0) wall=vec3(.82,.58,.62);
  else if(style<2.0) wall=vec3(.62,.77,.58);
  else if(style<3.0) wall=vec3(.58,.70,.82);
  else if(style<4.0) wall=vec3(.88,.77,.45);
  else if(style<5.0) wall=vec3(.68,.62,.80);
  else if(style<6.0) wall=vec3(.86,.64,.52);
  else if(style<7.0) wall=vec3(.53,.52,.48);
  // About one in five never painted: grey cement plaster.
  if(fract(wear_seed*5.3)<.12) wall=vec3(.56,.55,.51);
  float grain=dot(texture(wall_albedo,uv/2.0).rgb,vec3(.333));
  paint=wall*(.38+.70*grain)*mix(.90,1.04,noise(uv*.3+wear_seed*17.0));
  float column=1.0-smoothstep(.030,.045,abs(fract(u+.5)-.5));
  float level=mod(v,3.1);
  float beam=v>1.0 ? max(step(2.86,level),1.0-step(.07,level)) : 0.0;
  float frame=max(column,beam);
  vec3 trim=fract(wear_seed*7.0)<.5 ? vec3(.86,.85,.80) : wall*.80;
  if(style>=6.0 && style<7.0) trim=vec3(.50,.49,.45);
  // Some buildings were never finished: brick between the frame, upper floors first.
  float bare_cell=hash(vec2(floor(u),floor(v/3.1))+floor(wear_seed*733.0));
  float unfinished=step(fract(wear_seed*13.7),.24)*step(.45,bare_cell)*step(3.0,v);
  float along=dot(world_pos.xz,normalize(vec2(-world_normal.z,world_normal.x)+vec2(.0001)));
  float course=floor(v/.09);
  float brick=fract(along/.24+mod(course,2.0)*.5);
  float mortar=max(step(.90,brick),step(.80,fract(v/.09)));
  vec3 bricks=vec3(.55,.29,.19)*mix(.75,1.15,hash(vec2(floor(along/.24+mod(course,2.0)*.5),course)));
  paint=mix(paint,mix(bricks,vec3(.52,.50,.45),mortar),unfinished*(1.0-frame));
  paint=mix(paint,trim*(.70+.40*grain),frame);
  normal=texture(wall_normal,uv/2.0).rgb;
  normal_depth=.8;
  rough=.88; weather=.45;
 } else if(category==13 || category==5) {
  // A drawn house's wall: its own paint over plaster. Category 5 carries its windows too
  // (houses beyond about 130 m of the line, and the walls of flats): UV.x counts window
  // columns, UV.y is metres above the floor, storeys of 3 m.
  wear_as=10;
  float grain=dot(texture(wall_albedo,uv/2.0).rgb,vec3(.333));
  paint*=mix(.94,1.04,noise(uv*.35))*mix(.86,1.06,grain);
  normal=texture(wall_normal,uv/2.0).rgb; normal_depth=.45;
  rough=.86; weather=.26;
  if(category==5 && UV.y>=0.0) {
   float u=mod(UV.x,256.0),slot=floor(UV.x/256.0);
   float column=floor(u),level=floor(UV.y/3.0),cx=fract(u),cy=fract(UV.y/3.0);
   float home=hash(vec2(slot,column*7.0+level*131.0));
   float kind_=hash(vec2(slot*3.0+column,91.0));
   float mpp=house_mpp(world_pos);
   vec3 trim=mix(paint*.72,vec3(.70,.69,.64),step(.45,fract(wear_seed*5.0)));
   vec3 light=vec3(0.0);
   if(slot>40.0) {
    // Flats: the same opening all the way up each column: balconies, windows, bathroom vents.
    if(kind_<.40) {
     vec2 w=vec2((cx-.08)/.84,(cy-.02)/.80);
     if(w.x>0.0 && w.x<1.0 && w.y>0.0 && w.y<1.0) {
      float m=0.0;
      house_window(vec2(w.x*3.0,w.y),home,2.0,mpp,paint,rough,m,light,length(VERTEX));
      paint*=.62; light*=.7;
      float rail=step(w.y,.40);
      vec3 bars=fract(wear_seed*11.0)<.5 ? trim*1.05 : mix(paint,vec3(.22,.23,.24),.55+.45*step(.5,fract(w.x*22.0))*(1.0-smoothstep(.01,.03,mpp)));
      float wash=step(.72,home)*step(.44,w.y)*step(w.y,.72)*step(.25,hash(vec2(floor(w.x*6.0),home*97.0)));
      paint=mix(paint,.55*vec3(hash(vec2(floor(w.x*6.0),slot)),hash(vec2(floor(w.x*6.0),slot+9.0)),hash(vec2(floor(w.x*6.0),slot+5.0)))+.12,wash);
      paint=mix(paint,bars,rail); light*=1.0-rail*.8;
      wear_as=8;
     }
    } else {
     bool vent=kind_>.86;
     vec2 half_=vent ? vec2(.10,.09) : vec2(.25,.215);
     vec2 w=(vec2(cx,cy)-vec2(.5,vent ? .66 : .53)+half_)/(half_*2.0);
     if(w.x>0.0 && w.x<1.0 && w.y>0.0 && w.y<1.0) {
      house_window(vec2(w.x*(vent ? 1.0 : 2.0),w.y),home,2.0,mpp,paint,rough,metal,light,length(VERTEX));
      wear_as=4;
     } else if(!vent && abs(cx-.5)<.33 && cy>.77 && cy<.81) paint=trim;
     else if(!vent && abs(cx-.5)<.33 && cy>.70 && cy<=.77) paint*=.62;
     // An air conditioner's box beside some windows.
     if(!vent && home>.78 && cx>.80 && cx<.95 && cy>.36 && cy<.55) { paint=vec3(.55,.55,.52)*(.6+.4*step(.03,abs(cy-.455))); wear_as=8; }
    }
    if(cy>.955) paint=mix(paint,trim,.8);
   } else if(kind_<.86) {
    vec2 w=(vec2(cx,cy)-vec2(.5,.52)+vec2(.22,.21))/vec2(.44,.42);
    if(w.x>0.0 && w.x<1.0 && w.y>0.0 && w.y<1.0) {
     house_window(vec2(w.x*2.0,w.y),home,fract(wear_seed*3.0)<.7 ? 0.0 : 2.0,mpp,paint,rough,metal,light,length(VERTEX));
     wear_as=4;
    } else if(abs(cx-.5)<.30 && cy>.75 && cy<.79) paint=trim;
    else if(abs(cx-.5)<.30 && cy>.69 && cy<=.75) paint*=.60;
   }
   EMISSION=light;
  }
 } else if(category==12) {
  wear_as=4;
  vec3 light=vec3(0.0);
  house_window(UV,COLOR.r,floor(COLOR.g*2.0+.5),house_mpp(world_pos),paint,rough,metal,light,length(VERTEX));
  EMISSION=light; weather=.03;
 } else if(category==14) {
  // UV: metres across, 0..1 of 2.6 m up; COLOR: seed, trade/16, width/12.
  wear_as=8; weather=.0; keep=0.0;
  vec3 look=(INV_VIEW_MATRIX*vec4(normalize(VERTEX),0.0)).xyz;
  vec3 beside=cross(vec3(0.0,1.0,0.0),world_normal);
  vec3 light=vec3(0.0);
  house_shop(vec2(UV.x,UV.y*2.6),COLOR.b*12.0,int(floor(COLOR.g*16.0+.5)),COLOR.r,vec3(dot(look,beside),look.y,-dot(look,world_normal)),house_mpp(world_pos),paint,rough,metal,light);
  EMISSION=light;
 } else if(category==6) {
  // Laterite blocks (reddish paint), rubble in mortar (a greenish grey) or slips of cut stone (grey and brown).
  bool laterite=COLOR.r>COLOR.b*1.6,rubble=COLOR.g>COLOR.r*1.02;
  vec2 size=laterite ? vec2(.40,.22) : (rubble ? vec2(.38,.24) : vec2(.34,.095));
  float along=dot(world_pos.xz,normalize(vec2(-world_normal.z,world_normal.x)+vec2(.0001)));
  float high=world_pos.y;
  if(rubble) { vec2 q=vec2(along,high); along+=(noise(q*3.1)-.5)*.34; high+=(noise(q*2.7+31.0)-.5)*.30; }
  if(laterite) high+=(noise(vec2(along*1.7,floor(high/.22)*3.1))-.5)*.05;
  float row=high/size.y,course=floor(row);
  float at=along/size.x+hash(vec2(course,7.0));
  float near_=1.0-smoothstep(size.y*.22,size.y*.6,house_mpp(world_pos));
  float one=mix(.5,hash(vec2(floor(at),course)),near_);
  float joint=max(1.0-smoothstep(.02,.06,min(fract(at),1.0-fract(at))),1.0-smoothstep(.05,.13,min(fract(row),1.0-fract(row))));
  paint*=mix(.62,1.32,one);
  if(rubble) paint=mix(paint,vec3(.30,.29,.25),joint*near_*.62)*mix(.80,1.08,noise(vec2(along,world_pos.y)*22.0));
  else if(laterite) {
   // Laid nearly dry: thin sunk joints of the stone's own mud. The stone is full of pits, and the monsoons blacken it in patches.
   paint*=1.0-.42*joint*near_;
   paint*=mix(1.0,mix(.55,1.15,smoothstep(.28,.55,noise(vec2(along,world_pos.y)*26.0))),near_);
   float aged=smoothstep(.35,.75,noise(vec2(along*.55,world_pos.y*1.5+3.0))*.6+noise(vec2(along*2.3,world_pos.y*3.1))*.4);
   paint=mix(paint,vec3(.052,.043,.034),aged*.70);
  }
  else paint*=1.0-.55*joint*near_;
  rough=.93; weather=.40; wear_as=8;
 } else if(category==7) {
  // Profiled roofing sheet: UV.x metres along the eave. A rib every 20 cm, a lap every 1.05 m.
  float mpp=house_mpp(world_pos),near_=1.0-smoothstep(.03,.09,mpp);
  float rib=fract(UV.x/.20);
  float shade=smoothstep(.0,.12,rib)*(1.0-smoothstep(.22,.34,rib));
  paint*=mix(1.0,mix(.80,1.14,shade),near_);
  paint*=1.0-.22*(1.0-smoothstep(.0,.035,abs(fract(UV.x/1.05)-.5)*1.05))*(1.0-smoothstep(.02,.06,mpp));
  paint*=mix(.86,1.05,noise(vec2(UV.x*.9,UV.y*.18)));
  metal=.22; rough=.50; weather=.30; wear_as=3;
 } else if(category==8) {
  rough=.66; weather=.10;
 } else if(category==10) {
  // Town shop-houses (game/kerala_towns.gd): clean distemper colour with a
  // little plaster grain; the weathering below adds damp and monsoon streaks.
  paint*=mix(.88,1.04,noise(uv*.35))*mix(.92,1.04,texture(wall_albedo,uv/2.0).r);
  rough=.86; weather=.40;
 } else if(category==9) {
  paint*=mix(.72,1.12,noise(uv*vec2(24,.6)));
  rough=.89; weather=.23;
 }
 float age=noise(world_pos.xz*.09+vec2(world_pos.y*.04))*.6+noise(world_pos.xz*.7+vec2(world_pos.y*.32))*.4;
 float rising=1.0-smoothstep(.10,1.15,local_pos.y);
 float streak=noise(vec2(world_pos.x+world_pos.z,world_pos.y*.07)*4.0);
 float dirt=weather*(rising*.65+(1.0-age)*.32+smoothstep(.50,.86,streak)*.32);
 if(category==1) dirt+=(1.0-smoothstep(.01,.55,mod(3.28-local_pos.y,3.15)))*noise(world_pos.xz*2.1)*.20;
 // Monsoon wear (house_wear.gdshaderinc); the older dirt above then counts for less.
 if(house_wear>0.0) {
  house_weather_by(keep,wear_as,world_pos,world_normal,wear_height,wear_seed,category==11 ? 3.1 : (category==13 || category==5 ? 3.0 : 3.15),house_mpp(world_pos),paint,rough);
  dirt*=mix(1.0,.6,house_wear);
 }
 ALBEDO=paint*(.93+variation.x*.14)*mix(vec3(1),vec3(.53,.49,.39),clamp(dirt,0.0,.55));
 if(boundary && UV.y>-1.0) {
  float along=dot(world_pos.xz,normalize(vec2(-world_normal.z,world_normal.x)+vec2(.0001)));
  float below=mod(UV.x,256.0);
  // Mud splashed up by the monsoon, 30 to 50 cm, moss over it.
  float splash=1.0-smoothstep(.16,.50+.22*noise(vec2(along*1.3,3.0)),UV.y+.12*noise(vec2(along*6.0,UV.y*5.0)));
  ALBEDO=mix(ALBEDO,vec3(.075,.058,.040),splash*.72);
  float moss=(1.0-smoothstep(.25,1.05,UV.y+.5*noise(vec2(along*1.9,UV.y*2.3))))*smoothstep(.38,.70,noise(vec2(along*.7,7.0)));
  ALBEDO=mix(ALBEDO,vec3(.050,.066,.028),moss*.55);
  // Black runs of algae from under the coping, some long, most short.
  float run=smoothstep(.42,.80,noise(vec2(along*5.5,below*.35+slot_)))*(1.0-smoothstep(.15,.45+1.1*noise(vec2(along*1.1,11.0)),below));
  float edge=1.0-smoothstep(.02,.16,below);
  ALBEDO=mix(ALBEDO,vec3(.040,.040,.034),clamp(run*.62+edge*.38,0.0,.75));
 }
 vec3 bump=normal*2.0-1.0; bump.xy*=normal_depth;
 NORMAL=mapped_normal(NORMAL,VERTEX,uv,normalize(bump));
 ROUGHNESS=clamp(rough+dirt*.10,.18,1.0);
 METALLIC=metal;
 SPECULAR=.35;
 CLEARCOAT=wear_as==3 ? .18 : (wear_as==4 ? .55 : .0);
 CLEARCOAT_ROUGHNESS=.35;
 // The bounced light (SDFGI) sees the world in coarse cells, drawn by a camera without perspective: a small
 // lit window filled a whole cell there and the wall beside it glowed. It counts for its true size now.
 if(category!=14 && PROJECTION_MATRIX[3][3]>.5) EMISSION*=.25;
}
