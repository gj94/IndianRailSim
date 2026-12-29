shader_type spatial;
// The lit inside of a coach as its windows mirror it (tools/bake_window_mirrors.gd): the light painted on its corners (the root of
// a quarter of it), by the lamps as they are now. Drawn into the mirror's own picture only.
// (The bake winds its triangles anticlockwise as seen from inside the coach, which Godot calls the back: hence cull_front.)
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;
uniform float light = 1.0;          // the lamps now, against the lamps it was painted under
void fragment() { ALBEDO = COLOR.rgb * COLOR.rgb * (4.0 * light); }
