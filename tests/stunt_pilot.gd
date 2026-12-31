class_name StuntPilot
extends RefCounted
## Flies a drone along a timed path in ACRO, through its sticks only. The path is
## a cubic spline; at every tick the pilot works out which way the drone must
## point to produce the needed force, and steers it there. Loops and dives follow
## from the path: at the top of a loop the needed force points down, so it is inverted.

const GRAVITY := Vector3(0, -9.81, 0)
const LEAD := 0.045            # s, compensates for motor and rate-loop lag

var drone: Drone
var duration := 0.0
var time := 0.0
var worst_error := 0.0
var peak_load := 0.0           # g
## Barrel rolls on top of the path: [[start s, end s, turns], ...]
var rolls: Array = []

var _t := PackedFloat64Array()
var _p: Array[Vector3] = []
var _m: Array[Vector3] = []    # second derivatives at the knots
var _up := Vector3.UP
var _target := Basis.IDENTITY
var _has_target := false
var _spin := Vector3.ZERO


## points: [x, y, z, speed] with speed in m/s on arrival.
func setup(target: Drone, points: Array) -> void:
	drone = target
	_p.clear()
	_t = PackedFloat64Array([0.0])
	for i in points.size():
		_p.append(Vector3(points[i][0], points[i][1], points[i][2]))
		if i > 0:
			_t.append(_t[i - 1] + _p[i].distance_to(_p[i - 1]) / ((float(points[i][3]) + float(points[i - 1][3])) * 0.5))
	duration = _t[-1]
	_solve()
	time = 0.0
	_up = Vector3.UP
	_has_target = false


## Natural cubic spline: continuous position, velocity and acceleration.
func _solve() -> void:
	var n := _p.size()
	_m.resize(n)
	_m.fill(Vector3.ZERO)
	var c := PackedFloat64Array()
	c.resize(n)
	var d: Array[Vector3] = []
	d.resize(n)
	d.fill(Vector3.ZERO)
	for i in range(1, n - 1):
		var a := _t[i] - _t[i - 1]
		var b := _t[i + 1] - _t[i]
		var w := 2.0 * (a + b) - a * c[i - 1]
		c[i] = b / w
		d[i] = (((_p[i + 1] - _p[i]) / b - (_p[i] - _p[i - 1]) / a) * 6.0 - d[i - 1] * a) / w
	for i in range(n - 2, 0, -1):
		_m[i] = d[i] - _m[i + 1] * c[i]


func _segment(t: float) -> int:
	var i := 0
	while i < _t.size() - 2 and t > _t[i + 1]:
		i += 1
	return i


func position(t: float) -> Vector3:
	t = clampf(t, 0.0, duration)
	var i := _segment(t)
	var h := _t[i + 1] - _t[i]
	var a := (_t[i + 1] - t) / h
	var b := 1.0 - a
	return _p[i] * a + _p[i + 1] * b + (_m[i] * (a * a * a - a) + _m[i + 1] * (b * b * b - b)) * h * h / 6.0


func velocity(t: float) -> Vector3:
	t = clampf(t, 0.0, duration)
	var i := _segment(t)
	var h := _t[i + 1] - _t[i]
	var a := (_t[i + 1] - t) / h
	var b := 1.0 - a
	return (_p[i + 1] - _p[i]) / h + (_m[i + 1] * (3.0 * b * b - 1.0) - _m[i] * (3.0 * a * a - 1.0)) * h / 6.0


func acceleration(t: float) -> Vector3:
	t = clampf(t, 0.0, duration)
	var i := _segment(t)
	var b := (t - _t[i]) / (_t[i + 1] - _t[i])
	return _m[i].lerp(_m[i + 1], b)


func get_start() -> Transform3D:
	return Transform3D(_attitude(acceleration(0.0) - GRAVITY, velocity(0.0)), position(0.0))


## Body axes for a required force per kilogram and a direction of travel.
func _attitude(force: Vector3, travel: Vector3) -> Basis:
	var along := travel.normalized()
	# With almost no force to give (free fall) the nose simply follows the path,
	# which is how a dive is flown.
	var keep := _up - along * _up.dot(along)
	keep = keep.normalized() if keep.length() > 0.05 else _up
	var need := clampf(force.length() / 6.0, 0.0, 1.0)
	var up := (force.normalized() * need + keep * (1.0 - need) * 0.8).normalized()
	var nose := along - up * along.dot(up)
	if nose.length() < 0.15 and _has_target:
		nose = -_target.z - up * (-_target.z).dot(up)
	nose = nose.normalized()
	_up = up
	return Basis(nose.cross(up), up, -nose)


func step(dt: float) -> void:
	time += dt
	var body := drone.global_basis.orthonormalized()
	var config := drone.config
	var error := position(time) - drone.global_position
	if time > 0.5:
		worst_error = maxf(worst_error, error.length())

	# Air drag is known from the physics model; everything else is feedback.
	var thrust := 0.0
	for m in drone.model.motors:
		thrust += m.thrust
	var drag := (drone.model.force - body.y * thrust) / config.mass
	var wanted := acceleration(time + LEAD) + error * 22.0 + (velocity(time) - drone.linear_velocity) * 7.5
	var force := wanted - GRAVITY - drag
	peak_load = maxf(peak_load, force.length() / 9.81)

	var previous := _target
	_target = _attitude(force, velocity(time + LEAD))
	if _has_target:
		var turned := (previous.transposed() * _target).get_rotation_quaternion()
		_spin = _spin.lerp(_rotation_vector(turned) / dt, 0.35)
	_has_target = true
	var aim := _target
	var extra := 0.0
	for r: Array in rolls:
		if time > r[0] and time < r[1]:
			var share := (time - float(r[0])) / (float(r[1]) - float(r[0]))
			aim = _target * Basis(Vector3.BACK, -TAU * float(r[2]) * smoothstep(0.0, 1.0, share))
			extra = -TAU * float(r[2]) * 6.0 * share * (1.0 - share) / (float(r[1]) - float(r[0]))
	var rate := _rotation_vector((body.transposed() * aim).get_rotation_quaternion()) * 13.0 + _spin * 0.85
	rate.z += extra

	# Throttle for that thrust, including the loss from moving along the axis.
	var needed := maxf(force.dot(body.y), 0.0) * config.mass / (4.0 * config.motor_max_thrust)
	var advance := (body.transposed() * drone.linear_velocity).y / (config.motor_max_rps * config.prop_zero_thrust_pitch)
	var speed := (advance + sqrt(advance * advance + 4.0 * needed)) * 0.5
	drone.set_sticks(-_stick(rate.z, config.rate_roll), -_stick(rate.x, config.rate_pitch), -_stick(rate.y, config.rate_yaw),
		clampf(speed / maxf(drone.model.battery.get_voltage_ratio(), 0.1), 0.0, 1.0))


static func _rotation_vector(q: Quaternion) -> Vector3:
	if q.w < 0.0:
		q = -q
	var axis := Vector3(q.x, q.y, q.z)
	var s := axis.length()
	return axis / s * 2.0 * atan2(s, q.w) if s > 1e-7 else Vector3.ZERO


## Stick deflection that asks the flight controller for this rate.
static func _stick(rate: float, curve: DroneConfig.AxisRate) -> float:
	var low := 0.0
	var high := 1.0
	for i in 14:
		var middle := (low + high) * 0.5
		if FlightController.stick_to_rate(middle, curve) < absf(rate):
			low = middle
		else:
			high = middle
	return signf(rate) * high
