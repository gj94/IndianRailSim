// The vertex and the outline of window_bar_drops.gdshaderinc's drops: a quad turned to the eye, drawn out along the way it falls.
varying vec2 at;            // -1 .. 1 across the quad
varying flat float bursts;
varying flat float number;

void vertex() {
	vec3 going;
	float burst;
	vec4 drop = bar_drop(UV.x, INSTANCE_CUSTOM, COLOR, going, burst);
	at = VERTEX.xy;
	bursts = burst;
	number = UV.x + INSTANCE_CUSTOM.z * 13.0;
	vec3 middle = (MODELVIEW_MATRIX * vec4(drop.xyz, 1.0)).xyz;
	vec3 way = mat3(MODELVIEW_MATRIX) * going;
	vec2 down = length(way.xy) > 0.05 ? normalize(way.xy) : normalize((mat3(MODELVIEW_MATRIX) * vec3(0.0, -1.0, 0.0)).xy + vec2(0.0, -1e-5));
	// (Half of what it falls in a sixtieth of a second: an eye sees it drawn out.)
	float along = drop.w * (burst > 0.0 ? 1.0 : 1.28) + length(way.xy) * 0.006;
	float across = drop.w * mix(1.0, 0.55, min(length(way.xy) * 1.5, 1.0));
	middle.xy += vec2(-down.y, down.x) * at.x * across - down * at.y * along;
	middle.z += drop.w;
	VERTEX = middle;
	POSITION = drop.w > 0.0 ? PROJECTION_MATRIX * vec4(middle, 1.0) : vec4(2.0, 2.0, 2.0, 1.0);
}

// How far out of the drop's middle, 0 .. 1 at the rim; above it nothing is there. A splash: small drops thrown up and out.
float drop_rim(out vec2 lens) {
	lens = at;
	if (bursts <= 0.0) return length(at);
	float best = 2.0;
	for (int i = 0; i < 6; i++) {
		float a = bar_hash(vec2(number, float(i) + 3.0));
		vec2 to = vec2((a - 0.5) * 1.9 * bursts, -0.75 + bursts * (2.6 + a) * (1.0 - bursts * 0.9) * 0.62);
		vec2 rel = (at - to) / (0.15 * (1.1 - bursts * 0.7));
		if (length(rel) < best) { best = length(rel); lens = rel; }
	}
	return best;
}
