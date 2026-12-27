// Service wear on the stock (docs/stock-weathering.md, 10 December 2026): brake dust over
// the bogies and the lower body side, rain streaks down from the gutter and the window line,
// faded chalky paint and repaint patches on old rakes, rust at the door bottoms, betel stains
// under the windows, mud up the ends, soot and carbon on the roofs, brake-dust brown running
// gear with oily patches, dusty glass with wiped patches. Presentation only.
//
// Keyed by the vehicle's own frame (stock_frame: x across, y up from the rail top, z along,
// centred on the body; game/stock_wear.gd measures it from the model), varied per vehicle by
// stock_seed (an instance uniform: one material is shared by every car of a type) and scaled
// by the family's age times the user's strength (stock_age; 0 = off, the finish untouched).
// Arithmetic noise only: no texture lookups. Colour, roughness and specular only: emission
// (lit windows, lamps, marker lights) is never touched. Called before the wet layer, so rain
// darkens the grime and makes it glossy like the paint.
uniform mat4 stock_frame;
// x half width, y body top above the rail, z half length, w what it is: 0 van or other,
// 1 passenger coach or unit car, 2 electric locomotive, 3 diesel locomotive.
uniform vec4 stock_box = vec4(1.6, 4.0, 11.0, 0.0);
uniform float stock_age = 0.0;
// 0 untouched, 1 body paint, 2 roof, 3 running gear and underframe, 4 glass, 5 lettering
// and markings (a light dust only, so they stay legible), 6 bright metal.
uniform int stock_part = 0;
instance uniform float stock_seed : instance_index(13);
uniform int stock_debug = 0; // tools/capture_stock_wear.gd --debug only: shows the part and frame

float stock_hash(vec2 p) {
 vec3 p3=fract(vec3(p.xyx)*.1031);
 p3+=dot(p3,p3.yzx+33.33);
 return fract((p3.x+p3.y)*p3.z);
}
float stock_noise(vec2 p) {
 vec2 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return mix(mix(stock_hash(i),stock_hash(i+vec2(1.0,0.0)),f.x),mix(stock_hash(i+vec2(0.0,1.0)),stock_hash(i+vec2(1.0,1.0)),f.x),f.y);
}

// 1 where a body face looks out of the vehicle (its sides, ends and the tops of sills and
// steps), 0 inside the shell: from the geometry, as the baked sky visibility of some
// shells is low on the outside too.
float stock_wear_outside(vec3 p, vec3 n) {
 if(abs(n.y)>.7) return 1.0;
 bool across=abs(n.x)>=abs(n.z);
 return across ? step(stock_box.x-.32,abs(p.x)) : step(stock_box.z-1.6,abs(p.z));
}

// p, n: the point and its normal in the vehicle frame; px: metres per pixel there.
// water: how far the rain has washed this side and how much dirt the wheels have thrown up it
// (game/train_wetness.gd; both 0 for a train that has not run in the rain: the finish as before).
// Five value noises (20 hashes) at most on paint, three on the roof, two on gear and glass.
void stock_wear_apply(inout vec3 w_albedo, inout float w_rough, inout float w_spec, inout float w_metal, vec3 p, vec3 n, float px, bool onboard, vec2 water) {
 if(stock_age<=0.0 || stock_part==0) return;
 if(stock_debug==1) { w_albedo=vec3(float(stock_part==1||stock_part==2||stock_part==6),float(stock_part==3||stock_part==2),float(stock_part>=4))*.5+.05; return; }
 if(stock_debug==2) { w_albedo=vec3(fract(p.y),fract(p.z*.25),abs(p.x)*.5); return; }
 float age=stock_age;
 float s=fract(stock_seed*7.31+.137)*61.0;
 float h=p.y;
 bool across=abs(n.x)>=abs(n.z);
 // Along the surface (metres): down the side for a side, across the end for an end.
 float u=across ? p.z : p.x;
 // Fine marks (rust pits, stains, thin streaks) fade once a pixel covers a few centimetres,
 // before they alias; the broad grime stays at any distance.
 float fine=1.0-smoothstep(.012,.05,px);
 float broad=stock_noise(vec2(u*.33+s,h*.45-s));
 vec3 c=w_albedo;
 if(stock_part==3) {
  // Bogies, underframe, couplers: brake-dust brown on every vehicle, oily dark patches.
  float g=clamp(.55+.45*age,0.0,1.25);
  float mid=stock_noise(vec2(u*2.3+s,h*2.9));
  vec3 dust=vec3(.125,.078,.046);
  float cover=clamp(g*(.55+.40*mid)*(.8+.2*max(n.y,0.0)),0.0,.88);
  c=mix(c,dust,cover);
  w_metal=mix(w_metal,.05,cover);
  float oil=smoothstep(.70,.92,stock_noise(vec2(u*4.1-s,h*5.3+s)))*smoothstep(.2,.7,g);
  c=mix(c,vec3(.030,.026,.022),oil*.7);
  w_rough=mix(mix(w_rough,.85,cover),.32,oil);
  w_spec=mix(w_spec,.35,g*.5);
  w_albedo=c;
  return;
 }
 if(stock_part==4) {
  // Dust on glass, heavier low down and on old stock, with clear wiped patches.
  if(onboard) return;
  float clear=smoothstep(.38,.62,stock_noise(vec2(u*1.1+s,h*1.9)));
  float d=clamp(age*(.30+.25*broad)*(1.0-.75*clear)*(1.25-.25*smoothstep(1.8,3.2,h)),0.0,.42);
  // A locomotive's windscreen faces the end: wipers keep a broad arc of it clear.
  if(stock_box.w>=2.0 && !across) d*=mix(1.0,.35,smoothstep(.5,.15,abs(abs(p.x)-.55)));
  w_albedo=mix(c,vec3(.30,.27,.22),d*.55);
  w_rough=mix(w_rough,.42,d*.7);
  return;
 }
 if(stock_part==2) {
  // Roofs: soot and grime, darker on the crown; carbon from the pantographs along the
  // middle of an electric locomotive, exhaust soot over a diesel.
  float up=max(n.y,0.0);
  float soot=clamp(age*(.85+.30*broad+.20*up),0.0,.96);
  if(stock_box.w==2.0) soot=max(soot,age*(1.0-smoothstep(.25,.75,abs(p.x)+(broad-.5)*.3))*.85);
  if(stock_box.w==3.0) soot=max(soot,clamp(age*(1.1-smoothstep(.3,1.3,abs(p.x)))*(.6+.4*broad),0.0,.95));
  // Rain washes clean channels across the roof towards the gutters.
  float wash=smoothstep(.62,.9,stock_noise(vec2(p.z*3.2+s,0.5)))*fine;
  soot*=1.0-.35*wash;
  c=mix(c,vec3(.030,.028,.025),soot);
  w_rough=mix(w_rough,.86,soot*.7);
  w_spec=mix(w_spec,.3,soot*.6);
  w_albedo=c;
  return;
 }
 // Paint, lettering and bright metal on the body.
 float hl=stock_box.z;
 float top=min(stock_box.y,4.1);
 float side=clamp(1.0-abs(n.y)*1.4,0.0,1.0);
 float mid=stock_noise(vec2(u*1.7-s,h*2.3));
 // Brake dust up the lower side, strongest over the bogies.
 float bogie=1.0-smoothstep(1.4,5.0,abs(abs(p.z)-hl*.64));
 float band=1.0-smoothstep(1.0,2.1+.5*bogie,h+(mid-.5)*.45);
 float dust=band*(.5+.5*bogie)*(.6+.4*broad);
 // Mud and grime sprayed up the ends.
 float end=across ? 0.0 : smoothstep(.55,.9,abs(n.z));
 float mud=end*(1.0-smoothstep(.4,2.8,h+(mid-.5)*.6))*(.55+.45*broad)+end*.25;
 float grime=age*(dust*1.3+mud*.9);
 // Rain first cuts clean streaks through the road film, then takes most of it away.
 float washed=0.0;
 if(water.x>0.0) {
  washed=smoothstep(-.12,.22,water.x*1.25-stock_noise(vec2(u*7.0+s,h*.5))*.8)*(1.0-.55*band);
  grime*=1.0-.75*washed;
 }
 // A wet run throws brown water from the wheels up the lower panels and the ends.
 if(water.y>0.0) {
  float reach=1.0-smoothstep(1.0,1.75+.45*bogie+.35*mid,h);
  float speckle=mix(.75,stock_noise(vec2(u*31.0,h*37.0+s)),fine);
  grime+=water.y*reach*(.30+.35*bogie)*(.45+.75*speckle)*mix(1.0,1.5,end);
 }
 if(stock_part==5) {
  // Lettering, numbers, stencils: the same road film, lightly, and nothing that hides them.
  c=mix(c,vec3(.115,.075,.045),clamp(grime*.35,0.0,.3));
  w_rough=mix(w_rough,.7,clamp(grime*.3,0.0,.3));
  w_albedo=c;
  return;
 }
 // Streaks running down from the roof gutter and from the window line.
 float gutter=top-.42;
 float col=stock_noise(vec2(u*5.3+s,.5+s));
 float thin=stock_noise(vec2(u*19.0-s,h*.35));
 float from_gutter=clamp((gutter-h)/(1.0+1.2*col),0.0,1.0);
 float sill=1.95;
 float below_sill=step(h,sill)*(1.0-smoothstep(.0,.6+.6*col,sill-h));
 float streak=smoothstep(.52,.86,col)*(step(h,gutter+.04)*(1.0-from_gutter)+below_sill*.75)*mix(.45,1.0,thin*fine+(1.0-fine)*.5)*side;
 // Old paint fades and chalks (ICF, MEMU, freight); newer stock keeps its gloss.
 float chalk=smoothstep(.45,1.1,age)*(.45+.55*broad);
 float lum=dot(c,vec3(.299,.587,.114));
 c=mix(c,vec3(lum)*vec3(1.06,1.04,1.0)+vec3(.018,.016,.012),chalk*.38);
 w_rough=mix(w_rough,.62,chalk*.55);
 if(stock_part==1 && across && age>.3) {
  // Patch repaints: a fresher, deeper rectangle here and there along the side.
  float cell=floor((u+s*3.0)/2.4);
  float r=stock_hash(vec2(cell,4.1+s));
  float lo=.95+.5*stock_hash(vec2(cell,7.7)), hi=lo+.7+.9*stock_hash(vec2(cell,9.3));
  float fu=fract((u+s*3.0)/2.4);
  float x0=.1+.3*stock_hash(vec2(cell,2.9)), x1=x0+.25+.3*stock_hash(vec2(cell,5.3));
  float repaint=step(r,.07+.12*age)*step(lo,h)*step(h,hi)*step(x0,fu)*step(fu,x1);
  float l2=dot(c,vec3(.299,.587,.114));
  c=mix(c,mix(vec3(l2),c,1.25)*.88,repaint*.85);
  w_rough=mix(w_rough,w_rough*.7,repaint);
 }
 // Brake dust and road film: a light rusty brown low down, mud up the ends.
 float brown=clamp(grime,0.0,.82);
 c=mix(c,vec3(.165,.100,.058),brown);
 // Rain streaks and a general film: grey-brown, darker on light paint.
 float film=clamp(age*(streak*.8+.2*broad*side),0.0,.65)*(1.0-.6*washed);
 c=mix(c,vec3(.085,.078,.066),film);
 w_rough=mix(w_rough,.76,clamp(brown+film,0.0,1.0)*.75);
 w_spec=mix(w_spec,.35,clamp(brown+film,0.0,1.0)*.6);
 w_metal=mix(w_metal,0.0,brown);
 if(stock_part==1 && fine>0.0) {
  // Rust blisters at the door bottoms and step boards, on older stock.
  float door=smoothstep(2.6,1.4,hl-abs(p.z))*step(h,1.55);
  float pits=smoothstep(.70,.86,stock_noise(vec2(u*16.0+s,h*16.0)));
  float rust=door*pits*smoothstep(.5,1.0,age)*fine*side;
  c=mix(c,vec3(.19,.080,.032),rust*.85);
  w_rough=mix(w_rough,.9,rust);
  // Betel stains: a splash under a window sill and its run, on old passenger stock.
  if(stock_box.w==1.0 && across) {
   float cell=floor((u+s)/1.1);
   float r=stock_hash(vec2(cell,13.1+s));
   float cx=(cell+.2+.6*stock_hash(vec2(cell,17.9)))*1.1-s;
   float len=.25+.45*stock_hash(vec2(cell,21.7));
   float w=.025+.03*stock_hash(vec2(cell,3.3))*(1.0-clamp((sill-.04-h)/len,0.0,1.0));
   float drip=(1.0-smoothstep(.5,1.0,abs(u-cx)/w))*step(h,sill-.04)*(1.0-smoothstep(0.0,len,sill-.04-h));
   float betel=drip*step(r,.16*smoothstep(.55,1.0,age))*fine;
   c=mix(c,vec3(.24,.045,.030),betel*.75);
  }
 }
 if(stock_part==6) w_rough=max(w_rough,mix(w_rough,.5,age*.6));
 w_albedo=c;
}
