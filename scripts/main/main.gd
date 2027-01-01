extends Node
## Application root: owns the world, the screens and the current activity.

enum State { LOADING, MENU, FLYING, PAUSED, RESULT, EDITOR, REPLAY }

## Shorter flights are not worth a summary or a history entry.
const MIN_RECORDED_TIME := 3.0

var state := State.LOADING
var activity := "free"              # free, lesson, race, mission

var world := Node3D.new()
var environment := EnvironmentManager.new()
var drone: Drone
var visual := DroneVisual.new()
var controller := DroneController.new()
var camera := CameraManager.new()
var session := FlightSession.new()
var training := TrainingManager.new()
var race := RaceManager.new()
var editor := TrackEditor.new()
var map_editor := MapEditor.new()
var mission: MissionMode
var recorder := FlightRecorder.new()
var player := ReplayPlayer.new()
var motion := MotionEffect.new()
var guard := PerformanceGuard.new()
var link := VideoLink.new()
var room := LanRoom.new()          # race with the other computers of the class
var updater := Updater.new()

var hud := HUD.new()
var main_menu := MainMenu.new()
var settings_menu := SettingsMenu.new()
var controller_menu := ControllerMenu.new()
var workshop_menu := WorkshopMenu.new()
var map_menu := MapMenu.new()
var academy_menu := AcademyMenu.new()
var race_menu := RaceMenu.new()
var mission_menu := MissionMenu.new()
var stats_menu := StatsMenu.new()
var result_screen := ResultScreen.new()
var pause_menu := PauseMenu.new()
var editor_panel := EditorPanel.new()
var design_menu := DesignMenu.new()
var drone_designer := DroneDesigner.new()
var map_editor_panel := MapEditorPanel.new()
var replay_panel := ReplayPanel.new()
var lan_menu := LanMenu.new()
var standings_screen := StandingsScreen.new()
var update_screen := UpdateScreen.new()

var _loading: CanvasLayer
var _testing_from_editor := false
var _tested_map := ""             # own map flown from the map designer
var _edited_track: TrackData
var _mission_map := ""
var _mission_seed := 0
var _cup: Championship
var _room_plan := {}               # a race of the room that waits to be loaded
var _room_result: Array[Dictionary] = []   # of the last race of the room, until it was shown
var _room_notice := ""             # why the room closed while its result was on screen
var _last_flight: FlightRecording   # of the result on screen, null if there is none
var _intro_playing := false
var _update_offered := false       # once per start


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_loading = _build_loading_screen()
	add_child(_loading)
	await _loading_frames()
	_build_world()
	_build_interface()
	_enter_menu()
	_play_intro()
	_loading.hide()
	_look_for_update()


# --- construction ----------------------------------------------------------------

func _build_loading_screen() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 10
	var background := ColorRect.new()
	background.color = UIStyle.BACKGROUND
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(background)
	var text := UIStyle.label("LOADING", 30, UIStyle.MUTED)
	text.set_anchors_preset(Control.PRESET_CENTER)
	text.grow_horizontal = Control.GROW_DIRECTION_BOTH
	text.offset_top += 210
	text.offset_bottom += 210
	background.add_child(text)
	var logo := LogoMark.new()
	logo.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.add_child(logo)
	return layer


## Only for a person who starts the application, not for tests that build it.
func _play_intro() -> void:
	if get_tree().current_scene != self or DisplayServer.get_name() == "headless":
		return
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	var intro := Intro.new()
	intro.leaving.connect(func() -> void: UIStyle.appear(main_menu))
	intro.finished.connect(func() -> void:
		_intro_playing = false
		layer.queue_free())
	_intro_playing = true
	layer.add_child(intro)


# --- updates ---------------------------------------------------------------------

func _look_for_update() -> void:
	if get_tree().current_scene != self or not Updater.can_update():
		return
	if SettingsManager.get_value("updates") != "off":
		updater.check()
	# The version that was replaced needs a moment to close before it can be deleted.
	await get_tree().create_timer(5.0, true, false, true).timeout
	if not updater.is_busy() and updater.stage != Updater.Stage.READY:
		updater.clean_up()


## Only in the main menu, never over a flight or another screen.
func _offer_update() -> void:
	if _update_offered or updater.stage != Updater.Stage.AVAILABLE or SettingsManager.get_value("updates") == "off" \
			or state != State.MENU or not main_menu.visible or _intro_playing or _loading.visible:
		return
	_open_update_screen()
	# A version that did not start last time is not installed again and again without a question.
	if SettingsManager.get_value("updates") == "auto" and SettingsManager.get_value("update_tried") != updater.version:
		updater.install()


func _open_update_screen() -> void:
	_update_offered = true
	main_menu.hide()
	settings_menu.hide()
	update_screen.open()


func _restart_updated() -> void:
	SettingsManager.set_value("update_tried", updater.version)
	SettingsManager.save_now()
	if updater.swap():
		OS.set_restart_on_exit(true, OS.get_cmdline_args())
		get_tree().quit()


## Lets the loading screen reach the display before work blocks the main thread.
func _loading_frames() -> void:
	_loading.show()
	await get_tree().process_frame
	await get_tree().process_frame


func _build_world() -> void:
	world.process_mode = PROCESS_MODE_PAUSABLE
	add_child(world)
	PerformanceGuard.check_computer()
	GraphicsQuality.apply(get_viewport(), SettingsManager.get_value("graphics_quality"))
	world.add_child(environment)
	if not EnvironmentManager.has_map(SettingsManager.get_value("map")):
		SettingsManager.set_value("map", "park")
	if not DroneLibrary.has(SettingsManager.get_value("drone")):
		SettingsManager.set_value("drone", "freestyle")
	environment.load_map(SettingsManager.get_value("map"))
	drone = preload("res://scenes/drone/drone.tscn").instantiate()
	drone.can_flip_over = true
	world.add_child(drone)
	world.add_child(visual)
	visual.setup(drone)
	controller.drone = drone
	world.add_child(controller)
	camera.drone = drone
	world.add_child(camera)
	session.track(drone)
	world.add_child(session)
	recorder.track(drone)
	world.add_child(recorder)
	link.setup(drone)
	world.add_child(link)
	world.add_child(player)
	world.add_child(training)
	training.setup(drone)
	world.add_child(race)
	race.setup(drone, controller)
	add_child(room)
	add_child(updater)
	add_child(editor)
	add_child(map_editor)
	motion.drone = drone
	motion.camera = camera
	add_child(motion)
	add_child(guard)
	guard.lowered.connect(func(level: int) -> void:
		hud.show_message(tr("QUALITY_LOWERED") % tr(GraphicsQuality.pick(PerformanceGuard.LEVEL_NAMES, level)), 5.0))
	AudioManager.attach(drone, camera, environment)
	_apply_drone(SettingsManager.get_value("drone"))

	SettingsManager.changed.connect(_on_setting_changed)
	RCInput.flight_action.connect(_on_flight_action)
	RCInput.device_lost.connect(func(_name: String) -> void:
		if state == State.FLYING:
			pause()
			hud.show_message(tr("MSG_DEVICE_LOST"), 3.0))
	controller.arm_refused.connect(func(reason: String) -> void: hud.show_message(tr(reason)))
	training.step_completed.connect(func(_i: int) -> void: AudioManager.play("step"))
	training.finished.connect(_on_lesson_finished)
	training.message.connect(hud.show_message)
	training.fault_struck.connect(func() -> void: AudioManager.play("penalty"))
	training.demo_changed.connect(func(showing: bool) -> void:
		controller.locked = showing
		if not showing:
			camera.make_current()
			camera.snap())
	race.countdown_changed.connect(_on_countdown)
	race.gate_passed.connect(func(index: int) -> void:
		if race.shared:
			room.report_progress(race.passed)
		if index != 0:
			AudioManager.play("gate"))
	race.lap_completed.connect(func(time: float, best: bool) -> void:
		AudioManager.play("lap")
		hud.show_message(tr("RACE_LAP_BEST" if best else "RACE_LAP") % HUD.format_time(time), 2.5))
	race.penalty_added.connect(func(seconds: float) -> void:
		AudioManager.play("penalty")
		hud.show_message(tr("RACE_PENALTY") % roundi(seconds), 1.5))
	race.wrong_way.connect(func() -> void: hud.show_message(tr("RACE_WRONG_WAY"), 2.0))
	race.finished.connect(_on_race_finished)


func _build_interface() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	hud.drone = drone
	hud.controller = controller
	hud.session = session
	hud.camera = camera
	hud.link = link
	hud.room = room
	lan_menu.bind_room(room)
	settings_menu.bind_updater(updater)
	update_screen.bind_updater(updater)
	room.race_prepared.connect(func(plan: Dictionary) -> void: _room_plan = plan)
	room.race_started.connect(race.begin)
	room.race_ended.connect(_on_room_race_ended)
	room.changed.connect(_refresh_room_result)
	room.closed.connect(_on_room_closed)
	hud.training = training
	hud.race = race
	editor_panel.bind_editor(editor)
	map_editor_panel.bind_editor(map_editor)
	replay_panel.bind_player(player)
	for screen: Control in [hud, replay_panel, editor_panel, map_editor_panel, main_menu, pause_menu, map_menu, academy_menu, race_menu, lan_menu, mission_menu,
			workshop_menu, design_menu, drone_designer, stats_menu, result_screen, standings_screen, settings_menu, controller_menu, update_screen]:
		screen.hide()
		layer.add_child(screen)

	main_menu.chosen.connect(_on_menu_chosen)
	for screen: MenuScreen in [academy_menu, race_menu, mission_menu, workshop_menu, stats_menu, map_menu, design_menu]:
		screen.closed.connect(_enter_menu)
	map_menu.fly_requested.connect(func() -> void:
		map_menu.hide()
		start_free_flight())
	academy_menu.lesson_requested.connect(func(lesson: Dictionary) -> void:
		academy_menu.hide()
		start_lesson(lesson))
	race_menu.race_requested.connect(func(track: TrackData) -> void:
		race_menu.hide()
		start_race(track))
	mission_menu.mission_requested.connect(func(id: String, map: String) -> void:
		mission_menu.hide()
		start_mission(id, map))
	race_menu.random_requested.connect(func(map: String, daily: bool) -> void:
		race_menu.hide()
		start_random_race(map, TrackGenerator.get_daily_seed() if daily else randi(), daily))
	race_menu.lan_requested.connect(func() -> void:
		race_menu.hide()
		lan_menu.open())
	lan_menu.closed.connect(func() -> void:
		await _enter_menu()
		main_menu.hide()
		race_menu.open())
	race_menu.cup_requested.connect(func(cup: String) -> void:
		race_menu.hide()
		_cup = Championship.new(cup)
		start_race(_cup.get_track()))
	race_menu.editor_requested.connect(func(track: TrackData, map: String) -> void:
		race_menu.hide()
		open_editor(track, map))
	workshop_menu.drone_changed.connect(func() -> void: _apply_drone(SettingsManager.get_value("drone")))
	workshop_menu.design_requested.connect(func(id: String) -> void:
		workshop_menu.hide()
		_open_drone_designer(id))
	drone_designer.drone_changed.connect(func() -> void: _apply_drone(drone_designer.id))
	drone_designer.closed.connect(_open_design_menu)
	design_menu.drone_edit_requested.connect(func(id: String) -> void:
		design_menu.hide()
		_open_drone_designer(id))
	design_menu.map_edit_requested.connect(func(id: String) -> void:
		design_menu.hide()
		open_map_editor(MapDesign.load_design(id)))
	design_menu.map_create_requested.connect(func(template: String) -> void:
		design_menu.hide()
		open_map_editor(MapDesign.create_from(template)))
	design_menu.fly_requested.connect(func(map: String, own_drone: String) -> void:
		design_menu.hide()
		if map != "":
			SettingsManager.set_value("map", map)
		else:
			SettingsManager.set_value("drone", own_drone)
		start_free_flight())
	map_editor_panel.exit_requested.connect(func() -> void:
		_close_map_editor()
		_open_design_menu())
	map_editor_panel.test_requested.connect(func() -> void:
		_tested_map = map_editor.design["id"]
		_close_map_editor()
		start_free_flight(_tested_map))
	settings_menu.closed.connect(_on_settings_closed)
	settings_menu.update_requested.connect(func() -> void:
		if state == State.MENU:
			_open_update_screen())
	update_screen.closed.connect(main_menu.show)
	update_screen.restart_requested.connect(_restart_updated, CONNECT_DEFERRED)
	settings_menu.camera_tilt_changed.connect(func() -> void:
		if activity != "lesson" or state == State.MENU:
			camera.set_tilt(DroneLibrary.get_tuning(SettingsManager.get_value("drone"))["camera_tilt"]))
	settings_menu.controller_setup_requested.connect(func() -> void:
		settings_menu.hide()
		controller_menu.open())
	controller_menu.closed.connect(settings_menu.open)
	pause_menu.resume_requested.connect(resume)
	pause_menu.settings_requested.connect(func() -> void:
		pause_menu.hide()
		settings_menu.open())
	pause_menu.end_requested.connect(end_flight)
	pause_menu.reset_requested.connect(func() -> void:
		resume()
		_restart_activity())
	result_screen.retry_requested.connect(func() -> void:
		result_screen.hide()
		_start_again())
	result_screen.next_requested.connect(func() -> void:
		result_screen.hide()
		if _cup != null:
			start_race(_cup.get_track())
			return
		start_lesson(TrainingManager.get_next(training.lesson)))
	result_screen.menu_requested.connect(_leave_result)
	standings_screen.leave_requested.connect(_leave_standings)
	result_screen.replay_requested.connect(_replay_last_flight)
	stats_menu.replay_requested.connect(_replay_saved)
	replay_panel.exit_requested.connect(_close_replay)
	editor_panel.exit_requested.connect(func() -> void:
		_close_editor()
		await _enter_menu()
		main_menu.hide()
		race_menu.open())
	editor_panel.test_requested.connect(func(track: TrackData) -> void:
		_testing_from_editor = true
		_close_editor()
		start_race(track))
	editor_panel.track_opened.connect(func(track: TrackData) -> void: open_editor(track, track.map))


func _on_menu_chosen(entry: String) -> void:
	main_menu.hide()
	match entry:
		"FREE_FLIGHT": start_free_flight()
		"ACADEMY": academy_menu.open()
		"RACE": race_menu.open()
		"MISSIONS": mission_menu.open()
		"WORKSHOP":
			camera.set_orbit_offset(0.17, 1.3)
			workshop_menu.open()
		"DESIGN": design_menu.open()
		"MAPS": map_menu.open()
		"STATS": stats_menu.open()
		"SETTINGS": settings_menu.open()
		"QUIT": quit()


# --- activities --------------------------------------------------------------------

func start_free_flight(map := "") -> void:
	await _prepare(map if map != "" else str(SettingsManager.get_value("map")), true)
	activity = "free"
	_apply_drone(SettingsManager.get_value("drone"))
	drone.set_mode(SettingsManager.get_value("flight_mode"))
	_begin_flying()
	_start_speed_course()


## On a map with a timed straight, free flight measures every pass.
func _start_speed_course() -> void:
	var course := environment.current.speed_course
	hud.course = course
	if course == null:
		return
	course.start(drone)
	environment.current.refresh_record()
	if course.passed.get_connections().size() > 1:
		return
	course.entered.connect(func() -> void: AudioManager.play("beep"))
	course.passed.connect(func(speed: float, record: bool, valid: bool) -> void:
		AudioManager.play("success" if record else "lap")
		hud.show_message(tr("COURSE_WINDY" if not valid else ("COURSE_RECORD" if record else "COURSE_PASS")) % roundi(speed * 3.6), 3.5))


func start_lesson(lesson: Dictionary) -> void:
	await _prepare(lesson["map"], false)
	activity = "lesson"
	_apply_drone(lesson["drone"])
	drone.set_mode(FlightController.Mode.ACRO if lesson["mode"] == "acro" else FlightController.Mode.ANGLE)
	_begin_flying()
	training.start(lesson, environment.current)


func start_race(track: TrackData) -> void:
	await _prepare(track.map, false)
	activity = "race"
	_apply_drone(SettingsManager.get_value("drone"))
	drone.set_mode(SettingsManager.get_value("flight_mode"))
	_begin_flying()
	if _cup != null:
		race.start(track, environment.current, Championship.LAPS, Championship.RIVALS, SettingsManager.get_value("race_level"), SettingsManager.get_value("race_ghost"))
		hud.show_message(tr("CUP_RACE") % [tr(Championship.name_key(_cup.id)), _cup.index + 1, _cup.get_race_count()], 3.0)
		session.restart(environment.current.get_ground_height(track.start_position.x, track.start_position.y))
		return
	race.start(track, environment.current, SettingsManager.get_value("race_laps"), SettingsManager.get_value("race_rivals"),
		SettingsManager.get_value("race_level"), SettingsManager.get_value("race_ghost"))
	session.restart(environment.current.get_ground_height(track.start_position.x, track.start_position.y))


## A race of the room. The map is loaded first; the room starts the countdown when all are ready.
func start_room_race(plan: Dictionary) -> void:
	for screen: Control in [main_menu, lan_menu, result_screen, standings_screen]:
		screen.hide()
	_room_result.clear()
	_cup = null
	var track := TrackData.from_dict(plan["track"])
	track.builtin = plan["builtin"]
	track.title = plan["title"]
	if not track.builtin:
		track.id = ""              # it is not kept on this computer
	track.map = EnvironmentManager.get_chosen_version(track.map)
	await _prepare(track.map, false)
	environment.current.set_default_gates_enabled(false)
	# Free places on the grid are only known once the physics world has the map.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not room.is_open() or room.stage == LanRoom.Stage.LOBBY or room.get_own().slot < 0:
		_open_room_screen()
		return
	activity = "race"
	_apply_drone("racing" if plan["same_drone"] else str(SettingsManager.get_value("drone")), plan["same_drone"])
	drone.set_mode(SettingsManager.get_value("flight_mode"))
	_begin_flying()
	race.start_shared(track, environment.current, plan["laps"], room, plan["same_drone"])
	camera.snap()
	session.restart(environment.current.get_ground_height(track.start_position.x, track.start_position.y))
	room.report_loaded()


func _open_room_screen() -> void:
	await _enter_menu(true)
	main_menu.hide()
	lan_menu.open()
	if not _room_result.is_empty():
		_show_standings()          # the race ended on the way here


## A track drawn for this race only; the track of the day is the same for everyone.
func start_random_race(map: String, seed_value: int, daily := false) -> void:
	await _prepare(map, false)
	environment.current.set_default_gates_enabled(false)
	# The search for free places needs the physics world to know the map.
	await get_tree().physics_frame
	await get_tree().physics_frame
	var track := TrackGenerator.new().generate(environment.current, map, seed_value)
	if track == null:
		environment.current.set_default_gates_enabled(true)
		await _enter_menu()
		main_menu.hide()
		race_menu.open()
		return
	track.title = tr("TRACK_DAILY" if daily else "TRACK_RANDOM")
	start_race(track)


## Same seed on a retry, so a mission can be practised.
func start_mission(id: String, map: String, seed_value := -1) -> void:
	await _prepare(map, false)
	activity = "mission"
	_mission_map = map
	_mission_seed = seed_value if seed_value >= 0 else randi() % 100000
	_apply_drone(SettingsManager.get_value("drone") if SettingsManager.get_value("mission_own_drone") else Missions.get_info(id)["drone"])
	drone.set_mode(SettingsManager.get_value("flight_mode"))
	_begin_flying()
	environment.current.set_default_gates_enabled(id in ["tricks", "balloons", "chase"])
	# The search for free places needs the physics world to know the new map.
	await get_tree().physics_frame
	await get_tree().physics_frame
	mission = Missions.create(id, SettingsManager.get_value("mission_level"))
	world.add_child(mission)
	mission.message.connect(hud.show_message)
	mission.sound.connect(func(name: String) -> void: AudioManager.play(name))
	mission.finished.connect(_on_mission_finished)
	mission.begin(drone, environment.current, camera, _mission_seed)
	hud.mission = mission


func _stop_mission() -> void:
	if is_instance_valid(mission):
		hud.mission = null
		mission.queue_free()
		mission = null
		environment.current.set_default_gates_enabled(true)


func _stop_speed_course() -> void:
	hud.course = null
	if environment.current != null and environment.current.speed_course != null:
		environment.current.speed_course.stop()


## Loads the map if needed and clears whatever ran before.
func _prepare(map: String, conditions: bool) -> void:
	training.stop()
	race.stop()
	_stop_mission()
	_stop_speed_course()
	environment.use_conditions = conditions
	if environment.current_id != map:
		await _loading_frames()
		environment.load_map(map)
		_loading.hide()
	environment.refresh_conditions()


func _begin_flying() -> void:
	state = State.FLYING
	get_tree().paused = false
	hud.activity = activity
	hud.show()
	camera.auto_orbit = false
	camera.make_current()
	camera.set_view(CameraManager.View.FPV)
	controller.locked = false
	controller.enabled = true
	_place_at_spawn()
	session.restart(environment.current.get_spawn().origin.y)
	recorder.begin()
	link.begin(environment.current)
	_update_link()
	_update_mouse()


## Lessons have a fault of their own for the picture and are flown without this one.
func _update_link() -> void:
	link.active = SettingsManager.get_value("video_loss") and state in [State.FLYING, State.PAUSED] and activity != "lesson"


func _place_at_spawn() -> void:
	drone.reset_to(environment.current.get_spawn())
	controller.waiting_for_throttle = false
	camera.snap()


## The reset key: back to the start, but a race restarts completely.
func reset_flight() -> void:
	if race.shared:
		race.respawn()             # everybody started together, there is no second start
		camera.snap()
	elif activity == "race":
		race.restart()
		recorder.begin()
		session.restart(session.ground_level)
		camera.snap()
	else:
		_place_at_spawn()


func _restart_activity() -> void:
	if activity in ["lesson", "mission"]:
		_start_again()
	else:
		reset_flight()


func _start_again() -> void:
	match activity:
		"lesson": start_lesson(training.lesson)
		"race": start_race(race.track)
		"mission": start_mission(mission.id, _mission_map, _mission_seed)
		_: start_free_flight(_tested_map)


func pause() -> void:
	state = State.PAUSED
	# The others fly on, so a shared race goes on without the hands of the pilot.
	get_tree().paused = not race.shared
	controller.enabled = not race.shared
	pause_menu.configure("room" if race.shared else activity)
	pause_menu.open()
	_update_mouse()


func resume() -> void:
	state = State.FLYING
	controller.enabled = true
	pause_menu.hide()
	get_tree().paused = false
	_update_mouse()


## Leaves a flight before its natural end and shows what was flown.
func end_flight() -> void:
	pause_menu.hide()
	var recorded := _record_flight()
	if race.shared:
		race.stop()                # first, or the end of the race would show its result
		room.report_gone()
		_open_room_screen()
	elif _testing_from_editor:
		_return_to_editor()
	elif _tested_map != "":
		_return_to_map_editor()
	elif recorded:
		_show_flight_summary()
	else:
		_enter_menu()


func _record_flight() -> bool:
	if session.flight_time < MIN_RECORDED_TIME:
		return false
	ProfileManager.record_flight(session.get_summary(activity, environment.current_id, drone.config.id))
	return true


## Shared resources live in static caches, which outlive the scene tree.
func _exit_tree() -> void:
	SurfaceLibrary.clear()
	PropBatch.clear()
	TreeFactory.clear()
	UIStyle.clear()
	DroneVisual.clear()
	GlassPane.clear()


func quit() -> void:
	SettingsManager.save_now()
	get_tree().quit()


# --- results ------------------------------------------------------------------------

func _flight_rows() -> Array:
	return [
		["STATS_TIME", HUD.format_duration(session.flight_time)],
		["STATS_DISTANCE", "%d m" % roundi(session.distance)],
		["STATS_MAX_SPEED", "%d km/h" % roundi(session.maximum_speed * 3.6)],
		["STATS_AVG_SPEED", "%d km/h" % roundi(session.get_average_speed() * 3.6)],
		["STATS_MAX_ALTITUDE", "%.1f m" % session.maximum_altitude],
		["STATS_COLLISIONS", str(session.impact_count)]]


## Results of the timed straight, if it was flown.
func _speed_rows() -> Array:
	var course: SpeedCourse = hud.course
	if course == null or course.passes == 0:
		return []
	var rows := [["COURSE_ROW_PASS", "%d km/h" % roundi(course.last * 3.6)]]
	if course.get_two_way() > 0.0:
		rows.append(["COURSE_ROW_TWO_WAY", "%d km/h" % roundi(course.get_two_way() * 3.6)])
	rows.append(["COURSE_ROW_RECORD", "%d km/h" % roundi(ProfileManager.get_best_speed(drone.config.id) * 3.6)])
	return rows


func _enter_result() -> void:
	state = State.RESULT
	_last_flight = recorder.finish(_describe_flight())
	result_screen.can_replay = _last_flight != null
	get_tree().paused = false
	link.active = false
	controller.enabled = false
	controller.locked = false
	hud.hide()
	camera.set_view(CameraManager.View.CHASE)
	_update_mouse()


func _show_flight_summary() -> void:
	_cup = null
	var checkpoints := []
	if activity == "race":
		checkpoints = [["RESULT_CHECKPOINTS", "%d / %d" % [race.passed, race.gates.size() * race.laps + 1]]]
	var speed_rows := _speed_rows()
	_enter_result()
	drone.set_armed(false)
	training.stop()
	race.stop()
	_stop_mission()
	_stop_speed_course()
	activity = "free" if activity == "mission" else activity
	result_screen.present(tr("RESULT_FLIGHT"), HUD.format_duration(session.flight_time), "", speed_rows + _flight_rows() + checkpoints)


func _on_lesson_finished(result: Dictionary) -> void:
	_record_flight()
	var better := ProfileManager.record_lesson(result["lesson"], result["score"], result["passed"], result["time"])
	AudioManager.play("success" if result["passed"] else "penalty")
	_enter_result()
	var rows := [["RESULT_TIME", HUD.format_time(result["time"])], ["STATS_COLLISIONS", str(result["collisions"])]]
	if result["accuracy"] >= 0:
		rows.append(["RESULT_ACCURACY", "%d%%" % result["accuracy"]])
	if session.flight_time > 1.0:
		rows.append_array([["STATS_MAX_SPEED", "%d km/h" % roundi(session.maximum_speed * 3.6)],
			["STATS_MAX_ALTITUDE", "%.1f m" % session.maximum_altitude]])
	var remark := tr("RESULT_PASSED") if result["passed"] else tr("RESULT_FAILED") % TrainingManager.PASS_SCORE
	if better and result["passed"]:
		remark += "  " + tr("RESULT_NEW_BEST")
	var has_next: bool = result["passed"] and not TrainingManager.get_next(training.lesson).is_empty()
	result_screen.present(TrainingManager.localized(training.lesson["title"]), tr("RESULT_SCORE") % result["score"],
		remark, rows, result["stars"], has_next)


func _on_mission_finished(result: Dictionary) -> void:
	_record_flight()
	var better := ProfileManager.record_mission(result)
	AudioManager.play("success" if result["success"] else "penalty")
	_enter_result()
	drone.set_armed(false)
	var rows: Array = result["rows"] + [["RESULT_TIME", HUD.format_time(result["time"])], ["MISSION_LEVEL", "LEVEL_%d" % result["level"]],
		["STATS_COLLISIONS", str(session.impact_count)], ["STATS_MAX_SPEED", "%d km/h" % roundi(session.maximum_speed * 3.6)]]
	var remark := tr("MISSION_DONE") if result["success"] else tr("MISSION_FAILED")
	if better:
		remark += "  " + tr("RESULT_NEW_BEST")
	result_screen.present(tr(Missions.name_key(result["mission"])), tr("RESULT_SCORE") % result["score"], remark, rows)


func _on_race_finished(result: Dictionary) -> void:
	if race.shared:
		_finish_room_race(result)
		return
	_record_flight()
	# An unsaved editor track has no id, so there is nothing to file the time under.
	var news := {"lap": false, "total": false}
	if result["track"] != "":
		news = ProfileManager.record_race(result)
	AudioManager.play("success")
	_enter_result()
	if _cup != null:
		drone.set_armed(false)
		_show_cup(result["position"], result["order"])
		return
	var remark := ""
	if result["position"] > 0:
		remark = tr("RESULT_WON") if result["won"] else tr("RESULT_PLACE") % [result["position"], race.opponents.size() + 1]
	if news["total"]:
		remark += ("  " if remark != "" else "") + tr("RESULT_NEW_RECORD")
	var rows := [["RESULT_BEST_LAP", HUD.format_time(result["best_lap"]) + ("  ★" if news["lap"] else "")]]
	for i in result["lap_times"].size():
		rows.append([tr("RESULT_LAP") % (i + 1), HUD.format_time(result["lap_times"][i])])
	rows.append_array([["RESULT_PENALTY", "+%d s" % roundi(result["penalty"])], ["STATS_COLLISIONS", str(result["collisions"])],
		["RESULT_CHECKPOINTS", str(result["checkpoints"])], ["STATS_MAX_SPEED", "%d km/h" % roundi(session.maximum_speed * 3.6)]])
	result_screen.present(race.track.get_display_name(), HUD.format_time(result["total_time"]), remark, rows)
	drone.set_armed(false)


func _finish_room_race(result: Dictionary) -> void:
	_record_flight()
	if result["track"] != "":
		ProfileManager.record_race(result)
	AudioManager.play("success")
	_show_room_result(HUD.format_time(result["total_time"]))
	room.report_finish(result["checkpoints"], float(result["total_time"]), float(result["best_lap"]))


## The table fills up while the others arrive.
func _show_room_result(headline: String) -> void:
	for screen: Control in [pause_menu, settings_menu, controller_menu]:
		screen.hide()
	_enter_result()
	result_screen.can_replay = false      # the next race may start at any time
	drone.set_armed(false)
	result_screen.menu_text = "LAN_TO_ROOM"
	result_screen.present(race.track.get_display_name(), headline, _get_room_remark(), _get_room_rows(), -1, false, false)
	result_screen.menu_text = "RESULT_MENU"


func _get_room_remark() -> String:
	var own := room.get_own()
	if own == null:
		return ""
	return tr("LAN_OTHERS_FLY")


func _get_room_rows() -> Array:
	var rows := []
	var standings := room.get_standings()
	for i in mini(standings.size(), 10):
		rows.append(["%d.  %s" % [i + 1, standings[i].name], LanMenu.describe(standings[i])])
	return rows


func _refresh_room_result() -> void:
	if race.shared and state == State.RESULT:
		result_screen.refresh(_get_room_remark(), _get_room_rows())


## Everybody has arrived, or the owner of the room ended the race. Every computer of the
## room shows the final order; one that is loading does so when it is back in the room.
func _on_room_race_ended() -> void:
	_room_result = room.get_result()
	if race.shared:
		if state in [State.FLYING, State.PAUSED]:
			_record_flight()
			_enter_result()
			drone.set_armed(false)
		if state == State.RESULT:
			_show_standings()
	elif lan_menu.visible:
		_show_standings()


func _show_standings() -> void:
	for screen: Control in [pause_menu, settings_menu, controller_menu, result_screen, lan_menu]:
		screen.hide()
	_room_notice = ""
	var title := str(room.plan.get("title", ""))      # empty for who came during the race
	standings_screen.present(tr(title) if room.plan.get("builtin", false) else title, _room_result)
	_room_result = []


func _leave_standings() -> void:
	standings_screen.hide()
	if race.shared:
		await _open_room_screen()
	else:
		lan_menu.open()
	if _room_notice != "" and lan_menu.visible:
		lan_menu.show_notice(_room_notice)
	_room_notice = ""


## The owner is gone: back to the screen of the rooms, which says why.
func _on_room_closed(reason: String) -> void:
	_room_plan = {}
	_room_result = []
	if standings_screen.visible:
		_room_notice = reason      # the order stays until it has been read
		return
	if not race.shared:
		return
	if state in [State.FLYING, State.PAUSED]:
		_record_flight()
	for screen: Control in [pause_menu, settings_menu, controller_menu, result_screen]:
		screen.hide()
	await _open_room_screen()
	lan_menu.show_notice(reason)


## Standings after a race of a cup, and the prize giving after the last one.
func _show_cup(place: int, order: Array) -> void:
	_cup.record(order)
	var rows := []
	for entrant: int in _cup.get_standings():
		rows.append(["CUP_YOU" if entrant == 0 else "CUP_RIVAL_%d" % entrant, tr("RESULT_SCORE") % _cup.points[entrant]])
	var title := tr("CUP_RACE") % [tr(Championship.name_key(_cup.id)), _cup.index, _cup.get_race_count()]
	if not _cup.is_over():
		result_screen.present(title, tr("CUP_PLACE") % place, tr("CUP_STANDINGS"), rows, -1, true, false, "CUP_NEXT")
		return
	var final := _cup.get_place()
	var better := ProfileManager.record_cup(_cup.id, final)
	result_screen.present(tr("CUP_OVER") % tr(Championship.name_key(_cup.id)), tr("CUP_PLACE") % final,
		(tr("CUP_WON") if final == 1 else tr("CUP_STANDINGS")) + ("  " + tr("RESULT_NEW_BEST_PLACE") if better else ""), rows, 4 - final, false, false)


func _leave_result() -> void:
	result_screen.hide()
	_last_flight = null
	if _testing_from_editor:
		_return_to_editor()
		return
	var finished := activity
	if race.shared:
		_open_room_screen()
		return
	await _enter_menu()   # may load another map first
	# Back to the list the flight was started from.
	if finished == "lesson":
		main_menu.hide()
		academy_menu.open()
	elif finished == "race":
		main_menu.hide()
		race_menu.open()
	elif finished == "mission":
		main_menu.hide()
		mission_menu.open()


func _on_countdown(number: int) -> void:
	AudioManager.play("beep" if number > 0 else "go")
	hud.show_message(str(number) if number > 0 else tr("RACE_GO"), 1.0)


# --- replay -------------------------------------------------------------------------

## What a replay needs to know besides the movement. Read before the race or
## lesson is cleared away.
func _describe_flight() -> Dictionary:
	var gates := []
	var title := tr(EnvironmentManager.get_map_name(environment.current_id))
	match activity:
		"race":
			title = race.track.get_display_name()
			for i in race.gates.size():
				gates.append([race.track.gates[i].type, race.gates[i]])
		"lesson":
			title = TrainingManager.localized(training.lesson["title"])
			gates = training.get_gates()
		"mission":
			title = tr(Missions.name_key(mission.id))
	return {"map": environment.current_id, "drone": drone.config.id, "tuning": DroneLibrary.get_tuning(drone.config.id).duplicate(true),
		"activity": activity, "title": title, "pilot": ProfileManager.get_active()["name"], "date": Time.get_datetime_string_from_system(),
		"weather": SettingsManager.get_value("weather") if environment.use_conditions else "clear", "ground": session.ground_level,
		"gates": gates, "default_gates": environment.current.default_gates.visible}


func _replay_last_flight() -> void:
	result_screen.hide()
	training.stop()
	race.stop()
	_open_replay(_last_flight)


## A replay from the statistics, on the map it was flown on.
func _replay_saved(recording: FlightRecording) -> void:
	stats_menu.hide()
	_last_flight = null
	await _prepare(recording.info["map"], false)
	environment.current.apply_weather(str(recording.info.get("weather", "clear")))
	_open_replay(recording)


func _open_replay(recording: FlightRecording) -> void:
	state = State.REPLAY
	hud.hide()
	drone.freeze = true      # the real one waits, unseen
	player.open(recording, environment.current, visual, camera)
	motion.drone = player.drone
	replay_panel.open()
	_update_mouse()


func _close_replay() -> void:
	if state != State.REPLAY:
		return
	replay_panel.hide()
	player.close()
	visual.drone = drone
	camera.drone = drone
	motion.drone = drone
	AudioManager.drone = drone
	drone.freeze = false
	_apply_drone(drone.config.id)
	if _last_flight == null:
		await _enter_menu()
		main_menu.hide()
		stats_menu.open()
		stats_menu.show_replays()
		return
	state = State.RESULT
	camera.make_current()
	camera.set_view(CameraManager.View.CHASE)
	result_screen.can_replay = true
	result_screen.reopen()
	_update_mouse()


# --- menu and editor -----------------------------------------------------------------

## keep_map: whoever waits in a room stays on the map of its last race.
func _enter_menu(keep_map := false) -> void:
	_cup = null
	recorder.discard()
	state = State.MENU
	get_tree().paused = false
	_testing_from_editor = false
	_tested_map = ""
	training.stop()
	race.stop()
	_stop_mission()
	_stop_speed_course()
	link.active = false
	controller.enabled = false
	controller.locked = false
	pause_menu.hide()
	hud.hide()
	environment.use_conditions = true
	var map: String = SettingsManager.get_value("map") if not keep_map else environment.current_id
	if environment.current_id != map:
		await _loading_frames()
		environment.load_map(map)
		_loading.hide()
	environment.refresh_conditions()
	_apply_drone(SettingsManager.get_value("drone"))
	_place_at_spawn()
	camera.auto_orbit = true
	camera.make_current()
	camera.set_view(CameraManager.View.INSPECT)
	camera.set_orbit_offset(-0.27)
	main_menu.show()
	_update_mouse()


## keep_steps: back from a test flight, what was done before can still be undone.
func open_editor(track: TrackData, map: String, keep_steps := false) -> void:
	await _prepare(map, false)
	state = State.EDITOR
	get_tree().paused = false
	hud.hide()
	controller.enabled = false
	var work := TrackEditor.blank_track(map, environment.current) if track == null else TrackData.from_dict(track.to_dict())
	if track != null:
		# A built-in track is edited as a copy; saving creates a new one.
		work.id = "" if track.builtin else track.id
		work.title = "" if track.builtin else track.title
	_edited_track = work
	editor.set_active(true)
	editor.open(work, environment.current, keep_steps)
	drone.reset_to(work.get_start(environment.current))
	editor_panel.open()
	_update_mouse()


func _close_editor() -> void:
	editor_panel.hide()
	editor.close()


func _return_to_editor() -> void:
	recorder.discard()
	_testing_from_editor = false
	var unsaved := editor.dirty
	var id := _edited_track.id
	await open_editor(_edited_track, _edited_track.map, true)
	editor.track.id = id
	editor.dirty = unsaved


func _open_design_menu() -> void:
	drone_designer.hide()
	await _enter_menu()
	main_menu.hide()
	design_menu.open()


func _open_drone_designer(id: String) -> void:
	camera.set_orbit_offset(0.42, 1.35)
	drone_designer.edit(id)


func open_map_editor(design: Dictionary) -> void:
	training.stop()
	race.stop()
	_stop_mission()
	_stop_speed_course()
	hud.hide()
	main_menu.hide()
	controller.enabled = false
	await _loading_frames()
	state = State.EDITOR
	get_tree().paused = false
	environment.use_conditions = false
	map_editor.set_active(true)
	map_editor.open(design, environment)
	visual.hide()
	map_editor_panel.open()
	_loading.hide()
	_update_mouse()


func _close_map_editor() -> void:
	map_editor_panel.hide()
	map_editor.close()
	visual.show()


func _return_to_map_editor() -> void:
	recorder.discard()
	var id := _tested_map
	_tested_map = ""
	open_map_editor(MapDesign.load_design(id))


func _on_settings_closed() -> void:
	if state == State.PAUSED:
		pause_menu.open()
	else:
		main_menu.show()


# --- input and settings ----------------------------------------------------------------

func _on_flight_action(action: StringName, pressed: bool, is_switch: bool) -> void:
	if settings_menu.visible or controller_menu.visible:
		return
	if action == &"flight_pause":
		if state == State.PAUSED:
			resume()
		elif state == State.FLYING:
			pause()
		return
	if state != State.FLYING:
		return
	if training.is_demo():
		if action == &"flight_arm" and pressed:
			training.skip_demo()
		return
	match action:
		&"flight_arm":
			if is_switch:
				controller.request_arm(pressed)
			else:
				controller.toggle_arm()
		&"flight_mode":
			if is_switch:
				drone.set_mode(FlightController.Mode.ACRO if pressed else FlightController.Mode.ANGLE)
			else:
				controller.toggle_mode()
		&"flight_camera":
			camera.next_view()
			hud.show_message(tr(["VIEW_FPV", "VIEW_CHASE", "VIEW_INSPECT"][camera.view]), 1.2)
			_update_mouse()
		&"flight_recover":
			if activity == "race":
				race.respawn()
				camera.snap()
			# Only near rest, so it cannot be used as a brake in the air.
			elif drone.get_speed() < 1.5 and not drone.armed:
				drone.recover_upright()
		&"flight_reset":
			reset_flight()
		&"flight_osd":
			SettingsManager.set_value("osd_enabled", pressed if is_switch else not SettingsManager.get_value("osd_enabled"))


func _process(_delta: float) -> void:
	_offer_update()
	guard.watching = state == State.FLYING
	if not _room_plan.is_empty() and not _loading.visible:
		var plan := _room_plan
		_room_plan = {}
		start_room_race(plan)


func _physics_process(delta: float) -> void:
	if drone == null or environment.current == null:
		return
	drone.model.wind = environment.wind + training.faults.wind
	if race.shared and Engine.get_physics_frames() % 4 == 0 and not drone.is_teleporting():
		room.report_state(drone)
	if state == State.FLYING and environment.current.speed_course != null:
		environment.current.speed_course.update_tilt_limit(drone, deg_to_rad(SettingsManager.get_value("max_tilt")), delta)
	if state == State.FLYING and not drone.is_teleporting() \
			and not environment.current.is_inside_bounds(drone.global_position):
		if activity == "race":
			race.respawn()
		else:
			_place_at_spawn()
		hud.show_message(tr("MSG_OUT_OF_BOUNDS"), 3.0)


func _update_mouse() -> void:
	var needed := state != State.FLYING or camera.view == CameraManager.View.INSPECT
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if needed else Input.MOUSE_MODE_HIDDEN


func _on_setting_changed(key: String, value: Variant) -> void:
	match key:
		"graphics_quality":
			GraphicsQuality.apply(get_viewport(), value)
		"video_loss":
			_update_link()
		"max_tilt", "infinite_battery":
			_apply_flight_settings()


## Builds the drone from its preset and workshop tuning, physics and model alike.
## stock: as it came, without the changes made in the workshop.
func _apply_drone(id: String, stock := false) -> void:
	var mode := drone.model.flight.mode
	var tuning: Dictionary = DroneLibrary.get_preset(id)["tuning"] if stock else DroneLibrary.get_tuning(id)
	drone.apply_config(DroneLibrary.build(id, tuning))
	drone.model.flight.mode = mode
	var frame := DroneLibrary.get_drone_frame(id, tuning)
	visual.rebuild(frame, DroneLibrary.get_preset(id)["accent"], int(tuning["prop_blades"]), DroneLibrary.get_look(id))
	camera.set_drone_size(drone.config.arm_length, float(tuning["camera_tilt"]),
		float(frame["bulk"]))
	_apply_flight_settings()


func _apply_flight_settings() -> void:
	drone.model.flight.max_tilt = deg_to_rad(SettingsManager.get_value("max_tilt"))
	drone.model.battery.infinite = SettingsManager.get_value("infinite_battery")
