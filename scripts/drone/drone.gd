class_name Drone
extends RigidBody3D
## Rigid body that carries the QuadcopterPhysics model. Receives stick values
## through set_sticks(); does not read input devices or touch the UI.

signal armed_changed(armed: bool)
signal mode_changed(mode: FlightController.Mode)
signal impact(speed: float)
signal crashed

## Rolling over from the back, as with the "turtle mode" of real racing drones.
const FLIP_STICK := 0.3        # the stick has to mean it
const FLIP_WAIT := 0.35        # s on its back before the sticks do this
const FLIP_FINISH := 1.2      # s it may go on by itself once it is past the edge
const FLIP_RATE := 4.0         # rad/s with full stick

var config: DroneConfig
var model := QuadcopterPhysics.new()
var armed := false
var grounded := false
var is_crashed := false
## Set for the drone of the pilot: a stick turns it over when it lies on its back.
var can_flip_over := false
var flipping := false

var _roll := 0.0
var _pitch := 0.0
var _yaw := 0.0
var _throttle := 0.0

var _teleport_pending := false
var _teleport_target := Transform3D.IDENTITY
var _expected_velocity := Vector3.ZERO
var _has_expected_velocity := false
var _impact_cooldown := 0.0
var _on_back := 0.0
var _flip_stick := Vector2.ZERO   # roll or yaw, pitch: the turn under way
var _flip_past := 0.0
var _flip_effort := 1.0       # grows while something holds the drone back
var _since_contact := 1.0


func _ready() -> void:
	if config == null:
		apply_config(DroneLibrary.build("freestyle"))
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 6
	# All drag comes from QuadcopterPhysics, so the engine's own damping is off.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	var surface := PhysicsMaterial.new()
	surface.friction = 0.7
	surface.bounce = 0.2
	physics_material_override = surface


func apply_config(new_config: DroneConfig) -> void:
	config = new_config
	model.setup(config)
	mass = config.mass
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	inertia = config.inertia
	var shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape == null:
		shape = CollisionShape3D.new()
		shape.name = "CollisionShape3D"
		add_child(shape)
	var box := BoxShape3D.new()
	box.size = config.collision_size
	box.margin = 0.005
	shape.shape = box


## Lies on the ground upside down or on its side, so that a stick can turn it over.
func is_on_back() -> bool:
	return _on_back >= FLIP_WAIT


## Extra mass carried under the drone (kg). Changes how it really flies.
func set_payload(kilograms: float) -> void:
	mass = config.mass + kilograms
	# A slung load resists tilting more than turning.
	var arm := config.arm_length * 0.7
	inertia = config.inertia + Vector3(1.0, 0.35, 1.0) * kilograms * arm * arm
	model.inertia = inertia


## Throttle that holds the current mass in the air.
func get_hover_throttle() -> float:
	return clampf(sqrt(mass * 9.81 / (4.0 * config.motor_max_thrust)), 0.05, 0.95)


## How far the roll and pitch sticks are pushed together, 0 to 1.
func get_stick_lean() -> float:
	return minf(Vector2(_roll, _pitch).length(), 1.0)


func set_sticks(roll: float, pitch: float, yaw: float, throttle: float) -> void:
	_roll = clampf(roll, -1.0, 1.0)
	_pitch = clampf(pitch, -1.0, 1.0)
	_yaw = clampf(yaw, -1.0, 1.0)
	_throttle = clampf(throttle, 0.0, 1.0)


## Roll, pitch, yaw -1..1 and throttle 0..1.
func get_sticks() -> Array[float]:
	return [_roll, _pitch, _yaw, _throttle]


func set_armed(value: bool) -> void:
	if armed == value:
		return
	armed = value
	if armed:
		is_crashed = false
	armed_changed.emit(armed)


func set_mode(mode: FlightController.Mode) -> void:
	if model.flight.mode == mode:
		return
	model.flight.mode = mode
	mode_changed.emit(mode)


## Places the drone at rest, disarmed, with a fresh battery.
func reset_to(target: Transform3D) -> void:
	set_armed(false)
	is_crashed = false
	model.reset()
	# Drones on long legs would start with their feet in the ground.
	var legs := maxf(config.collision_size.y * 0.5 - 0.05, 0.0) if config != null else 0.0
	_teleport(target.translated(Vector3.UP * legs))


## Turns a flipped drone upright where it lies, keeping heading and battery.
func recover_upright() -> void:
	set_armed(false)
	is_crashed = false
	var nose := -global_basis.z
	var heading := Vector3(nose.x, 0, nose.z)
	if heading.length_squared() < 0.01:
		heading = Vector3.FORWARD
	_teleport(Transform3D(Basis.looking_at(heading.normalized()),
		global_position + Vector3.UP * 0.25))


## True until a requested reset has reached the physics engine; positions read
## before that are still the old ones.
func is_teleporting() -> bool:
	return _teleport_pending


func get_speed() -> float:
	return linear_velocity.length()


func _teleport(target: Transform3D) -> void:
	set_sticks(0, 0, 0, 0)
	_teleport_target = target
	_teleport_pending = true


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _teleport_pending:
		_teleport_pending = false
		state.transform = _teleport_target
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_has_expected_velocity = false
		_impact_cooldown = 0.2
		# Without this the camera would be seen sweeping across the map.
		reset_physics_interpolation.call_deferred()
		return

	var dt := state.step
	grounded = state.get_contact_count() > 0
	_detect_impact(state.linear_velocity, dt)

	var attitude := state.transform.basis.orthonormalized()
	if can_flip_over and _flip_over(state, attitude, dt):
		return
	model.step(dt, attitude, state.linear_velocity, state.angular_velocity,
		_roll, _pitch, _yaw, _throttle, armed, grounded)
	state.apply_central_force(model.force)
	state.apply_torque(model.torque)

	_expected_velocity = state.linear_velocity \
		+ (model.force * state.inverse_mass + state.total_gravity) * dt
	_has_expected_velocity = true


## Turtle mode: the motors on one side run backwards, lift that side off the ground and roll the
## drone over its other edge. Roll and yaw turn it about its nose, pitch over the nose.
## Returns true while it moves the drone in place of the flight model.
func _flip_over(state: PhysicsDirectBodyState3D, attitude: Basis, dt: float) -> bool:
	_since_contact = 0.0 if grounded else _since_contact + dt
	var up := attitude.y.y
	var lying := up < 0.7 and _since_contact < 0.2 and state.linear_velocity.length() < 1.5
	_on_back = _on_back + dt if lying else 0.0
	var aside := _roll if absf(_roll) >= absf(_yaw) else _yaw
	var sticks := Vector2(0.0, _pitch) if absf(_pitch) > absf(aside) else Vector2(aside, 0.0)
	if flipping and up > 0.0:
		# Past the edge it finishes the turn, or it would fall back when the stick is let go.
		_flip_past += dt
		sticks = _flip_stick
	var level := up > 0.93 or _flip_past > FLIP_FINISH
	if sticks.length() < FLIP_STICK or not (flipping or is_on_back()) or level or _since_contact > 0.6:
		flipping = false
		_flip_past = 0.0
		return false
	_flip_stick = sticks
	var ahead := sticks.y != 0.0
	var stick := sticks.x + sticks.y
	if not flipping:
		flipping = true
		_flip_effort = 1.0
		if armed:
			set_armed.call_deferred(false)
		model.flight.reset()
	_on_back = FLIP_WAIT

	# Both turns are about an axis that keeps its direction in the drone while it rolls over.
	var axis := (Vector3.LEFT if ahead else Vector3.FORWARD) * signf(stick)
	var rate := axis.dot(attitude.transposed() * state.angular_velocity)
	var wanted := FLIP_RATE * remap(absf(stick), FLIP_STICK, 1.0, 0.6, 1.0)
	_flip_effort = minf(_flip_effort + dt * 3.0, 5.0) if rate < wanted * 0.4 else maxf(_flip_effort - dt * 4.0, 1.0)
	var side := axis.cross(Vector3.UP)          # of the motors that lift
	var weight := mass * 9.81
	var thrust := 0.0
	if up < 0.0:
		thrust = weight * clampf(0.62 + (wanted - rate) * 0.25 * _flip_effort, 0.0, 1.0 + 0.6 * _flip_effort)
	var most := weight * config.arm_length
	var push := clampf((wanted - rate) * 15.0 * _flip_effort * mass * pow(config.arm_length, 2.0), -most, most * 0.8 * _flip_effort)
	var arm := side * config.arm_length * 0.7
	model.force = attitude * (Vector3.DOWN * thrust)
	model.torque = attitude * (arm.cross(Vector3.DOWN * thrust) + axis * push)
	for m in model.motors:
		var works := up < 0.0 and m.position.dot(side) > 0.0
		m.speed = move_toward(m.speed, 0.45 if works else 0.0, dt * 6.0)
		m.thrust = 0.0
		m.reaction_torque = 0.0
	state.apply_central_force(model.force)
	state.apply_torque(model.torque)
	# Dropping onto its feet is no new crash.
	_has_expected_velocity = false
	_impact_cooldown = 0.4
	return true


## An impact is a velocity change our own forces and gravity do not explain.
## Its size is how much speed the obstacle took away.
func _detect_impact(velocity: Vector3, dt: float) -> void:
	_impact_cooldown = maxf(_impact_cooldown - dt, 0.0)
	if not _has_expected_velocity:
		return
	var change := (velocity - _expected_velocity).length()
	if change < config.impact_count_speed:
		return
	if _impact_cooldown <= 0.0:
		_impact_cooldown = 0.25
		impact.emit.call_deferred(change)
	if change >= config.impact_crash_speed and not is_crashed:
		is_crashed = true
		set_armed.call_deferred(false)
		crashed.emit.call_deferred()
