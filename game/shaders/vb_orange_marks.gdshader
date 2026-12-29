shader_type spatial;
// Lettering and marks of the orange Vande Bharat (tools/blender/build_vb_orange_marks.py): the
// vertex colour is the paint, its alpha bare metal. Wear and rain as on the body beside it.
#include "res://game/shaders/train_occlusion.gdshaderinc"
uniform mat4 author_from_mesh;
uniform bool onboard_glass = false;
varying vec3 author_position;
varying vec3 author_normal;
void vertex() {
 author_position = (author_from_mesh * vec4(VERTEX, 1.0)).xyz;
 author_normal = normalize(mat3(author_from_mesh) * NORMAL);
}
void fragment() {
 ALBEDO = COLOR.rgb;
 METALLIC = COLOR.a * .8;
 ROUGHNESS = mix(.30, .28, COLOR.a);
 AO = train_ambient_visibility(vec2(1.0));
}
