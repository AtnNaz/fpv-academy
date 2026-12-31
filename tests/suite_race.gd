extends TestSuite
## Runs full races: the AI opponent on every built-in track, and the player's
## drone under RaceManager with timing, penalties and respawn.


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
	for track in TrackData.list_all():
		if not track.builtin:
			continue
		manager.load_map(track.map)
		race.start(track, manager.current, 1, 1)
		race.opponent.drone.crashed.connect(func() -> void: print("  info: opponent crashed near gate %d" % (race.opponent.gates_passed % track.gates.size() + 1)))
		var ticks := 0
		while not race.opponent.finished and ticks < 240 * 110:
			drone.set_sticks(0, 0, 0, 0)
			await _ticks(1)
			ticks += 1
		_check("opponent completes %s" % track.id, race.opponent.finished, "%.0f s, %d of %d gates" % [
			ticks * TICK - 3.0, race.opponent.gates_passed, track.gates.size() + 1])
		race.stop()

	# A full race for the player's side.
	var track: TrackData = null
	for t in TrackData.list_all():
		if t.id == "park_beginner":
			track = t
	manager.load_map("park")
	var results: Array = []
	var laps: Array = []
	race.finished.connect(func(r: Dictionary) -> void: results.append(r))
	race.lap_completed.connect(func(time: float, _best: bool) -> void: laps.append(time))
	race.start(track, manager.current, 2, 0, 1, true)
	_check("countdown locks the drone", controller.locked and not drone.armed)
	await _ticks(240 * 3 + 10)
	_check("the start arms the drone", race.state == RaceManager.State.RUNNING and drone.armed and not controller.locked)
	var pilot := AutoPilot.new()
	pilot.setup(drone)
	pilot.top_speed = 7.0
	var ticks := 0
	var respawned := false
	while results.is_empty() and ticks < 240 * 150:
		var index := race.get_next_gate()
		pilot.fly_through(GateZone.get_center(track.gates[index].type, race.gates[index]), -race.gates[index].basis.z, 4.0)
		if race.passed == 3 and not respawned:
			respawned = true
			var penalty := race.penalty
			var passed := race.passed
			race.respawn()
			await _ticks(3)
			_check("respawn costs time and keeps progress", race.penalty == penalty + RaceManager.RESPAWN_PENALTY and race.passed == passed
				and drone.armed)
		await _ticks(1)
		ticks += 1
	_check("race finishes after two laps", results.size() == 1 and laps.size() == 2)
	if results.size() == 1:
		var r: Dictionary = results[0]
		_near("total = clock + penalties", r["total_time"], race.clock + race.penalty, 0.001)
		_check("lap times are plausible", r["best_lap"] > 5.0 and r["lap_times"][0] + r["lap_times"][1] < r["total_time"],
			"laps %s, total %.2f, penalty %.0f, collisions %d" % [r["lap_times"], r["total_time"], r["penalty"], r["collisions"]])
	var ghost := race.ghost
	_check("the best lap becomes the ghost", ghost != null and absf(ghost.best_time - laps.min()) < 0.001 and ghost._samples.size() / 7 > int(laps.min() * 15.0),
		"%.2f s, %d samples" % [ghost.best_time, ghost._samples.size() / 7])
	race.start(track, manager.current, 1, 0, 1, true)
	_check("the ghost is stored for the next race", absf(race.ghost.best_time - laps.min()) < 0.001)
	race.start(track, manager.current, 1, 3, 2, false)
	ticks = 0
	while race.opponents.any(func(r: RaceOpponent) -> bool: return not r.finished) and ticks < 240 * 90:
		drone.set_sticks(0, 0, 0, 0)
		await _ticks(1)
		ticks += 1
	_check("three rivals on the hard level finish", race.opponents.size() == 3 and race.opponents.all(func(r: RaceOpponent) -> bool: return r.finished), "%.0f s" % (ticks * TICK - 3.0))
	_check("the player's rank counts all rivals", race.get_rank() == 4)
	# A cup with a driver who never flies: always last.
	var cup := Championship.new("rookie")
	_check("every cup track exists", Championship.CUPS.keys().all(func(c: String) -> bool:
		var k := Championship.new(c)
		for i in k.get_race_count():
			k.index = i
			if k.get_track() == null:
				return false
		return true))
	await _ticks(2)
	_check("arrival order lists the rivals first", race._get_order().size() == 3 and race.arrivals.size() == 3, str(race.arrivals))
	for i in cup.get_race_count():
		cup.record([1, 2, 3, 0] if i > 0 else [0, 1, 2, 3])
	_check("cup points add up", cup.is_over() and cup.points == [16, 36, 22, 14] and cup.get_place() == 3, str(cup.points))
	race.restart()
	_check("restart clears the race", race.state == RaceManager.State.COUNTDOWN and race.passed == 0 and race.penalty == 0.0)
	race._on_impact(5.0)
	_check("no penalty during the countdown", race.penalty == 0.0)
	race.stop()
