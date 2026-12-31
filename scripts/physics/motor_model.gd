class_name MotorModel
extends RefCounted
## One brushless motor with its propeller.
##
## `speed` is the rotor speed as a fraction of the maximum at full battery
## voltage. It follows the command with a first-order lag, because a real rotor
## has inertia and cannot change speed instantly.

var position := Vector3.ZERO  # relative to the centre of mass, body frame
var spin := 1.0               # +1 = counter-clockwise seen from above, -1 = clockwise

var speed := 0.0
var thrust := 0.0             # N, along body +Y
var reaction_torque := 0.0    # N·m about body +Y, acting on the frame
## Share of its thrust a damaged motor still gives. 1 = healthy, 0 = stopped.
var health := 1.0

var _max_thrust := 0.0
var _max_rps := 0.0
var _tau_up := 0.0
var _tau_down := 0.0
var _rotor_inertia := 0.0
var _torque_per_thrust := 0.0
var _zero_thrust_pitch := 0.0


func setup(config: DroneConfig, motor_position: Vector3, spin_direction: float) -> void:
	position = motor_position
	spin = spin_direction
	_max_thrust = config.motor_max_thrust
	_max_rps = config.motor_max_rps
	_tau_up = config.motor_spin_up
	_tau_down = config.motor_spin_down
	_rotor_inertia = config.rotor_inertia
	_torque_per_thrust = config.torque_per_thrust
	_zero_thrust_pitch = config.prop_zero_thrust_pitch


func reset() -> void:
	health = 1.0
	speed = 0.0
	thrust = 0.0
	reaction_torque = 0.0


## command: 0..1 from the mixer. voltage_ratio: battery voltage / full voltage.
## axial_velocity: air speed of the rotor along its own thrust axis (m/s).
func step(dt: float, command: float, voltage_ratio: float, axial_velocity: float) -> void:
	var target := clampf(command, 0.0, 1.0) * voltage_ratio
	var tau := _tau_up if target > speed else _tau_down
	var previous := speed
	# Exact solution of ds/dt = (target - s) / tau over one step. Unlike a plain
	# Euler step it gives the same curve whatever the timestep is.
	speed += (target - speed) * (1.0 - exp(-dt / tau))

	# Static thrust and drag torque both grow with the square of rotor speed.
	var static_thrust := _max_thrust * speed * speed * health

	# A propeller moving along its own axis meets the air at a smaller angle of
	# attack. Thrust falls to zero at the speed where it would simply screw
	# through the air, and rises somewhat when descending. This is what limits
	# top speed, and it also damps roll and pitch rotation.
	var screw_speed := maxf(speed * _max_rps * _zero_thrust_pitch, 0.5)
	var inflow := clampf(1.0 - axial_velocity / screw_speed, 0.0, 1.25)
	thrust = static_thrust * inflow

	# Reaction on the frame: propeller drag, plus the torque that accelerates the
	# rotor. The second term gives quads their immediate yaw "kick".
	var rotor_acceleration := (speed - previous) * _max_rps * TAU / dt
	reaction_torque = -spin * (static_thrust * _torque_per_thrust
		+ _rotor_inertia * rotor_acceleration)


func get_rps() -> float:
	return speed * _max_rps
