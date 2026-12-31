extends TestSuite


func run() -> void:
	var ground := _add_ground()
	var d := await _spawn(0.2)
	await _ticks(240)
	_near("rests on the ground (m)", d.global_position.y, d.config.collision_size.y * 0.5, 0.02)
	_check("ground contact is detected", d.grounded)

	d.set_mode(FlightController.Mode.ANGLE)
	d.set_armed(true)
	d.set_sticks(0, 0, 0, 0)
	await _ticks(240)
	_check("armed at idle stays put", d.global_position.length() < 0.1 and _tilt_deg(d) < 1.0,
		str(d.global_position))
	d.set_sticks(0, 0, 0, d.config.hover_throttle() * 1.3)
	await _ticks(240)
	_check("takes off cleanly", d.global_position.y > 1.0 and _tilt_deg(d) < 2.0,
		"%.2f m" % d.global_position.y)

	for case: Array in [["straight down", Vector3(0, -45, 0)], ["shallow", Vector3(35, -20, 0)]]:
		d = await _spawn(12.0, Basis(Vector3(1, 0, 1).normalized(), 0.8))
		var seen := [0, false]
		d.impact.connect(func(_s: float) -> void: seen[0] += 1)
		d.crashed.connect(func() -> void: seen[1] = true)
		d.set_armed(true)
		d.linear_velocity = case[1]
		var lowest := INF
		for i in 480:
			await _ticks(1)
			lowest = minf(lowest, d.global_position.y)
		_check("%s: does not pass through the ground" % case[0], lowest > -0.15, "lowest %.3f m" % lowest)
		_check("%s: counted and crashed" % case[0], seen[0] >= 1 and seen[1], "%d impacts" % seen[0])
		_check("%s: crash disarms" % case[0], not d.armed)

	# Upside down on the ground, then recover and fly again.
	d = await _spawn(0.3, Basis(Vector3.BACK, PI))
	await _ticks(300)
	_check("lies inverted", d.global_basis.y.y < -0.9)
	d.recover_upright()
	await _ticks(240)
	_check("recovery puts it upright", d.global_basis.y.y > 0.98, "tilt %.1f" % _tilt_deg(d))
	d.set_armed(true)
	d.set_sticks(0, 0, 0, d.config.hover_throttle() * 1.3)
	await _ticks(200)
	_check("flies again after recovery", d.global_position.y > 0.8, "%.2f m" % d.global_position.y)
	await _turtle()
	ground.queue_free()


## A stick rolls a drone over that lies on its back, for every drone and both turns.
func _turtle() -> void:
	for id in DroneLibrary.PRESETS:
		for stick: Array in [["roll", 1.0, 0.0, 0.0], ["roll left", -1.0, 0.0, 0.0], ["yaw", 0.0, 0.0, 1.0], ["pitch", 0.0, 1.0, 0.0], ["half roll", 0.5, 0.0, 0.0]]:
			var d := await _spawn(0.4, Basis(Vector3.BACK, PI))
			d.apply_config(DroneLibrary.build(id))
			d.can_flip_over = true
			await _ticks(240)
			var start := d.global_position
			var nose := -d.global_basis.z
			_check("%s lies on its back" % id, d.is_on_back() and d.global_basis.y.y < -0.8)
			d.set_sticks(stick[1], stick[2], stick[3], 0.0)
			var ticks := 0
			var highest := 0.0
			while d.global_basis.y.y < 0.4 and ticks < 720:
				await _ticks(1)
				ticks += 1
				highest = maxf(highest, d.global_position.y)
			d.set_sticks(0, 0, 0, 0)
			await _ticks(240)
			_check("%s: %s rolls it over" % [id, stick[0]], d.global_basis.y.y > 0.97 and not d.flipping,
				"%.2f s, %.2f m high, %.2f m aside" % [ticks / 240.0, highest, d.global_position.distance_to(start)])
			_check("%s: %s looks like rolling, not like a jump" % [id, stick[0]], ticks > 60 and highest < 0.9 and d.global_position.distance_to(start) < 1.2)
			if stick[0] == "roll":
				_check("%s: keeps its heading" % id, nose.dot(-d.global_basis.z) > 0.85, "%.2f" % nose.dot(-d.global_basis.z))
				d.set_armed(true)
				d.set_sticks(0, 0, 0, d.config.hover_throttle() * 1.3)
				await _ticks(240)
				_check("%s: flies on" % id, d.global_position.y > 0.6 and d.armed)
			d.queue_free()
	# Beside a wall and on a slope, where one edge has less room.
	for place: String in ["wall", "slope"]:
		for way: float in [1.0, -1.0]:
			var body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.4, 4, 8) if place == "wall" else Vector3(12, 1, 12)
			shape.shape = box
			body.add_child(shape)
			add_child(body)
			body.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.42, 1, 0)) if place == "wall" else Transform3D(Basis(Vector3.BACK, 0.3), Vector3(0, 0.2, 0))
			var d := await _spawn(0.3 if place == "wall" else 1.1, Basis(Vector3.BACK, PI))
			d.can_flip_over = true
			await _ticks(300)
			var before := d.is_on_back()
			d.set_sticks(way, 0, 0, 0)
			var ticks := 0
			while d.global_basis.y.y < 0.4 and ticks < 960:
				await _ticks(1)
				ticks += 1
			d.set_sticks(0, 0, 0, 0)
			await _ticks(240)
			_check("rolls over: %s, stick %d" % [place, int(way)], before and d.global_basis.y.y > 0.9, "%.2f s, on its back before: %s" % [ticks / 240.0, before])
			body.queue_free()
	# Without a stick it stays, in the air nothing changes, and other drones never do it.
	var still := await _spawn(0.3, Basis(Vector3.BACK, PI))
	still.can_flip_over = true
	await _ticks(480)
	_check("stays on its back without a stick", still.global_basis.y.y < -0.9 and not still.flipping)
	still.can_flip_over = false
	still.set_sticks(1, 0, 0, 0)
	await _ticks(240)
	_check("only the pilot's drone does it", still.global_basis.y.y < -0.9)
	still.queue_free()
	var high := await _spawn(60.0, Basis(Vector3.BACK, PI))
	high.can_flip_over = true
	high.set_sticks(1, 0, 0, 0)
	await _ticks(120)
	_check("no turtle mode in the air", not high.flipping and not high.is_on_back())
	high.queue_free()
