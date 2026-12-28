shader_type spatial;
// The light of a flyover's street lamps on its road (game/road_bridge_works.gd _lamps, docs/road-bridges.md): a strip over the
// carriageway whose colour says how much light falls there. By day the strip has no size.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
global uniform float train_night_glow; // 0 by day .. 1.8 at night (game/day_night.gd)
void vertex() {
	if(train_night_glow<.02) VERTEX = vec3(0.0);
}
void fragment() {
	ALBEDO = vec3(1.0,.90,.70)*COLOR.r*train_night_glow*.05;
}
