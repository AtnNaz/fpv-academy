class_name FlightController
extends RefCounted
## Simulated flight controller firmware: sticks -> rate targets -> PID -> mixer.
##
## Body frame: +X right, +Y up, -Z forward (Godot convention).
## Stick signs: roll + = right, pitch + = forward (nose down), yaw + = right.
## By the right-hand rule those motions are all NEGATIVE rotations about
## X (pitch), Y (yaw) and Z (roll), hence the minus signs below.

enum Mode { ACRO, ANGLE }

var mode := Mode.ANGLE
var max_tilt := deg_to_rad(40.0)
var target_rate := Vector3.ZERO        # rad/s, body frame
var motor_commands := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
var saturated := false

var _config: DroneConfig
var _pid_x := PIDController.new()
var _pid_y := PIDController.new()
var _pid_z := PIDController.new()
var _mix := PackedVector3Array()       # torque contribution signs of each motor
var _demand := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])


func setup(config: DroneConfig, motors: Array[MotorModel]) -> void:
	_config = config
	max_tilt = config.angle_max_tilt
	_pid_x.setup(config.pid_pitch, config.d_filter_hz)
	_pid_y.setup(config.pid_yaw, config.d_filter_hz)
	_pid_z.setup(config.pid_roll, config.d_filter_hz)
	_mix.clear()
	for m in motors:
		# Torque of thrust T at arm r is r x (0,T,0) = (-r.z T, 0, r.x T).
		# Yaw comes from the propeller reaction, opposite to the spin direction.
		_mix.append(Vector3(-signf(m.position.z), -m.spin, signf(m.position.x)))
	reset()


func reset() -> void:
	_pid_x.reset()
	_pid_y.reset()
	_pid_z.reset()
	target_rate = Vector3.ZERO
	saturated = false
	motor_commands.fill(0.0)


## gyro: angular velocity in the body frame (rad/s).
func update(dt: float, attitude: Basis, gyro: Vector3, roll: float, pitch: float,
		yaw: float, throttle: float, grounded: bool) -> void:
	if mode == Mode.ACRO:
		target_rate = Vector3(
			-stick_to_rate(pitch, _config.rate_pitch),
			-stick_to_rate(yaw, _config.rate_yaw),
			-stick_to_rate(roll, _config.rate_roll))
	else:
		target_rate = _angle_mode_rates(attitude, roll, pitch, yaw)

	# Resting on the ground with no throttle: hold idle. Otherwise the loop would
	# fight the ground, wind up and tip the drone over.
	if grounded and throttle < 0.02:
		_pid_x.reset()
		_pid_y.reset()
		_pid_z.reset()
		motor_commands.fill(_config.motor_idle)
		saturated = false
		return

	var torque := Vector3(
		_pid_x.update(dt, target_rate.x, gyro.x, saturated),
		_pid_y.update(dt, target_rate.y, gyro.y, saturated),
		_pid_z.update(dt, target_rate.z, gyro.z, saturated))
	_mix_motors(throttle, torque)


## "Actual rates" curve: `center` sets the slope around centre stick, `maximum`
## the rate at full stick, and expo how late the extra rate comes in.
static func stick_to_rate(stick: float, rate: DroneConfig.AxisRate) -> float:
	var s := clampf(stick, -1.0, 1.0)
	var a := absf(s)
	var curve := a * (pow(a, 5.0) * rate.expo + a * (1.0 - rate.expo))
	return s * rate.center + signf(s) * maxf(rate.maximum - rate.center, 0.0) * curve


## Self-levelling: find the "up" direction the sticks ask for, and rotate the
## drone's own up axis towards it along the shortest path. Working with
## directions instead of Euler angles means it also recovers from inverted.
func _angle_mode_rates(attitude: Basis, roll: float, pitch: float, yaw: float) -> Vector3:
	var forward := -attitude.z
	var heading := Vector3(forward.x, 0.0, forward.z)
	if heading.length_squared() < 0.04:
		# Nose almost straight up or down: take the heading from the top side.
		heading = Vector3(attitude.y.x, 0.0, attitude.y.z) * -signf(forward.y)
	heading = heading.normalized()
	var right := heading.cross(Vector3.UP)

	var lean := Vector2(roll, pitch).limit_length(1.0)
	var amount := lean.length()
	var desired_up := Vector3.UP
	if amount > 0.0001:
		var direction := (right * lean.x + heading * lean.y) / amount
		var tilt := amount * max_tilt
		desired_up = Vector3.UP * cos(tilt) + direction * sin(tilt)

	# Express the target in the body frame; there the drone's own up is (0,1,0).
	var up_body := attitude.transposed() * desired_up
	var axis := Vector3.UP.cross(up_body)
	var sine := axis.length()
	var angle := atan2(sine, up_body.y)
	if sine > 0.0001:
		axis /= sine
	else:
		axis = Vector3.BACK  # exactly inverted: any axis works, roll is quickest
	var rates := axis * minf(angle * _config.angle_level_gain, _config.angle_max_level_rate)

	# Yaw turns about the world vertical so the horizon stays level in a turn.
	rates += attitude.transposed() * (Vector3.UP * (-yaw * _config.angle_yaw_rate))
	return rates


## Combines throttle and torque requests into four motor commands.
##
## The sum is done in thrust, not in motor speed. Thrust is proportional to
## speed squared, so taking the square root at the end keeps the PID response
## the same at low and high throttle.
func _mix_motors(throttle: float, torque: Vector3) -> void:
	var lowest := INF
	var highest := -INF
	for i in 4:
		var value := _mix[i].dot(torque)
		_demand[i] = value
		lowest = minf(lowest, value)
		highest = maxf(highest, value)

	# If the requested spread cannot fit in 0..1, scale it down evenly. The ratio
	# between axes is kept, so the drone rotates slower but not in a wrong direction.
	var spread := highest - lowest
	var scale := 1.0 / spread if spread > 1.0 else 1.0
	saturated = spread > 1.0

	# "Airmode": move collective thrust just enough for the torque to fit, so
	# there is full control authority even at zero or full throttle.
	var t := clampf(throttle, 0.0, 1.0)
	var collective := clampf(t * t, -lowest * scale, 1.0 - highest * scale)
	for i in 4:
		motor_commands[i] = maxf(
			sqrt(clampf(collective + _demand[i] * scale, 0.0, 1.0)), _config.motor_idle)
