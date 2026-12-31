extends TestSuite
## Flies every lesson from start to finish with AutoPilot, through the same
## sticks a student uses. Proves that each step can be reached and completed.

var _result := {}
var _pilot := AutoPilot.new()
var _tricks := TrickPilot.new()
var _trick_step := -1
var _trim := Vector3.ZERO      # what the pilot learned about wind or a weak motor
var _spoken := PackedStringArray()


func run() -> void:
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	var training := TrainingManager.new()
	add_child(training)
	var drone := await _spawn(500.0)
	training.setup(drone)
	training.finished.connect(func(r: Dictionary) -> void: _result = r)
	training.message.connect(func(text: String, _s: float) -> void: _spoken.append(text))
	if _wanted(0):
		_check_courses()
	for lesson in TrainingManager.get_lessons():
		if not _wanted(int(lesson["order"])):
			continue
		var surprises: Array[String] = [""]
		if lesson["id"] == "fault_exam":
			surprises = FaultSimulator.SURPRISES
		for surprise in surprises:
			FaultSimulator.forced = surprise
			await _fly_lesson(lesson, manager, training, drone, surprise)
	FaultSimulator.forced = ""
	if _wanted(1):
		await _check_reset(manager, training, drone)
		await _check_faults()


## Texts, links between lessons and the split into courses.
func _check_courses() -> void:
	var total := 0
	for course in TrainingManager.COURSES:
		var lessons := TrainingManager.get_lessons(course)
		total += lessons.size()
		_check("course %s has lessons and ends" % course, lessons.size() >= 6 and TrainingManager.get_next(lessons[-1]).is_empty()
			and TrainingManager.get_next(lessons[0])["id"] == lessons[1]["id"] and tr("COURSE_" + course.to_upper()) != "COURSE_" + course.to_upper())
	_check("every lesson belongs to a course", total == TrainingManager.get_lessons().size())


## After a crash in an advanced course the student starts again from take-off,
## with a drone that works.
func _check_reset(manager: EnvironmentManager, training: TrainingManager, drone: Drone) -> void:
	var lesson: Dictionary = TrainingManager.get_lessons("emergency")[2]
	manager.load_map(lesson["map"])
	drone.apply_config(DroneLibrary.build(lesson["drone"]))
	drone.reset_to(manager.current.get_spawn())
	await _ticks(30)
	training.start(lesson, manager.current)
	training._begin_step(2)
	await _ticks(480)
	var broken := drone.model.motors.any(func(m: MotorModel) -> bool: return m.health < 0.5)
	drone.reset_to(manager.current.get_spawn())
	await _ticks(5)
	_check("a reset repairs the drone and goes back to take-off", broken and training.get_step()["type"] == "arm" and not training.faults.is_active()
		and drone.model.motors.all(func(m: MotorModel) -> bool: return m.health == 1.0))
	training.stop()
	training.start(TrainingManager.get_lessons("tricks")[0], manager.current)
	await _ticks(60)
	var shown := training.is_demo()
	training.skip_demo()
	await _ticks(3)
	_check("a demonstration can be skipped and leaves normal speed", shown and not training.is_demo() and training.step_index == 1 and Engine.time_scale == 1.0)
	training.stop()


## What each fault does to the physics.
func _check_faults() -> void:
	var d := await _spawn(200.0)
	d.apply_config(DroneLibrary.build("trainer", DroneLibrary.get_preset("trainer")["tuning"]))
	d.set_armed(true)
	var faults := FaultSimulator.new()
	faults.setup(d, Transform3D.IDENTITY)
	var fly := func(seconds: float) -> void:
		for i in int(seconds * 240):
			faults.update(TICK)
			d.model.wind = faults.wind
			d.set_sticks(0, 0, 0, d.get_hover_throttle())
			await _ticks(1)
	faults.start({"type": "wind", "speed": 9.0})
	await fly.call(5.0)
	_check("wind pushes the drone sideways", d.linear_velocity.x > 1.5, "%.1f m/s" % d.linear_velocity.x)
	faults.start({"type": "battery", "charge": 0.07})
	await fly.call(1.0)
	_check("a weak battery loses voltage", d.model.battery.get_voltage_ratio() < 0.85 and faults.wind == Vector3.ZERO)
	faults.start({"type": "motor", "health": 0.0})
	var turned := 0.0
	for i in 240 * 2:
		faults.update(TICK)
		d.set_sticks(0, 0, 0, d.get_hover_throttle())
		await _ticks(1)
		turned = maxf(turned, _tilt_deg(d))
	_check("a drone with a stopped motor tumbles", turned > 60.0, "%.0f deg" % turned)
	faults.clear()
	_check("a cleared fault leaves no trace", d.model.motors.all(func(m: MotorModel) -> bool: return m.health == 1.0))


func _fly_lesson(lesson: Dictionary, manager: EnvironmentManager, training: TrainingManager, drone: Drone, surprise: String) -> void:
	var title: String = lesson["id"] + (" (%s)" % surprise if surprise != "" else "")
	manager.load_map(lesson["map"])
	drone.apply_config(DroneLibrary.build(lesson["drone"]))
	drone.set_mode(FlightController.Mode.ANGLE)
	drone.reset_to(manager.current.get_spawn())
	await _ticks(30)
	_result = {}
	_trick_step = -1
	_trim = Vector3.ZERO
	_spoken.clear()
	training.start(lesson, manager.current)
	_pilot.setup(drone)
	_pilot.top_speed = 4.0
	_pilot.acceleration = 5.0
	var budget := 240 * 150
	while _result.is_empty() and budget > 0:
		if not training.is_demo():
			drone.model.wind = training.faults.wind
			_fly_step(training, drone)
		await _ticks(1)
		budget -= 1
	RCInput.set_physics_process(true)
	if _result.is_empty():
		_check("lesson %s can be completed" % title, false, "stuck at step %d (%s) at %s" % [
			training.step_index + 1, training.get_step()["type"], drone.global_position])
		training.stop()
		return
	_check("lesson %s can be completed and passed" % title, _result["passed"],
		"score %d, %.0f s of %d s, %d collisions" % [_result["score"], _result["time"], lesson["par_time_s"], _result["collisions"]])
	_check("  ...within the target time", _result["time"] < lesson["par_time_s"])


## "part=2/3" on the command line runs every third lesson, starting at the second.
func _wanted(order: int) -> bool:
	for a in arguments:
		if a.begins_with("part="):
			var numbers := a.trim_prefix("part=").split("/")
			return order % int(numbers[1]) == int(numbers[0]) % int(numbers[1])
	return true


func _fly_step(training: TrainingManager, drone: Drone) -> void:
	var step := training.get_step()
	var ground := training._environment.get_ground_height(drone.global_position.x, drone.global_position.z)
	var here := drone.global_position
	match step["type"]:
		"stick":
			# Stand in for the pilot's hands: only the lesson reads these values.
			RCInput.set_physics_process(false)
			RCInput.sticks.fill(0.0)
			RCInput.sticks[InputProfile.CHANNEL_NAMES.find(step["channel"])] = float(step["direction"]) * 0.7
		"arm":
			drone.set_sticks(0, 0, 0, 0)
			drone.set_armed(true)
		"disarm":
			drone.set_armed(false)
		"altitude":
			if drone.model.flight.mode == FlightController.Mode.ACRO:
				_fly_acro(drone, ground + (float(step["min"]) + 13.0) * 0.5)
			else:
				_pilot.hold(Vector3(training._start.origin.x, ground + (float(step["min"]) + float(step["max"])) * 0.5, training._start.origin.z))
		"reach", "hold":
			_pilot.fly_to(_lean(training, training.get_step_position(), here), 0.0, -training._start.basis.z)
		"heading":
			var face := training._start.basis * Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(step["degrees"]))
			_pilot.fly_to(Vector3(training._start.origin.x, ground + 2.0, training._start.origin.z), 0.0, face)
		"gate":
			var gate := training.get_step_gate()
			_pilot.fly_through(GateZone.get_center(step["gate"], gate), -gate.basis.z, 2.5)
		"mode":
			drone.set_mode(FlightController.Mode.ACRO if step["mode"] == "acro" else FlightController.Mode.ANGLE)
			if step["mode"] != "acro":
				_pilot.hold(here)
		"level":
			_fly_acro(drone, ground + 11.0)
		"trick":
			if _trick_step != training.step_index or _tricks.done:
				_trick_step = training.step_index
				_tricks.start(step["trick"], drone, training.get_trick_home())
			_tricks.step(TICK)
		"cut":
			_pilot.hold(Vector3(training._start.origin.x, ground + 14.0, training._start.origin.z))
			if training.faults.is_active() and training.faults.time > 0.4:
				drone.set_armed(false)
		"rotation":
			drone.set_sticks(1.0, 0, 0, 0.45)
		"land":
			var p := training.get_step_position()
			var off := Vector2(here.x - p.x, here.z - p.z).length()
			if drone.grounded and off < float(step["radius"]) * 0.9:
				drone.set_sticks(0, 0, 0, 0)
				drone.set_armed(false)
			elif training.faults.is_active():
				# Like a student: keep correcting, and only sink while over the spot.
				var aim := Vector3(p.x, p.y + 1.6 if off > 1.6 else here.y - 0.9, p.z)
				_pilot.fly_to(_lean(training, aim, here) if here.y - ground > 0.3 else aim, 0.0, -training._start.basis.z)
			elif off > 0.5 and here.y - ground > 0.6:
				_pilot.fly_to(Vector3(p.x, maxf(p.y + 1.2, here.y - 1.0), p.z))
			else:
				_pilot.land()


## Aims beside the target by as much as a fault pushes the drone away from it.
func _lean(training: TrainingManager, target: Vector3, here: Vector3) -> Vector3:
	if training.faults.is_active() and here.distance_to(target) < 6.0:
		_trim += (target - here) * TICK * 0.8
		_trim = Vector3(_trim.x, 0, _trim.z).limit_length(6.0) + Vector3.UP * clampf(_trim.y, -1.0, 3.0)
	return target + _trim


## Balances in ACRO by hand: the stick gives a rate, so tilt has to be steered out.
func _fly_acro(drone: Drone, height: float) -> void:
	var up := drone.global_basis.transposed() * Vector3.UP
	var lift := clampf(9.81 + (height - drone.global_position.y) * 1.5 - drone.linear_velocity.y * 2.0, 3.0, 20.0)
	drone.set_sticks(clampf(up.x * 1.6, -0.8, 0.8), clampf(-up.z * 1.6, -0.8, 0.8), 0,
		sqrt(clampf(drone.config.mass * lift / (4.0 * drone.config.motor_max_thrust), 0, 1)))
