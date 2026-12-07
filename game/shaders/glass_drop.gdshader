shader_type spatial;
// One raindrop on a windscreen (game/glass_drops.gd, game/windshield_view.gd): a quad on the
// glass drawn as a small water lens. A drop on glass is a spherical cap: what is behind it shows
// inverted and squeezed into it (a wide, upside-down view of the scene ahead), out of focus for
// a driver looking down the line, with a dark rim where the light bends away and a glint of the
// cab lamp or the sky on its crown. At night every drop carries its own tiny images of the
// signals and lamps ahead: the field of sparks of a wet windscreen. Running drops are drawn as
// tears, round head first. Presentation only.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, world_vertex_coords;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
// Glass axes in world space (metres), for moving drops on between simulation steps.
uniform vec3 glass_right_w = vec3(1.0, 0.0, 0.0);
uniform vec3 glass_up_w = vec3(0.0, 1.0, 0.0);
uniform float since_step = 0.0;
// Wipers: what the blades swept since the last simulation step goes at once.
uniform int wiper_count = 0;
uniform vec2 wiper_pivot[2];
uniform vec2 wiper_reach[2];
// A blade set at an angle to its arm: its near end trails the tip by this (radians).
uniform float wiper_phi[2];
uniform float wiper_from[2];
uniform float wiper_now[2];
// A drop is a strong lens: whatever its size it shows most of the scene ahead, upside down
// (the sky at its bottom, the ground at its top). `reach` is the half-height of what it shows,
// as a fraction of the screen height.
uniform float reach = 0.42;
uniform float blur = 1.8;
uniform float night = 0.0;
// Light scattered in the water from outside (the train's own headlight at night) and from the cab.
uniform float spill = 0.0;
uniform vec3 spill_color : source_color = vec3(1.0, 0.93, 0.8);
uniform vec3 glint_color : source_color = vec3(1.0, 0.95, 0.85);
uniform float glint = 0.35;
uniform int debug_solid = 0;
// Lamps in a drop's field show in it as small inverted points of light. A point lamp is a few
// pixels on screen and the drop squeezes a large field into a few pixels, so the lamp would fall
// between samples; a coarse mip spreads its light so every drop that sees it catches it.
uniform float catch_gain = 10.0;
uniform float catch_threshold = 0.12;

varying vec2 local;
varying float alive;
varying float stretch;
varying float seed;
varying float alpha_in;

void vertex() {
	local = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	stretch = max(INSTANCE_CUSTOM.y, 1.0);
	seed = INSTANCE_CUSTOM.z;
	alpha_in = INSTANCE_CUSTOM.w;
	vec2 g = COLOR.xy + COLOR.zw * since_step;
	alive = 1.0;
	for (int w = 0; w < wiper_count; w++) {
		vec2 d = g - wiper_pivot[w];
		float dist = length(d);
		float lo = min(wiper_from[w], wiper_now[w]);
		float span = abs(wiper_now[w] - wiper_from[w]);
		float bend = wiper_phi[w] * clamp((wiper_reach[w].y - dist) / max(wiper_reach[w].y - wiper_reach[w].x, 0.01), 0.0, 1.0);
		float rel = mod(atan(d.y, d.x) - bend - lo + PI, TAU) - PI;
		if (span > 0.0005 && dist > wiper_reach[w].x && dist < wiper_reach[w].y && rel > -0.006 && rel < span + 0.006) {
			alive = 0.0;
		}
	}
	VERTEX += (glass_right_w * COLOR.z + glass_up_w * COLOR.w) * since_step;
}

void fragment() {
	if (alive < 0.5) discard;
	// q in drop radii: x along the motion (head at +x), y across.
	vec2 q = vec2(local.x * stretch, local.y);
	vec2 head = vec2(stretch - 1.0, 0.0);
	float d = length(q - head);
	vec2 lens = q - head;
	if (stretch > 1.01 && q.x < head.x) {
		// The tail: a cone from the head back to a point.
		float half_width = clamp((q.x + stretch) / (2.0 * stretch - 1.0), 0.0, 1.0);
		float td = abs(q.y) / max(half_width, 0.001);
		if (td < d) { d = td; lens = vec2(0.0, q.y / max(half_width, 0.001)) * 0.8; }
	}
	// Slightly irregular outline: a drop on real glass is never a perfect circle.
	float wobble = 0.06 * sin(atan(lens.y, lens.x) * 3.0 + seed * 40.0);
	d *= 1.0 + wobble;
	if (d > 1.0) discard;
	float aa = max(fwidth(d), 0.02);
	float edge = 1.0 - smoothstep(1.0 - 1.5 * aa, 1.0, d);
	// Where the drop's centre is on screen, from the quad's own derivatives.
	vec2 dx = dFdx(local);
	vec2 dy = dFdy(local);
	float det = dx.x * dy.y - dx.y * dy.x;
	vec2 to_centre = vec2(0.0);
	if (abs(det) > 1e-9) {
		vec2 p = -local;
		to_centre = vec2(dy.y * p.x - dy.x * p.y, -dx.y * p.x + dx.x * p.y) / det;
	}
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 centre = SCREEN_UV + to_centre * px;
	// Inverted: the view through the cap's slope at this point, wider towards the rim. The
	// slope is in the quad's axes (x along the motion); the derivatives turn it into pixels.
	vec2 slope = lens * (1.0 + 0.8 * d * d);
	vec2 in_px = abs(det) > 1e-9 ? vec2(dy.y * slope.x - dy.x * slope.y, -dx.y * slope.x + dx.x * slope.y) / det : slope;
	vec2 screen_dir = normalize(in_px + vec2(1e-6)) * length(slope);
	screen_dir.x *= VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
	vec2 uv = clamp(centre - screen_dir * reach, vec2(0.002), vec2(0.998));
	vec3 col = textureLod(screen_tex, uv, blur).rgb;
	// (Band-pass: the coarse mip less a coarser one keeps lamps, not the bright sky by day.)
	vec3 lamp = max(textureLod(screen_tex, uv, 4.5).rgb - textureLod(screen_tex, uv, 7.0).rgb * 2.0 - vec3(catch_threshold * mix(4.0, 0.2, night)), vec3(0.0));
	col += lamp * catch_gain * (1.0 - 0.5 * d);
	// The rim bends light from inside the cab and darkens; a thin bright ring of reflection.
	float rim = smoothstep(0.55, 1.0, d);
	col *= mix(1.0, 0.18, rim);
	vec3 around = textureLod(screen_tex, centre, 4.0).rgb;
	col += around * 0.18 * smoothstep(0.85, 0.98, d) * (1.0 - smoothstep(0.98, 1.0, d));
	// A glint of the light above on the crown.
	float spot = 1.0 - smoothstep(0.0, 0.22, length(lens - vec2(-0.28, 0.42)));
	col += glint_color * glint * spot * mix(1.0, 0.35, night);
	// Headlight and cab light scattered in the water: a faint glow, brighter at the lower rim
	// (the headlight shines up from below the windscreen).
	col += spill_color * spill * (0.04 + 0.2 * smoothstep(0.4, 1.0, d) * (1.0 - smoothstep(-0.8, 0.3, lens.y)));
	ALBEDO = col;
	ALPHA = edge * alpha_in;
	if (debug_solid == 1) { ALBEDO = vec3(1.0, 0.0, 0.0); ALPHA = 1.0; }
}
