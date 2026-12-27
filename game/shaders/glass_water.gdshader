shader_type spatial;
// Draws the water on a windscreen from its height map alone (game/shaders/glass_water.glsl): r the height of
// the water in millimetres, below nought outside its edge; g the film's own depth. Light bends at the
// slope of the surface as it does in water (n - 1 = 0.33), so a bead shows the scene upside down, with
// the sky at its foot and a dark edge where it is steepest, without being told to.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://game/shaders/glass_holes.gdshaderinc"
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D water : filter_linear, repeat_disable;
uniform vec2 glass_mm = vec2(2000.0, 1000.0);
uniform float cell = 1.5;
uniform float night = 0.0;
// The train's own headlight caught in the water.
uniform float spill = 0.0;
uniform vec3 spill_color : source_color = vec3(1.0, 0.93, 0.8);
uniform int wiper_count = 0;
uniform vec2 wiper_pivot[2];
uniform vec2 wiper_reach[2];
// Lamps and signals: place in the world, w how strong they are here.
uniform int light_count = 0;
uniform vec4 light_at[12];
uniform vec3 light_colour[12];
uniform int show = 0;

vec4 at(vec2 q) { return textureLod(water, vec2(q.x / glass_mm.x, 1.0 - q.y / glass_mm.y), 0.0); }

vec2 to_screen(vec3 dir, mat4 projection) {
	vec4 c = projection * vec4(dir * 100.0, 1.0);
	return c.xy / max(c.w, 0.01) * 0.5 + 0.5;
}

void fragment() {
	vec2 q = UV * glass_mm;
	float px = max(length(dFdx(q)), length(dFdy(q)));   // glass mm in a screen pixel
	vec4 w = at(q);
	float e = max(cell, px * 0.75);
	vec4 l = at(q - vec2(e, 0)), r = at(q + vec2(e, 0)), d = at(q - vec2(0, e)), u = at(q + vec2(0, e));
	vec2 grad = vec2(r.r - l.r, u.r - d.r) / (2.0 * e);
	float steep = length(grad);
	grad *= min(1.0, 1.25 / max(steep, 1e-4));
	// The edge, in pixels: found where the height passes nought.
	float inside = clamp(w.r / max(steep, 0.12) / (px * mix(1.0, 1.8, smoothstep(0.35, 1.3, px))) + 0.5, 0.0, 1.0);
	// (Glass with no more than a thin film on it lies just under nought: it is not half in a drop.)
	inside *= smoothstep(-0.036, -0.012, w.r);
	vec2 thin = vec2(r.g - l.g, u.g - d.g) / (2.0 * e);
	vec2 slope = mix(thin, grad, inside);
	vec3 gx = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(1, 0, 0, 0)).xyz);
	vec3 gy = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(0, 1, 0, 0)).xyz);
	vec3 ray = normalize(VERTEX);
	float bend = 0.33 * (1.0 + 0.35 * dot(slope, slope));
	vec3 bent = normalize(ray + (gx * slope.x + gy * slope.y) * bend);
	bent.z = min(bent.z, -0.05);
	vec2 uv = to_screen(bent, PROJECTION_MATRIX);
	// What one pixel of the drop takes in of the scene: a small drop squeezes much of it into few pixels.
	float spread = max(length(dFdx(uv) * VIEWPORT_SIZE), length(dFdy(uv) * VIEWPORT_SIZE));
	float lod = clamp(log2(max(spread, 1.0)) - 0.3, 0.0, 6.0) * inside;
	lod += clamp(w.g * 14.0, 0.0, 1.0) * (1.0 - inside);
	vec2 off = max(max(-uv, uv - 1.0), vec2(0.0));
	vec2 safe = clamp(uv, vec2(0.004), vec2(0.996));
	lod = max(lod, min(length(off) * 12.0, 5.0));
	vec3 col = textureLod(screen_tex, safe, lod).rgb;
	// Water too thin to run does not lie flat: it is a mist of beads finer than the map or a pixel, and
	// each throws light from all over the scene (mostly the sky) into the eye.
	vec4 around = 0.25 * (at(q + vec2(2.0 * e, e)) + at(q + vec2(-e, 2.0 * e)) + at(q - vec2(2.0 * e, e)) + at(q + vec2(e, -2.0 * e)));
	float mist = 1.0 - exp(-max(mix(w.g, around.g, 0.6) - 0.002, 0.0) * 85.0);
	vec3 veil = mix(textureLod(screen_tex, safe, 5.0).rgb, textureLod(screen_tex, vec2(safe.x, safe.y * 0.6 + 0.3), 6.5).rgb, 0.45);
	col = mix(col, textureLod(screen_tex, safe, lod + 2.5 * mist).rgb, 1.0 - inside);
	col = mix(col, veil, 0.7 * mist * (1.0 - 0.6 * inside));
	// A burst: churned water, too steep and too quick to look through. It takes its light from far off
	// the screen: from the ground where it leans up, from the sky where it leans down.
	float tone = clamp(slope.y * 1.6, -0.62, 0.45) - 0.16 * smoothstep(0.3, 1.0, steep);
	col *= 1.0 + tone * smoothstep(0.03, 0.35, w.a) * min(inside * 1.6, 1.0);
	// Lamps seen in a bead are far smaller than a pixel: their light, not lost between samples.
	vec3 lamp = max(textureLod(screen_tex, safe, max(lod, 3.0)).rgb - textureLod(screen_tex, safe, 6.5).rgb * 2.0 - vec3(mix(0.5, 0.01, night)), vec3(0.0));
	col += lamp * 1.6 * (1.0 - night) * inside * smoothstep(0.1, 0.5, steep);
	// At its steep edge light is turned back inside the water.
	float s = min(steep, 1.25);
	float rim = smoothstep(0.62, 1.02, s) * inside;
	// (Too small on screen to show its edge, a bead is a soft grey dot, not a black one.)
	col *= mix(1.0, mix(0.22, 0.72, smoothstep(0.35, 1.3, px)), rim);
	col += spill_color * spill * 0.03 * rim;
	// A film with little mist in it hides little: what is not in the copy (falling rain, leaves) is seen
	// through it as well.
	float alpha = max(inside, smoothstep(0.0, 0.6, mist));
	// Leaves are not in the copy at all (glass_holes.gdshaderinc): there the picture itself shows, behind
	// the same haze as beside them and the dark edges of the water.
	float hole = GLASS_HOLE(screen_tex, safe, exp2(lod) / VIEWPORT_SIZE);
	float haze = 0.7 * mist * (1.0 - 0.6 * inside);
	float edge = 0.6 * rim;
	float through = clamp(haze + edge, 0.0, 1.0);
	col = mix(col / max(1.0 - hole, 0.4), veil * haze / max(haze + edge, 1e-3), hole);
	alpha = mix(alpha, through, hole);
	// At night the train's own headlight lights the water from outside: a faint milky veil, strongest
	// low on the glass, less where a blade has just been.
	float milk = spill * mist * (0.35 + 0.65 * (1.0 - smoothstep(0.0, 0.8, UV.y))) * 0.035;
	// The lamps themselves. A piece of water sends a lamp to the eye where it leans just enough to turn
	// the one line of sight into the other (need): in a bead that is one bright spot, or the whole bead
	// when it is too small to show where; in mist, which leans every way a little, a halo; in what a blade
	// leaves, ridged along its arc, a streak across the arc, towards and away from the pivot.
	vec3 glow = vec3(0.0);
	// (Not the flat film, which would show every lamp a second time as a disc.)
	float body = inside * smoothstep(0.0, 0.05, w.r) * smoothstep(0.04, 0.16, steep);
	vec3 gn = normalize(cross(gx, gy));
	vec2 change = 0.5 * (abs(dFdx(slope)) + abs(dFdy(slope)));
	float loose = 0.014 + dot(change, change);
	float smear = smoothstep(0.0006, 0.004, around.g) * exp(-around.g * 30.0) * (1.0 - inside);
	for (int i = 0; i < light_count; i++) {
		vec3 to = (VIEW_MATRIX * vec4(light_at[i].xyz, 1.0)).xyz;
		if (to.z > -1.0) continue;
		vec3 L = normalize(to);
		float k = dot(ray, gn) / dot(L, gn);
		if (k <= 0.0) continue;
		vec2 need = vec2(k * dot(L, gx) - dot(ray, gx), k * dot(L, gy) - dot(ray, gy)) / 0.36;
		float n2 = dot(need, need);
		if (n2 > 9.0) continue;
		// Is it hidden (a tree, a mast)? Looked up where it stands on the screen.
		vec2 on = to_screen(L, PROJECTION_MATRIX);
		float seen = 1.0;
		if (all(greaterThan(on, vec2(0.0))) && all(lessThan(on, vec2(1.0)))) {
			// (And a little to each side: a guard bar before the eye hides it from the eye, not from the glass.)
			float most = 0.0;
			for (int j = -2; j <= 2; j++) most = max(most, dot(textureLod(screen_tex, on + vec2(float(j) * 0.011, 0.0), 2.0).rgb, light_colour[i]));
			seen = smoothstep(0.03, 0.25, most);
		}
		if (seen <= 0.0) continue;
		vec2 miss = slope - need;
		float bead = exp(-dot(miss, miss) / (2.0 * loose)) * pow(0.014 / loose, 0.7);
		// Past what a bead can lean, only its edge towards the lamp catches a little.
		float lean_ = max(dot(slope, need) / max(sqrt(n2) * max(steep, 0.2), 1e-3), 0.0);
		bead += 0.05 * pow(lean_, 4.0) * smoothstep(0.35, 0.9, steep) / (1.0 + n2);
		float halo = mist * (1.0 - inside) * (0.30 / pow(1.0 + n2 * 500.0, 1.2) + 0.020 / (1.0 + n2 * 14.0));
		float streak = 0.0;
		for (int b = 0; b < wiper_count; b++) {
			vec2 arm = q - wiper_pivot[b];
			float reach = length(arm);
			if (reach < wiper_reach[b].x || reach > wiper_reach[b].y) continue;
			arm /= reach;
			float along = dot(need, arm), aside = dot(need, vec2(-arm.y, arm.x));
			streak += exp(-aside * aside / 0.0006) / (1.0 + along * along * 30.0);
		}
		glow += light_colour[i] * light_at[i].w * seen * (bead * body * 1.8 + halo + 0.22 * smear * streak);
	}
	glow *= mix(0.12, 1.0, night);
	glow += spill_color * milk;
	float share = max(alpha, clamp(max(glow.r, max(glow.g, glow.b)) * 20.0, 0.0, 0.25));
	ALBEDO = col + glow / max(share, 0.02);
	ALPHA = share;
	if (show == 1) { ALBEDO = vec3(max(w.r, 0.0) * 0.5, w.g * 10.0, inside * 0.3); ALPHA = 1.0; }
}
