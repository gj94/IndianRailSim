// Track wear (docs/track-wear.md, game/track_wear.gd): arithmetic only, no texture.
// `track_wear` is 1 unless TRAIN_GAME_NO_TRACK_WEAR=1 set it to 0 on the material.
uniform float track_wear = 1.0;

float wear_hash(float p) {
	p = fract(p*.1031);
	p *= p+33.33;
	p *= p+p;
	return fract(p);
}

// Smooth 1D value noise in 0..1, one cell per unit. Wraps every 4096 cells, so
// chainage in metres keeps full float precision across the whole map.
float wear_noise(float x) {
	float i = floor(x);
	float f = x-i;
	i = mod(i, 4096.0);
	return mix(wear_hash(i), wear_hash(mod(i+1.0, 4096.0)), f*f*(3.0-2.0*f));
}
