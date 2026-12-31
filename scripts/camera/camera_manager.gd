class_name CameraManager
extends Node3D
## One camera with three views of a drone: FPV, chase and inspection orbit.
## Runs per rendered frame on the interpolated drone transform.

signal view_changed(view: View)

enum View { FPV, CHASE, INSPECT }

const CHASE_DISTANCE := 1.9
const CHASE_HEIGHT := 0.65
const INSPECT_MIN := 0.28
const INSPECT_MAX := 6.0

var drone: Drone
var view := View.FPV
## Slow automatic orbit, used behind the main menu.
var auto_orbit := false
## Speed of a replay; the shaking slows down and stops with it.
var pace := 1.0

var _camera := Camera3D.new()
var _noise := FastNoiseLite.new()
var _time := 0.0
var _smoothed := Quaternion.IDENTITY
var _chase_heading := Vector3.FORWARD
var _orbit := Vector2(0.7, 0.35)     # yaw, pitch
var _orbit_distance := 0.62
var _orbit_offset := -0.27
var _orbit_zoom := 1.0
var _scale := 1.0
var _tilt := deg_to_rad(20.0)
var _snap := true


func _ready() -> void:
	# This node places itself from an already interpolated transform.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 100   # after the drone model has moved
	add_child(_camera)
	_camera.near = 0.02
	_camera.far = 3000.0
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_camera.make_current()
	_noise.frequency = 1.0
	SettingsManager.changed.connect(func(key: String, _value: Variant) -> void:
		if key == "camera_fov": _apply_view())
	_apply_view()


func set_view(new_view: View) -> void:
	view = new_view
	snap()
	_apply_view()
	view_changed.emit(view)


func next_view() -> void:
	set_view((view + 1) % View.size() as View)


## Jump to the target instead of gliding there (after a reset, for example).
func make_current() -> void:
	_camera.make_current()


func set_tilt(degrees: float) -> void:
	_tilt = deg_to_rad(degrees)


## Shifts the picture sideways while orbiting behind a menu.
func set_orbit_offset(offset: float, zoom := 1.0) -> void:
	_orbit_offset = offset
	_orbit_zoom = zoom
	_apply_view()


## Views keep their framing whatever the size of the drone.
func set_drone_size(arm_length: float, camera_tilt: float, bulk := 1.0) -> void:
	_scale = arm_length / 0.11
	_orbit_distance = 0.68 * _scale * bulk
	_tilt = deg_to_rad(camera_tilt)
	_apply_view()


func snap() -> void:
	_snap = true


func _process(delta: float) -> void:
	if drone == null:
		return
	_time += delta * pace
	var target := drone.get_global_transform_interpolated()
	if _snap:
		_smoothed = target.basis.get_rotation_quaternion()
		_chase_heading = _heading(target.basis, Vector3.FORWARD)
	match view:
		View.FPV:
			_update_fpv(target, delta)
		View.CHASE:
			_update_chase(target, delta)
		View.INSPECT:
			_update_inspect(target, delta)
	_snap = false


## Drag to orbit and scroll to zoom in the inspection view.
func _unhandled_input(event: InputEvent) -> void:
	if view != View.INSPECT or auto_orbit:
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_orbit.x -= event.relative.x * 0.006
		_orbit.y = clampf(_orbit.y + event.relative.y * 0.006, -0.3, 1.45)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_orbit_distance = maxf(_orbit_distance * 0.9, INSPECT_MIN * _scale)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_orbit_distance = minf(_orbit_distance * 1.1, INSPECT_MAX)


func _apply_view() -> void:
	# Behind the menu the drone sits right of the centre, clear of the buttons.
	_camera.h_offset = _orbit_offset * _orbit_distance * _orbit_zoom if auto_orbit else 0.0
	if view == View.FPV:
		# The setting is horizontal FOV at 16:9; Godot wants the vertical one.
		var horizontal := deg_to_rad(SettingsManager.get_value("camera_fov"))
		_camera.fov = rad_to_deg(2.0 * atan(tan(horizontal * 0.5) * 9.0 / 16.0))
		_camera.cull_mask = 0xFFFFF & ~DroneVisual.LAYER
	else:
		_camera.fov = 62.0 if view == View.CHASE else 42.0
		_camera.cull_mask = 0xFFFFF


func _update_fpv(target: Transform3D, delta: float) -> void:
	# The camera is bolted to the frame, so it takes the drone's full rotation.
	var rotation_now := target.basis.get_rotation_quaternion()
	var smoothing: float = SettingsManager.get_value("camera_smoothing")
	if smoothing > 0.0:
		_smoothed = _smoothed.slerp(rotation_now, 1.0 - exp(-delta / (smoothing * 0.12)))
	else:
		_smoothed = rotation_now
	var tilt := Basis(Vector3.RIGHT, _tilt)
	_camera.global_transform = Transform3D(Basis(_smoothed) * tilt * _vibration(),
		_eye(target))


## The camera sits above the box that touches the ground. On its back the drone would look out
## from under the grass, so the eye never goes below the lowest corner of that box.
func _eye(target: Transform3D) -> Vector3:
	var place := target * drone.config.camera_position
	var half := drone.config.collision_size * 0.5
	var b := target.basis
	var lowest := target.origin.y - absf(b.x.y) * half.x - absf(b.y.y) * half.y - absf(b.z.y) * half.z
	place.y = maxf(place.y, lowest + 0.035)
	return place


## Where the FPV camera looks, whatever view is on screen.
func get_fpv_transform() -> Transform3D:
	var target := drone.global_transform
	return Transform3D(target.basis.orthonormalized() * Basis(Vector3.RIGHT, _tilt), target * drone.config.camera_position)


## Fine shake that grows with motor speed, plus a little buffeting with airspeed.
func _vibration() -> Basis:
	var amount: float = SettingsManager.get_value("camera_vibration")
	if amount <= 0.0:
		return Basis.IDENTITY
	var motor := drone.model.get_average_motor_speed()
	var strength := amount * (motor * motor * 0.0042 + minf(drone.get_speed() / 40.0, 1.0) * 0.0016)
	return Basis.from_euler(Vector3(
		_noise.get_noise_2d(_time * 38.0, 0.0),
		_noise.get_noise_2d(_time * 34.0, 50.0) * 0.6,
		_noise.get_noise_2d(_time * 41.0, 100.0)) * strength)


func _update_chase(target: Transform3D, delta: float) -> void:
	# Follow the direction of travel at speed and the nose when slow.
	var flat := Vector3(drone.linear_velocity.x, 0, drone.linear_velocity.z)
	var wanted := _heading(target.basis, _chase_heading)
	wanted = wanted.lerp(flat.normalized(), smoothstep(3.0, 12.0, flat.length()) * 0.6)
	if wanted.length_squared() > 0.01:
		_chase_heading = _chase_heading.slerp(wanted.normalized(), 1.0 - exp(-delta * 4.0)).normalized() \
			if _chase_heading.dot(wanted.normalized()) > -0.99 else wanted.normalized()
	var focus := target.origin + Vector3.UP * 0.12
	var size := lerpf(0.45, 1.0, _scale)   # closer to small drones, but not too close
	var eye := focus - _chase_heading * CHASE_DISTANCE * size + Vector3.UP * CHASE_HEIGHT * size
	_camera.global_position = _avoid_obstacles(focus, eye)
	_camera.look_at(focus + _chase_heading * 0.6)


func _update_inspect(target: Transform3D, delta: float) -> void:
	if auto_orbit:
		_orbit.x += delta * 0.09
	var direction := Vector3(cos(_orbit.y) * sin(_orbit.x), sin(_orbit.y), cos(_orbit.y) * cos(_orbit.x))
	_camera.global_position = _avoid_obstacles(target.origin, target.origin + direction * _orbit_distance * (_orbit_zoom if auto_orbit else 1.0))
	_camera.look_at(target.origin)


func _avoid_obstacles(from: Vector3, to: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return to
	return (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.08


static func _heading(attitude: Basis, fallback: Vector3) -> Vector3:
	var nose := Vector3(-attitude.z.x, 0, -attitude.z.z)
	return nose.normalized() if nose.length_squared() > 0.05 else fallback
