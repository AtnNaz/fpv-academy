extends TestSuite
## The speed course: timing, records, and every drone flown flat out over it.
## "part=1/3" flies only every third drone.


func run() -> void:
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	manager.load_map("salt")
	var env := manager.current
	var course := env.speed_course
	var got := []
	course.passed.connect(func(speed: float, record: bool, valid: bool) -> void: got.append([speed, record, valid]))
	_check("only the speed mission runs here", Missions.is_allowed("speed", "salt") and not Missions.is_allowed("rings", "salt"))
	_check("no circuits are offered here", not "salt" in EnvironmentManager.get_race_maps() and "park" in EnvironmentManager.get_race_maps())
	var part := PackedInt32Array([1, 1])
	for a in arguments:
		if a.begins_with("part="):
			part = PackedInt32Array([int(a.get_slice("=", 1).get_slice("/", 0)), int(a.get_slice("/", 1))])
	for i in DroneLibrary.PRESETS.size():
		if i % part[1] != part[0] - 1:
			continue
		var id := DroneLibrary.PRESETS[i]
		var drone := await _spawn(500.0)
		var tuning: Dictionary = DroneLibrary.get_preset(id)["tuning"].duplicate()
		drone.apply_config(DroneLibrary.build(id, tuning))
		drone.set_mode(FlightController.Mode.ANGLE)
		course.start(drone)
		got.clear()
		# 400 m are plenty for all but the fastest one, which flies the whole course.
		var start := env.get_spawn() if id == "speed" else Transform3D(Basis.IDENTITY, Vector3(0, 0.1, course.trap + 400.0))
		var flown := await _run(drone, start, -1.0, course)
		_check("%s: the pass is timed and becomes the record" % id, got.size() == 1 and got[0][1] and is_equal_approx(ProfileManager.get_best_speed(id), course.last),
			"%.0f km/h, peak %.0f, battery %d%%" % [course.last * 3.6, course.peak * 3.6, roundi(drone.model.battery.charge * 100.0)])
		_check("%s: top speed is reached before the timing starts" % id, flown[0] > course.peak * 0.97, "%.0f km/h at the portal" % (flown[0] * 3.6))
		_check("%s: average and peak agree" % id, course.last <= course.peak * 1.001 and course.last > course.peak * 0.95)
		_check("%s: full sticks in ANGLE mode hold the height" % id, flown[1] > 0.5 and drone.global_position.y < 6.0, "lowest %.1f m, end %.1f m" % [flown[1], drone.global_position.y])
		if id != "speed":
			continue
		_check("one way is not yet a two-way result", course.get_two_way() == 0.0)
		var first := course.last
		await _run(drone, Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.1, -960)), 1.0, course)
		_near("both ways are averaged", course.get_two_way(), (first + course.last) * 0.5, 0.01)
		_near("both directions are equally fast", course.last, first, first * 0.02)
		# A gale from behind helps, so it must not count.
		var best := ProfileManager.get_best_speed(id)
		drone.model.wind = Vector3(0, 0, -10)
		await _run(drone, start, -1.0, course)
		drone.model.wind = Vector3.ZERO
		_check("tail wind makes it faster but no record", course.last > best + 3.0 and not got[-1][2] and ProfileManager.get_best_speed(id) == best, "%.0f km/h" % (course.last * 3.6))
		var count := got.size()
		await _run(drone, start, -1.0, course, 20.0)
		_check("flying over the portals does not count", got.size() == count)
		# Everything the workshop allows; the course must cope with that too.
		tuning.merge({"motor_thrust_g": 4160, "motor_rpm": 54400, "prop_pitch_in": 10.9, "battery_cells": 9, "battery_mah": 2080, "dry_mass_g": 240}, true)
		drone.apply_config(DroneLibrary.build(id, tuning))
		var height: float = (await _run(drone, start, -1.0, course))[1]
		_check("a tuned drone holds its height and is timed too", got.size() == count + 1 and height > 0.5 and drone.global_position.y < 8.0,
			"%.0f km/h, lowest %.1f m, end %.1f m" % [course.last * 3.6, height, drone.global_position.y])
		# Hitting the salt at full speed must not push the drone through it.
		drone.reset_to(Transform3D(Basis.IDENTITY, Vector3(0, 30, -900)))
		await _ticks(3)
		drone.linear_velocity = Vector3(0, -50, -85)
		await _ticks(480)
		_check("the ground holds at 300 km/h", drone.global_position.y > -0.05, "y %.2f" % drone.global_position.y)
	course.stop()
	manager.queue_free()


## One run from a standing start, the way a beginner flies it: climb for a moment,
## then push both sticks fully forward. Returns [speed at the first portal, lowest
## height after that push].
func _run(drone: Drone, from: Transform3D, heading: float, course: SpeedCourse, height := 2.5) -> Array:
	drone.reset_to(from)
	drone.set_sticks(0, 0, 0, 0)
	course.update_tilt_limit(drone, deg_to_rad(40), TICK)
	await _ticks(5)
	drone.set_armed(true)
	var at_portal := 0.0
	var lowest := INF
	var ticks := 0
	while drone.global_position.z * heading < course.trap + 5.0 and ticks < 240 * 60:
		course.update_tilt_limit(drone, deg_to_rad(40), TICK)
		if drone.global_position.y < height and lowest == INF:
			drone.set_sticks(0, 0, 0, 0.75)
		else:
			drone.set_sticks(0, 1, 0, 1)
			lowest = minf(lowest, drone.global_position.y)
		await _ticks(1)
		ticks += 1
		if at_portal == 0.0 and drone.global_position.z * heading > -course.trap:
			at_portal = drone.get_speed()
	drone.set_armed(false)
	return [at_portal, lowest]
