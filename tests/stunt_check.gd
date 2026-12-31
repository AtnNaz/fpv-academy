extends Node
## Flies every stunt once without rendering: reports tracking error, load and hits.
##   godot --headless --path . --fixed-fps 240 res://tests/stunt_check.tscn [-- id ...]

func _ready() -> void:
	SettingsManager.path = "user://film_settings_%d.json" % OS.get_process_id()
	var manager := EnvironmentManager.new()
	add_child(manager)
	manager.use_conditions = false
	var wanted := OS.get_cmdline_user_args()
	for id: String in Stunts.all():
		if not wanted.is_empty() and not id in wanted:
			continue
		var stunt: Dictionary = Stunts.all()[id]
		manager.load_map(stunt["map"])
		manager.current.set_default_gates_enabled(true)
		var film := StuntFlight.new()
		add_child(film)
		film.setup(stunt, manager.current)
		var fastest := 0.0
		while not film.finished:
			await get_tree().physics_frame
			fastest = maxf(fastest, film.drone.get_speed())
		print("%-10s %5.1f s  error %.2f m  load %4.1f g  top %3.0f km/h  hits %s" % [id, film.pilot.duration, film.pilot.worst_error,
			film.pilot.peak_load, fastest * 3.6, film.hits])
		print("           knots ", Array(film.pilot._t).map(func(v: float) -> String: return "%.2f" % v))
		film.queue_free()
		await get_tree().physics_frame
	SettingsManager._save_queued = false
	get_tree().quit()
