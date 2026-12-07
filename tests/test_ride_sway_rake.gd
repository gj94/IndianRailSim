extends RefCounted
## game/vehicle_ride.gd moves a rake's sprung bodies with sim/ride_dynamics.gd step(),
## the spring terms worked out once per profile and update (Body.terms), not per body.
## That must give exactly the numbers each body's own advance() gives.
const Ride := preload("res://game/vehicle_ride.gd")
const Body := preload("res://sim/ride_dynamics.gd")
const Profiles := preload("res://game/ride_profiles.gd")

func test_rake_sway_matches_ride_dynamics_exactly():
	var rng := RandomNumberGenerator.new()
	rng.seed = 94
	for family in ["icf", "vb", "loco"]:
		var reference := Body.new()
		var copy := Body.new()
		reference.profile = Profiles.FAMILIES[family]; copy.profile = reference.profile
		reference.half = 7.39; copy.half = 7.39
		reference.reset(12.5); copy.reset(12.5)
		var at := 12.5
		for step in 2000:
			var delta: float = [1.0 / 60.0, 1.0 / 144.0, 1.0 / 30.0, .004, .2, 0.0][step % 6] * rng.randf_range(.3, 1.0)
			var speed := rng.randf_range(0.0, 40.0)
			var acceleration := rng.randf_range(-2.0, 2.0)
			var lateral := rng.randf_range(-3.0, 3.0)
			var quality := rng.randf_range(1.0, 2.2)
			at += speed * delta
			if step % 7 == 0:
				var strength := rng.randf_range(0.0, 1.5)
				var kick := rng.randf_range(-.01, .01)
				reference.contact(speed, strength, .6, -1.0, kick, .004); copy.contact(speed, strength, .6, -1.0, kick, .004)
			reference.advance(delta, at, speed, acceleration, lateral, quality)
			if delta > 0:
				var count := Body.steps(delta)
				copy.step(Body.terms(copy.profile, delta / count), count, at, speed, acceleration, lateral, quality)
			if reference.displacement != copy.displacement or reference.velocity != copy.velocity or reference.angles != copy.angles \
					or reference.angular_velocity != copy.angular_velocity or reference.distance != copy.distance or reference.hunt != copy.hunt:
				return "%s differs at step %d: %s / %s" % [family, step, reference.angles, copy.angles]
	return true
