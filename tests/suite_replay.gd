extends TestSuite
## Recording a flight, playing it back, filming it, and the way there in the app.


func run() -> void:
	var part := ""
	for a in arguments:
		if a.begins_with("part="):
			part = a.trim_prefix("part=")
	if part in ["", "data"]:
		_quality_levels()
		_performance_guard()
		await _recording()
	if part in ["", "film"]:
		for map: String in ["park", "hall", "garage", "cosb"]:
			await _film(map)
	if part in ["", "app"]:
		await _app_flow()


## Very low counts as -1; as an index that would mean the last entry, ultra.
func _quality_levels() -> void:
	var values := [10, 11, 12, 13, 14]
	_check("each quality level picks its own value", range(-1, 4).map(func(l: int) -> int: return GraphicsQuality.pick(values, l)) == values)
	_check("levels outside the range are held at its ends", GraphicsQuality.pick(values, 9) == 14 and GraphicsQuality.pick(values, -5) == 10)
	var viewport := SubViewport.new()
	add_child(viewport)
	var before := 0.0
	for level in range(-1, 3):
		GraphicsQuality.apply(viewport, level)
		_check("quality %d is not coarser than the one below" % level, viewport.scaling_3d_scale >= before)
		before = viewport.scaling_3d_scale
	viewport.queue_free()
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	for map in EnvironmentManager.MAPS:
		manager.load_map(map)
		for level: int in [3, -1, 0, -1]:
			manager.current.apply_quality(level)
		var lights := manager.current.find_children("*", "DirectionalLight3D", true, false)
		if manager.current is OutdoorEnvironment:
			var env := manager.current as OutdoorEnvironment
			_check(map + ": very low has neither shadows nor grass", not lights[0].shadow_enabled and not env.terrain.is_grass_shown())
			env.apply_quality(2)
			_check(map + ": shadows return with a higher level", lights[0].shadow_enabled)
	manager.queue_free()


## Weak computers get a fitting quality, strong ones and own choices stay.
func _performance_guard() -> void:
	var integrated := RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	_check("graphics in the processor start on low", PerformanceGuard.suggest(integrated, "Intel", 2) == 0 and PerformanceGuard.suggest(integrated, "AMD", 2) == 0)
	_check("Apple and separate cards keep high", PerformanceGuard.suggest(integrated, "Apple", 2) == 2 and PerformanceGuard.suggest(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "NVIDIA", 2) == 2)
	var guard := PerformanceGuard.new()
	add_child(guard)
	guard.set_process(false)
	var seen := []
	guard.lowered.connect(func(level: int) -> void: seen.append(level))
	var fly := func(rate: float, seconds: float) -> void:
		for i in int(rate * seconds):
			guard.judge(1.0 / rate)
	SettingsManager.set_value("graphics_quality", 2)
	fly.call(60.0, 30.0)
	_check("a fluid flight changes nothing", seen.is_empty())
	guard.judge(2.0)
	fly.call(25.0, 5.0)
	_check("a short stutter changes nothing", seen.is_empty(), str(seen))
	fly.call(25.0, 60.0)
	_check("lasting stutter goes down step by step, to very low at most", seen == [1, 0, -1] and SettingsManager.get_value("graphics_quality") == -1, str(seen))
	seen.clear()
	SettingsManager.set_value("graphics_quality", 3)
	SettingsManager.set_value("graphics_auto", false)
	fly.call(10.0, 60.0)
	_check("a level chosen by the user stays", seen.is_empty() and SettingsManager.get_value("graphics_quality") == 3)
	SettingsManager.set_value("graphics_auto", true)
	SettingsManager.set_value("graphics_quality", 2)
	guard.queue_free()
	# Godot computes the light of the sky again every frame if its shader uses TIME.
	var code := (load("res://shaders/sky.gdshader") as Shader).code
	var lines := Array(code.split("\n")).filter(func(l: String) -> bool: return not l.strip_edges().begins_with("//"))
	_check("the sky shader does not use TIME", not "TIME" in " ".join(lines).replace("cloud_time", ""))


## A short flight with turns, a jump back to the start and a crash.
func _fly(recorder: FlightRecorder, log: Array) -> FlightRecording:
	var ground := _add_ground()
	var d := await _spawn(6.0)
	recorder.track(d)
	add_child(recorder)
	recorder.begin()
	d.set_mode(FlightController.Mode.ANGLE)
	await _ticks(720)          # three seconds on the ground: only the end is kept
	d.reset_to(Transform3D(Basis.IDENTITY, Vector3(0, 6, 0)))
	await _ticks(2)
	d.set_armed(true)
	var note := func(count: int) -> void:
		for i in count:
			await get_tree().physics_frame
			log.append([recorder.recording.get_length() if recorder.recording != null else 0.0, d.global_position, d.global_basis.get_rotation_quaternion(), recorder._tick % 6])
	d.set_sticks(0.4, 0.8, 0.3, d.get_hover_throttle() * 1.12)
	await note.call(480)
	d.reset_to(Transform3D(Basis.IDENTITY, Vector3(40, 20, 0)))
	await _ticks(3)
	d.set_armed(true)
	d.set_sticks(0, 0, 0, d.get_hover_throttle())
	await note.call(240)
	d.set_armed(false)
	await _ticks(700)
	var r := recorder.finish({"map": "park", "drone": "freestyle", "tuning": DroneLibrary.get_tuning("freestyle").duplicate(), "title": "Deneme ğüşİ",
		"gates": [["square", Transform3D(Basis.IDENTITY, Vector3(3, 0, -10))]], "default_gates": false, "ground": 0.0})
	ground.queue_free()
	return r


func _recording() -> void:
	var idle := FlightRecorder.new()
	var parked := await _spawn(6.0)
	idle.track(parked)
	add_child(idle)
	idle.begin()
	await _ticks(200)
	_check("without a take-off there is nothing to replay", idle.finish({}) == null)
	idle.queue_free()

	var log := []
	var recorder := FlightRecorder.new()
	var r := await _fly(recorder, log)
	_check("a flight is recorded", r != null and r.get_count() > 200, str(r.get_count()))
	var first_armed := 0
	while not r.at(first_armed * FlightRecording.STEP).armed:
		first_armed += 1
	_check("waiting on the ground is cut to a second and a half", first_armed <= FlightRecorder.LEAD_IN + 1, str(first_armed))
	var worst := 0.0
	var worst_turn := 0.0
	for entry: Array in log:
		# Notes taken on the tick of a sample can be compared with it directly.
		if entry[3] == 0 and entry[0] > 0.0:
			var s := r.at(entry[0])
			worst = maxf(worst, s.position.distance_to(entry[1]))
			worst_turn = maxf(worst_turn, s.attitude.angle_to(entry[2]))
	_check("the replay goes through the real places", worst < 0.15 and worst_turn < 0.06, "%.4f m, %.4f rad" % [worst, worst_turn])
	var jumps := range(r.get_count()).filter(func(i: int) -> bool: return r.is_cut(i))
	_check("being put back is marked as a cut", jumps.size() >= 1, str(jumps))
	var cut: int = jumps[-1]
	var held := r.at((cut - 0.3) * FlightRecording.STEP).position
	_check("nothing flies across a cut", held.distance_to(r.get_position(cut - 1)) < 0.01 and r.get_speed(cut - 1) < 60.0)
	_check("the crash is recorded with its moment", r.impacts.size() >= 1 and r.impacts[-1][0] > 0.0 and r.impacts[-1][0] <= r.get_length())
	_check("reading beyond both ends is safe", r.at(-5.0).position == r.get_position(0) and r.at(9999.0).position == r.get_position(r.get_count() - 1))

	_check("a replay can be saved", r.save() and r.path != "")
	var listed := FlightRecording.list()
	_check("it appears in the list", listed.size() == 1 and listed[0]["info"]["title"] == "Deneme ğüşİ" and absf(listed[0]["length"] - r.get_length()) < 0.001)
	var back := FlightRecording.load_file(r.path)
	_check("it loads unchanged", back != null and back.samples == r.samples and str(back.impacts) == str(r.impacts) and str(back.info) == str(r.info))
	var bytes := FileAccess.get_file_as_bytes(r.path)
	print("  info: %.0f KB per minute" % (bytes.size() / 1024.0 / r.get_length() * 60.0))
	var broken := FlightRecording.user_dir + "replay_1.fpvr"
	for damage: PackedByteArray in [PackedByteArray(), "not a replay at all".to_utf8_buffer()]:
		var f := FileAccess.open(broken, FileAccess.WRITE)
		f.store_buffer(damage)
		f.close()
		_check("a damaged file is refused and not listed", FlightRecording.load_file(broken) == null and FlightRecording.list().size() == 1)
	for case: Array in [["samples of the wrong size", PackedFloat32Array([1, 2, 3])], ["values that are no numbers", _filled(NAN)], ["places far outside the world", _filled(1e30)]]:
		var bad := FlightRecording.new()
		bad.info = {"map": "park", "drone": "freestyle"}
		bad.samples = case[1]
		bad.save()
		_check(case[0] + " are refused", FlightRecording.load_file(bad.path) == null)
		FlightRecording.delete(bad.path)
	FlightRecording.delete("user://settings.json")
	FlightRecording.delete(broken)
	FlightRecording.delete(r.path)
	_check("a deleted replay is gone", FlightRecording.list().is_empty())

	var t := ReplayPlayer.clean_tuning("freestyle", {"prop_blades": 99, "frame": "../x", "dry_mass_g": -4, "motor_rpm": INF, "prop_front": "nothing", "camera_tilt": 500, "junk": 1})
	var usual: Dictionary = DroneLibrary.get_preset("freestyle")["tuning"]
	_check("impossible values from a file are replaced", t["prop_blades"] == usual["prop_blades"] and t["frame"] == usual["frame"] and t["dry_mass_g"] == usual["dry_mass_g"]
		and t["motor_rpm"] == usual["motor_rpm"] and t["prop_front"] == usual["prop_front"] and t["camera_tilt"] == 90.0 and not t.has("junk"))

	var long := FlightRecording.new()
	for i in 200:
		long.add(Vector3(i, 0, 0), Quaternion.IDENTITY, [0, 0, 0, 0], [0, 0, 0, 0], true, false)
	long.impacts = [[1.0, 0.5], [4.0, 0.7]]
	long.drop_first(80)
	_check("a long flight loses its beginning, not its timing", long.get_count() == 120 and long.get_position(0).x == 80.0 and long.impacts.size() == 1 and absf(long.impacts[0][0] - 2.0) < 1e-6)
	recorder.queue_free()


func _filled(value: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(FlightRecording.FIELDS * 4)
	a.fill(value)
	return a


## A made-up flight around the start of a map, filmed by every camera.
func _film(map: String) -> void:
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	manager.load_map(map)
	await _ticks(3)
	var env := manager.current
	var start := env.get_spawn()
	var small := env.is_indoor()
	var r := FlightRecording.new()
	r.info = {"map": map, "drone": "freestyle", "ground": start.origin.y, "default_gates": true, "gates": [["arch", start.translated_local(Vector3(0, 0, -6))], ["nonsense", 3], 5]}
	var radius := 2.5 if small else 24.0
	for i in 40 * 24:
		var a := i * (0.02 if small else 0.012)
		var p := start * Vector3(radius * sin(a), 0, radius * (cos(a) - 1.0))
		p.y = maxf(start.origin.y, env.get_ground_height(p.x, p.z)) + (1.0 + 0.3 * sin(a * 3.0) if small else 5.0 + 3.0 * sin(a * 2.0))
		r.add(p, Quaternion(Vector3.UP, a), [0.5, 0.5, 0.5, 0.5], [0, 0, 0, 0.4], true, i == 600)
	r.impacts = [[2.0, 0.5]]
	var real := await _spawn(500.0)
	var visual := DroneVisual.new()
	add_child(visual)
	visual.setup(real)
	var camera := CameraManager.new()
	camera.drone = real
	add_child(camera)
	AudioManager.camera = camera
	AudioManager.environment = manager
	var player := ReplayPlayer.new()
	add_child(player)
	var gates_before := env.default_gates.visible
	player.open(r, env, visual, camera)
	_check(map + ": the replay starts by itself with the TV camera", player.playing and player.view == ReplayPlayer.View.TV and player._film.current)
	_check(map + ": gates of the flight stand, rubbish is skipped", player._gates.get_child_count() == 1)
	await _ticks(20)
	_check(map + ": time runs", player.time > 0.05)
	_near(map + ": the drone reports the speed of the flight", player.drone.get_speed(), player.state.velocity.length(), 0.01)
	_check(map + ": the drone is where the recording says", player.drone.global_position.distance_to(player.state.position) < 0.001 and visual.global_position.distance_to(player.state.position) < 0.3)
	player.set_playing(false)
	await _ticks(2)
	var stopped := player.time
	await _ticks(10)
	_check(map + ": pause holds the picture", player.time == stopped and visual.pace == 0.0 and AudioManager.pace == 0.0)

	# The TV camera must always show the drone, large enough, mostly unobstructed.
	var in_picture := 0
	var clear := 0
	var total := 0
	var smallest := 1.0
	var space := env.get_world_3d().direct_space_state
	for k in 96:
		player.seek(player.length * k / 96.0)
		player._film_beside(0.01)
		var at := player.drone.global_position
		var eye := player._film.global_position
		var angle := rad_to_deg((-player._film.global_basis.z).angle_to(at - eye))
		total += 1
		in_picture += int(angle < player._film.fov * 0.45)
		clear += int(space.intersect_ray(PhysicsRayQueryParameters3D.create(at, eye, 1)).is_empty())
		smallest = minf(smallest, 0.3 / (2.0 * at.distance_to(eye) * tan(deg_to_rad(player._film.fov) * 0.5)))
	_check(map + ": the TV camera always has the drone in the picture", in_picture == total, "%d of %d" % [in_picture, total])
	_check(map + ": the view is rarely blocked", clear >= total * 0.8, "%d of %d" % [clear, total])
	_check(map + ": the drone is large enough to see", smallest > 0.025, "%.1f%% of the picture height" % (smallest * 100.0))
	player.seek(9.0)
	player._film_beside(0.01)
	var place := player._film.global_position
	player.seek(1.0)
	player._film_beside(0.01)
	player.seek(9.0)
	player._film_beside(0.01)
	_check(map + ": the same moment is filmed from the same place", place == player._film.global_position)

	for view: ReplayPlayer.View in ReplayPlayer.View.values():
		player.set_view(view)
		await _ticks(4)
		var active := get_viewport().get_camera_3d()
		var wanted: Camera3D = player._film if view in [ReplayPlayer.View.TV, ReplayPlayer.View.TOP] else camera._camera
		_check("%s: camera %s is on" % [map, ReplayPlayer.View.keys()[view]], active == wanted and active.global_position.is_finite())
		if view != ReplayPlayer.View.FPV:
			_check("%s: camera %s looks at the drone" % [map, ReplayPlayer.View.keys()[view]],
				rad_to_deg((-active.global_basis.z).angle_to(player.drone.global_position - active.global_position)) < active.fov * 0.5)
	player.set_view(ReplayPlayer.View.TV)
	player.set_speed(4.0)
	player.seek(player.length - 0.3)
	player.set_playing(true)
	await _ticks(60)
	_check(map + ": stops at the end", not player.playing and player.time == player.length)
	player.set_playing(true)
	_check(map + ": play at the end starts again", player.playing and player.time < 0.1)
	player.close()
	_check(map + ": closing restores what it changed", visual.pace == 1.0 and camera.pace == 1.0 and AudioManager.pace == 1.0 and visual.magnify == 1.0
		and env.default_gates.visible == gates_before and player._gates.get_child_count() == 0)
	AudioManager.drone = null
	visual.queue_free()
	camera.queue_free()
	player.queue_free()
	manager.queue_free()
	await _ticks(2)


func _key(code: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _ticks(3)


## Through the real application: fly, watch, save, leave, and open it again.
func _app_flow() -> void:
	SettingsManager.set_value("map", "park")
	var app: Node = load("res://scenes/main/main.tscn").instantiate()
	add_child(app)
	while app.state == app.State.LOADING:
		await get_tree().process_frame
	await _hop(app, "")
	_check("the result offers the replay", app.state == app.State.RESULT and app.result_screen._replay.visible)
	app.result_screen._replay.pressed.emit()
	await _ticks(10)
	var player: ReplayPlayer = app.player
	_check("the replay opens", app.state == app.State.REPLAY and app.replay_panel.visible and player.playing and not app.result_screen.visible)
	_check("model, camera and sound follow the replay", app.visual.drone == player.drone and app.camera.drone == player.drone and AudioManager.drone == player.drone)
	await _key(KEY_SPACE)
	_check("the space bar pauses and does not arm the drone", not player.playing and not app.drone.armed)
	var before := player.time
	await _key(KEY_RIGHT)
	_near("the arrow key jumps ahead (s)", player.time - before, minf(ReplayPanel.JUMP, player.length - before), 0.01)
	await _key(KEY_DOWN)
	_near("the down key slows the replay", player.speed, 0.5, 1e-6)
	await _key(KEY_C)
	_check("C changes the camera", player.view == ReplayPlayer.View.FPV)
	await _key(KEY_H)
	_check("H hides the panel", not app.replay_panel._bar.visible)
	await _key(KEY_H)
	app.replay_panel._save.pressed.emit()
	_check("saving works once", FlightRecording.list().size() == 1 and app.replay_panel._save.disabled)
	await _key(KEY_ESCAPE)
	_check("Esc returns to the result", app.state == app.State.RESULT and app.result_screen.visible and not app.replay_panel.visible)
	_check("model, camera and sound are back on the real drone", app.visual.drone == app.drone and app.camera.drone == app.drone and AudioManager.drone == app.drone
		and app.motion.drone == app.drone and not app.drone.freeze)
	app.result_screen.menu_requested.emit()
	await _ticks(10)
	_check("nothing is recorded in the menu", app.state == app.State.MENU and app.recorder.recording == null)

	# From the statistics, while another map is chosen.
	SettingsManager.set_value("map", "hall")
	await app._enter_menu()
	app._on_menu_chosen("STATS")
	app.stats_menu.show_replays()
	await _ticks(3)
	var watch: Array = app.stats_menu._page.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.text == tr("REPLAY_WATCH"))
	_check("the statistics list the replay", watch.size() == 1)
	watch[0].pressed.emit()
	await _ticks(20)
	_check("a saved replay opens on its own map", app.state == app.State.REPLAY and app.environment.current_id == "park" and app.replay_panel._save.disabled)
	app.replay_panel.exit_requested.emit()
	await _ticks(20)
	_check("and returns to the statistics", app.state == app.State.MENU and app.stats_menu.visible and app.environment.current_id == "hall" and not app.main_menu.visible)
	app.stats_menu.close()

	await _reset_button(app)

	# A race: its gates stand in the replay, and it can be flown again afterwards.
	var track: TrackData = TrackData.list_all().filter(func(t: TrackData) -> bool: return t.builtin and t.map == "park")[0]
	app.start_race(track)
	await _ticks(5)
	_check("a race is recorded", app.recorder.recording != null)
	await _ticks(1000)
	app.drone.set_sticks(0, 0, 0, 0.6)
	app.session.flight_time = 5.0
	app.end_flight()
	await _ticks(5)
	app.result_screen._replay.pressed.emit()
	await _ticks(5)
	_check("the gates of the race stand in the replay", player._gates.get_child_count() == track.gates.size() and not app.environment.current.default_gates.visible)
	app.replay_panel.exit_requested.emit()
	await _ticks(5)
	app.result_screen.retry_requested.emit()
	await _ticks(10)
	_check("the race can be flown again", app.state == app.State.FLYING and app.race.gates.size() == track.gates.size() and app.camera._camera.current)
	app.pause()
	app.end_flight()
	await _ticks(5)
	app.queue_free()
	await _ticks(3)


## The workshop button that returns a drone to how it came.
func _reset_button(app: Node) -> void:
	SettingsManager.set_value("drone", "freestyle")
	app._on_menu_chosen("WORKSHOP")
	await _ticks(3)
	var menu: WorkshopMenu = app.workshop_menu
	var original := str(DroneLibrary.get_tuning("freestyle"))
	var weight: float = app.drone.config.mass
	for id in DroneLibrary.PRESETS:
		_check(id + ": untouched counts as original", not DroneLibrary.is_changed(id))
	_check("the reset button is off for an untouched drone", menu._reset.disabled)
	DroneLibrary.get_tuning("freestyle")["dry_mass_g"] = 900.0
	DroneLibrary.get_tuning("freestyle")["prop_front"] = "blue"
	menu._changed()
	DroneLibrary.get_tuning("racing")["rate_roll"] = 300.0
	DroneLibrary.save_tuning("racing")
	_check("it wakes up after a change", not menu._reset.disabled and app.drone.config.mass > weight * 1.2)
	menu._reset.pressed.emit()
	_check("it asks first", menu._confirm.visible and "%" not in menu._confirm.dialog_text and DroneLibrary.is_changed("freestyle"))
	menu._confirm.hide()
	menu._confirm.confirmed.emit()
	await _ticks(2)
	_check("everything is back as it came", str(DroneLibrary.get_tuning("freestyle")) == original and is_equal_approx(app.drone.config.mass, weight) and menu._reset.disabled)
	_check("the saved changes are gone too", not FileAccess.file_exists(DroneLibrary.user_dir + "freestyle.json"))
	_check("other drones keep their changes", DroneLibrary.is_changed("racing"))
	DroneLibrary.reset_tuning("racing")
	menu.close()
	await _ticks(3)


## Free flight: up, forward, and the end from the pause menu.
func _hop(app: Node, map: String) -> void:
	app.main_menu.hide()
	app.start_free_flight(map)
	await _ticks(10)
	app.drone.set_armed(true)
	app.controller.enabled = false
	app.drone.set_sticks(0, 0.4, 0, app.drone.get_hover_throttle() * 1.15)
	await _ticks(1100)
	app.pause()
	app.end_flight()
	await _ticks(5)
