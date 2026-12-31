class_name AutoPilot
extends RefCounted
## Flies a drone in ANGLE mode through its sticks only, exactly as a person does.
## Used by the race opponent and by the tests that prove lessons are flyable.

## Collision layers looked at for obstacles: the map and everything that moves on it.
const SEES := 1 | Mover.LAYER

var drone: Drone
var top_speed := 9.0
var acceleration := 9.0
## Highest point fly_around may use, for buildings with several storeys.
var ceiling := INF

var _detour := Vector3.ZERO
var _top := INF
var _plan_ticks := 0


func setup(target: Drone) -> void:
	drone = target
	drone.set_mode(FlightController.Mode.ANGLE)


## Flies towards a point. pass_speed is the speed to keep on arrival; face is an
## optional world direction for the nose (default: direction of travel).
func fly_to(target: Vector3, pass_speed := 0.0, face := Vector3.ZERO) -> void:
	var offset := target - drone.global_position
	var distance := offset.length()
	var speed := minf(maxf(distance * 1.1, pass_speed), top_speed)
	var wanted := offset / maxf(distance, 0.001) * speed
	wanted.y = clampf(offset.y * 1.8, -3.5, 5.0)
	_track_velocity(wanted, face)


## Like fly_to, but goes over whatever stands in the straight line, or round it
## where there is no way over.
func fly_around(target: Vector3, pass_speed := 0.0, face := Vector3.ZERO) -> void:
	var here := drone.global_position
	if _is_free(here, target):
		_plan_ticks = 0
		fly_to(target, pass_speed, face)
		return
	_plan_ticks -= 1
	if _plan_ticks <= 0:
		_plan_ticks = 24
		_top = _find_top(here, target)
		if _top == INF:
			_plan_ticks = 110
			_detour = _find_way(here, target, drone.get_world_3d().direct_space_state)
	if _top == INF:
		fly_to(here + _detour * 4.0, 2.0, face)
	elif here.y < _top - 0.6:
		fly_to(Vector3(here.x, _top + 0.6, here.z), 0.0, face)
	else:
		fly_to(Vector3(target.x, _top, target.z), 3.0, face)


## The lowest height at which one can climb, cross and descend freely. INF: none.
func _find_top(here: Vector3, target: Vector3) -> float:
	var base := maxf(here.y, target.y)
	for i in 20:
		var y := base + i * 2.0
		if y > ceiling:
			return INF
		var over := Vector3(here.x, y, here.z)
		if i > 0 and not _is_free(here, over):
			return INF
		var above := Vector3(target.x, y, target.z)
		if _is_free(over, above) and _is_free(above, target):
			return y
	return INF


## Room for the whole drone along a line, not only for its centre.
func _is_free(from: Vector3, to: Vector3) -> bool:
	var way := to - from
	if way.length() < 0.05:
		return true
	var side := way.cross(Vector3.UP if absf(way.normalized().y) < 0.95 else Vector3.RIGHT).normalized()
	var up := side.cross(way).normalized()
	var space := drone.get_world_3d().direct_space_state
	for offset: Vector3 in [Vector3.ZERO, side * 0.55, -side * 0.55, up * 0.45, -up * 0.45]:
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(from + offset, to + offset, SEES)).is_empty():
			return false
	return true


## The direction with the most room that still leads roughly to the target.
func _find_way(here: Vector3, target: Vector3, space: PhysicsDirectSpaceState3D) -> Vector3:
	var goal := (target - here).normalized()
	var best := Vector3.UP
	var best_value := -INF
	for up: float in [-0.7, 0.0, 0.7, 1.6]:
		for i in 12:
			var way := Vector3(cos(TAU * i / 12.0), up, sin(TAU * i / 12.0)).normalized()
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(here, here + way * 9.0, SEES))
			var room := 9.0 if hit.is_empty() else here.distance_to(hit["position"])
			if room < 1.6 or (way.y > 0.0 and here.y + way.y * 3.0 > ceiling):
				continue
			# Sticking to the last choice avoids going back and forth.
			var value := minf(room, 7.0) * 0.5 + way.dot(goal) * 2.0 + way.dot(_detour) * 1.4 + way.y * 0.8
			if value > best_value:
				best_value = value
				best = way
	return best


## Passes a gate along its axis: line up in front, then aim along the centre line.
## Call every tick; the caller notices the pass itself.
func fly_through(center: Vector3, forward: Vector3, pass_speed: float) -> void:
	var relative := drone.global_position - center
	var along := relative.dot(forward)              # negative in front of the gate
	var side := (relative - forward * along).length()
	if along > 0.5 or (along > -5.0 and side > 1.0 + maxf(-along - 1.0, 0.0) * 0.45):
		# Wrong side or too far off the axis: go round to the approach point.
		var detour := center - forward * 7.0
		if along > -1.5:
			var lateral := relative - forward * along
			lateral.y = 0.0
			if lateral.length() < 4.0:
				lateral = forward.cross(Vector3.UP) if lateral.length() < 0.1 else lateral.normalized()
				detour = center + lateral.normalized() * 6.0 + forward * minf(along, 2.0)
		fly_to(detour, 3.5)
	elif along < -9.0:
		fly_to(center - forward * 5.0, pass_speed)
	else:
		fly_to(center + forward * minf(along + 4.0, 3.0), pass_speed, forward)


func hold(position: Vector3, face := Vector3.ZERO) -> void:
	fly_to(position, 0.0, face if face != Vector3.ZERO else -drone.global_basis.z)


func land() -> void:
	_track_velocity(Vector3(-drone.linear_velocity.x * 0.2, -0.7, -drone.linear_velocity.z * 0.2), -drone.global_basis.z)


func _track_velocity(wanted: Vector3, face: Vector3) -> void:
	var pull := (wanted - drone.linear_velocity) * 2.4
	var flat := Vector3(pull.x, 0, pull.z).limit_length(acceleration)
	var lift := clampf(9.81 + pull.y * 1.4, 2.0, 22.0)

	# Tilt that turns part of the thrust into the wanted sideways force.
	var nose := -drone.global_basis.z
	nose = Vector3(nose.x, 0, nose.z).normalized()
	var right := nose.cross(Vector3.UP)
	var limit := drone.model.flight.max_tilt
	var pitch := atan2(flat.dot(nose), lift) / limit
	var roll := atan2(flat.dot(right), lift) / limit

	if face == Vector3.ZERO:
		face = Vector3(wanted.x, 0, wanted.z)
	var yaw := 0.0
	if Vector2(face.x, face.z).length() > 0.5:
		yaw = clampf(-nose.signed_angle_to(Vector3(face.x, 0, face.z), Vector3.UP) * 1.8, -1.0, 1.0)

	var up := maxf(drone.global_basis.y.y, 0.4)
	var ratio := drone.model.battery.get_voltage_ratio()
	var strongest := 4.0 * drone.config.motor_max_thrust * ratio * ratio
	drone.set_sticks(roll, pitch, yaw, sqrt(clampf(drone.mass * lift / up / strongest, 0.0, 1.0)))
