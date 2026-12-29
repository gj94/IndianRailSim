// Bigger towns on the night sky (game/town_glow.gd): a low warm dome in the air over each, and a patch of light
// on the underside of a closed low cloud. Kept faint: a glow, never a fire.
uniform sampler2D town_sky : filter_nearest, repeat_disable, hint_default_transparent;
const vec3 TOWN_WARM = vec3(1.0, .70, .42);
const float TOWN_RADIUS = 2.4;  // km
const float TOWN_BASE = .7;     // km: the cloud's underside
const float TOWN_AIR = .15;    // set by eye
const float TOWN_CLOUD = .085;

vec3 town_glow(vec3 dir) {
	float up = max(dir.y, 0.0) / max(length(dir.xz), .05);
	vec2 flat_way = normalize(dir.xz + vec2(1e-5));
	float air = 0.0, cloud = 0.0;
	for (int i = 0; i < 8; i++) {
		vec4 t = texelFetch(town_sky, ivec2(i, 0), 0);
		if (t.z <= 0.0) break;
		float d = length(t.xy);
		// In the air: as wide as the town and a little more with distance, thinning with height.
		float ahead = dot(flat_way, t.xy / max(d, .01));
		float aside = d * sqrt(max(1.0 - ahead * ahead, 0.0)) / (TOWN_RADIUS + .22 * d);
		float wide = mix(.45, exp(-aside * aside) * smoothstep(-.1, .4, ahead), smoothstep(1.0, 4.5, d));
		air += t.z * wide * exp(-up * max(d, 2.5) / .85) * 6.0 / (6.0 + d);
		// On the cloud: where this ray meets its underside, how far that is from the town.
		if (t.w > 0.0) {
			float s = TOWN_BASE / max(up, .012);
			vec2 off = (flat_way * s - t.xy) / (TOWN_RADIUS * 1.3);
			cloud += t.w * exp(-dot(off, off)) * exp(-s / 13.0);
		}
	}
	return TOWN_WARM * (TOWN_AIR * (1.0 - exp(-air)) + TOWN_CLOUD * (1.0 - exp(-cloud))) * smoothstep(-.06, .01, dir.y);
}
