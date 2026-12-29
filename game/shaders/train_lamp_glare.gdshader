shader_type spatial;
// The glare of a train's lamp as the eye sees it: a headlight's dazzling point
// and halo, or the red tail lamp. One shader for the lamp on a drawn train
// (train_night_lights.gd) and for the lamps of trains too far away to be drawn
// (far_train_lights.gd), so a train coming into model range keeps the same
// point of light. Camera-facing, depth-tested (hills, curves and trees hide it),
// never writes depth, no light of its own.
// The lamp points along its node's -Z. A far lamp keeps a few pixels on screen
// and dims with distance instead of shrinking to nothing.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, fog_disabled, shadows_disabled;
global uniform float train_night_glow;
uniform vec4 lamp_tint : source_color = vec4(1.0, .93, .80, 1.0);
uniform bool flashing = false;
// Glare size up close (metres) and the least it is held to on screen (pixels).
uniform float physical = 1.1;
uniform float min_pixels = 22.0;
// Nearer than the camera's far plane (far_train_lights.gd sets it): a lamp
// beyond it is drawn at this depth along its own line of sight, same size on screen.
uniform float depth_limit = 1e6;
instance uniform float in_bore = 0.0; // 0..1: in a tunnel by day the lamp glares as at night
varying float strength;
varying vec3 tint;
varying float flash;
void vertex() {
	vec3 centre = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 beam = normalize((MODELVIEW_MATRIX * vec4(0.0, 0.0, -1.0, 0.0)).xyz);
	float d = max(length(centre), .01);
	vec3 to_eye = -centre / d;
	float facing = dot(beam, to_eye);
	float night = max(clamp(train_night_glow / 1.8, 0.0, 1.0), in_bore);
	float pixel = 2.0 * d / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	// The node's scale sizes the lamp (a tail lamp is smaller than a headlight).
	float size = max(physical, pixel * min_pixels * mix(.5, 1.0, night)) * length(MODELVIEW_MATRIX[0].xyz);
	// In front of the lamp's own housing, so the body does not cut it.
	centre += to_eye * min(1.2, d * .2);
	float pull = min(1.0, depth_limit / d);
	centre *= pull;
	size *= pull;
	VERTEX = centre + vec3(VERTEX.xy * size, 0.0);
	NORMAL = vec3(0.0, 0.0, 1.0);
	// Head-on a lamp dazzles; well off its axis it is a dim dot; from behind
	// (the driver's own lamp seen from the cab) nothing.
	float aim = smoothstep(0.0, .35, facing) * (.2 + .8 * pow(max(facing, 0.0), 12.0));
	// A point source's flux falls off with distance, but it never goes out: a
	// headlight on straight track is seen from kilometres.
	float far = clamp(pow(500.0 / d, .5), .28, 1.0);
	// By day the lamps are swamped by daylight (as the drawn lens always was).
	strength = aim * far * night;
	tint = COLOR.rgb * lamp_tint.rgb;
	flash = (flashing || COLOR.a < .5) ? 1.0 : 0.0;
}
void fragment() {
	float r = length(UV - vec2(.5)) * 2.0;
	float core = exp(-r * r * 55.0) * 7.0;
	float halo = exp(-r * r * 6.0) * .3;
	// IR tail lamps are red LED flashers, about once a second.
	float on = mix(1.0, step(.5, fract(TIME * .85)), flash);
	ALBEDO = tint * (core + halo) * strength * on;
}
