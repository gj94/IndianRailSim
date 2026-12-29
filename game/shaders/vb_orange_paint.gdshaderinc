// The orange Vande Bharat's paint and trim (docs/vb-orange.md), on the blue train's own models:
// colours chosen by where a point lies on the car. p is the source frame in metres: x forward
// (the cab end), y across, z up from the rail; n its normal. Kept to what both Godot and OSL
// understand: tools/blender/vb_orange_scene.py turns this file into the shader of its pictures,
// so what the pictures show is what the game is given.
#define VBO_ORANGE vec3(.670, .100, .022)
#define VBO_CHARCOAL vec3(.0175, .0185, .0205)
#define VBO_TAUPE vec3(.110, .080, .060)
#define VBO_NOSE_GREY vec3(.200, .176, .154)
#define VBO_BAND vec3(.0035, .0040, .0048)
#define VBO_BASIN vec3(.690, .520, .430)
#define VBO_BELLOWS vec3(.150, .165, .185)
#define VBO_SILVER vec3(.430, .450, .460)
#define VBO_LEAN 1.20
#define VBO_EAVE 3.19

// 1 above the edge, 0 below, a pixel wide between (w: metres a pixel covers).
float vbo_edge(float v, float w) { return clamp(v/max(w,.0004)+.5,0.0,1.0); }
float vbo_in(float v, float lo, float hi, float w) { return vbo_edge(v-lo,w)*vbo_edge(hi-v,w); }

// panel: s of the panel's rear and front ends at the eaves, first and last glass edge.
// cab: x 1 for the driving car, the two ends of its cab panel at the eaves, where the stripes begin.
// doors: rear and front passenger door. px: metres a pixel covers.
// Returns the colour; finish: roughness, metal, and 1 where the paint applies (0: as authored).
vec3 vb_orange_outside(vec3 p, vec3 n, vec4 panel, vec4 cab, vec2 doors, float px, out vec3 finish) {
 float x=p.x, y=abs(p.y), z=p.z, w=px;
 float s=x-VBO_LEAN*(VBO_EAVE-z);
 finish=vec3(.20,.08,1.0);
 // Roof and shoulder.
 float roof=vbo_edge(z-VBO_EAVE,w);
 vec3 c=VBO_CHARCOAL;
 // The long panel between the doors: taupe, the orange band under the windows, and above
 // them the number's strip, four slanted stripes, the display's dark field and a last patch.
 float in_panel=vbo_in(s,panel.x,panel.y,w*1.6);
 c=mix(c,VBO_TAUPE,in_panel);
 c=mix(c,VBO_ORANGE,in_panel*vbo_in(z,1.640,2.000,w));
 float stripes=cab.w;
 float top=vbo_edge(z-2.99,w);
 c=mix(c,VBO_CHARCOAL,top*vbo_in(s,stripes,min(stripes+2.78,panel.y-.72),w*1.6));
 float t=s-stripes;
 float stripe=vbo_in(t,0.0,.235,w*1.6)+vbo_in(t,.360,.595,w*1.6)+vbo_in(t,.720,.955,w*1.6)+vbo_in(t,1.080,1.315,w*1.6);
 c=mix(c,VBO_ORANGE,top*stripe);
 // One black glass band from the first window to the last, over the pillars too.
 float band=vbo_in(z,2.030,3.005,w)*vbo_in(x,panel.z-.10,panel.w+.10,w);
 c=mix(c,VBO_BAND,band);
 finish.x=mix(finish.x,.10,band);
 // The corners by the gangways.
 float corner=vbo_edge(panel.x-1.75-s-VBO_LEAN*1.0,w*1.6)*vbo_edge(-11.27-x,w);
 c=mix(c,VBO_ORANGE,corner*vbo_edge(1.95-z,w));
 if(cab.x>.5 && x>doors.y+.6) {
  c=VBO_CHARCOAL; finish=vec3(.20,.08,1.0);
  // The window beside the first door keeps its black surround.
  c=mix(c,VBO_BAND,vbo_in(z,2.09,2.96,w)*vbo_in(x,5.60,6.32,w));
  float ahead=vbo_edge(s-cab.y,w*1.6);
  float upper=vbo_edge(cab.z-s,w*1.6);
  // The band runs level to behind the cab door, then arches over the script to the nose.
  float rise=smoothstep(8.60,10.15,x), fall=max(x-10.15,0.0)/1.25;
  float high=mix(2.050,2.330,rise)-.60*fall*fall;
  float low=mix(1.730,2.020,rise)-.34*fall*fall;
  high=max(high,low);
  vec3 c2=mix(VBO_CHARCOAL,VBO_TAUPE,upper);
  c2=mix(c2,VBO_ORANGE,vbo_edge(high-z,w));
  c2=mix(c2,VBO_TAUPE,vbo_edge(low-z,w));
  c2=mix(c2,VBO_CHARCOAL,vbo_edge(1.400-z,w));
  c=mix(c,c2,ahead);
  // The driver's door: a bare aluminium frame and cross rail.
  float dx=abs(x-8.25), dz=abs(z-2.29);
  float leaf=vbo_edge(.285-dx,w)*vbo_edge(.915-dz,w);
  float inner=vbo_edge(.235-dx,w)*vbo_edge(.862-dz,w);
  float rail=vbo_in(z,2.315,2.350,w);
  float silver=leaf*max(1.0-inner,rail);
  c=mix(c,VBO_SILVER,silver);
  finish.x=mix(finish.x,.34,silver); finish.y=mix(finish.y,.75,silver);
  // The nose: orange from this line forward and along the brow beside the windscreen.
  float line=z>2.40 ? 11.03-(z-2.40)*1.20 : min(11.03+(2.40-z)*.52,11.40);
  float nose=vbo_edge(x-line,w);
  if(z<1.40) nose*=vbo_edge(x-(11.40-(1.40-z)*.55),w);
  c=mix(c,VBO_ORANGE,nose);
  // The front face itself, by its share of the half width there.
  float front=smoothstep(.25,.50,abs(n.x))*step(9.0,x);
  if(x>10.0 && y<1.02) front=1.0;
  float half_width=mix(1.53,1.30,clamp((z-2.64)/.90,0.0,1.0));
  if(z<2.10) half_width=1.50;
  float u=y/half_width;
  vec3 f=VBO_ORANGE;
  if(z>2.12) f=mix(f,VBO_NOSE_GREY,vbo_edge(.915-u,w)*vbo_edge(3.93-z,w));
  // The grey shield below the windscreen and the dark panel that carries the emblem.
  float shield=vbo_edge(z-(1.800+.075*y*y),w)*vbo_edge(.80+(z-1.80)*.62-y,w);
  f=mix(f,VBO_NOSE_GREY,shield*vbo_edge(2.20-z,w));
  float badge=vbo_in(z,1.985,2.215,w)*vbo_edge(.735-(2.215-z)*.30-y,w);
  f=mix(f,VBO_BAND,badge);
  // The rescue apron: charcoal over a silver lip.
  f=mix(f,VBO_CHARCOAL,vbo_edge(1.045-z,w));
  f=mix(f,VBO_SILVER*.8,vbo_edge(.860-z,w));
  c=mix(c,f,front);
  finish.x=mix(finish.x,.10,front*badge);
 }
 c=mix(c,VBO_ORANGE,roof*(1.0-(cab.x>.5 && x>8.85 ? smoothstep(.25,.50,abs(n.x)) : 0.0)));
 finish.x=mix(finish.x,.27,roof);
 // Passenger doors: orange from the roof to the sill, the plate below the leaf as well.
 float door=max(vbo_edge(.525-abs(x-doors.x),w),vbo_edge(.525-abs(x-doors.y),w));
 door*=vbo_edge(VBO_EAVE-z,w);
 c=mix(c,VBO_ORANGE,door);
 finish.x=mix(finish.x,.20,door);
 // The flat ends and the skirts under the sill are plain dark.
 float ends=step(.80,abs(n.x))*step(11.45,abs(x))*(cab.x>.5 ? step(x,0.0) : 1.0);
 c=mix(c,VBO_CHARCOAL,ends);
 if(z<1.26 && y<1.565 && y>1.30 && !(cab.x>.5 && x>10.6)) { c=VBO_CHARCOAL; finish.x=.45; }
 // The bellows between two cars are grey.
 if(abs(x)>11.62 && !(cab.x>.5 && x>0.0)) { c=VBO_BELLOWS; finish=vec3(.75,0.0,1.0); }
 // The inner face of a side wall stays as authored.
 if(y<1.555 && y>1.35 && z<3.21 && abs(x)<11.40 && z>1.17 && !(cab.x>.5 && x>7.38)) finish.z=0.0;
 return c;
}

// Whether the paint reaches a part: 1 for the body's white and blue (mode 0 and 1); of the black
// parts (2) only the crown of the nose mask; of the bare alloy (3) the sole bar and cab sill, the
// rain hoods over the doors and the end frames. The air conditioners stay grey. Of the brushed
// metal (4) the border of the emergency window, which is black here: only its notice marks it;
// of the rubber (5) the bellows between the cars.
float vb_orange_reaches(vec3 p, float mode, vec4 cab) {
 float y=abs(p.y);
 if(mode<1.5) return 1.0;
 if(mode<2.5) return (cab.x>.5 && p.x>8.8 && p.z>3.70 && y<1.30) ? 1.0 : 0.0;
 if(mode>4.5) return (abs(p.x)>11.62 && !(cab.x>.5 && p.x>0.0)) ? 1.0 : 0.0;
 if(mode>3.5) return (y>1.60 && p.z>2.03 && p.z<3.03) ? 1.0 : 0.0;
 if(p.z<1.27 && y>1.30) return 1.0;
 if(p.z>3.18 && p.z<3.28 && y>1.57) return 1.0;
 return abs(p.x)>11.45 && p.z>3.0 && p.x<11.6 ? 1.0 : 0.0;
}

// The blue train's raised lettering that this train does not carry (1: leave it out):
// VANDE BHARAT and INDIAN RAILWAYS on the sides and ICF on the nose. Blue and white materials only.
float vb_orange_unlettered(vec3 p) {
 float y=abs(p.y);
 if(y>1.6335 && abs(p.x)<.62 && ((p.z>1.61 && p.z<1.76) || (p.z>3.22 && p.z<3.32))) return 1.0;
 return 0.0;
}

// Small notices kept from the blue train (class, door, emergency window) are printed light.
float vb_orange_notice(vec3 p) {
 return step(1.6335,abs(p.y))*step(p.z,3.20)*step(1.90,p.z);
}

// Inside. part 1: chair car cloth, 2: moulded seat shell and trim, 3: ceramic, 4: pocket net.
// seats: x where the rows turn to face each other, the way the rows below it face, basin x.
// Returns the colour; finish: roughness, 1 where it applies, 1 where it is smooth (no weave).
vec3 vb_orange_inside(vec3 p, vec3 n, float part, vec4 seats, float px, out vec3 finish) {
 finish=vec3(.5,0.0,0.0);
 float w=px;
 vec3 c=vec3(.5,.5,.5);
 if(part<1.5) {
  // A one-piece grey shell up to the top of the back, and a light blue headrest in smooth hide.
  float facing=p.x<seats.x ? seats.y : -seats.y;
  float back=step(.12,-n.x*facing)*vbo_edge(p.z-2.18,w);
  float head=vbo_edge(p.z-2.345,w)*(1.0-back);
  c=mix(vec3(.170,.345,.560),vec3(.490,.520,.510),back);
  finish=vec3(mix(.46,.43,back),max(back,head),1.0);
 } else if(part<2.5) {
  // The seat ring of the toilets is white like the walls; the counter is one piece with the basin.
  if(abs(p.x)>seats.z && p.z<2.10 && abs(p.y)>.60) { c=vec3(.820,.830,.810); finish=vec3(.30,1.0,1.0); }
  if(abs(p.x-seats.w)<.16 && abs(abs(p.y)-1.10)<.22 && p.z>1.97 && p.z<2.05) { c=VBO_BASIN; finish=vec3(.24,1.0,1.0); }
 } else if(part<3.5) {
  // The basin: a deeper bowl in pinkish beige.
  if(abs(p.x-seats.w)<.15 && abs(abs(p.y)-1.10)<.20 && p.z>1.89 && p.z<2.05) { c=VBO_BASIN; finish=vec3(.24,1.0,1.0); }
 } else if(p.z<1.95) { c=vec3(.085,.115,.145); finish=vec3(.80,1.0,1.0); }
 return c;
}
