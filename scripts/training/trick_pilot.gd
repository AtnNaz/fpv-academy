class_name TrickPilot
extends RefCounted
## Flies one trick in ACRO through the sticks only, step by step as a person is
## taught to. `caption` says what the hands are doing. Used for the demonstrations
## in the trick lessons and by the test that proves those lessons can be passed.

const TRICKS: Array[String] = ["TRICK_ROLL", "TRICK_FLIP", "TRICK_LOOP", "TRICK_SPLIT_S", "TRICK_DIVE"]
## Height above the ground at which each one starts.
const HEIGHT := {"TRICK_ROLL": 10.0, "TRICK_FLIP": 10.0, "TRICK_LOOP": 12.0, "TRICK_SPLIT_S": 17.0, "TRICK_DIVE": 27.0}

var caption := ""
var sticks := Vector4.ZERO     # roll, pitch, yaw, throttle
var done := false
var in_trick := false          # the short part worth watching slowly

var _drone: Drone
var _trick := ""
var _home := Transform3D.IDENTITY   # on the ground; the trick heads towards its -Z
var _phase := 0
var _time := 0.0               # in this phase
var _from_height := 0.0        # above the ground when this phase began
var _turned := 0.0             # degrees about the axis of the trick


func start(trick: String, drone: Drone, home: Transform3D) -> void:
	_trick = trick
	_drone = drone
	_home = home
	_phase = 0
	_time = 0.0
	_turned = 0.0
	done = false
	in_trick = false
	drone.set_mode(FlightController.Mode.ACRO)


func step(delta: float) -> void:
	_time += delta
	match _trick:
		"TRICK_LOOP": _fly_loop(delta)
		"TRICK_SPLIT_S": _fly_split_s(delta)
		"TRICK_DIVE": _fly_dive(delta)
		_: _fly_turn(delta)
	_drone.set_sticks(sticks.x, sticks.y, sticks.z, sticks.w)


func _next() -> void:
	_from_height = _drone.global_position.y - _home.origin.y
	_phase += 1
	_time = 0.0
	_turned = 0.0


## One full turn about the roll or pitch axis on a short hop.
func _fly_turn(delta: float) -> void:
	var rolling := _trick == "TRICK_ROLL"
	match _phase:
		0:
			_settle(0.0)
		1:
			caption = "DEMO_PUNCH"
			in_trick = true
			_balance(0.0, 24.0)
			if _time > 0.32:
				_next()
		2:
			caption = "DEMO_ROLL" if rolling else "DEMO_FLIP"
			sticks = Vector4(1.0 if rolling else 0.0, 0.0 if rolling else 1.0, 0.0, 0.16)
			_measure(Vector3.BACK if rolling else Vector3.RIGHT, delta)
			if _turned > 318.0:
				_next()
		_:
			_catch(0.0)


func _fly_loop(delta: float) -> void:
	match _phase:
		0:
			_settle(0.0)
		1:
			caption = "DEMO_SPEED"
			_balance(13.0)
			if _speed_ahead() > 9.5:
				_next()
		2:
			in_trick = true
			# Strong on the way up, almost nothing over the top, strong again below.
			var top := _turned > 150.0 and _turned < 235.0
			caption = "DEMO_OVER_TOP" if top else "DEMO_PULL"
			_pull(-200.0, 7.0 if top else 44.0, delta)
			if _turned > 325.0:
				_next()
		_:
			_catch(2.0)


func _fly_split_s(delta: float) -> void:
	match _phase:
		0:
			_settle(0.0)
		1:
			caption = "DEMO_FORWARD"
			_balance(9.0)
			if _speed_ahead() > 5.5:
				_next()
		2:
			caption = "DEMO_HALF_ROLL"
			in_trick = true
			sticks = Vector4(0.85, 0.0, 0.0, 0.18)
			_measure(Vector3.BACK, delta)
			if _turned > 172.0 or _drone.global_basis.y.y < -0.93:
				_next()
		3:
			caption = "DEMO_PULL_THROUGH"
			_pull(-230.0, 30.0, delta)
			if _turned > 150.0:
				_next()
		_:
			_catch(4.0, -1.0, maxf(_from_height - 1.5, 3.0))


func _fly_dive(delta: float) -> void:
	var height := _drone.global_position.y - _home.origin.y
	match _phase:
		0:
			_settle(0.0)
		1:
			caption = "DEMO_NOSE_DOWN"
			in_trick = true
			sticks = Vector4(0.0, 0.55, 0.0, 0.1)
			_measure(Vector3.RIGHT, delta)
			if _turned > 68.0:
				_next()
		2:
			caption = "DEMO_FALL"
			sticks = Vector4(0.0, 0.0, 0.0, 0.1)
			if height < 14.5 or _drone.linear_velocity.y < -15.0:
				_next()
		_:
			_catch(4.0, 1.0, 9.0)
			caption = "DEMO_PULL_OUT" if _drone.linear_velocity.y < -2.0 else "DEMO_CATCH"


# --- building blocks ---------------------------------------------------------------

## Waits at the right height and place until the drone is calm.
func _settle(ahead: float) -> void:
	caption = "DEMO_START"
	in_trick = false
	_balance(ahead)
	var off := absf(_drone.global_position.y - _home.origin.y - float(HEIGHT[_trick]))
	if _time > 1.0 and off < 1.0 and _drone.get_speed() < 1.5 and _drone.global_basis.y.y > 0.97:
		_next()


## Level again and flying on; height: where to stay afterwards.
func _catch(ahead: float, direction := 1.0, height := -1.0) -> void:
	caption = "DEMO_CATCH"
	_balance(ahead * direction, -1.0, height if height > 0.0 else float(HEIGHT[_trick]), direction)
	if _time > 0.5:
		in_trick = false
	if _time > 1.6 and _drone.global_basis.y.y > 0.9:
		done = true


## Keeps the drone level or leaning just enough for the wanted speed ahead. In
## ACRO the stick gives a rate, so every tilt has to be steered in and out.
## lift: upward acceleration to ask for instead of holding the height.
func _balance(ahead: float, lift := -1.0, height := -1.0, facing := 1.0) -> void:
	var travel := -_home.basis.z
	var body := _drone.global_basis.orthonormalized()
	var velocity := _drone.linear_velocity
	var pull := travel * ahead - Vector3(velocity.x, 0, velocity.z)
	if _phase == 0:
		# Back over the starting point between two attempts.
		var off := _home.origin - _drone.global_position
		pull += Vector3(off.x, 0, off.z).limit_length(5.0) * 0.8
	pull = (pull * 1.6).limit_length(9.0)
	if lift < 0.0:
		var wanted := _home.origin.y + (height if height > 0.0 else float(HEIGHT[_trick]))
		lift = clampf(9.81 + (wanted - _drone.global_position.y) * 1.6 - velocity.y * 2.4, 3.0, 30.0)
	var up := body.transposed() * (pull + Vector3.UP * lift).normalized()
	var nose := body.transposed() * (travel * facing)
	sticks.x = clampf(up.x * 1.7, -0.85, 0.85)
	sticks.y = clampf(-up.z * 1.7, -0.85, 0.85)
	if up.y < 0.0 and absf(sticks.x) + absf(sticks.y) < 0.4:
		sticks.x = 0.8          # exactly upside down: any way round will do
	sticks.z = clampf(nose.x * 0.6, -0.5, 0.5) if body.y.y > 0.7 else 0.0
	sticks.w = _throttle_for((pull + Vector3.UP * lift).length() / maxf(body.y.y, 0.55))


## Steady pitch rate (degrees per second, negative = nose up) with strong thrust.
func _pull(rate: float, push: float, delta: float) -> void:
	sticks = Vector4(0.0, signf(rate) * _stick_for(absf(rate), _drone.config.rate_pitch), 0.0, _throttle_for(push))
	_measure(Vector3.RIGHT, delta)


func _measure(axis: Vector3, delta: float) -> void:
	_turned += absf(rad_to_deg((_drone.global_basis.orthonormalized().transposed() * _drone.angular_velocity).dot(axis))) * delta


func _speed_ahead() -> float:
	return _drone.linear_velocity.dot(-_home.basis.z)


## Throttle that gives this acceleration (m/s²) along the drone's own axis.
func _throttle_for(acceleration: float) -> float:
	var ratio := maxf(_drone.model.battery.get_voltage_ratio(), 0.1)
	return sqrt(clampf(_drone.mass * acceleration / (4.0 * _drone.config.motor_max_thrust * ratio * ratio), 0.0, 1.0))


static func _stick_for(degrees: float, curve: DroneConfig.AxisRate) -> float:
	var low := 0.0
	var high := 1.0
	for i in 12:
		var middle := (low + high) * 0.5
		if rad_to_deg(FlightController.stick_to_rate(middle, curve)) < degrees:
			low = middle
		else:
			high = middle
	return (low + high) * 0.5
