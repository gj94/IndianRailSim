shader_type canvas_item;
// One step of the windscreen's water film (game/windshield_view.gd): two float viewports take
// turns, each reading the other's last state. The texture covers the glass frame (x across,
// y up; texture y runs down). Channels as windshield_film.gdshader reads them:
//   R mist (micro-droplets building up between wipes), G smear (the film a blade leaves),
//   B sheet (running water in a downpour, carried by gravity or the air), A wipe seed.
// The wipers clear what they sweep this frame (the swept sector, exact whatever the frame
// rate) and leave a streaky smear. The water they gather rides ahead of each blade as a ridge
// along its whole length (wiper_load: the bank of beads game/glass_drops.gd has on that blade,
// drawn with it as drops); where the stroke turns, the ridge is left behind on the
// glass and runs down with the sheet (or up and off with the air at speed), and water pushed off
// the tip piles up along the outer edge of the sweep.
render_mode blend_disabled, unshaded;

uniform sampler2D prev : filter_linear, repeat_disable;
uniform vec2 glass_size = vec2(2.4, 0.9);
uniform float dt = 0.016;
uniform float time = 0.0;
uniform float mist_rate = 0.0;
uniform float sheet_rate = 0.0;
uniform float dry_rate = 0.0;
uniform float smear_decay = 0.05;
uniform vec2 sheet_flow = vec2(0.0, -0.1);
uniform int wiper_count = 0;
uniform vec2 wiper_pivot[2];
uniform vec2 wiper_reach[2];
// A blade set at an angle to its arm: its near end trails the tip by this (radians).
uniform float wiper_phi[2];
uniform float wiper_from[2];
uniform float wiper_to[2];
// Water riding on each blade, 0..1 (it builds over the first part of a stroke).
uniform float wiper_load[2];
// > 0: start from this steady state (mist, smear, sheet) instead of the last frame.
uniform vec4 reset = vec4(-1.0);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	vec2 g = vec2(uv.x, 1.0 - uv.y) * glass_size;
	vec4 s = texture(prev, uv);
	// The sheet moves with the flow (semi-Lagrangian: fetch from upstream).
	vec2 back = sheet_flow * dt / glass_size;
	float sheet = texture(prev, uv + vec2(-back.x, back.y)).b;
	float mist = s.r;
	float smear = s.g;
	float seed = s.a;
	if (reset.x >= 0.0) {
		mist = reset.x; smear = reset.y; sheet = reset.z * (0.6 + 0.8 * vnoise(g * vec2(30.0, 6.0)));
		seed = hash12(g * 0.0 + vec2(time));
	}
	mist = clamp(mist + mist_rate * dt * (1.0 - mist) - dry_rate * dt, 0.0, 1.0);
	// Rain feeds the sheet in streaks; it thins as it runs off.
	float feed = 0.55 + 0.9 * vnoise(g * vec2(26.0, 5.0) + vec2(0.0, time * 0.7));
	sheet = clamp(sheet * (1.0 - 0.35 * dt) + sheet_rate * dt * feed - dry_rate * dt * 0.5, 0.0, 1.0);
	smear = max(0.0, smear - smear_decay * dt);
	for (int w = 0; w < wiper_count; w++) {
		vec2 d = g - wiper_pivot[w];
		float dist = length(d);
		float lo = min(wiper_from[w], wiper_to[w]);
		float span = abs(wiper_to[w] - wiper_from[w]);
		if (span < 0.00001) continue;
		float bend = wiper_phi[w] * clamp((wiper_reach[w].y - dist) / max(wiper_reach[w].y - wiper_reach[w].x, 0.01), 0.0, 1.0);
		float rel = mod(atan(d.y, d.x) - bend - lo + PI, TAU) - PI;
		bool in_arc = rel >= -0.002 && rel <= span + 0.002;
		// Just ahead of the blade, the way it is going: the ridge it pushes (1.2-2 cm wide).
		float ahead = wiper_to[w] > wiper_from[w] ? rel - span : -rel;
		// (Wider the more water the blade has gathered: 1.2 cm of a light bank to 4 cm of a full one.)
		float band = (0.012 + 0.022 * wiper_load[w] + 0.008 * vnoise(vec2(dist * 40.0, float(w) * 5.0))) / max(dist, 0.05);
		if (ahead > 0.0 && ahead < band && dist > wiper_reach[w].x && dist < wiper_reach[w].y + 0.01 && wiper_load[w] > 0.0) {
			// Beaded, not a ruled line: the ridge is lumpy along the rubber. A smooth rope of
			// water (the sheet), not micro-droplets: those would show as specks along it.
			float lump = 0.55 + 0.9 * vnoise(vec2(dist * 70.0, time * 3.0 + float(w) * 9.0));
			sheet = max(sheet, clamp((0.35 + 0.9 * wiper_load[w]) * lump * (1.0 - ahead / band * 0.5), 0.0, 1.0));
		} else if (in_arc && dist > wiper_reach[w].x && dist < wiper_reach[w].y) {
			float wet = clamp(mist + sheet * 1.5, 0.0, 1.0);
			// Concentric streaks: the rubber's wear leaves lines along its arc.
			float lines = vnoise(vec2(dist * 60.0, float(w) * 17.0)) * 0.6 + vnoise(vec2(dist * 24.0, 3.0)) * 0.4;
			smear = clamp(0.10 + 0.45 * wet + 0.35 * lines * wet, 0.0, 1.0);
			mist *= 0.03;
			sheet = 0.0;
			seed = fract(seed + 0.618034 + hash12(vec2(time, float(w))) * 0.1);
		} else if (in_arc && dist >= wiper_reach[w].y && dist < wiper_reach[w].y + 0.014) {
			// Water pushed off the blade's tip piles up along the edge of the sweep.
			sheet = clamp(sheet + 0.06 + 0.5 * mist, 0.0, 1.0);
			smear = max(smear, 0.45);
			mist = clamp(mist + 0.2, 0.0, 1.0);
		}
	}
	COLOR = vec4(mist, smear, sheet, seed);
}
