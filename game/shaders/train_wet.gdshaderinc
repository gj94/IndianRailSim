// Wet stock (docs/wet-weather.md, night of 7-8 Dec 2026): the outside of every coach and
// locomotive drawn by the generated ported shaders (ICF, LHB, Vande Bharat, WAP-7) darkens,
// turns glossy, carries water running down its sides and beads of rain. Presentation only.
// train_occlusion.gdshaderinc routes each shader's closing AO line through
// train_wet_visibility(), which also gets the PBR values written so far.
// Outside only: the baked sky visibility (COLOR.g, low inside the shell, under the frame
// and in the bogies) masks it, so seats, cabs and saloons never get wet.
// Glass and polished metal (roughness under ~.15) are left to the windows' own shaders.
#include "res://game/shaders/weather_wet.gdshaderinc"

// Bump from a height field by screen derivatives (any space; p is the view position).
vec3 train_wet_bump(vec3 n, vec3 p, float h, float strength) {
 vec3 px=dFdx(p), py=dFdy(p);
 vec3 r1=cross(py,n), r2=cross(n,px); float det=dot(px,r1);
 vec3 grad=sign(det)*(dFdx(h)*r1+dFdy(h)*r2);
 return normalize(abs(det)*n-strength*grad+vec3(1e-20));
}

// False for a vehicle's inside finishes (game/train_material_finish.gd outside()).
uniform bool train_wet_outside = true;

float train_wet_visibility(vec2 visibility, inout vec3 albedo, inout float roughness, inout float specular, inout vec3 normal,
		inout vec3 emission, vec3 author_pos, vec3 author_n, vec3 view_pos, mat4 view_matrix) {
 float ao=train_sky_visibility(visibility);
 if(weather_wetness<=0.0 || !train_wet_outside) return ao;
 float exposed=smoothstep(.50,.85,visibility.g);
 float body=smoothstep(.13,.24,roughness);
 float wet=weather_wetness*exposed*body;
 if(wet<=.001) return ao;
 // Authoring frame: z is up; the side's run is whichever of x, y varies along it.
 float up=author_n.z;
 float along=abs(author_n.x)>abs(author_n.y) ? author_pos.y : author_pos.x;
 float near=1.0-smoothstep(4.0,14.0,length(view_pos));
 // Water running down the sides in threads, sheeting on the roof; the threads move.
 float threads=wet_noise(vec2(along*9.0,author_pos.z*.9+TIME*.35))*.6+wet_noise(vec2(along*23.0,author_pos.z*2.1+TIME*.8))*.4;
 float side=1.0-abs(up);
 float film=mix(1.0,mix(.45,1.0,smoothstep(.42,.70,threads)),side*smoothstep(-.3,.2,-up)+side*.4);
 film=clamp(film,0.0,1.0)*(up<-.5 ? .25 : 1.0);
 // Soaked paint: darker and deeper in colour; a grimy roof darkens most.
 float lum=dot(albedo,vec3(.299,.587,.114));
 albedo=mix(albedo,mix(vec3(lum),albedo,1.18),wet*.8);
 albedo*=mix(1.0,mix(.80,.62,smoothstep(.3,.9,up)*step(.6,roughness)),wet);
 roughness=mix(roughness,mix(.22,.05,film),wet);
 specular=mix(specular,.55,wet);
 // Beads of rain on the sides close by: a few millimetres each, scattered (a jittered
 // cell of 15 mm, a third of them filled, each its own size), drawn out a little
 // downwards as they creep; the threads standing proud of the paint.
 vec2 cell=vec2(along*64.0,author_pos.z*52.0);
 vec2 id=floor(cell);
 float r1=wet_hash(id+vec2(7.0,3.0)),r2=wet_hash(id+vec2(1.0,17.0)),r3=wet_hash(id+vec2(29.0,5.0));
 vec2 f=fract(cell)-(vec2(.25)+.5*vec2(r2,r3));
 f.y*=1.6;
 float size=mix(.03,.10,r2*r2);
 float bead=step(.66,r1)*max(0.0,1.0-dot(f,f)/size)*side*near*(1.0-smoothstep(.12,.35,length(fwidth(cell))));
 float h=bead*.0012+smoothstep(.55,.85,threads)*side*.0008;
 normal=train_wet_bump(normal,view_pos,h,wet*mix(.4,1.0,near));
 roughness=mix(roughness,.03,bead*wet);
 // The platform lamps, signals and street lights in the wet paint (weather_reflections.gd):
 // soft sheens on the film, sharp sparks in the beads.
 emission+=wet*wet_light_reflections(view_pos,normal,view_matrix,roughness);
 return ao;
}
