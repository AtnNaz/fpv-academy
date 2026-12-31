class_name SimEnvironment
extends Node3D
## Base class for every map. A map JSON names a script that extends this.

var data: Dictionary = {}
var default_gates := Node3D.new()
## Timed straight, on maps that have one.
var speed_course: SpeedCourse


## Creates terrain, structures, lighting and collision.
func build(_map_data: Dictionary) -> void:
	pass


## quality: -1 very low .. 3 ultra, see GraphicsQuality.pick(). May be called again at any time.
func apply_quality(_quality: int) -> void:
	pass


func apply_weather(_id: String) -> void:
	pass


## Visual reaction to wind (grass, trees). The drone gets it from the manager.
func set_visual_wind(_wind: Vector3) -> void:
	pass


## Boards with the record of the current drone, on maps with a timed straight.
func refresh_record() -> void:
	pass


func is_indoor() -> bool:
	return data.get("indoor", false)


func get_ground_height(_x: float, _z: float) -> float:
	return 0.0


func get_spawn() -> Transform3D:
	var spawn: Dictionary = data.get("spawn", {})
	var p: Array = spawn.get("position", [0, 0])
	return Transform3D(Basis(Vector3.UP, deg_to_rad(spawn.get("heading_deg", 0.0))),
		Vector3(p[0], get_ground_height(p[0], p[1]) + get_spawn_clearance(), p[1]))


func get_spawn_clearance() -> float:
	return 0.08  # the launch pad is 3 cm thick


func is_inside_bounds(p: Vector3) -> bool:
	if p.y > float(data.get("ceiling_m", 200.0)) or p.y < -50.0:
		return false
	if data.has("bounds_half_size_m"):
		var half: Array = data["bounds_half_size_m"]
		return absf(p.x) < half[0] and absf(p.z) < half[1]
	return Vector2(p.x, p.z).length() < data.get("bounds_radius_m", 500.0)


## Gates that belong to the map for free flight. Races, lessons and the editor
## bring their own, so they switch these off, including their collision.
func set_default_gates_enabled(enabled: bool) -> void:
	default_gates.visible = enabled
	for body in default_gates.find_children("*", "StaticBody3D", true, false):
		body.collision_layer = 1 if enabled else 0


func _build_default_gates() -> void:
	add_child(default_gates)
	for g: Dictionary in data.get("gates", []):
		var gate := GateBuilder.create(g["type"])
		gate.transform = place(g["position"], g["heading_deg"])
		default_gates.add_child(gate)
	for f: Array in data.get("flags", []):
		var flag := GateBuilder.create_flag()
		flag.transform = place(f, fposmod(float(f[0]) * 7.0, 40.0) - 20.0)
		default_gates.add_child(flag)


## Transform on the ground at map coordinates [x, z].
func place(p: Array, heading: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(heading)),
		Vector3(p[0], get_ground_height(p[0], p[1]), p[1]))
