extends TestSuite
## Controller profiles and wizard, drone presets and workshop tuning.


func run() -> void:
	_profiles()
	_wizard("gamepad", {"throttle": [1, -1.0], "yaw": [0, 1.0], "pitch": [3, -1.0], "roll": [2, 1.0]}, true, [-1.0, 1.0])
	# A radio with an odd channel order, reversed yaw, short travel and a low throttle.
	_wizard("odd radio", {"throttle": [5, 1.0], "yaw": [2, -1.0], "pitch": [7, 1.0], "roll": [4, -1.0]}, false, [-0.82, 0.74])
	# The same, but the system has not reported any position yet when it starts.
	_wizard("silent radio", {"throttle": [5, 1.0], "yaw": [2, -1.0], "pitch": [7, 1.0], "roll": [4, -1.0]}, false, [-0.82, 0.74], true)
	await _switches()
	await _drones_fly()
	_tuning()
	await _intro()


func _profiles() -> void:
	var p := InputProfile.load_file("res://data/input/gamepad_default.json")
	p.set_calibration(0, -0.8, 0.1, 0.9)
	_near("calibrated maximum gives full deflection", p.shape(0, 0.9), 1.0, 1e-5)
	_near("calibrated minimum gives full deflection", p.shape(0, -0.8), -1.0, 1e-5)
	_near("calibrated centre gives zero", p.shape(0, 0.1), 0.0, 1e-5)
	_check("beyond calibration is clamped", p.shape(0, 1.0) == 1.0)
	p.set_calibration(1, 0.0, 0.05, 0.1)
	_near("an implausible calibration is ignored", p.high[1], 1.0, 1e-6)
	p.actions[&"flight_arm"] = {"switch": true, "axis": 6, "above": false}
	var copy := InputProfile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	_check("profile survives saving", JSON.stringify(copy.to_dict()) == JSON.stringify(p.to_dict()))


## Plays a person following the wizard with a simulated device.
func _wizard(label: String, layout: Dictionary, centering: bool, limits: Array, silent := false) -> void:
	var w := ControllerWizard.new()
	var rest := PackedFloat32Array()
	rest.resize(InputProfile.AXIS_COUNT)
	var throttle: Array = layout["throttle"]
	var deflect := func(raw: PackedFloat32Array, control: Array, amount: float) -> void:
		var v: float = amount * control[1]
		raw[control[0]] = v * absf(limits[1]) if v > 0.0 else v * absf(limits[0])
	if not centering:
		deflect.call(rest, throttle, -1.0)
	# A trigger-like axis that sits at its end and never moves must not disturb.
	rest[9] = 0.0 if silent else -1.0
	var nothing := PackedFloat32Array()
	nothing.resize(InputProfile.AXIS_COUNT)
	w.next(nothing if silent else rest)
	if silent:
		for i in InputProfile.AXIS_COUNT:
			w.correct_rest(i, rest[i])
	_check(label + ": cannot continue before moving the sticks", not w.can_continue())
	for i in 200:
		var raw := rest.duplicate()
		for c: String in layout:
			deflect.call(raw, layout[c], sin(i * 0.2 + float(layout[c][0])))
		w.update(raw, 0.016)
	_check(label + ": range step sees four axes", w.moved_axis_count() == 4)
	w.next(rest)
	for c: String in ["throttle", "yaw", "pitch", "roll"]:
		for i in 10:
			w.update(rest, 0.016)
		var raw := rest.duplicate()
		deflect.call(raw, layout[c], 1.0)
		for i in 40:
			w.update(raw, 0.016)
	_check(label + ": wizard finishes", w.step == ControllerWizard.Step.DONE, str(w.step))
	var p := InputProfile.new()
	w.apply_to(p)
	_check(label + ": throttle type recognised", p.self_centering_throttle == centering)
	for i in 4:
		var control: Array = layout[InputProfile.CHANNEL_NAMES[i]]
		var up := rest.duplicate()
		deflect.call(up, control, 1.0)
		var down := rest.duplicate()
		deflect.call(down, control, -1.0)
		_check("%s: %s mapped, full travel, right direction" % [label, InputProfile.CHANNEL_NAMES[i]],
			p.axis[i] == control[0] and absf(p.shape(i, up[p.axis[i]]) - 1.0) < 0.02
			and absf(p.shape(i, down[p.axis[i]]) + 1.0) < 0.02)


func _switches() -> void:
	var seen: Array = []
	var listener := func(action: StringName, pressed: bool, is_switch: bool) -> void:
		seen.append([action, pressed, is_switch])
	var move := func(axis: int, value: float) -> void:
		var e := InputEventJoypadMotion.new()
		e.device = TEST_PAD
		e.axis = axis as JoyAxis
		e.axis_value = value
		Input.parse_input_event(e)
	move.call(0, 1.0)
	await _ticks(3)
	RCInput.profile = InputProfile.load_file("res://data/input/joystick_default.json")
	RCInput.profile.actions[&"flight_arm"] = {"axis": 5, "above": true, "switch": true}
	RCInput.profile.actions[&"flight_camera"] = {"button": 9}
	move.call(0, 0.0)
	move.call(5, -1.0)
	await _ticks(5)
	RCInput.flight_action.connect(listener)
	move.call(5, 1.0)
	await _ticks(5)
	move.call(5, -1.0)
	await _ticks(5)
	_check("axis switch reports both positions", seen == [[&"flight_arm", true, true], [&"flight_arm", false, true]], str(seen))
	seen.clear()
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.device = TEST_PAD
		e.button_index = JOY_BUTTON_LEFT_SHOULDER
		e.pressed = down
		Input.parse_input_event(e)
		await _ticks(3)
	_check("button reports only the press", seen == [[&"flight_camera", true, false]], str(seen))
	RCInput.flight_action.disconnect(listener)
	RCInput.select_device(RCInput.KEYBOARD)


func _drones_fly() -> void:
	for id in DroneLibrary.PRESETS:
		var config := DroneLibrary.build(id)
		var e := DroneLibrary.estimate(config)
		print("  info: %s %.0f g, thrust %.1f:1, hover %.0f%%, %.1f min, %.0f km/h" % [id, e["mass_g"], e["thrust_ratio"],
			e["hover_percent"], e["flight_minutes"], e["top_speed_kmh"]])
		_check(id + ": figures are plausible", e["thrust_ratio"] > 2.0 and e["thrust_ratio"] < 18.0
			and e["flight_minutes"] > 2.0 and e["flight_minutes"] < 45.0 and e["top_speed_kmh"] > 25.0 and e["top_speed_kmh"] < 400.0)
		var d := await _spawn()
		d.apply_config(config)
		d.set_mode(FlightController.Mode.ACRO)
		d.set_armed(true)
		var hover := config.hover_throttle()
		d.set_sticks(0, 0, 0, hover)
		await _ticks(60)
		for a: Array in [["roll", Vector3(0.5, 0, 0), 2, config.rate_roll], ["pitch", Vector3(0, 0.5, 0), 0, config.rate_pitch], ["yaw", Vector3(0, 0, 0.5), 1, config.rate_yaw]]:
			var target := FlightController.stick_to_rate(0.5, a[3])
			d.set_sticks(a[1].x, a[1].y, a[1].z, hover)
			var peak := 0.0
			var low := INF
			var high := -INF
			for i in 160:
				await _ticks(1)
				var rate: float = -_gyro(d)[a[2]]
				peak = maxf(peak, rate)
				if i > 110:
					low = minf(low, rate)
					high = maxf(high, rate)
			_check("%s: %s tracks its rate without oscillation" % [id, a[0]], peak < target * 1.18
				and absf((low + high) * 0.5 - target) < target * 0.08 and high - low < target * 0.08,
				"target %.0f, reached %.0f, peak %.0f, ripple %.0f" % [rad_to_deg(target), rad_to_deg((low + high) * 0.5), rad_to_deg(peak), rad_to_deg(high - low)])
			d.set_sticks(0, 0, 0, hover)
			await _ticks(60)
		d.set_mode(FlightController.Mode.ANGLE)
		await _ticks(480)
		_near(id + ": levels itself (deg)", _tilt_deg(d), 0.0, 1.0)


func _tuning() -> void:
	var base := DroneLibrary.build("freestyle")
	var base_speed: float = DroneLibrary.estimate(base)["top_speed_kmh"]
	var changed := func(key: String, value: Variant) -> DroneConfig:
		var t: Dictionary = (DroneLibrary.get_preset("freestyle")["tuning"] as Dictionary).duplicate()
		t[key] = value
		return DroneLibrary.build("freestyle", t)
	var c: DroneConfig = changed.call("dry_mass_g", 600)
	_check("more weight: heavier, more inertia, more hover throttle", c.mass > base.mass and c.inertia.x > base.inertia.x
		and c.hover_throttle() > base.hover_throttle())
	c = changed.call("battery_mah", 2000)
	_check("bigger battery: longer flight, more weight", c.mass > base.mass and DroneLibrary.estimate(c)["flight_minutes"]
		> DroneLibrary.estimate(base)["flight_minutes"])
	c = changed.call("battery_cells", 4)
	_check("fewer cells: less thrust", c.motor_max_thrust < base.motor_max_thrust * 0.6)
	c = changed.call("prop_pitch_in", 6.0)
	_check("steeper propeller: faster", DroneLibrary.estimate(c)["top_speed_kmh"] > base_speed)
	c = changed.call("motor_response_ms", 40)
	_check("slower motor response", c.motor_spin_up > base.motor_spin_up)
	c = changed.call("frame", "cruiser")
	_check("larger frame: longer arms, more inertia and drag", c.arm_length > base.arm_length and c.inertia.z > base.inertia.z
		and c.drag_area.z > base.drag_area.z)
	c = changed.call("prop_blades", 4)
	_check("more blades: more thrust", c.motor_max_thrust > base.motor_max_thrust)
	c = changed.call("pid_roll_p", 150)
	_near("PID gain is applied", c.pid_roll.p, base.pid_roll.p * 1.5, 1e-6)
	c = changed.call("rate_roll", 900)
	_near("rate limit is applied (deg/s)", rad_to_deg(c.rate_roll.maximum), 900, 0.01)


## The opening animation ends by itself, a key ends it early, and nobody waits for it in tests.
func _intro() -> void:
	for skip: bool in [false, true]:
		var intro := Intro.new()
		var seen := []
		intro.leaving.connect(func() -> void: seen.append("leaving"))
		intro.finished.connect(func() -> void: seen.append("finished"))
		add_child(intro)
		var frames := 0
		while not "finished" in seen and frames < 2000:
			if skip and frames == 30:
				var key := InputEventKey.new()
				key.keycode = KEY_SPACE
				key.pressed = true
				Input.parse_input_event(key)
			await get_tree().process_frame
			frames += 1
		_check("opening animation shows the menu and ends" + (" after a key" if skip else ""), seen == ["leaving", "finished"], "%d frames" % frames)
		if skip:
			_check("a key makes it shorter", intro._time >= Intro.LENGTH and frames * get_process_delta_time() < Intro.EXIT, "%.2f s" % (frames * get_process_delta_time()))
		intro.queue_free()
