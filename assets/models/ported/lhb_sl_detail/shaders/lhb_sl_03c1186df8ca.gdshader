shader_type spatial;
render_mode cull_disabled;
#include "res://game/shaders/train_occlusion.gdshaderinc"
uniform mat4 author_from_mesh;
uniform sampler3D noise_volume : filter_linear, repeat_enable;
uniform bool onboard_glass = false;
varying vec3 author_position;
varying vec3 author_normal;
varying vec3 object_position;
varying vec3 generated_position;
void vertex() {
 author_position = (author_from_mesh * vec4(VERTEX, 1.0)).xyz;
 author_normal = normalize(mat3(author_from_mesh) * NORMAL);
 object_position = vec3(CUSTOM0.x, 1.0-CUSTOM0.y, CUSTOM0.z);
 generated_position = vec3(UV2.x, 1.0-UV2.y, 1.0-CUSTOM0.w);
}
float noise3(vec3 p) {
 vec3 i=floor(p), f=fract(p); f=f*f*(3.0-2.0*f);
 return texture(noise_volume,(i+f+vec3(0.5))/64.0).r;
}
float grain(vec3 p, float detail, float rough, float lac) {
 // Fade subpixel grain before it aliases in motion; broad service wear stays.
 float footprint=max(length(dFdx(p)),length(dFdy(p)));
 if(footprint>=2.0) return 0.5;
 float total=0.0, weight=0.0, amplitude=1.0;
 for(int i=0;i<5;i++) { if(float(i)>detail) break;
  total+=(footprint>=2.0 ? 0.5 : mix(noise3(p),0.5,smoothstep(0.5,2.0,footprint)))*amplitude;
  weight+=amplitude; p*=lac; footprint*=lac; amplitude*=rough;
 }
 return total/max(weight,0.0001);
}
vec2 brick_pattern(vec3 p, float width, float height, float offset, float frequency, float squash, float squash_frequency, float mortar, float smoothness, float bias) {
 float row=floor(p.y/max(height,0.000001));
 float w=width*(mod(row,max(squash_frequency,1.0))<0.5 ? squash : 1.0);
 float shift=mod(row,max(frequency,1.0))<0.5 ? offset*w : 0.0;
 vec2 cell=vec2((p.x+shift)/max(w,0.000001),p.y/max(height,0.000001));
 vec2 edge=min(fract(cell),1.0-fract(cell))*vec2(w,height);
 float distance=min(edge.x,edge.y);
 float joint=1.0-smoothstep(mortar,mortar+max(smoothness,0.00001),distance);
 float tint=clamp(fract(sin(dot(floor(cell),vec2(12.9898,78.233)))*43758.5453)+bias,0.0,1.0);
 return vec2(joint,tint);
}
vec3 bump_normal(vec3 n, vec3 p, float h, float strength) {
 vec3 px=dFdx(p), py=dFdy(p);
 vec3 r1=cross(py,n), r2=cross(n,px); float det=dot(px,r1);
 vec3 grad=sign(det)*(dFdx(h)*r1+dFdy(h)*r2);
 return normalize(abs(det)*n-strength*grad+vec3(1e-20));
}


uniform float source_values[33];
void fragment() {
 vec3 n0 = object_position;
 float n1 = grain((n0)*(source_values[0]),source_values[1],source_values[2],source_values[3]);
 vec4 n2 = mix(vec4(source_values[4],source_values[5],source_values[6],source_values[7]),vec4(source_values[8],source_values[9],source_values[10],source_values[11]),clamp((n1-source_values[12])/source_values[13],source_values[14],source_values[15]));
 vec3 n3 = bump_normal(NORMAL,VERTEX,(n1)*(source_values[16]),(source_values[17]));
 ALBEDO = vec3(source_values[18],source_values[19],source_values[20]);
 ROUGHNESS = clamp(dot(n2.rgb,vec3(source_values[21],source_values[22],source_values[23])),source_values[24],source_values[25]);
 METALLIC = source_values[26];
 EMISSION = (vec3(source_values[27],source_values[28],source_values[29])*source_values[30]);
 NORMAL = n3;
 CLEARCOAT = source_values[31];
 CLEARCOAT_ROUGHNESS = source_values[32];
 AO = train_ambient_visibility(COLOR.rg);
 EMISSION = max(EMISSION, train_ceiling_emission(author_position.z));
 EMISSION += train_window_glow(onboard_glass) * mix(0.15, 1.0, smoothstep(12.0, 40.0, length(VERTEX)));
}
