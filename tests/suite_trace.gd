extends TestSuite


func run() -> void:
	var d := await _spawn(500)
	d.set_mode(FlightController.Mode.ACRO)
	d.set_armed(true)
	var step := 0
	while step < 240 * 5:
		var t := step * TICK
		d.set_sticks(sin(t * 2.0) * 0.6, cos(t * 1.3) * 0.5, sin(t * 0.7) * 0.4, 0.45 + 0.2 * sin(t))
		await get_tree().physics_frame
		step += 1
	print("TRACE pos=%s vel=%s rot=%s" % [d.global_position, d.linear_velocity,
		d.global_basis.get_rotation_quaternion()])
