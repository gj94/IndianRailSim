// Daylight that comes in under a station roof from the sunlit platform edge, track and wall opposite. The engine's bounced
// light leaves the raised floors out (gi_participation.gd), so what stands under a roof saw only a slice of sky and was
// near black at noon. No lamp and no pass: a share of the sun's own light on the ground (game/day_night.gd: by its
// height and the cloud before it; none in rain, at dusk or at night), most from below, least from above.
global uniform vec3 train_roof_bounce;
vec3 roof_bounce(vec3 albedo, float up) { return albedo * train_roof_bounce * (1.0 - .42 * up); }
