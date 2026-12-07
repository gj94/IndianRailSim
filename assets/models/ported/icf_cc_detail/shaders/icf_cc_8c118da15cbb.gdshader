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
vec3 bump_normal(vec3 n, vec3 p, float h, float strength) {
 vec3 px=dFdx(p), py=dFdy(p);
 vec3 r1=cross(py,n), r2=cross(n,px); float det=dot(px,r1);
 vec3 grad=sign(det)*(dFdx(h)*r1+dFdy(h)*r2);
 return normalize(abs(det)*n-strength*grad+vec3(1e-20));
}

uniform sampler2D tex0 : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D tex1 : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float source_values[19];
void fragment() {
 vec4 n0 = texture(tex0,vec2((vec3(UV.x,source_values[0]-UV.y,source_values[1])).x,source_values[2]-(vec3(UV.x,source_values[3]-UV.y,source_values[4])).y));
 float n1 = texture(tex1,vec2((vec3(UV.x,source_values[5]-UV.y,source_values[6])).x,source_values[7]-(vec3(UV.x,source_values[8]-UV.y,source_values[9])).y)).a;
 ALBEDO = n0.rgb;
 ROUGHNESS = clamp(source_values[10],source_values[11],source_values[12]);
 METALLIC = source_values[13];
 EMISSION = (vec3(source_values[14],source_values[15],source_values[16])*source_values[17]);
 NORMAL = NORMAL;
 ALPHA = n1;
 ALPHA_SCISSOR_THRESHOLD = source_values[18];
 AO = train_ambient_visibility(COLOR.rg);
 EMISSION = max(EMISSION, train_ceiling_emission(author_position.z));
 EMISSION += train_window_glow(onboard_glass) * mix(0.15, 1.0, smoothstep(12.0, 40.0, length(VERTEX)));
}
