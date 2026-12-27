extends SceneTree
## Makes assets/weather/spray_drops.res, the tileable picture of flying drops in the train spray
## (ours, computed here): short tapered streaks along x, the drops' own movement in one frame of a
## film, most of them small and faint. One tile is about 2.6 m. Headless:
##   <godot> --headless --path . --script res://tools/make_spray_drops.gd
const N := 512
func _initialize() -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = 20261223
	var a := PackedFloat32Array(); a.resize(N * N)
	for i in 620:
		var big := pow(rng.randf(), 3.0)                       # few large, many small
		var x := rng.randf() * N; var y := rng.randf() * N
		var half := lerpf(3.0, 24.0, rng.randf() * (.35 + .65 * big)) # px, 5 mm each
		var thick := lerpf(.65, 1.7, big)
		var light := lerpf(.30, 1.0, sqrt(rng.randf()) * (.5 + .5 * big))
		var slant := rng.randf_range(-.16, .16)
		for dx in range(-ceili(half), ceili(half) + 1):
			var u := dx / half
			if absf(u) > 1.0: continue
			var body := 1.0 - u * u                             # tapers to both ends
			var yy := y + dx * slant
			for dy in range(-3, 4):
				var d := absf(floorf(yy) + dy - yy) / (thick * (.45 + .55 * body))
				var v := light * body * exp(-d * d * 1.2)
				if v < .01: continue
				var p := posmod(int(floorf(yy)) + dy, N) * N + posmod(int(x) + dx, N)
				a[p] = 1.0 - (1.0 - a[p]) * (1.0 - v)
	var out := Image.create_empty(N, N, false, Image.FORMAT_R8)
	for y in N:
		for x in N: out.set_pixel(x, y, Color(a[y * N + x], 0, 0))
	out.generate_mipmaps()
	print("DROPS ", ResourceSaver.save(ImageTexture.create_from_image(out), "res://assets/weather/spray_drops.res", ResourceSaver.FLAG_COMPRESS))
	quit()
