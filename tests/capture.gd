extends Node
## Drives the real application with injected input and saves screenshots.
##   godot --path . res://tests/capture.tscn -- <output folder> [shot ...]

var _app: Node
var _folder := ""


func _ready() -> void:
	SettingsManager.path = "user://capture_settings.json"
	SettingsManager.load_settings()
	SettingsManager.set_value("graphics_auto", false)
	SettingsManager.set_value("graphics_checked", true)
	ProfileManager.directory = "user://capture_profiles/"
	ProfileManager.reload()
	FlightRecording.user_dir = "user://capture_replays/"
	var args := OS.get_cmdline_user_args()
	_folder = args[0]
	var wanted := args.slice(1)
	# macOS stops drawing covered windows, and a screenshot would wait forever.
	get_window().always_on_top = true
	var started := Time.get_ticks_msec()
	_app = load("res://scenes/main/main.tscn").instantiate()
	add_child(_app)
	while _app.state == _app.State.LOADING:
		await get_tree().process_frame
	print("load time: %d ms" % (Time.get_ticks_msec() - started))
	for shot: String in ["menu", "settings", "screens", "flight", "chase", "inspect", "pause", "crash", "turtle", "places", "hall", "industrial", "weather", "lesson", "race", "editor", "pad", "perf", "drones", "missions", "maps", "lists", "cup", "moving", "speedrun", "replay", "reset"]:
		if wanted.is_empty() or shot in wanted:
			await call("_shot_" + shot)
	SettingsManager._save_queued = false
	DirAccess.remove_absolute(SettingsManager.path)
	for file in DirAccess.get_files_at(ProfileManager.directory):
		DirAccess.remove_absolute(ProfileManager.directory + file)
	DirAccess.remove_absolute(ProfileManager.directory)
	for replay in FlightRecording.list():
		FlightRecording.delete(replay["path"])
	DirAccess.remove_absolute(FlightRecording.user_dir)
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true).timeout


func _save(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_folder.path_join(shot_name + ".png"))
	print("saved ", shot_name)


func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _tap(code: Key) -> void:
	_key(code, true)
	await get_tree().process_frame
	await get_tree().process_frame
	_key(code, false)
	await get_tree().process_frame


func _hold(code: Key, seconds: float) -> void:
	_key(code, true)
	await _wait(seconds)
	_key(code, false)


## From the main menu into the air, using only the keyboard.
func _take_off() -> void:
	if _app.state != _app.State.MENU:
		_app._enter_menu()
	await _wait(0.4)
	await _tap(KEY_ENTER)
	await _wait(0.5)
	await _tap(KEY_SPACE)
	await _wait(0.3)
	await _hold(KEY_W, 1.2)


func _shot_menu() -> void:
	await _wait(1.0)
	await _save("menu")


func _shot_settings() -> void:
	_app._on_menu_chosen("SETTINGS")
	await _wait(0.4)
	await _save("settings_graphics")
	await _tap(KEY_ESCAPE)
	print("back in menu: ", _app.main_menu.visible)


## Every menu screen, with some sample data for the statistics.
func _shot_screens() -> void:
	for n: Array in [["Ayşe", 5, 88], ["Mert", 3, 71], ["Zeynep", 9, 94]]:
		ProfileManager.create(n[0])
		for i in n[1]:
			ProfileManager.record_lesson(TrainingManager.get_lessons()[i]["id"], n[2] - i * 2, true, 40.0)
		for i in 4:
			ProfileManager.record_flight({"date": Time.get_datetime_string_from_system(), "activity": ["free", "race", "lesson", "free"][i],
				"map": ["park", "industrial", "hall", "park"][i], "duration": 75.0 + i * 31, "distance": 900.0, "max_speed": 14.0 + i * 3,
				"average_speed": 7.5, "max_altitude": 12.0 + i, "collisions": i})
	ProfileManager.record_race({"track": "park_beginner", "track_name": "TRACK_PARK_BEGINNER", "track_builtin": true, "laps": 3, "best_lap": 31.42, "total_time": 98.1})
	for entry: String in ["ACADEMY", "RACE", "WORKSHOP", "MAPS", "STATS"]:
		_app._on_menu_chosen(entry)
		await _wait(0.7)
		await _save("screen_" + entry.to_lower())
		if entry == "STATS":
			for i in [1, 3]:
				_app.stats_menu._show_section(i)
				await _wait(0.2)
				await _save("screen_stats_%d" % i)
		if entry == "WORKSHOP":
			for id: String in ["micro", "speed"]:
				_app.workshop_menu._select(id)
				await _wait(0.4)
				await _save("workshop_" + id)
			_app.workshop_menu._select("freestyle")
		await _tap(KEY_ESCAPE)
		await _wait(0.2)
	_pad_axis(JOY_AXIS_RIGHT_X, 0.8)
	await _wait(0.2)
	RCInput.profile = InputProfile.load_file("res://data/input/gamepad_default.json")
	_app.main_menu.hide()
	_app.controller_menu.open()
	await _wait(0.4)
	await _save("screen_controller")
	_app.controller_menu._start_wizard()
	await _wait(0.2)
	await _save("screen_wizard")
	_app.controller_menu.close()
	_app.settings_menu.close()
	_pad_axis(JOY_AXIS_RIGHT_X, 0.0)
	RCInput.select_device(RCInput.KEYBOARD)


## Fixed camera positions in another map: [name, position, target].
func _views(map: String, views: Array) -> void:
	SettingsManager.set_value("map", map)
	await _app._enter_menu()
	_app.main_menu.hide()
	_app.camera.set_process(false)
	var camera: Camera3D = _app.camera._camera
	camera.h_offset = 0
	camera.fov = 65
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("only="))
	for view: Array in views:
		if not only.is_empty() and view[0] not in only[0].trim_prefix("only=").split(","):
			continue
		camera.look_at_from_position(view[1], view[2])
		await _wait(0.4)
		await _save(map + "_" + view[0])
	_app.camera.set_process(true)


## A real run on the timed straight, seen as the player sees it.
func _shot_speedrun() -> void:
	SettingsManager.set_value("map", "salt")
	SettingsManager.set_value("drone", "speed")
	_app.main_menu.hide()
	await _app.start_free_flight()
	_app.controller.enabled = false
	for i in 10:
		await get_tree().physics_frame
	_app.drone.set_armed(true)
	var left := ["entry", "passed"]
	var up := false
	while not left.is_empty() and _app.session.flight_time < 25.0:
		up = up or _app.drone.global_position.y > 2.5
		_app.drone.set_sticks(0, 1 if up else 0, 0, 1.0 if up else 0.6)
		await get_tree().physics_frame
		var z: float = _app.drone.global_position.z
		if (left[0] == "entry" and z < 60.0) or (left[0] == "passed" and z < -112.0):
			await _save("speedrun_" + left.pop_front())
	_app.end_flight()
	await _wait(0.4)
	await _save("speedrun_result")
	_app._leave_result()
	await _wait(0.3)
	_app.main_menu.hide()
	_app.map_menu.open()
	await _wait(0.3)
	await _save("speedrun_maps")
	_app.map_menu.hide()


func _shot_hall() -> void:
	await _views("hall", [["overview", Vector3(-30, 8.5, 20), Vector3(8, 1, -8)], ["start", Vector3(3, 2.2, 19), Vector3(-4, 1.8, 0)],
		["zone_c", Vector3(8, 3, 4), Vector3(22, 2.5, -10)]])


func _shot_industrial() -> void:
	await _views("industrial", [["overview", Vector3(-85, 48, 92), Vector3(5, 0, -8)], ["road", Vector3(3, 3, 52), Vector3(-2, 5, -20)],
		["frame", Vector3(-14, 9, 78), Vector3(-44, 7, 52)], ["warehouse", Vector3(-14, 4, -8), Vector3(-46, 4, -8)],
		["containers", Vector3(18, 4, 74), Vector3(34, 3, 56)], ["silos", Vector3(50, 9, -40), Vector3(24, 8, -66)]])


func _shot_weather() -> void:
	for id: String in ["overcast", "sunset", "mist"]:
		SettingsManager.set_value("weather", id)
		await _views("park", [["weather_" + id, Vector3(-30, 9, 34), Vector3(10, 4, -50)]])
	SettingsManager.set_value("weather", "clear")


func _pilot_for(seconds: float, act: Callable) -> void:
	_app.controller.enabled = false
	var until := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < until:
		act.call()
		await get_tree().physics_frame


func _shot_lesson() -> void:
	await _app.start_lesson(TrainingManager.get_lessons()[6])
	await _wait(0.3)
	await _save("lesson_start")
	_app.drone.set_armed(true)
	var pilot := AutoPilot.new()
	pilot.setup(_app.drone)
	pilot.top_speed = 3.0
	await _pilot_for(4.0, func() -> void: pilot.fly_to(_app.training._start.origin + Vector3(0, 2, -1.5)))
	await _save("lesson_gate")
	_app.training._finish()
	await _wait(0.5)
	await _save("lesson_result")
	print("lesson result state: ", _app.state == _app.State.RESULT)
	_app._leave_result()


func _shot_race() -> void:
	for t in TrackData.list_all():
		if t.id == "industrial_yard":
			await _app.start_race(t)
	await _wait(1.0)
	await _save("race_countdown")
	await _wait(2.6)
	var race: RaceManager = _app.race
	var pilot := AutoPilot.new()
	pilot.setup(_app.drone)
	var fly := func() -> void:
		var i := race.get_next_gate()
		pilot.fly_through(GateZone.get_center(race.track.gates[i].type, race.gates[i]), -race.gates[i].basis.z, 5.0)
	await _pilot_for(4.5, fly)
	await _save("race_flying")
	_app.pause()
	await _wait(0.3)
	_app.end_flight()
	await _wait(0.5)
	await _save("race_summary")
	_app._leave_result()


func _shot_editor() -> void:
	_app.main_menu.hide()
	for t in TrackData.list_all():
		if t.id == "park_beginner":
			await _app.open_editor(t, t.map)
	await _wait(0.4)
	_app.editor.select(2)
	await _wait(0.2)
	await _save("editor")
	_app.editor_panel.test_requested.emit(_app.editor.track)
	await _wait(0.6)
	print("editor test runs race: ", _app.activity, " ", _app.race.state == RaceManager.State.COUNTDOWN)
	_app.pause()
	_app.end_flight()
	await _wait(0.4)
	print("back in editor: ", _app.state == _app.State.EDITOR)
	_app.editor_panel.exit_requested.emit()
	await _wait(0.3)
	print("race menu after editor: ", _app.race_menu.visible)
	_app.race_menu.close()


func _shot_flight() -> void:
	await _take_off()
	print("flying: state=%d armed=%s altitude=%.1f" % [_app.state, _app.drone.armed, _app.session.altitude])
	await _save("flight_fpv")
	_key(KEY_UP, true)
	_key(KEY_RIGHT, true)
	await _wait(0.9)
	await _save("flight_turn")
	_key(KEY_UP, false)
	_key(KEY_RIGHT, false)


func _shot_chase() -> void:
	await _take_off()
	await _tap(KEY_C)
	_key(KEY_UP, true)
	await _wait(1.4)
	await _save("chase")
	_key(KEY_UP, false)


func _shot_inspect() -> void:
	await _take_off()
	_app.camera.set_view(CameraManager.View.INSPECT)
	await _wait(0.5)
	await _save("inspect")


func _shot_pause() -> void:
	await _take_off()
	await _tap(KEY_ESCAPE)
	await _wait(0.4)
	var frozen: Vector3 = _app.drone.global_position
	await _wait(0.3)
	print("pause freezes drone: ", frozen == _app.drone.global_position)
	await _save("pause")
	await _tap(KEY_ESCAPE)
	print("resumed: ", _app.state == _app.State.FLYING and not get_tree().paused)


func _shot_crash() -> void:
	await _take_off()
	await _tap(KEY_SPACE)
	var deadline := Time.get_ticks_msec() + 6000
	while not _app.drone.is_crashed and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	await _wait(0.8)
	print("crashed=%s armed=%s" % [_app.drone.is_crashed, _app.drone.armed])
	await _save("crash")
	await _tap(KEY_R)
	await _wait(0.3)
	print("reset altitude %.2f crashed=%s" % [_app.session.altitude, _app.drone.is_crashed])


## Drops the drone on its back and rolls it over with the arrow key of the roll stick, then with yaw.
func _shot_turtle() -> void:
	await _take_off()
	await _tap(KEY_SPACE)
	for key: Key in [KEY_RIGHT, KEY_A]:
		var place: Vector3 = _app.drone.global_position
		_app.drone.set_armed(false)
		_app.drone._teleport(Transform3D(Basis(Vector3.BACK, PI), Vector3(place.x, _app.environment.current.get_ground_height(place.x, place.z) + 0.6, place.z)))
		await _wait(1.6)
		# From outside for the roll, through the camera of the drone for the yaw.
		if (key == KEY_RIGHT) == (_app.camera.view == CameraManager.View.FPV):
			_app.camera.view = CameraManager.View.INSPECT if key == KEY_A else CameraManager.View.FPV
			_app.camera.next_view()
		_app.camera.snap()
		await _wait(0.6)
		var name := "turtle_%s_" % ("roll" if key == KEY_RIGHT else "yaw")
		await _save(name + "0")
		_key(key, true)
		for i in 5:
			await _wait(0.09)
			await _save(name + str(i + 1))
		await _wait(0.6)
		_key(key, false)
		await _wait(0.5)
		await _save(name + "6")
		print("%s: upright %.2f, armed=%s" % [name, _app.drone.global_basis.y.y, _app.drone.armed])


func _pad_axis(axis: JoyAxis, value: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)


func _pad_tap(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		await _wait(0.08)


## The whole flow using injected gamepad events only.
func _shot_pad() -> void:
	if _app.state != _app.State.MENU:
		_app._enter_menu()
	await _wait(0.4)
	await _pad_tap(JOY_BUTTON_A)
	await _wait(0.3)
	# With no physical pad attached the device is unknown; use the gamepad profile.
	RCInput.profile = InputProfile.load_file("res://data/input/gamepad_default.json")
	print("pad: started=%s armed too early=%s" % [_app.state == _app.State.FLYING, _app.drone.armed])
	await _pad_tap(JOY_BUTTON_A)
	_pad_axis(JOY_AXIS_LEFT_Y, -0.55)
	await _wait(1.0)
	_pad_axis(JOY_AXIS_LEFT_Y, 0.0)
	print("pad: armed=%s altitude=%.1f" % [_app.drone.armed, _app.session.altitude])
	await _pad_tap(JOY_BUTTON_B)
	_pad_axis(JOY_AXIS_RIGHT_X, 1.0)
	await _wait(0.35)
	var rate: float = -(_app.drone.global_basis.transposed() * _app.drone.angular_velocity).z
	print("pad: ACRO=%s roll rate=%.0f deg/s" % [_app.drone.model.flight.mode == 0, rad_to_deg(rate)])
	_pad_axis(JOY_AXIS_RIGHT_X, 0.0)
	await _pad_tap(JOY_BUTTON_Y)
	await _pad_tap(JOY_BUTTON_START)
	print("pad: view=%d paused=%s" % [_app.camera.view, get_tree().paused])
	await _pad_tap(JOY_BUTTON_A)
	print("pad: resumed=%s still armed=%s" % [_app.state == _app.State.FLYING, _app.drone.armed])
	await _pad_tap(JOY_BUTTON_BACK)
	await _wait(0.2)
	print("pad: reset altitude=%.2f" % _app.session.altitude)


## Fixed viewpoints around the park.
func _shot_places() -> void:
	SettingsManager.set_value("map", "park")
	await _app._enter_menu()
	_app.main_menu.hide()
	_app.camera.set_process(false)
	var camera: Camera3D = _app.camera._camera
	camera.fov = 60
	camera.h_offset = 0
	for view: Array in [
			["overview", Vector3(-70, 38, 70), Vector3(10, 0, -50)],
			["clubhouse", Vector3(-12, 5, 20), Vector3(-34, 3, 20)],
			["hangar", Vector3(74, 4, 2), Vector3(62, 4, -30)],
			["tower", Vector3(-44, 7, -72), Vector3(-62, 8, -86)],
			["gates", Vector3(-4, 2.2, -8), Vector3(8, 2.2, -50)],
			["grass", Vector3(-20, 1.2, 40), Vector3(-34, 1.5, 60)]]:
		var ground: float = _app.environment.current.get_ground_height(view[1].x, view[1].z)
		camera.global_position = view[1] + Vector3.UP * ground
		var target_ground: float = _app.environment.current.get_ground_height(view[2].x, view[2].z)
		camera.look_at(view[2] + Vector3.UP * target_ground)
		await _wait(0.4)
		await _save("place_" + view[0])
	_app.camera.set_process(true)


## Frame cost at each quality level, flying low over the field, with a picture of each.
func _shot_perf() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _take_off()
	var viewport := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for level in range(GraphicsQuality.VERY_LOW, 4):
		SettingsManager.set_value("graphics_quality", level)
		await _wait(0.5)
		var frames := 0
		var gpu := 0.0
		var physics := 0.0
		var start := Time.get_ticks_usec()
		while Time.get_ticks_usec() - start < 1_500_000:
			await get_tree().process_frame
			frames += 1
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
			physics += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		print("  video memory %.0f MB, textures %.0f MB, main memory %.0f MB" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1e6, Performance.get_monitor(Performance.MEMORY_STATIC) / 1e6])
		print("quality %d: %.0f FPS, GPU %.2f ms, worst physics step %.3f ms, %d draw calls, %.2f M triangles, window %s" % [
			level, frames / 1.5, gpu / frames, physics / frames * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, get_window().size])
		await _save("quality_%d" % level)


## Every drone in the workshop.
func _shot_drones() -> void:
	_app._on_menu_chosen("WORKSHOP")
	await _wait(0.5)
	for id: String in DroneLibrary.PRESETS:
		_app.workshop_menu._select(id)
		await _wait(0.35)
		await _save("drone_" + id)
	_app.workshop_menu.close()


## The reset button of the workshop: nothing to undo, something to undo, question.
func _shot_reset() -> void:
	DroneLibrary.user_dir = "user://capture_drones/"
	DroneLibrary.forget("freestyle")
	_app._on_menu_chosen("WORKSHOP")
	await _wait(0.4)
	await _save("reset_off")
	DroneLibrary.get_tuning("freestyle")["dry_mass_g"] = 600.0
	_app.workshop_menu._changed()
	_app.workshop_menu._show_current()
	await _wait(0.4)
	await _save("reset_on")
	_app.workshop_menu._reset.pressed.emit()
	await _wait(0.4)
	await _save("reset_question")
	_app.workshop_menu._confirm.hide()
	_app.workshop_menu._reset_drone()
	_app.workshop_menu.close()
	DirAccess.remove_absolute(DroneLibrary.user_dir)


## The mission menu, then every mission in flight, flown by the test's pilot.
func _shot_missions() -> void:
	_app._on_menu_chosen("MISSIONS")
	await _wait(0.4)
	await _save("mission_menu")
	_app.mission_menu.hide()
	var maps := {"tricks": "stadium", "balloons": "city", "rings": "canyon", "delivery": "harbour", "rescue": "mountain", "inspection": "industrial", "landing": "hall",
		"chase": "campus", "speed": "industrial", "fire": "industrial", "survey": "park", "pylons": "campus", "limbo": "stadium", "drawing": "airfield"}
	var player: Node = (load("res://tests/suite_missions.gd") as GDScript).new()
	player._camera = _app.camera
	for m in Missions.LIST:
		var id: String = m["id"]
		var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return a.begins_with("only="))
		if not only.is_empty() and id not in only[0].trim_prefix("only=").split(","):
			continue
		await _app.start_mission(id, maps[id], 4)
		player._pilot.setup(_app.drone)
		player._pilot.top_speed = 8.0
		_app.drone.set_armed(true)
		var seconds := 5.0
		for a in OS.get_cmdline_user_args():
			if a.begins_with("for="):
				seconds = float(a.trim_prefix("for="))
		await _pilot_for(seconds, func() -> void: player._play(_app.mission, _app.drone))
		await _save("mission_" + id)
	player.free()
	_app.end_flight()
	await _wait(0.4)
	await _save("mission_summary")
	_app._leave_result()


## Fixed views of the maps named in "views:" arguments, for example views:canyon,city.
func _shot_maps() -> void:
	var list := {
		"canyon": [["overview", Vector3(70, 62, 120), Vector3(-30, 8, 0)], ["bridge", Vector3(6, 5, 92), Vector3(-6, 16, 40)], ["mine", Vector3(26, 7, -44), Vector3(56, 7, -80)],
			["arch", Vector3(12, 5, 142), Vector3(9, 7, 100)], ["oasis", Vector3(-100, 5, 26), Vector3(-120, 3, -6)], ["rim", Vector3(-46, 33, 60), Vector3(20, 10, -60)]],
		"mountain": [["overview", Vector3(70, 58, 130), Vector3(-10, 14, -40)], ["slope", Vector3(4, 14, 66), Vector3(-6, 20, -60)], ["lift", Vector3(-34, 16, 60), Vector3(-48, 22, -10)],
			["village", Vector3(20, 9, 60), Vector3(56, 3, 66)], ["lake", Vector3(66, 20, -10), Vector3(100, 10, -46)], ["station", Vector3(-30, 8, 74), Vector3(-46, 5, 100)]],
		"salt": [["overview", Vector3(-46, 16, 190), Vector3(4, 5, 60)], ["start", Vector3(5, 2.4, 978), Vector3(0, 2.6, 900)], ["camp", Vector3(-44, 12, 1000), Vector3(4, 1, 945)],
			["trap", Vector3(3, 3.0, 128), Vector3(0, 4.2, 60)], ["screen", Vector3(2, 5, -96), Vector3(-22, 6.5, -160)], ["run", Vector3(0.5, 1.6, 560), Vector3(0, 1.9, 480)],
			["high", Vector3(-150, 120, 560), Vector3(0, 0, 0)], ["stand", Vector3(12, 5, 60), Vector3(40, 3, 10)]],
		"cosb": [["photo1", Vector3(40.5, 2.6, 113), Vector3(9, 5.6, 78)], ["photo2", Vector3(-21, 2.2, 105), Vector3(4, 5.6, 82)], ["photo3", Vector3(15, 13, -45.5), Vector3(-6, 1.0, -86)],
			["photo4", Vector3(21, 12.5, -45.5), Vector3(24, 3.0, -92)], ["overview", Vector3(-90, 95, 170), Vector3(-6, 0, 0)], ["video1", Vector3(-2, 150, 128), Vector3(-4, 0, 34)], ["video2", Vector3(-8, 120, -128), Vector3(-6, 0, -22)], ["halls", Vector3(-62, 20, -36), Vector3(-26, 5, 4)], ["bust", Vector3(9.3, 2.4, 97.0), Vector3(11.2, 2.0, 92.4)], ["bustface", Vector3(9.9, 3.15, 93.9), Vector3(10.6, 2.95, 92.4)], ["bustside", Vector3(12.3, 3.2, 93.6), Vector3(10.6, 2.9, 92.4)], ["k001", Vector3(-11.7, 44, 138), Vector3(-11.0, 6, 72)], ["k010", Vector3(-52, 14, 118), Vector3(-14, 6, 84)], ["k014", Vector3(-10, 6.2, 109), Vector3(-6.5, 6.6, 83)], ["k016", Vector3(-72, 27, 2), Vector3(-36, 4, 5)], ["k017", Vector3(-60, 24, -54), Vector3(-16, 1, -46)], ["k008", Vector3(-44, 17.5, 92), Vector3(-12, 12, 84)], ["canopy", Vector3(-16, 17, 108), Vector3(3, 8, 86)], ["sign", Vector3(-9, 3, 98), Vector3(7, 5, 84)], ["alley", Vector3(-3, 5, 30), Vector3(-2, 5, 62)], ["east", Vector3(41, 6, 70), Vector3(33, 5, -20)]],
		"farm": [["overview", Vector3(-70, 44, 76), Vector3(20, 4, -40)], ["barn", Vector3(-8, 4, -2), Vector3(-40, 4, -12)], ["sunflowers", Vector3(30, 4, 62), Vector3(48, 2, 20)],
			["mills", Vector3(40, 10, -36), Vector3(84, 14, -66)], ["turbines", Vector3(-40, 20, -80), Vector3(-60, 34, -150)], ["house", Vector3(-6, 5, 40), Vector3(-34, 4, 34)]],
		"airfield": [["overview", Vector3(-70, 52, 110), Vector3(40, 0, 0)], ["runway", Vector3(3, 4, 150), Vector3(0, 3, 0)], ["jet", Vector3(26, 6, 48), Vector3(62, 5, 24)],
			["planes", Vector3(34, 4, -22), Vector3(58, 2, -58)], ["tower", Vector3(60, 5, -14), Vector3(92, 12, -4)], ["hangars", Vector3(56, 7, -44), Vector3(100, 4, -60)]],
		"ancient": [["overview", Vector3(80, 52, 70), Vector3(-10, 0, -40)], ["street", Vector3(0, 3, 40), Vector3(0, 4, -40)], ["temple", Vector3(-26, 7, -14), Vector3(-52, 6, -46)],
			["theatre", Vector3(46, 14, -40), Vector3(62, 2, 2)], ["aqueduct", Vector3(-20, 9, -64), Vector3(20, 9, -110)], ["gateway", Vector3(8, 4, -44), Vector3(0, 6, -70)]],
		"city": [["overview", Vector3(120, 95, 130), Vector3(-10, 10, -20)], ["street", Vector3(26, 3, 60), Vector3(28, 8, -20)], ["gate", Vector3(4, 6, -18), Vector3(0, 14, -60)],
			["site", Vector3(26, 12, -24), Vector3(60, 12, -60)], ["park", Vector3(-16, 7, 22), Vector3(6, 3, -10)], ["bridge", Vector3(-84, 9, -4), Vector3(-66, 18, -40)]],
		"harbour": [["overview", Vector3(-100, 60, -110), Vector3(10, 0, 20)], ["cranes", Vector3(88, 7, 10), Vector3(-10, 14, -10)], ["ship", Vector3(60, 12, -62), Vector3(-6, 6, -28)],
			["maze", Vector3(-84, 4, 36), Vector3(0, 5, 37)], ["lighthouse", Vector3(-88, 9, -66), Vector3(-120, 10, -96)], ["pier", Vector3(82, 6, -66), Vector3(112, 0, -38)]],
		"campus": [["overview", Vector3(70, 52, 96), Vector3(-6, 0, -10)], ["school", Vector3(-14, 8, 6), Vector3(4, 5, -50)], ["court", Vector3(16, 5, 30), Vector3(42, 2, 12)],
			["parking", Vector3(20, 8, 76), Vector3(54, 1, 54)], ["field", Vector3(-16, 7, 50), Vector3(-48, 1, 24)], ["back", Vector3(-30, 7, -84), Vector3(2, 4, -50)]],
		"garage": [["overview", Vector3(-31, 3.4, 20), Vector3(10, 0.4, -8)], ["lane", Vector3(-26, 1.8, 13), Vector3(20, 1.6, 12)], ["shaft", Vector3(-6.5, 11.5, 5), Vector3(4, 0, -3)],
			["ramp", Vector3(27, 2.4, 14), Vector3(34, 2.2, -10)]],
		"park": [["overview", Vector3(-70, 34, 60), Vector3(10, 0, -50)]],
		"industrial": [["overview", Vector3(-85, 48, 92), Vector3(5, 0, -8)]],
		"hall": [["overview", Vector3(-30, 8.5, 20), Vector3(8, 1, -8)]],
		"stadium": [["overview", Vector3(74, 46, 78), Vector3(0, 0, 0)], ["field", Vector3(-22, 3, 24), Vector3(20, 3, 14)], ["stands", Vector3(-10, 4, 4), Vector3(14, 5, 44)],
			["screen", Vector3(12, 6, 30), Vector3(0, 9, -60)], ["paddock", Vector3(-46, 9, 96), Vector3(10, 2, 72)], ["tower", Vector3(-20, 3, 30), Vector3(-38, 15, 60)]],
	}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("weather:"):
			SettingsManager.set_value("weather", a.trim_prefix("weather:"))
		if a.begins_with("views:"):
			for id in a.trim_prefix("views:").split(","):
				await _views(id, list[id])
				# Cost of the first view, the widest one.
				var viewport := get_viewport().get_viewport_rid()
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
				RenderingServer.viewport_set_measure_render_time(viewport, true)
				(_app.camera._camera as Camera3D).look_at_from_position(list[id][0][1], list[id][0][2])
				_app.camera.set_process(false)
				await _wait(0.3)
				var frames := 0
				var gpu := 0.0
				var start := Time.get_ticks_usec()
				while Time.get_ticks_usec() - start < 700_000:
					await get_tree().process_frame
					frames += 1
					gpu += RenderingServer.viewport_get_measured_render_time_gpu(viewport)
				print("cost %s: %.0f FPS, GPU %.2f ms, %d draw calls, %.2f M triangles, video memory %.0f MB" % [id, frames / 0.7, gpu / frames,
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6,
					Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6])
				_app.camera.set_process(true)


## The menus that grow with the content: maps, missions, races.
func _shot_lists() -> void:
	for item: Array in [["MAPS", _app.map_menu], ["MISSIONS", _app.mission_menu], ["RACE", _app.race_menu], ["STATS", _app.stats_menu]]:
		_app._on_menu_chosen(item[0])
		await _wait(0.4)
		await _save("list_" + (item[0] as String).to_lower())
		item[1].hide()


## A cup race that ends at once, to see the standings.
func _shot_cup() -> void:
	_app.main_menu.hide()
	_app.race_menu.cup_requested.emit("rookie")
	while _app.race.state != RaceManager.State.RUNNING:
		await get_tree().process_frame
	await _wait(4.0)
	await _save("cup_race")
	for i in 4:
		_app.race.lap_times = PackedFloat32Array([31.0, 30.2])
		_app.race._finish()
		await _wait(0.4)
		await _save("cup_%d" % (i + 1))
		if i < 3:
			_app.result_screen.next_requested.emit()
			while _app.race.state != RaceManager.State.RUNNING:
				await get_tree().process_frame
	_app._leave_result()


## Traffic, boats, trains and birds, and a race on a drawn track.
func _shot_moving() -> void:
	await _views("city", [["traffic", Vector3(-84, 4, 40), Vector3(-83, 1, -10)], ["traffic2", Vector3(-60, 12, 100), Vector3(-90, 0, 70)]])
	await _views("harbour", [["boats", Vector3(20, 8, -56), Vector3(-10, 0, -100)]])
	await _views("canyon", [["train", Vector3(8, 31, 62), Vector3(-10, 27, 50)]])
	await _views("park", [["birds", Vector3(-20, 14, 10), Vector3(-20, 30, -60)]])
	await _app.start_random_race("harbour", 7, true)
	await _wait(1.2)
	await _save("random_harbour")
	_app.race.stop()
	await _app._enter_menu()


## A flight, its result, and every camera of the replay.
func _shot_replay() -> void:
	SettingsManager.set_value("graphics_quality", 2)
	await _take_off()
	await _hold(KEY_UP, 1.6)
	_key(KEY_UP, true)
	await _hold(KEY_D, 1.3)
	await _hold(KEY_RIGHT, 0.8)
	_key(KEY_UP, false)
	await _hold(KEY_W, 0.6)
	await _wait(0.8)
	await _tap(KEY_ESCAPE)
	_app.end_flight()
	await _wait(0.5)
	await _save("replay_result")
	_app.result_screen.replay_requested.emit()
	var player: ReplayPlayer = _app.player
	for moment: float in [2.5, 4.5, 6.5]:
		player.seek(moment)
		player.set_playing(true)
		await _wait(0.25)
		await _save("replay_tv_%d" % int(moment * 10))
	for view: Array in [["fpv", ReplayPlayer.View.FPV], ["chase", ReplayPlayer.View.CHASE], ["top", ReplayPlayer.View.TOP], ["orbit", ReplayPlayer.View.ORBIT]]:
		player.set_view(view[1])
		player.seek(6.0)
		player.set_playing(true)
		await _wait(0.4)
		await _save("replay_" + view[0])
	_app.replay_panel._save_replay()
	await _wait(0.2)
	_app.replay_panel.exit_requested.emit()
	await _wait(0.4)
	_app.result_screen.menu_requested.emit()
	await _wait(0.4)
	_app._on_menu_chosen("STATS")
	_app.stats_menu.show_replays()
	await _wait(0.4)
	await _save("replay_list")
	_app.stats_menu.close()
	_app._on_menu_chosen("SETTINGS")
	await _wait(0.4)
	await _save("replay_settings")
	_app.settings_menu.close()
