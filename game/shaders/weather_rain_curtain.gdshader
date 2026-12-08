shader_type fog;
// The rain curtain (game/weather_rain.gd): in heavy rain the air itself is thick with water
// beyond the drops you can pick out, in sheets that sweep through on the wind. A world fog
// volume adds that to the volumetric haze (the near 160 m; the depth fog, which closes to the
// level's visibility, does the greying with distance),
// in tall soft sheets drifting with the wind and falling. Lit by the scene's own lights
// through the volumetric fog, so by night a lamp or a beam shows the rain round it, and the
// rest stays dark.
uniform float density = 0.0;            // extra extinction at the curtain's thickest, 1/m
uniform vec3 drift = vec3(0.0);         // world offset of the sheets (wind and fall, integrated)
uniform vec3 eye = vec3(0.0);
uniform vec3 albedo = vec3(.86, .89, .92);

float h3(vec3 p) {
	uvec3 q = uvec3(ivec3(floor(p)) + ivec3(1 << 20));
	uint h = (q.x * 1597334677u) ^ (q.y * 3812015801u) ^ (q.z * 2798796415u);
	h ^= h >> 16u; h *= 0x7feb352du; h ^= h >> 15u;
	return float(h) * (1.0 / 4294967295.0);
}
float vnoise(vec3 p) {
	vec3 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	float a = mix(mix(h3(i), h3(i + vec3(1, 0, 0)), f.x), mix(h3(i + vec3(0, 1, 0)), h3(i + vec3(1, 1, 0)), f.x), f.y);
	float b = mix(mix(h3(i + vec3(0, 0, 1)), h3(i + vec3(1, 0, 1)), f.x), mix(h3(i + vec3(0, 1, 1)), h3(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(a, b, f.z);
}

void fog() {
	vec3 p = WORLD_POSITION + drift;
	// Sheets: long in height, narrow across; a finer layer of streaks inside them.
	float sheets = vnoise(p * vec3(.028, .006, .028));
	float streaks = vnoise(p * vec3(.11, .02, .11) + vec3(31.0));
	float n = sheets * .7 + streaks * .3;
	// Clear close by: the sheets show from a dozen metres out and are whole beyond 45 m.
	float near = smoothstep(12.0, 45.0, distance(WORLD_POSITION, eye));
	DENSITY = density * near * mix(.25, 1.6, smoothstep(.25, .8, n));
	ALBEDO = albedo;
}
