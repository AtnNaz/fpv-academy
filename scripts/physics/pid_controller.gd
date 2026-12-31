class_name PIDController
extends RefCounted
## Rate PID. Output is a normalised torque request for the mixer.

## While the setpoint is changing quickly, the remaining error is only motor lag
## and says nothing about steady disturbances. Integrating it would cause drift
## after the sticks are released, so integration fades out ("I-term relax").
const RELAX_FILTER_HZ := 3.0
const RELAX_THRESHOLD := 0.7   # rad/s of setpoint change that stops integration

var kp := 0.0
var ki := 0.0
var kd := 0.0
var kff := 0.0
var i_limit := 0.2
var d_filter_hz := 70.0

var _integral := 0.0
var _last_measurement := 0.0
var _last_setpoint := 0.0
var _slow_setpoint := 0.0
var _d_filtered := 0.0
var _primed := false


func setup(gains: DroneConfig.AxisPid, filter_hz: float) -> void:
	kp = gains.p
	ki = gains.i
	kd = gains.d
	kff = gains.ff
	i_limit = gains.i_limit
	d_filter_hz = filter_hz


func reset() -> void:
	_integral = 0.0
	_d_filtered = 0.0
	_primed = false


## freeze_integral is set while the motors are saturated: the error cannot be
## corrected then, and integrating it would only cause overshoot later.
func update(dt: float, setpoint: float, measurement: float, freeze_integral: bool) -> float:
	if not _primed:
		_last_measurement = measurement
		_last_setpoint = setpoint
		_slow_setpoint = setpoint
		_primed = true

	var error := setpoint - measurement
	_slow_setpoint += (setpoint - _slow_setpoint) * (1.0 - exp(-TAU * RELAX_FILTER_HZ * dt))
	if not freeze_integral:
		var relax := maxf(1.0 - absf(setpoint - _slow_setpoint) / RELAX_THRESHOLD, 0.0)
		_integral = clampf(_integral + ki * error * relax * dt, -i_limit, i_limit)

	# D acts on the measurement, not the error, so stick movements do not cause
	# spikes. A first-order low-pass keeps gyro noise out of the motors.
	var raw_d := -(measurement - _last_measurement) / dt
	_d_filtered += (raw_d - _d_filtered) * (1.0 - exp(-TAU * d_filter_hz * dt))

	# Feed-forward reacts to stick movement before an error has built up.
	var feed_forward := kff * (setpoint - _last_setpoint) / dt
	_last_measurement = measurement
	_last_setpoint = setpoint
	return kp * error + _integral + kd * _d_filtered + clampf(feed_forward, -0.4, 0.4)
