extends TestSuite


func run() -> void:
	var d := await _spawn()
	var impacts := [0]
	d.impact.connect(func(_s: float) -> void: impacts[0] += 1)

	# Hover.
	d.set_mode(FlightController.Mode.ANGLE)
	d.set_armed(true)
	d.set_sticks(0, 0, 0, d.config.hover_throttle())
	await _ticks(120)
	var v0 := d.linear_velocity.y
	await _ticks(120)
	_near("hover throttle balances weight (m/s^2)", (d.linear_velocity.y - v0) / 0.5, 0.0, 0.4)
	_near("hover stays level (deg)", _tilt_deg(d), 0.0, 0.2)

	# Free fall.
	d = await _spawn(3000)
	var before := d.linear_velocity.y
	await _ticks(24)
	_near("free fall starts at 1 g (m/s gained in 0.1 s)", d.linear_velocity.y - before, -9.81 * 0.1, 0.01)
	await _ticks(240 * 9)
	var terminal := sqrt(2.0 * d.config.mass * 9.81
		/ (QuadcopterPhysics.AIR_DENSITY * d.config.drag_area.y))
	_near("free fall approaches terminal speed (m/s)", -d.linear_velocity.y, terminal, terminal * 0.03)

	# Direction and tracking of each axis in ACRO.
	var axes := [
		["roll right", Vector3(0.5, 0, 0), 2, "rate_roll"],
		["pitch forward", Vector3(0, 0.5, 0), 0, "rate_pitch"],
		["yaw right", Vector3(0, 0, 0.5), 1, "rate_yaw"]]
	for a: Array in axes:
		d = await _spawn()
		d.set_mode(FlightController.Mode.ACRO)
		d.set_armed(true)
		var hover := d.config.hover_throttle()
		d.set_sticks(0, 0, 0, hover)
		await _ticks(60)
		var s: Vector3 = a[1]
		d.set_sticks(s.x, s.y, s.z, hover)
		var target := FlightController.stick_to_rate(0.5, d.config.get(a[3]))
		var peak := 0.0
		var rise := -1
		var late_low := INF
		var late_high := -INF
		for i in 168:
			await _ticks(1)
			var rate: float = -_gyro(d)[a[2]]
			peak = maxf(peak, rate)
			if rise < 0 and rate > target * 0.9:
				rise = i
			if i >= 108:
				late_low = minf(late_low, rate)
				late_high = maxf(late_high, rate)
		_near("%s: correct direction and rate (deg/s)" % a[0],
			rad_to_deg((late_low + late_high) * 0.5), rad_to_deg(target), rad_to_deg(target) * 0.05)
		_check("%s: overshoot below 15%%" % a[0], peak < target * 1.15,
			"%.1f%%, 90%% rise in %.0f ms" % [(peak / target - 1.0) * 100, rise / 0.24])
		_check("%s: no sustained oscillation" % a[0], late_high - late_low < target * 0.06,
			"ripple %.1f deg/s" % rad_to_deg(late_high - late_low))
		d.set_sticks(0, 0, 0, hover)
		await _ticks(72)
		var held := d.global_basis
		await _ticks(120)
		_near("%s: ACRO holds attitude after release (deg)" % a[0],
			rad_to_deg(held.get_rotation_quaternion().angle_to(d.global_basis.get_rotation_quaternion())), 0.0, 1.5)

	# Full-stick flip at full throttle: motors are near saturation.
	d = await _spawn()
	d.set_mode(FlightController.Mode.ACRO)
	d.set_armed(true)
	d.set_sticks(1, 0, 0, 0.9)
	await _ticks(120)
	_near("full stick roll reaches the rate limit (deg/s)", rad_to_deg(-_gyro(d).z), 670, 40)

	# Self-levelling.
	for start: Array in [["40 deg roll", 40.0], ["inverted", 180.0]]:
		d = await _spawn(1000, Basis(Vector3.BACK, deg_to_rad(start[1])))
		d.set_mode(FlightController.Mode.ANGLE)
		d.set_armed(true)
		d.set_sticks(0, 0, 0, 0.35)
		await _ticks(360)
		_near("ANGLE levels from %s (deg)" % start[0], _tilt_deg(d), 0.0, 1.0)

	for s: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, -1)]:
		d = await _spawn()
		d.set_mode(FlightController.Mode.ANGLE)
		d.set_armed(true)
		d.set_sticks(s.x, s.y, 0, 0.4)
		var most := 0.0
		for i in 360:
			await _ticks(1)
			most = maxf(most, _tilt_deg(d))
		_near("ANGLE tilt with sticks %s (deg)" % s, _tilt_deg(d), 40.0, 1.5)
		_check("ANGLE never exceeds the limit by much", most < 44.0, "peak %.1f" % most)
		_check("stick moves the drone the right way",
			signf(d.linear_velocity.x) == signf(s.x) or s.x == 0.0, str(d.linear_velocity))
		if s.y != 0.0:
			_check("forward stick flies forward", signf(-d.linear_velocity.z) == signf(s.y))

	# Yaw while tilted keeps the tilt.
	d.set_sticks(0, 0.7, 1, 0.4)
	await _ticks(480)
	_near("ANGLE holds tilt while yawing (deg)", _tilt_deg(d), 28.0, 3.0)

	# Momentum: cut the sticks at speed and it must keep gliding.
	d = await _spawn(3000)
	d.set_mode(FlightController.Mode.ANGLE)
	d.model.flight.max_tilt = deg_to_rad(70)
	d.model.battery.infinite = true
	d.set_armed(true)
	d.set_sticks(0, 1, 0, 1.0)
	await _ticks(240 * 6)
	var top := Vector2(d.linear_velocity.x, d.linear_velocity.z).length()
	_check("top speed is plausible for a 5-inch quad", top > 28.0 and top < 55.0,
		"%.1f m/s = %.0f km/h" % [top, top * 3.6])
	d.set_sticks(0, 0, 0, d.config.hover_throttle())
	await _ticks(240)
	var glide := Vector2(d.linear_velocity.x, d.linear_velocity.z).length()
	_check("keeps momentum after levelling", glide > top * 0.3 and glide < top,
		"%.1f m/s one second later" % glide)
	_check("no false impacts in the air", impacts[0] == 0)

	# Torque-free tumbling: angular momentum must be conserved. This verifies that
	# gyroscopic coupling between unequal inertias is handled exactly once.
	d = await _spawn(3000)
	d.config.angular_drag = 0.0
	d.model.battery.charge = 0.0
	d.angular_velocity = Vector3(6, 4, 0.5)
	await _ticks(1)
	var l0 := _momentum(d)
	await _ticks(240)
	var l1 := _momentum(d)
	_near("free tumbling conserves angular momentum (deg)", rad_to_deg(l0.angle_to(l1)), 0.0, 5.0)


func _momentum(d: Drone) -> Vector3:
	return d.global_basis * (_gyro(d) * d.config.inertia)
