extends MissionMode
## Follow another drone. Points only flow while the distance is right.

var _rabbit: Drone
var _pilot := AutoPilot.new()
var _route: Array[Vector3] = []
var _leg := 0
var _good := 0.0
var _near := 2.5
var _far := 12.0
var _pile := 0.0


func _prepare() -> void:
	time_limit = by_level(80, 90, 100)
	_far = by_level(15, 12, 9)
	var indoor := environment.is_indoor()
	_route = sort_route(find_air_points(14, 2.0, 7.0 if indoor else 12.0, 2.2, 7.0 if indoor else 18.0, 0.45), _spawn.origin)
	_rabbit = preload("res://scenes/drone/drone.tscn").instantiate()
	add_child(_rabbit)
	_rabbit.apply_config(DroneLibrary.build("racing", DroneLibrary.get_preset("racing")["tuning"]))
	_rabbit.model.battery.infinite = true
	_rabbit.model.flight.max_tilt = deg_to_rad(48)
	var visual := DroneVisual.new()
	add_child(visual)
	visual.setup(_rabbit)
	visual.rebuild(DroneLibrary.get_frame("race_x"), "yellow")
	_pilot.setup(_rabbit)
	_pilot.top_speed = by_level(5.5, 8.0, 11.0) * (0.7 if indoor else 1.0)
	_pilot.acceleration = 9.0
	_rabbit.reset_to(_spawn.translated_local(Vector3(0, 1.5, -5.0)))


func _tick(delta: float) -> void:
	if _rabbit.is_teleporting():
		return
	if not _rabbit.armed:
		if _rabbit.is_crashed:
			_rabbit.reset_to(Transform3D(Basis.IDENTITY, _route[_leg]))
			_rabbit.is_crashed = false
		_rabbit.set_armed(true)
		return
	if clock <= 0.0:
		_pilot.hold(_spawn.origin + Vector3(0, 2.2, 0) - _spawn.basis.z * 5.0)
		return
	# Follow the route, but go round anything standing in the straight line.
	var goal := _route[_leg]
	var here := _rabbit.global_position
	if here.distance_to(goal) < 3.5:
		_leg = (_leg + 1) % _route.size()
	var ahead := _cast(here, here.move_toward(goal, 9.0))
	if not ahead.is_empty():
		goal = here + Vector3.UP * 4.0 + (ahead["normal"] as Vector3) * 2.0
	_pilot.fly_to(goal, _pilot.top_speed * 0.8)

	var distance := here.distance_to(drone.global_position)
	if distance >= _near * 0.4 and distance <= _far and drone.armed:
		_good += delta
		_pile += delta * (30.0 if distance < _far * 0.5 else 15.0)
		if _pile >= 1.0:
			score += int(_pile)
			_pile -= int(_pile)


func _time_up_is_success() -> bool:
	return _good > time_limit * 0.4


func get_target() -> Variant:
	return _rabbit.global_position


func get_status() -> Array:
	var distance := _rabbit.global_position.distance_to(drone.global_position)
	return [tr("MISSION_SCORE_TIME") % [score, ceili(get_time_left())], tr("CHASE_GOOD") % distance if distance <= _far else tr("CHASE_FAR") % distance,
		clampf(1.0 - distance / (_far * 2.0), 0.0, 1.0)]


func _result_rows() -> Array:
	return [["RESULT_CONTACT", "%d%%" % roundi(_good / maxf(clock, 0.1) * 100.0)]]
