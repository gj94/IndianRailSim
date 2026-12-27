// Water on a train's body as the rain has left it (docs/wet-weather.md, "A train's water
// history", 23 December 2026). Shared by the detailed stock (train_wet.gdshaderinc), the fleet
// finish (fleet_surface.gdshader) and the gj94 bodies (door_cut_body.gdshader), after
// weather_wet.gdshaderinc and stock_wear.gdshaderinc. Presentation only.
//
// Everything is keyed by the vehicle's frame (x across, y up from the rail, z along) and by what
// game/train_wetness.gd says of this vehicle: each side's film and running water, the roof's
// film and standing water. The same water at any distance: the threads that run down a side are
// drawn in lanes that double in width as they fall under a few pixels, so a coach still streams
// at 100 m, and near by the simulated drops (game/train_body_water.gd) run over them.
// Clear water has no colour: the paint under a film is darker and deeper, and what moves is seen
// by the sky's light on it (train_sky), never by paint that flows.

// The sky's light on the water, rgb (the overcast sky by day, nothing at night), and w 1 while
// any train near the camera is wet: 0 in clear weather, when none of this runs.
global uniform vec4 train_sky;
// (weather_detail, the graphics preset, comes with weather_wet.gdshaderinc: 0 Performance .. 1 High,
// 1.5 Epic. The thin threads and the sheet's crests are High's and Epic's.)
// This vehicle's history (game/weather_train_water.gd). x the +x side, y the -x side, z the roof;
// train_film.w is 1 when it is set (a train out of range: the weather's own wetness).
instance uniform vec4 train_film : instance_index(12); // how wet
instance uniform vec4 train_flow : instance_index(11); // running down each side, standing on the roof; w the roof's water tipped to +z (-1..1)
instance uniform vec4 train_dirt : instance_index(10); // washed by the rain, each side; z dirt thrown up by the wheels

bool train_is_wet() { return train_sky.w>0.0 && (weather_wetness>0.0 || train_film.w>0.0); }
vec3 train_film_now() { return train_film.w>.5 ? train_film.xyz : vec3(weather_wetness); }
vec3 train_flow_now() { return train_film.w>.5 ? train_flow.xyz : vec3(pow(weather_water.y,1.2)*.85,pow(weather_water.y,1.2)*.85,min(weather_water.x,weather_wetness)*.8); }
// What stock_wear_apply takes: how far this side is washed, and the wheels' dirt.
vec2 train_wash(float side_x) { return train_film.w>.5 ? vec2(side_x>0.0 ? train_dirt.x : train_dirt.y,train_dirt.z) : vec2(0.0); }

// Bump from a height field by screen derivatives (p is the view position).
vec3 train_bump(vec3 n, vec3 p, float h) {
 vec3 px=dFdx(p), py=dFdy(p);
 vec3 r1=cross(py,n), r2=cross(n,px); float det=dot(px,r1);
 vec3 grad=sign(det)*(dFdx(h)*r1+dFdy(h)*r2);
 return normalize(abs(det)*n-grad+vec3(1e-20));
}

// Threads of water running down a surface: `run` metres along it (already slanted by the air),
// `h` metres up it, lanes `lane` metres wide, `act` how much runs (0..1).
// x the thread (0..1), y its highlight, z how proud it stands (0..1).
vec3 train_threads(float run, float h, float lane, float act, float seed) {
 // (Unevenly spaced: bunches and gaps, as the ledges above let the water down.)
 // (Sines, not noise: a thread's track is worked out up to three times a pixel.)
 float q=run/lane+(sin(run/lane*.61+seed*9.0)+sin(run/lane*.173+seed*4.0)*1.6)*.62;
 float id=floor(q);
 float r=wet_hash(vec2(id+seed*17.0,3.1+seed));
 float on=smoothstep(r,r+.22,act*1.12);
 if(on<=0.0) return vec3(0.0);
 float r2=wet_hash(vec2(id,11.7+seed)),r3=wet_hash(vec2(id,23.9+seed));
 // A thread keeps to the track it has wetted: a slow lean of its own, never a weave.
 float at=(r2-.5)*.4+(sin(h*1.9+r3*37.0)+sin(h*4.3+r2*51.0)*.45)*.12;
 // Fed in surges: thicker swells run down it, each thread at its own pace.
 float fall=(h+TIME*mix(.45,1.15,r3))*mix(1.6,3.2,r2)+r*91.0;
 float swell=smoothstep(-.35,1.3,sin(fall*2.7)+sin(fall*1.63+r3*9.0)*.8);
 float w=lane*(.05+.10*on)*(.5+.8*swell);
 float d=((q-id-.5)-at)*lane/w;
 // (Broken here and there: a thread runs dry and a later one takes up its track.)
 float gap=sin((h+TIME*.5)*2.1+r2*53.0)+sin((h+TIME*.5)*1.27+r3*71.0);
 on*=mix(1.0,smoothstep(-1.15,-.55,gap),1.0-act*.55);
 float body=1.0-smoothstep(.55,1.0,abs(d));
 float shine=exp(-(d+.32)*(d+.32)*10.0)*(.25+.75*swell);
 return vec3(body,shine,max(1.0-d*d,0.0)*(.4+.6*swell))*on;
}

// Metres of surface a lane should be wide where a pixel covers `px` metres along the body:
// 5 cm close by, then doubling. x the lane, y how far towards the next size (0..1).
vec2 train_lane(float px) {
 float k=max(log2(px*5.5/.05),0.0);
 return vec2(.05*exp2(floor(k)),smoothstep(.6,1.0,fract(k)));
}

// Where a wetting side is wet already and where a drying one still is (0..1): `film` how wet the
// side is, `running` how much still runs. Rain wets it in streaks from the top and from where
// its drops land; it dries on the open panels first, last under the gutter, below the window
// line, at the door recesses and low down.
float train_cover(float along, float h, float film, float running, float hl, float px) {
 if(film>=.995) return 1.0;
 float fine=1.0-smoothstep(.03,.12,px);
 float col=wet_noise(vec2(along*5.3,h*.35+7.0))*.62+mix(.5,wet_noise(vec2(along*17.0,h*.8)),fine)*.38;
 float patchy=wet_noise(vec2(along*.9+3.0,h*1.3))*.6+mix(.5,wet_noise(vec2(along*4.0,h*5.0+col)),fine)*.4;
 float wetting=smoothstep(0.0,.16,film-(col*.62+(3.6-h)*.07)*.9);
 float keeps=(1.0-smoothstep(1.0,1.75,h))*.30+(1.0-smoothstep(0.0,.22,abs(h-3.22)))*.22+(1.0-smoothstep(0.0,.35,abs(h-1.82)))*.20*col*1.6
  +(1.0-smoothstep(.2,1.3,hl-abs(along)))*.22;
 float drying=smoothstep(-.10,.10,film-(.78-keeps)*(.55+.75*patchy));
 return mix(drying,wetting,smoothstep(.03,.16,running))*smoothstep(0.0,.04,film);
}

// The first drops on dry paint: dark spots a centimetre or two across, until they join.
float train_spots(vec2 at, float film, float px) {
 float fade=(1.0-smoothstep(.004,.012,px))*(1.0-smoothstep(.25,.5,film))*smoothstep(0.0,.03,film);
 if(fade<=0.0) return 0.0;
 vec2 q=at*vec2(27.0,25.0);
 vec2 id=floor(q),f=fract(q)-.5;
 float r=wet_hash(id+vec2(5.0,9.0));
 if(r>film*2.4) return 0.0;
 vec2 o=(vec2(wet_hash(id+vec2(1.0,2.0)),wet_hash(id+vec2(8.0,4.0)))-.5)*.5;
 return fade*(1.0-smoothstep(.12,.2,length((f-o)*vec2(1.0,.8))*mix(1.3,.7,fract(r*53.0))));
}

// Wets one point of a vehicle's outside. p, n: its place and normal in the vehicle's frame;
// `outside` how much of the sky it sees (0..1); `paint` 0 on glass and polished metal (they keep
// their own finish: only the water on them is drawn); `air_z` the air along the vehicle (m/s,
// towards +z); out `tilt` a height in metres for the bump. Returns how wet the paint is there.
float train_wet_surface(inout vec3 albedo, inout float rough, inout float spec, inout float metal, inout vec3 emission,
  out float tilt, vec3 p, vec3 n, vec3 view_pos, float outside, float paint, float air_z, float half_length) {
 tilt=0.0;
 vec3 film3=train_film_now(),flow3=train_flow_now();
 float rain=weather_water.y;
 float px=max(length(dFdx(p)),length(dFdy(p)));
 bool ends=abs(n.z)>abs(n.x);
 float along=ends ? p.x : p.z;
 vec3 face=normalize(cross(dFdx(view_pos),dFdy(view_pos))+vec3(1e-20));
 float top=smoothstep(.45,.85,n.y);
 float side_x=ends ? 0.0 : n.x;
 float film=ends ? max(film3.x,film3.y) : (side_x>0.0 ? film3.x : film3.y);
 float run=ends ? max(flow3.x,flow3.y)*.8 : (side_x>0.0 ? flow3.x : flow3.y);
 float cover=mix(train_cover(along,p.y,film,run,ends ? 99.0 : half_length,px),smoothstep(0.0,.75,film3.z*1.5-wet_noise(p.xz*vec2(3.0,1.7))*.5),top);
 // (The underside of the body keeps out of the rain.)
 cover*=n.y<-.5 ? .25 : 1.0;
 float spots=train_spots(vec2(along,p.y),max(film,film3.z*top),px);
 float wet=max(cover,spots*.8)*outside;
 if(wet<=.001 && run<=.001) return 0.0;
 float soaked=wet*paint;
 float lum=dot(albedo,vec3(.299,.587,.114));
 // Soaked paint: darker and deeper; a grimy roof darkens most.
 albedo=mix(albedo,mix(vec3(lum),albedo,1.22),soaked*.85);
 albedo*=mix(1.0,mix(.74,.60,top*step(.6,rough)),soaked);
 rough=mix(rough,mix(.13,.09,run),soaked);
 spec=mix(spec,.58,soaked);
 vec3 sky=train_sky.rgb*outside;
 // ---- the sides: threads, joining into a broken sheet as more runs ----
 float upright=(1.0-top)*smoothstep(-.6,-.2,n.y);
 if(run>.01 && upright>.0) {
  float slant=sign(air_z)*min(pow(abs(air_z)/36.0,1.7),2.5);
  float path=along+(ends ? 0.0 : slant*(p.y-2.2));
  // (Measured along the leaned path: leaning packs the threads closer on the screen, and at 100 km/h
  // their relief broke into rows of dots.)
  float px_path=max(length(vec2(dFdx(path),dFdy(path))),px*.35);
  vec2 lane=train_lane(px_path);
  // (At speed the air strips a share of it off the side.)
  float gust=smoothstep(8.0,30.0,abs(air_z));
  float act=run*mix(.92,.62,gust);
  vec3 t=train_threads(path,p.y,lane.x,act,0.0);
  if(lane.y>0.0) t=mix(t,train_threads(path,p.y,lane.x*2.0,act,1.0),lane.y);
  // (Thin partners between the main threads, close by only.)
  if(px<.006 && weather_detail>=1.0) {
   vec3 t2=train_threads(path+.013,p.y,.021,act*.6,2.0)*(1.0-smoothstep(.003,.006,px))*(1.0-gust);
   t=max(t,t2*vec3(.7,.6,.35));
  }
  // The sheet between them: low waves of water running down over each other, a hand apart.
  float sheet=smoothstep(.45,.95,run)*smoothstep(.35,.62,wet_noise(vec2(path*1.7,p.y*.22+3.0)));
  float wave=0.0;
  float near=1.0-smoothstep(.006,.020,px);
  if(sheet*near>.0 && weather_detail>=1.0) {
   // Thin crests, drawn out down the side: the edges of swells sliding over each other.
   // (Ten times as long as they are wide: rounder, their outlines read as squiggles in the paint.)
   float w1=wet_noise(vec2(path*17.0,(p.y+TIME*.95)*.9)),w2=wet_noise(vec2(path*31.0+9.0,(p.y+TIME*1.35)*1.5));
   wave=(smoothstep(.80,1.0,1.0-abs(w1*2.0-1.0))*.35+smoothstep(.80,1.0,1.0-abs(w2*2.0-1.0))*.22)*sheet*near;
  }
  t*=upright;wave*=upright;
  // (Far off the threads stand for many: drawn a little stronger, so a coach across the yard
  // still shows its water, and flattening out beyond about 150 m.)
  float far=mix(1.0,5.0,smoothstep(.005,.018,px))*(1.0-smoothstep(.06,.35,px)*.6);
  // (On pale paint clear water shows by the darker line it bends the light away from, and by what
  // of the paint it gathers beside it; on dark paint by the sky in it.)
  float pale=smoothstep(.10,.50,lum)*mix(.35,1.0,smoothstep(.02,.25,sky.g));
  albedo*=1.0+paint*outside*pale*.16*t.y;
  albedo*=1.0-paint*(mix(.20,.27,pale)*t.x*mix(1.0,2.3,smoothstep(.005,.018,px))+.10*sheet*upright)*outside;
  // The sky along each thread and on the sheet's swells: brighter the more glancing the view.
  float glance=1.0-abs(dot(normalize(view_pos),face));
  float mirror=.035+.022*pale+.30*glance*glance*glance;
  emission+=sky*(t.y*(1.15+.6*glance)*far+wave*.38)*mirror*mix(1.25,1.0,paint);
  // (The relief only where a thread is some pixels wide: finer, its slopes break into dots.)
  tilt=(t.z*.0022+wave*.0011)*outside*(1.0-smoothstep(.0018,.0045,px_path));
  rough=mix(rough,.05,max(t.x,sheet*.5)*outside*paint);
 }
 // ---- the roof: a film shed over its shoulders, standing water in the hollows ----
 if(top>.0 && film3.z>.02) {
  float pool=flow3.z*(1.0+clamp(train_flow.w*p.z/max(half_length,1.0),-1.0,1.0)*.9);
  // (Shallow and drawn out along the roof, between its seams.)
  float hollow=wet_noise(vec2(p.x*2.6+2.0,p.z*.42))*.55+wet_noise(vec2(p.x*6.5,p.z*1.6))*.45+smoothstep(half_length-1.2,half_length-.3,abs(p.z))*.12;
  float stands=smoothstep(0.0,.34,hollow-(.98-.72*pool))*smoothstep(.86,.97,n.y)*outside;
  albedo*=1.0-.14*stands*paint;
  rough=mix(rough,.045,stands*paint);
  float d=(1.0-smoothstep(.004,.02,px));
  if(rain>.02 && d>.0) {
   vec2 ring=wet_ring_layer(p.xz*7.0,3.0,rain,TIME,.5,.42)+wet_ring_layer(p.zx*11.0,5.0,rain,TIME,.4,.42);
   tilt+=(ring.x+ring.y)*.0010*d*top*outside;
   emission+=sky*max(ring.x+ring.y,0.0)*.05*d*top;
  }
  // Water shed across it to the gutters, in threads over the shoulder.
  float shed=1.0-smoothstep(.80,.98,n.y);
  if(shed>.0) {
   float path=p.z+sign(air_z)*min(pow(abs(air_z)/36.0,1.7),2.5)*(2.0-abs(p.x));
   float px_path=max(length(vec2(dFdx(path),dFdy(path))),px*.35);
   vec2 lane=train_lane(px_path);
   vec3 t=train_threads(path,p.y-abs(p.x),lane.x*1.4,clamp(pool*1.1,0.0,1.0),4.0)*shed*top;
   emission+=sky*t.y*.05*outside;
   tilt+=t.z*.0015*outside*(1.0-smoothstep(.0018,.0045,px_path));
  }
 }
 return soaked;
}
