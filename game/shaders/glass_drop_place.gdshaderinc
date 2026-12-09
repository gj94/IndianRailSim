// Where a windscreen drop is drawn this frame (glass_drop.gdshader and its TAA mark,
// glass_drop_mark.gdshader). The simulation (game/glass_drops.gd) steps 30 times a second; a
// blade's tip moves several centimetres in a frame, so between steps:
//   a drop on the glass (COLOR = glass x, y and its velocity, m/s) moves on with its velocity,
//   and goes if a blade has swept it since (the next step picks it up into the blade's bank);
//   water riding ahead of a blade (COLOR.z >= 10: 10 + 2 x blade + 1 if the blade turns the +
//   way; COLOR.w its angle ahead of the rubber) follows the blade as drawn this frame, and stays
//   where it is once the blade turns back (the step will leave it there).
uniform vec3 glass_right_w = vec3(1.0, 0.0, 0.0);
uniform vec3 glass_up_w = vec3(0.0, 1.0, 0.0);
uniform float since_step = 0.0;
uniform int wiper_count = 0;
uniform vec2 wiper_pivot[2];
uniform vec2 wiper_reach[2];
// A blade set at an angle to its arm: its near end trails the tip by this (radians).
uniform float wiper_phi[2];
uniform float wiper_from[2];
uniform float wiper_now[2];

float drop_bend(int w, float dist) {
	return wiper_phi[w] * clamp((wiper_reach[w].y - dist) / max(wiper_reach[w].y - wiper_reach[w].x, 0.01), 0.0, 1.0);
}

// The drop's move since the last step, in glass metres; alive 0 when a blade has swept it.
vec2 drop_offset(vec4 c, out float alive) {
	alive = 1.0;
	if (c.z >= 9.5) {
		float code = c.z - 10.0;
		int w = int(floor(code * 0.5 + 0.01));
		if (w >= wiper_count) return vec2(0.0);
		float side = mod(code + 0.01, 2.0) > 0.5 ? 1.0 : -1.0;
		vec2 d = c.xy - wiper_pivot[w];
		float along = length(d);
		float now = wiper_now[w] + drop_bend(w, along) + side * c.w;
		float rel = mod(atan(d.y, d.x) - now + PI, TAU) - PI;
		float a = now + (side > 0.0 ? max(rel, 0.0) : min(rel, 0.0));
		return wiper_pivot[w] + along * vec2(cos(a), sin(a)) - c.xy;
	}
	vec2 g = c.xy + c.zw * since_step;
	for (int w = 0; w < wiper_count; w++) {
		vec2 d = g - wiper_pivot[w];
		float dist = length(d);
		float lo = min(wiper_from[w], wiper_now[w]);
		float span = abs(wiper_now[w] - wiper_from[w]);
		float rel = mod(atan(d.y, d.x) - drop_bend(w, dist) - lo + PI, TAU) - PI;
		// Only ahead of where the blade was at the step: a drop just beyond the start of the stroke
		// is one the blade is leaving (game/glass_drops.gd `_wipe`).
		bool rising = wiper_now[w] > wiper_from[w];
		float behind = rising ? 0.0 : 0.006;
		float ahead = rising ? 0.006 : 0.0;
		if (span > 0.0005 && dist > wiper_reach[w].x && dist < wiper_reach[w].y && rel > -behind && rel < span + ahead) {
			alive = 0.0;
		}
	}
	return c.zw * since_step;
}
