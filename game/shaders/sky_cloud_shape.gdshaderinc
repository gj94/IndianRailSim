// Fair-weather cloud, shared by what draws it (sky_cloud_bake.gdshader) and by what shades the land under
// it (sky_cloud_shade.gdshader). game/sky_clouds.gd works out the same arithmetic for the sun at the
// camera (`body_of`, `sun_through`): change both. docs/day-night.md "Clouds with bodies".
const float CLOUD_TILE = 20000.0;     // the map of clouds repeats after this many metres
const float CLOUD_FLOOR = 900.0;      // cumulus base over the land, m

// The four numbers of the map at a place (assets/sky/cloud_map.res): R shape, G phase, B rank, A tallness.
// `life` the clouds' clock in lives, `cover` how many of them there are. Returns the body 0..1.
float cloud_body(vec4 m, float life, float cover) {
	float age = fract(life + m.g);
	float grown = smoothstep(0.0, .30, age) * (1.0 - smoothstep(.55, 1.0, age));
	grown *= smoothstep(0.0, .15, cover * 1.15 - m.b);
	return max(m.r - 1.0 + grown, 0.0);
}
// How high the cloud stands over its base there, m.
float cloud_height(vec4 m, float body, float grow, float tower) {
	return body * grow * mix(190.0, 1050.0, m.a) * (1.0 + tower * 1.3 * smoothstep(.45, .85, m.a) * smoothstep(.35, .95, body));
}
// The share of the sun's light that comes through that much cloud.
float cloud_light(float body) {
	// (A thin body is all shreds, with next to no shade; and a shadow's edge is some tens of metres wide.)
	float b = max(body - .2, 0.0);
	return mix(.14, 1.0, exp(-9.0 * b * b / (b + .12)));
}
// The sun's light on the land at a place of the map (metres): four readings, for a shadow's soft edge.
const float CLOUD_SOFT = 65.0;
float cloud_shadow(sampler2D map, vec2 at, float life, float cover) {
	float sum = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 off = vec2(float(i & 1) * 2.0 - 1.0, float(i >> 1) * 2.0 - 1.0) * CLOUD_SOFT;
		sum += cloud_light(cloud_body(textureLod(map, (at + off) / CLOUD_TILE, 0.0), life, cover));
	}
	return sum * .25;
}
