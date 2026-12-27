// Water standing on the track bed after long rain (track_ballast.gdshader): between two roads and in
// yards from about ten minutes of heavy rain, in lengths of the cribs after most of an hour. Clean
// and dark where it is deeper than a stone, stones' tops out of it along a ragged black shore, rings
// in the rain; never a splash. Include after land_wet.gdshaderinc.
// OFF: the user's rule is that ballast and sleepers look wet with no puddles or rings on them
// (tests/test_land_wet.gd). Made on the night of 23 Dec 2026 for the user to choose by the pictures
// (docs/wet-weather.md "Stages"); true turns it on. A constant: off, the compiler drops all of it.
#ifndef TRACK_WATER_INC
#define TRACK_WATER_INC
const bool TRACK_STANDING_WATER = false;
// x the water's cover 0..1, y its soaked shore. `across` metres from the track's centre line,
// `joined` 1 where the bed runs on into its neighbour's, `grey` the stone's own lightness.
vec2 track_water(vec2 xz, vec4 g, float across, float joined, float grey, float footprint) {
	float held = max(land_gather(xz), 0.0);
	float six = joined*smoothstep(1.55, 2.15, across);
	float crib_low = 1.0-smoothstep(.45, .70, across);
	float level = land_puddle_level(xz, -.62+six*(.95+held*.3)+crib_low*.30+held*.25);
	level += (wet_noise(wet_cells(xz, 6.0))-.5)*.10*(1.0-smoothstep(.05, .3, footprint));
	float line = puddle_line(g.z);
	float bed = 1.0-smoothstep(2.3, 2.7, across)*(1.0-joined);
	float depth = smoothstep(line+.03, line+.09, level);
	float cover = max(depth, smoothstep(line, line+.03, level)*(1.0-smoothstep(.08, .22, grey)));
	return vec2(cover, smoothstep(line-.10, line, level)*(1.0-depth))*bed;
}
vec2 track_water_rings(vec2 xz, float rain, float footprint) { return wet_ripples_at(xz, rain, TIME, footprint)*1.8; }
#endif
