extends Node
## Two-minute self-running tour of the real application, for filming and as an
## end-to-end check. Flights are flown by AutoPilot through the drone's sticks.
##   godot --path . res://tests/showcase.tscn            loops until Esc
##   godot --path . res://tests/showcase.tscn -- once    one round, then a report
## Uses its own settings and students; the user's data is not touched.

const LENGTH := 120.0

var _app: Node
var _pilot := AutoPilot.new()
var _started := 0
var _checks: Array = []
var _frames := 0
var _slowest := 0.0
var _measuring := false
var _shot_folder := ""     # "shots=<folder>" saves a picture every five seconds
var _next_shot := 0


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	SettingsManager.path = "user://showcase_settings.json"
	SettingsManager.load_settings()
	SettingsManager.set_value("graphics_auto", false)
	SettingsManager.set_value("graphics_checked", true)
	ProfileManager.directory = "user://showcase_profiles/"
	ProfileManager.reload()
	_add_students()
	RCInput.set_physics_process(false)
	var arguments := OS.get_cmdline_user_args()
	for a in arguments:
		if a.begins_with("shots="):
			_shot_folder = a.trim_prefix("shots=")
	if not "windowed" in arguments:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_app = load("res://scenes/main/main.tscn").instantiate()
	add_child(_app)
	while _app.state != _app.State.MENU:
		await get_tree().process_frame
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	while true:
		await _tour()
		if "once" in arguments:
			break
	_report()
	_quit()


func _process(delta: float) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if _shot_folder != "" and Time.get_ticks_msec() > _next_shot:
		_next_shot = Time.get_ticks_msec() + 5000
		get_viewport().get_texture().get_image().save_jpg(_shot_folder.path_join("t%03d.jpg" % int(_elapsed())))
	if _measuring:
		_frames += 1
		_slowest = maxf(_slowest, delta)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE \
			and not event.has_meta("showcase"):
		get_viewport().set_input_as_handled()
		_report()
		_quit()


func _quit() -> void:
	SettingsManager._save_queued = false
	if FileAccess.file_exists(SettingsManager.path):
		DirAccess.remove_absolute(SettingsManager.path)
	for file in DirAccess.get_files_at(ProfileManager.directory):
		DirAccess.remove_absolute(ProfileManager.directory + file)
	DirAccess.remove_absolute(ProfileManager.directory)
	get_tree().quit()


func _report() -> void:
	print("SHOWCASE %d frames, slowest %.0f ms" % [_frames, _slowest * 1000.0])
	for c: Array in _checks:
		print("  [%s] %s  %s" % ["ok" if c[1] else "FAIL", c[0], c[2]])


func _check(label: String, ok: bool, detail := "") -> void:
	_checks.append([label, ok, detail])


## Waits until this many seconds after the start of the round.
func _until(second: float) -> void:
	while _elapsed() < second:
		await get_tree().process_frame


func _elapsed() -> float:
	return (Time.get_ticks_msec() - _started) / 1000.0


## Runs `act` every physics tick until the given second, or until it returns true.
func _fly_until(second: float, act: Callable) -> void:
	_app.controller.enabled = false
	_app.controller.waiting_for_throttle = false
	while _elapsed() < second:
		if act.call() == true:
			return
		_show_sticks()
		await get_tree().physics_frame


## The OSD shows the pilot's sticks; here the pilot is AutoPilot.
func _show_sticks() -> void:
	var drone: Drone = _app.drone
	var hover := drone.config.hover_throttle()
	var throttle := drone._throttle
	RCInput.sticks[InputProfile.Channel.ROLL] = drone._roll
	RCInput.sticks[InputProfile.Channel.PITCH] = drone._pitch
	RCInput.sticks[InputProfile.Channel.YAW] = drone._yaw
	RCInput.sticks[InputProfile.Channel.THROTTLE] = throttle / hover - 1.0 if throttle < hover \
		else (throttle - hover) / (1.0 - hover)


func _add_students() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	for n: Array in [["Ayşe", 5, 91], ["Mert", 3, 76], ["Zeynep", 9, 97], ["Deniz", 7, 84], ["Kerem", 2, 68]]:
		ProfileManager.create(n[0])
		for i in n[1]:
			ProfileManager.record_lesson(TrainingManager.get_lessons()[i]["id"], n[2] - i, true, 40.0)
		for i in rng.randi_range(4, 11):
			ProfileManager.record_flight({"date": "2026-12-%02dT14:%02d:00" % [10 + i, i * 5], "activity": ["free", "lesson", "race"][i % 3],
				"map": EnvironmentManager.MAPS[i % 3], "duration": rng.randf_range(60, 260), "distance": rng.randf_range(400, 2600),
				"max_speed": rng.randf_range(9, 27), "average_speed": rng.randf_range(4, 9), "max_altitude": rng.randf_range(6, 32), "collisions": rng.randi_range(0, 4)})
	for p: Dictionary in ProfileManager.get_sorted():
		if p["name"] == "Pilot":
			ProfileManager.remove(p["id"])
		elif p["name"] == "Deniz":
			ProfileManager.select(p["id"])


func _tour() -> void:
	SettingsManager.set_value("map", "park")
	SettingsManager.set_value("weather", "clear")
	SettingsManager.set_value("drone", "freestyle")
	SettingsManager.set_value("race_laps", 1)
	await _app._enter_menu()
	_started = Time.get_ticks_msec()
	_measuring = true

	# 0-7 s: title screen, the highlight walks through the entries.
	await _until(2.5)
	for i in 4:
		_app.main_menu._buttons[MainMenu.ENTRIES[i]].grab_focus()
		await _until(3.0 + i * 0.9)

	# 7-17 s: workshop.
	_app._on_menu_chosen("WORKSHOP")
	await _until(8.6)
	_app.workshop_menu._tabs["micro"].grab_focus()
	_app.workshop_menu._select("micro")
	await _until(11.0)
	_app.workshop_menu._tabs["racing"].grab_focus()
	_app.workshop_menu._select("racing")
	await _until(12.8)
	var before: float = _app.drone.config.motor_max_thrust
	for i in 40:
		DroneLibrary.get_tuning("racing")["motor_thrust_g"] = 1750.0 + i * 12.0
		_app._apply_drone("racing")
		_app.workshop_menu._forms["racing"].refresh()
		if i % 8 == 0:
			_app.workshop_menu._show_estimate()
		await get_tree().process_frame
		await get_tree().process_frame
	_check("workshop changes the physics", _app.drone.config.motor_max_thrust > before)
	await _until(16.0)
	DroneLibrary.reset_tuning("racing")
	SettingsManager.set_value("drone", "freestyle")
	_app.workshop_menu.close()

	# 16-19 s: maps.
	_app._on_menu_chosen("MAPS")
	await _until(17.3)
	_app.map_menu._cards["hall"].grab_focus()
	await _until(19.0)
	_app.map_menu.hide()

	# 19-43 s: gate lesson in the hall.
	await _app.start_lesson(TrainingManager.get_lessons()[6])
	_pilot.setup(_app.drone)
	_pilot.top_speed = 5.0
	_pilot.acceleration = 6.0
	await _until(21.0)
	var training: TrainingManager = _app.training
	await _fly_until(46.0, _fly_lesson.bind(training))
	_check("gate lesson completed", _app.state == _app.State.RESULT, "step %d of %d" % [training.step_index + 1, training.get_step_count()])
	if _app.state != _app.State.RESULT:
		training._finish()
	await _until(maxf(_elapsed() + 2.5, 43.0))
	_app.result_screen.hide()

	# About 44-80 s: race against the opponent.
	for t in TrackData.list_all():
		if t.id == "industrial_yard":
			await _app.start_race(t)
	var race: RaceManager = _app.race
	_pilot.setup(_app.drone)
	_pilot.top_speed = 9.6
	_pilot.acceleration = 11.5
	_app.drone.model.flight.max_tilt = deg_to_rad(55)
	var race_start := _elapsed()
	var views := [[8.0, CameraManager.View.CHASE], [15.0, CameraManager.View.FPV], [23.0, CameraManager.View.CHASE]]
	await _fly_until(race_start + 42.0, func() -> bool:
		if _app.state != _app.State.FLYING:
			return true
		if not views.is_empty() and _elapsed() - race_start > views[0][0]:
			_app.camera.set_view(views.pop_front()[1])
		var i := race.get_next_gate()
		_pilot.fly_through(GateZone.get_center(race.track.gates[i].type, race.gates[i]), -race.gates[i].basis.z, 7.5)
		return false)
	_check("race completed", _app.state == _app.State.RESULT, "%d of %d gates, %d collisions, %.1f s" % [
		race.passed, race.gates.size() + 1, race.collisions, race.clock])
	await _until(_elapsed() + 2.6)
	_app.result_screen.hide()

	# Class overview.
	if _app.state == _app.State.RESULT:
		await _app._enter_menu()
	_app.main_menu.hide()
	_app.stats_menu.open()
	_app.stats_menu._show_section(3)
	await _until(_elapsed() + 2.6)
	_app.stats_menu.hide()

	# Track editor: one gate is added and turned.
	for t in TrackData.list_all():
		if t.id == "park_beginner":
			await _app.open_editor(t, t.map)
	await _until(_elapsed() + 1.2)
	_app.editor.select(1)
	_app.editor.add_gate(Vector3(-8, 0, -62))
	for i in 5:
		await _until(_elapsed() + 0.3)
		_app.editor.rotate_selected(15)
	_check("editor adds a gate", _app.editor.track.gates.size() == 7)
	await _until(_elapsed() + 0.8)
	_app._close_editor()

	# Rest of the round: sunset freestyle in the park.
	SettingsManager.set_value("weather", "sunset")
	await _app.start_free_flight()
	_pilot.setup(_app.drone)
	_pilot.top_speed = 17.0
	_pilot.acceleration = 15.0
	_app.drone.model.flight.max_tilt = deg_to_rad(58)
	_app.drone.set_armed(true)
	await _freestyle(LENGTH - 4.0)
	_check("freestyle flown without a crash", not _app.drone.is_crashed, "%d collisions, top %.0f km/h" % [
		_app.session.impact_count, _app.session.maximum_speed * 3.6])
	_measuring = false
	SettingsManager.set_value("weather", "sunset")
	await _app._enter_menu()
	await _until(LENGTH)


func _fly_lesson(training: TrainingManager) -> bool:
	if _app.state != _app.State.FLYING:
		return true
	var drone: Drone = _app.drone
	var step := training.get_step()
	match step["type"]:
		"arm":
			drone.set_armed(true)
		"altitude":
			_pilot.hold(training._start.origin + Vector3(0, 2.0, 0))
		"gate":
			var gate := training.get_step_gate()
			_pilot.fly_through(GateZone.get_center(step["gate"], gate), -gate.basis.z, 3.0)
		"land":
			var p := training.get_step_position()
			var height := drone.global_position.y - p.y
			var off := Vector2(drone.global_position.x - p.x, drone.global_position.z - p.z).length()
			if drone.grounded and off < 2.5:
				drone.set_armed(false)
			elif off > 0.8:
				_pilot.fly_to(p + Vector3(0, 1.4, 0))
			elif height > 0.0:
				_pilot.land()
	return false


## Sweeps over the park with rolls and flips in between.
func _freestyle(end: float) -> void:
	var drone: Drone = _app.drone
	var ground := func(x: float, y: float, z: float) -> Vector3:
		return Vector3(x, _app.environment.current.get_ground_height(x, z) + y, z)
	# [target, trick on arrival, camera view or -1]
	var route := [
		[ground.call(0, 5, -30), "", CameraManager.View.CHASE],
		[ground.call(6, 14, -62), "roll", -1],
		[ground.call(28, 12, -80), "flip", -1],
		[ground.call(66, 6.5, -56), "", CameraManager.View.FPV],
		["hangar", "", -1],
		[ground.call(40, 12, 12), "roll", CameraManager.View.CHASE],
		[ground.call(0, 10, -10), "flip", -1],
		[ground.call(-40, 9, -40), "roll", -1],
		[ground.call(-40, 8, -90), "", CameraManager.View.FPV],
		[ground.call(0, 6, -110), "", -1],
		[ground.call(10, 9, -50), "roll", CameraManager.View.CHASE],
		[ground.call(0, 6, -10), "", -1]]
	for leg: Array in route:
		if _elapsed() > end:
			return
		if leg[2] >= 0:
			_app.camera.set_view(leg[2])
		if leg[0] is String:
			await _through_hangar(end)
			continue
		var target: Vector3 = leg[0]
		await _fly_until(minf(end, _elapsed() + 9.0), func() -> bool:
			_pilot.fly_to(target, 13.0)
			return drone.global_position.distance_to(target) < 6.0)
		if leg[1] != "" and _elapsed() < end - 2.0:
			await _trick(leg[1])


func _through_hangar(end: float) -> void:
	var drone: Drone = _app.drone
	var building := Transform3D(Basis(Vector3.UP, deg_to_rad(20)), Vector3(62, _app.environment.current.get_ground_height(62, -30), -30))
	for z: float in [-19.0, 0.0, 18.0]:
		var p := building * Vector3(0, 3.6, z)
		await _fly_until(minf(end, _elapsed() + 6.0), func() -> bool:
			_pilot.fly_to(p, 7.0)
			return drone.global_position.distance_to(p) < 2.5)


## One full turn in ACRO: a short climb first, then level out in ANGLE.
func _trick(kind: String) -> void:
	var drone: Drone = _app.drone
	await _fly_until(_elapsed() + 0.35, func() -> bool:
		drone.set_sticks(0, 0, 0, 0.62)
		return false)
	drone.set_mode(FlightController.Mode.ACRO)
	var turned := [0.0]
	await _fly_until(_elapsed() + 1.5, func() -> bool:
		var axis := drone.global_basis.z if kind == "roll" else drone.global_basis.x
		turned[0] += absf(drone.angular_velocity.dot(axis)) / 240.0
		drone.set_sticks(0.95 if kind == "roll" else 0.0, 0.95 if kind == "flip" else 0.0, 0,
			0.30 if drone.global_basis.y.y > 0.0 else 0.08)
		return turned[0] > TAU * 0.93)
	drone.set_mode(FlightController.Mode.ANGLE)
	_app.drone.model.flight.max_tilt = deg_to_rad(58)
	await _fly_until(_elapsed() + 0.35, func() -> bool:
		drone.set_sticks(0, 0, 0, 0.5)
		return false)
