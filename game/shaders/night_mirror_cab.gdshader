shader_type spatial;
// A driving cab as its windows mirror it (night_mirror_copy.gdshader): painted twice, by the desk's own lamps and dials and by
// the ceiling lamp (CUSTOM0). A cab has several panes that see one another's images: each image shows in its own pane only.
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;
uniform float light = 1.0;
uniform float light_2 = 0.0;
uniform vec3 pane_normal = vec3(0.0, 0.0, -1.0);   // the pane, in the vehicle's own metres (as is this picture's world)
uniform float pane_out = 0.0;
uniform vec3 pane_right = vec3(1.0, 0.0, 0.0);
uniform vec4 pane_box = vec4(-9.0, -9.0, 9.0, 9.0); // along the pane: left, foot, right, head
varying vec3 second;
varying vec3 at;
void vertex() { second = CUSTOM0.rgb; at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD;
	float near = pane_out - dot(pane_normal, eye), far = dot(pane_normal, at - eye);
	vec3 q = eye + (at - eye) * (near / max(far, 1e-4));
	vec2 on = vec2(dot(q, pane_right), dot(q, cross(pane_right, pane_normal)));
	if (near < 0.0 || any(lessThan(on, pane_box.xy)) || any(greaterThan(on, pane_box.zw))) discard;
	ALBEDO = (COLOR.rgb * COLOR.rgb * light + second * second * light_2) * 4.0;
}
