extends TestSuite
## Tracks drawn at random must be valid, repeatable and flyable on every map.
## "map=park" limits the run to one map.


func run() -> void:
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	var drone := await _spawn(500.0)
	var controller := DroneController.new()
	controller.drone = drone
	add_child(controller)
	var race := RaceManager.new()
	add_child(race)
	race.setup(drone, controller)
	if "map=own_sample" in arguments:
		_save_sample_map()
	for map in EnvironmentManager.get_race_maps():
		if Array(arguments).any(func(a: String) -> bool: return a.begins_with("map=")) and not "map=" + map in arguments:
			continue
		manager.load_map(map)
		manager.current.set_default_gates_enabled(false)
		await _ticks(3)
		var made := 0
		var last: TrackData = null
		for seed_value in 12:
			var t := TrackGenerator.new().generate(manager.current, map, seed_value)
			if t != null:
				made += 1
				last = t
		_check("%s: tracks are found" % map, made == 12, "%d of 12" % made)
		if last == null:
			continue
		for seed_value in [3, 7]:
			var track := TrackGenerator.new().generate(manager.current, map, seed_value)
			if track == null:
				continue
			if seed_value == 3:
				var again := TrackGenerator.new().generate(manager.current, map, seed_value)
				_check("%s: same seed, same track" % map, JSON.stringify(track.to_dict()) == JSON.stringify(again.to_dict()))
			race.start(track, manager.current, 1, 1)
			var ticks := 0
			while not race.opponent.finished and ticks < 240 * 130:
				drone.set_sticks(0, 0, 0, 0)
				await _ticks(1)
				ticks += 1
			_check("%s: track %d can be flown" % [map, seed_value], race.opponent.finished, "%.0f s, %d gates" % [ticks * TICK - 3.0, track.gates.size()])
			race.stop()
			manager.current.set_default_gates_enabled(false)
			await _ticks(2)
