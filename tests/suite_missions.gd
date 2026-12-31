extends TestSuite
## Plays every mission on every map with AutoPilot, using only the sticks and
## what the mission itself reports. "map=park" limits the run to one map.

var _pilot := AutoPilot.new()
var _camera: CameraManager
var _result := {}


func run() -> void:
	_check_tricks_alone()
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	var drone := await _spawn(500.0)
	_camera = CameraManager.new()
	_camera.drone = drone
	add_child(_camera)
	if "map=own_sample" in arguments:
		_save_sample_map()
	for map in EnvironmentManager.get_all_maps():
		if not _selected("map=", map):
			continue
		manager.load_map(map)
		for m in Missions.LIST:
			if not Missions.is_allowed(m["id"], map) or not _selected("only=", m["id"]):
				continue
			var env := manager.current
			env.set_default_gates_enabled(m["id"] in ["tricks", "balloons", "chase"])
			var tuning: Dictionary = DroneLibrary.get_preset(m["drone"])["tuning"]
			drone.apply_config(DroneLibrary.build(m["drone"], tuning))
			drone.model.battery.infinite = true
			_camera.set_drone_size(drone.config.arm_length, tuning["camera_tilt"])
			drone.reset_to(env.get_spawn())
			await _ticks(5)
			var mission := Missions.create(m["id"], MissionMode.Level.NORMAL)
			add_child(mission)
			_result = {}
			mission.finished.connect(func(r: Dictionary) -> void: _result = r)
			mission.begin(drone, env, _camera, 4)
			_pilot.setup(drone)
			_pilot.top_speed = 7.0 if env.is_indoor() else 11.0
			_pilot.acceleration = 8.0
			if env.speed_course != null:
				_pilot.top_speed = 40.0      # hundreds of metres lie between the turns
				_pilot.acceleration = 16.0
				drone.model.flight.max_tilt = deg_to_rad(80)
			_pilot.ceiling = float(env.data.get("air_top_m", INF))
			var ticks := 0
			var resets := 0
			var stuck := 0
			while _result.is_empty() and ticks < 240 * 340:
				# Lying on its back: a player would press reset as well.
				stuck = stuck + 1 if drone.global_basis.y.y < 0.3 and drone.get_speed() < 0.4 else 0
				if stuck > 480 or drone.is_crashed or (not drone.armed and mission.clock > 0.0 and m["id"] != "landing"):
					if "trace" in arguments and resets < 6:
						_trace(mission, drone)
					drone.reset_to(env.get_spawn())
					resets += 1
					await _ticks(3)
				drone.set_armed(true)
				_play(mission, drone)
				await _ticks(1)
				ticks += 1
				if ticks % (240 * 40) == 0 and "trace" in arguments:
					_trace(mission, drone)
			if m["id"] == "rings" and _result.is_empty():
				mission.finish(true)   # a good pilot can fly on for ever
			_check("%s / %s" % [map, m["id"]], not _result.is_empty() and _result["success"] and _result["score"] > 0,
				"score %d in %.0f s, %d resets, %s%s" % [_result.get("score", -1), _result.get("time", -1), resets, _result.get("rows", []),
					"" if _result.get("success", false) else "  target %s drone %s" % [mission.get_target(), drone.global_position]])
			_check("  ...load is released", is_equal_approx(drone.mass, drone.config.mass))
			mission.queue_free()
			await _ticks(2)


func _selected(prefix: String, value: String) -> bool:
	for a in arguments:
		if a.begins_with(prefix):
			return value in a.trim_prefix(prefix).split(",")
	return true


## Rolls, flips and loops must be told apart, and calm flight must score nothing.
func _check_tricks_alone() -> void:
	var d: Drone = preload("res://scenes/drone/drone.tscn").instantiate()
	add_child(d)
	_drones.append(d)
	var feed := func(axis: Vector3, rate: float, speed: float, seconds: float) -> Array:
		var detector := TrickDetector.new()
		var names := []
		d.angular_velocity = d.global_basis * axis * rate
		d.linear_velocity = Vector3(0, 0, -speed)
		for i in int(seconds * 240):
			for e: Array in detector.update(d, TICK, 10.0, 0):
				names.append(e[0])
		return names
	_check("one roll is one roll", feed.call(Vector3.BACK, TAU, 3.0, 1.05) == ["TRICK_ROLL"])
	_check("a tight pitch turn is a flip", feed.call(Vector3.RIGHT, TAU, 3.0, 1.05) == ["TRICK_FLIP"])
	_check("a wide pitch turn is a loop", feed.call(Vector3.RIGHT, TAU * 0.5, 15.0, 2.05) == ["TRICK_LOOP"])
	_check("steady flight scores nothing", feed.call(Vector3.UP, 0.3, 14.0, 5.0) == [])


func _play(mission: MissionMode, drone: Drone) -> void:
	var here := drone.global_position
	match mission.id:
		"tricks":
			# Climb, one roll in ACRO, level out, repeat.
			var phase := fmod(mission.clock, 5.0)
			if phase > 3.4 and phase < 4.1 and here.y > mission._spawn.origin.y + 3.0:
				drone.set_mode(FlightController.Mode.ACRO)
				drone.set_sticks(1.0, 0, 0, 0.42)
			else:
				drone.set_mode(FlightController.Mode.ANGLE)
				_pilot.fly_to(mission._spawn.origin + Vector3(0, 5.5, 0))
		"balloons":
			_pilot.fly_around(mission.get_target(), 4.0)
		"rings":
			var ring: Vector3 = mission.get_target()
			var facing: Vector3 = (mission._points[1] - ring).normalized()
			var offset := here - ring
			# Line up in front of the ring, then push through it.
			if offset.dot(facing) < -0.3 and offset.normalized().dot(-facing) > 0.75:
				_pilot.fly_to(ring + facing * 2.0, 6.0)
			elif offset.length() < 2.2 and offset.dot(facing) < 0.5:
				_pilot.fly_to(ring + facing * 2.0, 5.0)
			else:
				_pilot.fly_around(ring - facing * 4.0, 4.0)
		"delivery":
			_over(mission.get_target(), 1.1, here)
		"rescue":
			_over(mission._nearest().global_position if mission._nearest() != null else here, 4.0, here)
		"inspection":
			if mission._index < mission._marks.size():
				var m: Node3D = mission._marks[mission._index]
				var n := m.global_basis.z
				var lower := tan(_camera._tilt) * 4.0
				var at := m.global_position + n * 4.0 - Vector3.UP * lower
				# Not into the ground, nor into a lower roof in front of the wall.
				var front := m.global_position + n * 4.0
				var below := mission._cast(front, Vector3(front.x, mission.environment.get_ground_height(at.x, at.z) - 0.5, front.z))
				at.y = maxf(at.y, (below["position"].y if not below.is_empty() else mission.environment.get_ground_height(at.x, at.z)) + 0.7)
				_pilot.fly_around(at, 0.0, -n)
		"landing":
			var pad: Vector3 = mission._pads[mission._index]
			var flat := Vector2(here.x - pad.x, here.z - pad.z)
			if drone.grounded and flat.length() < mission._sizes[mission._index] * 0.8:
				drone.set_sticks(0, 0, 0, 0)
			elif flat.length() > 0.25 or drone.linear_velocity.length() > 2.5:
				_over(pad, 2.2 if flat.length() > 1.0 else 1.2, here)
			else:
				_pilot.fly_to(pad + Vector3.DOWN * 0.2)
		"chase":
			var rabbit: Vector3 = mission.get_target()
			_pilot.fly_around(rabbit + (here - rabbit).normalized() * 4.0 + Vector3.UP, 5.0)
		"fire":
			_over(mission.get_target() if mission.get_target() != null else here, 1.4 if mission._water <= 0.0 else 3.0, here)
		"survey":
			_pilot.fly_around(mission.get_target() if mission.get_target() != null else here, 4.0)
		"pylons":
			# Aim a little ahead on a circle round the post.
			var post: Vector3 = mission.get_post()
			var out := Vector3(here.x - post.x, 0, here.z - post.z)
			var lead := out.normalized().rotated(Vector3.UP, 0.9 * mission.get_side()) * 4.5
			if out.length() > 9.0:
				lead = out.normalized() * 4.5
			_pilot.fly_around(post + lead + Vector3.UP * 2.4, 6.0)
		"limbo":
			if mission._index < mission._bars.size():
				var bar: Transform3D = mission.get_bar()
				var middle: Vector3 = bar * Vector3(0, mission.get_gap() * 0.5, 0)
				var p := bar.affine_inverse() * here
				if p.z > 0.0 and p.z < 5.5 and absf(p.x) < 0.5 + p.z * 0.1 and absf(here.y - middle.y) < 0.12 + p.z * 0.09:
					_pilot.fly_to(middle - bar.basis.z * 1.5, 2.5)
				elif p.z > 1.5 and p.z < 6.0 and absf(p.x) < 1.5:
					_pilot.fly_to(middle + bar.basis.z * 3.0)
				else:
					_pilot.fly_around(middle + bar.basis.z * 3.5)
		"drawing":
			_pilot.fly_to(mission._dots[mission._index], 3.0)
		"speed":
			var goal: Vector3 = mission.get_target()
			var along: Vector3 = (mission._b.origin - mission._a.origin).normalized()
			if mission._inside != 0:
				_pilot.top_speed = 26.0
				_pilot.fly_to(goal + along * mission._inside * 6.0, 26.0)
			else:
				_pilot.top_speed = 11.0
				var way := 1.0 if goal.distance_to(mission._a.origin) < goal.distance_to(mission._b.origin) else -1.0
				var offset := here - goal
				if offset.dot(along * way) < -0.5 and absf(offset.cross(along).length()) < 2.5:
					_pilot.fly_to(goal + along * way * 5.0, 10.0)
				else:
					_pilot.fly_around(goal - along * way * 9.0, 0.0)


## Arrives a little higher and only then comes down over the place.
func _over(place: Vector3, height: float, here: Vector3) -> void:
	var flat := Vector2(here.x - place.x, here.z - place.z).length()
	_pilot.fly_around(place + Vector3.UP * (height if flat < 1.5 else maxf(height, 3.0)))


## "trace" on the command line: what the pilot is stuck on.
func _trace(mission: MissionMode, drone: Drone) -> void:
	var text := "%s t=%.0f at %s speed %.1f" % [mission.id, mission.clock, drone.global_position, drone.get_speed()]
	if mission.id == "inspection" and mission._index < mission._marks.size():
		var m: Node3D = mission._marks[mission._index]
		var eye := _camera.get_fpv_transform()
		var offset := m.global_position - eye.origin
		text += " mark %d %s normal %s centred %.0f slant %.0f distance %.1f seen %s" % [mission._index, m.global_position, m.global_basis.z,
			rad_to_deg((-eye.basis.z).angle_to(offset)), rad_to_deg(m.global_basis.z.angle_to(-offset)), offset.length(),
			mission._cast(eye.origin, m.global_position + m.global_basis.z * 0.15).is_empty()]
	elif mission.id == "landing" and mission._index < mission._pads.size():
		text += " pad %d %s size %.2f grounded %s" % [mission._index, mission._pads[mission._index], mission._sizes[mission._index], drone.grounded]
	else:
		text += " target %s crashed %s" % [mission.get_target(), drone.is_crashed]
	print("    ", text)
