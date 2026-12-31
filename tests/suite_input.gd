extends TestSuite


func run() -> void:
	var C := InputProfile.Channel
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var button := InputEventJoypadButton.new()
		button.device = TEST_PAD
		button.button_index = pair[1]
		button.pressed = true
		_check("gamepad can operate menus: " + pair[0], button.is_action_pressed(pair[0]))
	# Keyboard, through the engine's real event path.
	_press_key(KEY_RIGHT, true)
	_press_key(KEY_W, true)
	await _ticks(6)
	var early := RCInput.sticks[C.ROLL]
	await _ticks(120)
	_check("keyboard ramps up smoothly", early > 0.0 and early < RCInput.sticks[C.ROLL],
		"%.2f -> %.2f" % [early, RCInput.sticks[C.ROLL]])
	_check("W raises throttle above hover", RCInput.get_throttle(0.35) > 0.5, "%.2f" % RCInput.get_throttle(0.35))
	_press_key(KEY_RIGHT, false)
	_press_key(KEY_W, false)
	await _ticks(120)
	_near("keyboard returns to centre", RCInput.sticks[C.ROLL], 0.0, 1e-6)
	_near("released throttle is hover", RCInput.get_throttle(0.35), 0.35, 1e-6)

	# Gamepad: right stick right, then forward, left stick up, left stick left.
	# Godot reports "up" on a stick as negative.
	var cases := [
		["right stick right = roll right", JOY_AXIS_RIGHT_X, 1.0, C.ROLL, 1.0],
		["right stick up = pitch forward", JOY_AXIS_RIGHT_Y, -1.0, C.PITCH, 1.0],
		["left stick left = yaw left", JOY_AXIS_LEFT_X, -1.0, C.YAW, -1.0],
		["left stick up = throttle up", JOY_AXIS_LEFT_Y, -1.0, C.THROTTLE, 1.0]]
	# The test machine may have no pad, so give the profile a chance to load for
	# an unknown device and then set the gamepad one explicitly.
	RCInput.select_device(TEST_PAD)
	await _ticks(3)
	_check("a radio without stick signal is noticed", RCInput.has_silent_sticks())
	_move_axis(JOY_AXIS_RIGHT_X, 0.3)
	await _ticks(3)
	_move_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _ticks(3)
	_check("  ...and stays cleared once a stick has moved", not RCInput.has_silent_sticks())
	RCInput.select_device(RCInput.KEYBOARD)
	_check("  ...and the keyboard never counts", not RCInput.has_silent_sticks())
	_move_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _ticks(3)
	_check("moving a pad stick makes the pad active", RCInput.device == TEST_PAD)
	RCInput.profile = InputProfile.load_file("res://data/input/gamepad_default.json")
	_move_axis(JOY_AXIS_RIGHT_X, 0.0)
	for c: Array in cases:
		_move_axis(c[1], c[2])
		await _ticks(3)
		_near(c[0], RCInput.sticks[c[3]], c[4], 0.001)
		var others := 0.0
		for i in 4:
			if i != c[3]:
				others += absf(RCInput.sticks[i])
		_near("  ...and nothing else moves", others, 0.0, 1e-6)
		_move_axis(c[1], 0.0)
		await _ticks(3)
	_move_axis(JOY_AXIS_RIGHT_X, 0.05)
	await _ticks(3)
	_near("deadzone removes drift", RCInput.sticks[C.ROLL], 0.0, 1e-6)
	_move_axis(JOY_AXIS_RIGHT_X, 0.0)
	_near("throttle stick centre is hover", RCInput.get_throttle(0.35), 0.35, 1e-6)
	_move_axis(JOY_AXIS_LEFT_Y, 1.0)
	await _ticks(3)
	_near("throttle stick down is zero", RCInput.get_throttle(0.35), 0.0, 1e-6)
	_move_axis(JOY_AXIS_LEFT_Y, 0.0)
	RCInput.profile.inverted[C.ROLL] = true
	_move_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _ticks(3)
	_near("inversion works", RCInput.sticks[C.ROLL], -1.0, 0.001)
	RCInput.profile.inverted[C.ROLL] = false
	_move_axis(JOY_AXIS_RIGHT_X, 0.0)

	var radio := InputProfile.load_file("res://data/input/joystick_default.json")
	_check("default radio channels use separate axes", radio.find_shared_axis().is_empty())
	radio.axis[C.THROTTLE] = radio.axis[C.YAW]
	_check("two channels on one axis are noticed",
		radio.find_shared_axis() == PackedInt32Array([C.YAW, C.THROTTLE]))
	radio = InputProfile.load_file("res://data/input/joystick_default.json")
	_near("radio throttle low is zero", InputProfile.stick_to_throttle(
		radio.shape(C.THROTTLE, -1.0), radio.self_centering_throttle, 0.35), 0.0, 1e-6)
	_near("radio throttle middle is half", InputProfile.stick_to_throttle(
		radio.shape(C.THROTTLE, 0.0), radio.self_centering_throttle, 0.35), 0.5, 1e-6)

	radio.deadzone[C.THROTTLE] = 0.1
	_near("radio throttle deadzone sits at the bottom", radio.shape(C.THROTTLE, -0.85), -1.0, 1e-6)
	_check("  ...not in the middle", radio.shape(C.THROTTLE, 0.05) > radio.shape(C.THROTTLE, 0.0) + 0.04)
	_near("  ...and full power stays", radio.shape(C.THROTTLE, 1.0), 1.0, 1e-6)
	radio.sensitivity[C.THROTTLE] = 0.5
	_near("less throttle sensitivity still reaches zero", radio.shape(C.THROTTLE, -1.0), -1.0, 1e-6)
	_near("  ...and halves the top", InputProfile.stick_to_throttle(radio.shape(C.THROTTLE, 1.0), false, 0.35), 0.5, 1e-6)

	# A radio's throttle that has not moved yet is unknown; it must not read half.
	var pad_profile := RCInput.profile
	for axis in InputProfile.AXIS_COUNT:
		_move_axis(axis, 0.0)
	await _ticks(3)
	RCInput.select_device(TEST_PAD)
	RCInput.profile = InputProfile.load_file("res://data/input/joystick_default.json")
	await _ticks(3)
	_near("an unheard radio throttle counts as zero", RCInput.get_throttle(0.35), 0.0, 1e-6)
	_move_axis(2, 0.4)
	await _ticks(3)
	_near("  ...until it moves", RCInput.get_throttle(0.35), 0.7, 1e-3)
	_move_axis(2, 0.0)
	await _ticks(3)
	_near("  ...and its middle is half from then on", RCInput.get_throttle(0.35), 0.5, 1e-3)

	# The radio over Bluetooth: the same profile must find the same channels.
	RCInput._elrs = true
	var sent := [0.1, 0.2, 0.5, 0.6, 0.3, 0.4, 0.7, 0.8]   # channel 5 arrives third
	for axis in 8:
		_move_axis(axis, sent[axis])
	await _ticks(3)
	var in_order := true
	for channel in 8:
		in_order = in_order and is_equal_approx(RCInput.raw_axes[channel], 0.1 * (channel + 1))
	_check("ELRS over Bluetooth is read in channel order", in_order, str(RCInput.raw_axes))
	_near("  ...so channel 3 is the throttle", RCInput.sticks[C.THROTTLE], 0.3, 1e-3)
	RCInput._elrs = false
	for axis in 8:
		_move_axis(axis, 0.0)
	await _ticks(3)
	RCInput.profile = pad_profile

	# Arming through the controller: no jump while the stick rests at centre.
	var ground := _add_ground()
	var d := await _spawn(0.1)
	var pilot := DroneController.new()
	pilot.drone = d
	add_child(pilot)
	pilot.enabled = true
	await _ticks(120)
	pilot.toggle_arm()
	await _ticks(240)
	_check("arming with a centred stick does not take off", d.armed and d.global_position.y < 0.1,
		"%.3f m" % d.global_position.y)
	_move_axis(JOY_AXIS_LEFT_Y, -0.6)
	await _ticks(180)
	_check("raising the stick takes off", d.global_position.y > 1.0, "%.2f m" % d.global_position.y)
	_move_axis(JOY_AXIS_LEFT_Y, 0.0)
	pilot.queue_free()
	ground.queue_free()

	# Settings survive a reload.
	SettingsManager.set_value("camera_fov", 93.0)
	SettingsManager.set_value("race_ghost", false)
	SettingsManager.save_now()
	SettingsManager.load_settings()
	_check("settings persist", SettingsManager.get_value("camera_fov") == 93.0
		and SettingsManager.get_value("race_ghost") == false)
	DirAccess.remove_absolute(SettingsManager.path)
	SettingsManager.load_settings()


func _press_key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func _move_axis(axis: int, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = TEST_PAD
	e.axis = axis as JoyAxis
	e.axis_value = value
	Input.parse_input_event(e)
