class_name QuadcopterPhysics
extends RefCounted
## Turns stick input and the current motion of the body into a force and torque.
## Knows nothing about nodes, rendering, input devices or UI. The rigid body
## (drone.gd) applies the result; gravity and contacts are left to the engine.

const AIR_DENSITY := 1.225

var config: DroneConfig
var motors: Array[MotorModel] = []
var battery := BatteryModel.new()
var flight := FlightController.new()
var wind := Vector3.ZERO           # m/s, world frame
var inertia := Vector3.ONE         # kg m^2 including any load

var force := Vector3.ZERO          # N, world frame
var torque := Vector3.ZERO         # N·m, world frame


func setup(drone_config: DroneConfig) -> void:
	config = drone_config
	inertia = config.inertia
	motors.clear()
	var a := config.arm_length / sqrt(2.0)
	# X layout, "props in": diagonal pairs share a direction so reaction torques
	# cancel in hover. Order: front right, front left, rear right, rear left.
	_add_motor(Vector3(a, 0, -a), 1.0)
	_add_motor(Vector3(-a, 0, -a), -1.0)
	_add_motor(Vector3(a, 0, a), -1.0)
	_add_motor(Vector3(-a, 0, a), 1.0)
	battery.setup(config)
	flight.setup(config, motors)


func reset() -> void:
	for m in motors:
		m.reset()
	battery.reset()
	flight.reset()
	force = Vector3.ZERO
	torque = Vector3.ZERO


## Advances motors, battery and flight controller by dt and updates force/torque.
func step(dt: float, attitude: Basis, velocity: Vector3, angular_velocity: Vector3,
		roll: float, pitch: float, yaw: float, throttle: float,
		armed: bool, grounded: bool) -> void:
	var to_body := attitude.transposed()
	var gyro := to_body * angular_velocity
	var air := to_body * (velocity - wind)   # velocity through the air, body frame

	if armed:
		flight.update(dt, attitude, gyro, roll, pitch, yaw, throttle, grounded)
	else:
		flight.reset()

	var body_force := Vector3.ZERO
	var body_torque := Vector3.ZERO
	var voltage_ratio := battery.get_voltage_ratio()
	var total_rps := 0.0
	for i in 4:
		var m := motors[i]
		# Rotor velocity includes the part from body rotation: v + w x r (Y only).
		var axial := air.y + gyro.z * m.position.x - gyro.x * m.position.z
		m.step(dt, flight.motor_commands[i], voltage_ratio, axial)
		body_force.y += m.thrust
		# r x F for a force along +Y.
		body_torque.x -= m.position.z * m.thrust
		body_torque.z += m.position.x * m.thrust
		body_torque.y += m.reaction_torque
		total_rps += m.get_rps()
	battery.step(dt, motors)

	# Frame drag: F = 1/2 rho CdA |v| v, with a different area for each direction.
	var pressure := 0.5 * AIR_DENSITY * air.length()
	body_force -= pressure * config.drag_area * air

	# Spinning rotors also resist sideways motion, roughly in proportion to rotor
	# speed times airspeed. This dominates at low speed, where v^2 is tiny.
	var rotor_drag := config.prop_in_plane_drag * total_rps
	body_force.x -= rotor_drag * air.x
	body_force.z -= rotor_drag * air.z

	body_torque -= gyro * gyro.length() * config.angular_drag

	# Gyroscopic coupling: with unequal inertias, spinning about two axes at once
	# creates torque about the third (Euler's equations, -w x (I w)). Godot's
	# rigid body does not include this term; tests/ checks momentum conservation.
	body_torque -= gyro.cross(inertia * gyro)

	force = attitude * body_force
	torque = attitude * body_torque


func get_average_motor_speed() -> float:
	return (motors[0].speed + motors[1].speed + motors[2].speed + motors[3].speed) * 0.25


func _add_motor(position: Vector3, spin: float) -> void:
	var m := MotorModel.new()
	m.setup(config, position, spin)
	motors.append(m)
