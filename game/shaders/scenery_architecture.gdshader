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
 if(category==11) { wear_seed=fract(floor(UV.x/256.0)*.6180339); wear_height=UV.y; }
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
  house_weather(category,world_pos,world_normal,wear_height,wear_seed,category==11 ? 3.1 : 3.15,house_mpp(world_pos),paint,rough);
  dirt*=mix(1.0,.6,house_wear);
 }
 ALBEDO=paint*(.93+variation.x*.14)*mix(vec3(1),vec3(.53,.49,.39),clamp(dirt,0.0,.55));
 vec3 bump=normal*2.0-1.0; bump.xy*=normal_depth;
 NORMAL=mapped_normal(NORMAL,VERTEX,uv,normalize(bump));
 ROUGHNESS=clamp(rough+dirt*.10,.18,1.0);
 METALLIC=metal;
 SPECULAR=.35;
 CLEARCOAT=category==3 ? .18 : (category==4 ? .55 : .0);
 CLEARCOAT_ROUGHNESS=.35;
}
