extends Node
## Headless test runner. Suites are independent and can run in parallel:
##   godot --headless --path . --fixed-fps 240 res://tests/test_runner.tscn -- flight
## No argument runs all of them.

const SUITES: Array[String] = ["model", "flight", "contact", "input", "setup", "data", "lessons", "race", "random", "missions", "speed", "design", "replay", "bando", "ultra", "link", "lan", "update", "trace"]


func _ready() -> void:
	# A radio plugged into this computer must not take part in the tests. Godot
	# may report it a few frames after the start.
	Input.joy_connection_changed.disconnect(RCInput._on_joy_connection_changed)
	RCInput.select_device(RCInput.KEYBOARD)
	# The exported test package always starts here; it can open the other tools too.
	for tool: String in ["showcase", "capture"]:
		if tool in OS.get_cmdline_user_args():
			get_tree().change_scene_to_file.call_deferred("res://tests/%s.tscn" % tool)
			return
	# Never touch the user's own settings, profiles, drones or tracks.
	SettingsManager.path = "user://test_settings_%d.json" % OS.get_process_id()
	SettingsManager.load_settings()
	ProfileManager.directory = "user://test_profiles_%d/" % OS.get_process_id()
	ProfileManager.reload()
	DroneLibrary.user_dir = "user://test_drones_%d/" % OS.get_process_id()
	MapDesign.user_dir = "user://test_maps_%d/" % OS.get_process_id()
	FlightRecording.user_dir = "user://test_replays_%d/" % OS.get_process_id()
	var arguments := OS.get_cmdline_user_args()
	var failures := 0
	var checks := 0
	var suites := SUITES.duplicate()
	for a in arguments:            # a suite of a map that is not in every copy of the project
		if a not in suites and a.is_valid_identifier() and ResourceLoader.exists("res://tests/suite_%s.gd" % a):
			suites.append(a)
	for id in suites:
		if not arguments.is_empty() and not id in arguments:
			continue
		print("== ", id)
		var suite: TestSuite = load("res://tests/suite_%s.gd" % id).new()
		suite.arguments = arguments
		add_child(suite)
		await suite.run()
		checks += suite.checks
		failures += suite.failures
		suite.queue_free()
	for file in DirAccess.get_files_at(ProfileManager.directory):
		DirAccess.remove_absolute(ProfileManager.directory + file)
	DirAccess.remove_absolute(ProfileManager.directory)
	for folder: String in [DroneLibrary.user_dir, MapDesign.user_dir, FlightRecording.user_dir]:
		if DirAccess.dir_exists_absolute(folder):
			for file in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder + file)
			DirAccess.remove_absolute(folder)
	SettingsManager._save_queued = false
	if FileAccess.file_exists(SettingsManager.path):
		DirAccess.remove_absolute(SettingsManager.path)
	print("RESULT %d checks, %d failed" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)
