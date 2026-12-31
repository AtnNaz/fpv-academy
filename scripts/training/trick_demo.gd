class_name TrickDemo
extends Node3D
## Shows a trick before the student tries it: a second real drone flies it with
## TrickPilot, seen from the side and slowed down while it happens. Its path stays
## visible, and the HUD shows its sticks.

signal ended

const SLOW := 0.32
const CLOSE: Array[String] = ["TRICK_ROLL", "TRICK_FLIP"]
const FADE := 1.0              # s, how long the last picture stays

var drone: Drone
var pilot := TrickPilot.new()
var running := false

var _visual := DroneVisual.new()
var _camera := Camera3D.new()
var _trail := MeshInstance3D.new()
var _points: Array[Vector3] = []
var _home := Transform3D.IDENTITY
var _after := 0.0
var _look := Vector3.ZERO
var _time := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.fov = 46
	_camera.far = 3000
	add_child(_camera)
	var line := StandardMaterial3D.new()
	line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.albedo_color = Color(1.0, 0.25, 0.18, 0.75)
	line.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	line.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail.material_override = line
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)


## home: a point on the ground; the trick is flown towards its -Z.
func start(trick: String, id: String, home: Transform3D) -> void:
	stop()
	_home = home
	drone = preload("res://scenes/drone/drone.tscn").instantiate()
	drone.collision_layer = 0
	drone.collision_mask = 0
	add_child(drone)
	drone.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	var tuning: Dictionary = DroneLibrary.get_preset(id)["tuning"]
	drone.apply_config(DroneLibrary.build(id, tuning))
	drone.model.battery.infinite = true
	_visual = DroneVisual.new()
	add_child(_visual)
	_visual.magnify = 1.3 if trick in CLOSE else 2.4
	_visual.setup(drone)
	_visual.rebuild(DroneLibrary.get_frame(tuning["frame"]), "yellow", int(tuning["prop_blades"]))
	drone.reset_to(home.translated(Vector3.UP * float(TrickPilot.HEIGHT[trick])))
	drone.set_armed(true)
	pilot.start(trick, drone, home)
	_points.clear()
	_after = 0.0
	_time = 0.0
	_look = home.origin + Vector3.UP * float(TrickPilot.HEIGHT[trick])
	running = true
	_camera.make_current()


func stop() -> void:
	if drone != null:
		drone.queue_free()
		_visual.queue_free()
		drone = null
	_trail.mesh = null
	if running:
		running = false
		Engine.time_scale = 1.0
		ended.emit()


func get_progress() -> float:
	return clampf(_time / 6.0, 0.0, 1.0)


func _notification(what: int) -> void:
	# The menus must not run in slow motion.
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_EXIT_TREE:
		Engine.time_scale = 1.0


func _physics_process(delta: float) -> void:
	if not running or drone.is_teleporting():
		return
	_time += delta
	pilot.step(delta)
	Engine.time_scale = SLOW if pilot.in_trick else 1.0
	if pilot.in_trick and (_points.is_empty() or _points[-1].distance_to(drone.global_position) > 0.12):
		_points.append(drone.global_position)
		_draw_trail()
	if pilot.done:
		_after += delta
		if _after > FADE:
			stop()


func _process(delta: float) -> void:
	if not running:
		return
	# Beside the path, far enough back for the whole trick.
	var at := drone.get_global_transform_interpolated().origin
	_look = _look.lerp(at, 1.0 - exp(-delta * 6.0 / maxf(Engine.time_scale, 0.1)))
	var close := pilot._trick in CLOSE
	var distance := 2.6 if close else 9.0
	var side := _home.basis.x * 0.86 + _home.basis.z * (0.5 if close else 0.35)
	_camera.look_at_from_position(_look + side * distance + Vector3.UP * distance * 0.16, _look)


## A thin upright band along the path.
func _draw_trail() -> void:
	if _points.size() < 2:
		return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _points.size():
		var along := _points[mini(i + 1, _points.size() - 1)] - _points[maxi(i - 1, 0)]
		var wide := along.cross(_home.basis.x)
		wide = wide.normalized() * 0.03 if wide.length() > 0.001 else Vector3.UP * 0.03
		mesh.surface_add_vertex(_points[i] - wide)
		mesh.surface_add_vertex(_points[i] + wide)
	mesh.surface_end()
	_trail.mesh = mesh
