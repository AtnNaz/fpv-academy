extends TestSuite


func run() -> void:
	var config := DroneLibrary.build("freestyle")
	var motor := MotorModel.new()
	motor.setup(config, Vector3.ZERO, 1.0)
	var steps := roundi(config.motor_spin_up / 0.0005)
	for i in steps:
		motor.step(0.0005, 1.0, 1.0, 0.0)
	_near("motor reaches 63.2% after one time constant", motor.speed, 0.632, 0.005)
	for i in 2000:
		motor.step(0.0005, 1.0, 1.0, 0.0)
	_near("motor reaches configured maximum thrust", motor.thrust, config.motor_max_thrust, 0.01)
	motor.step(TICK, 1.0, 1.0, 30.0)
	_check("thrust drops when climbing fast", motor.thrust < config.motor_max_thrust * 0.7,
		"%.2f N at 30 m/s" % motor.thrust)

	# A coarse and a fine timestep must give the same motor curve.
	var coarse := MotorModel.new()
	var fine := MotorModel.new()
	coarse.setup(config, Vector3.ZERO, 1.0)
	fine.setup(config, Vector3.ZERO, 1.0)
	for i in 5:
		coarse.step(0.01, 0.8, 1.0, 0.0)
	for i in 50:
		fine.step(0.001, 0.8, 1.0, 0.0)
	_near("motor lag is independent of timestep", coarse.speed, fine.speed, 1e-6)

	var physics := QuadcopterPhysics.new()
	physics.setup(config)
	for i in 240:
		physics.step(TICK, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO, 0, 0, 0, 1.0, true, false)
	var fresh := physics.force.y
	_check("voltage sags under load", physics.battery.get_cell_voltage() < 4.1,
		"%.2f V/cell at %.0f A" % [physics.battery.get_cell_voltage(), physics.battery.current])
	for i in 240 * 25:
		physics.step(TICK, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO, 0, 0, 0, 1.0, true, false)
	_check("a used battery gives less thrust", physics.force.y < fresh * 0.95,
		"%.1f N -> %.1f N at %.0f%%" % [fresh, physics.force.y, physics.battery.charge * 100])
	physics.battery.reset()
	var hover := config.hover_throttle()
	for i in 240 * 60:
		physics.step(TICK, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO, 0, 0, 0, hover, true, false)
	print("  info: hover endurance about %.1f min" % (1.0 / (1.0 - physics.battery.charge)))

	var clock := Time.get_ticks_usec()
	for i in 20000:
		physics.step(TICK, Basis.IDENTITY, Vector3.ZERO, Vector3.ZERO, 0.1, 0.1, 0, hover, true, false)
	var cost := (Time.get_ticks_usec() - clock) / 20000.0
	_check("model step is cheap", cost < 400.0, "%.1f us, budget per tick is 4167 us" % cost)

	# Mixer limits must hold for any request.
	var worst_low := 1.0
	var worst_high := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 3000:
		physics.flight._mix_motors(rng.randf(), Vector3(rng.randf_range(-2, 2),
			rng.randf_range(-2, 2), rng.randf_range(-2, 2)))
		for c in physics.flight.motor_commands:
			worst_low = minf(worst_low, c)
			worst_high = maxf(worst_high, c)
	_check("mixer output stays between idle and full",
		worst_low >= config.motor_idle - 1e-9 and worst_high <= 1.0 + 1e-9,
		"%.3f .. %.3f" % [worst_low, worst_high])
