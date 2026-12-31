class_name TestSuite
extends Node
## Shared helpers for the headless test suites.

const TICK := 1.0 / 240.0

var failures := 0
var checks := 0
var arguments := PackedStringArray()
var _drones: Array[Drone] = []


func run() -> void:
	pass


func _check(label: String, ok: bool, detail := "") -> void:
	checks += 1
	if not ok:
		failures += 1
	print("  [%s] %s  %s" % ["ok" if ok else "FAIL", label, detail])


func _near(label: String, value: float, expected: float, tolerance: float) -> void:
	_check(label, absf(value - expected) <= tolerance,
		"%.4f (expected %.4f +/- %.4f)" % [value, expected, tolerance])


## Number of a controller nobody has connected. With 0 the tests would meddle with a radio
## that is plugged in, and its own axis order would apply.
const TEST_PAD := 6


func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame


func _spawn(height := 1000.0, attitude := Basis.IDENTITY) -> Drone:
	for d in _drones:
		d.queue_free()
	_drones.clear()
	var drone: Drone = preload("res://scenes/drone/drone.tscn").instantiate()
	add_child(drone)
	_drones.append(drone)
	drone.reset_to(Transform3D(attitude, Vector3(0, height, 0)))
	await _ticks(2)
	return drone


func _gyro(d: Drone) -> Vector3:
	return d.global_basis.transposed() * d.angular_velocity


func _tilt_deg(d: Drone) -> float:
	return rad_to_deg(d.global_basis.y.angle_to(Vector3.UP))


## A map of the user with hills, a lake, a road, buildings, blocks and gates.
func _save_sample_map() -> String:
	var d := MapDesign.create("Deneme Haritası")
	d["id"] = "own_sample"
	d["seed"] = 77
	d["water"] = true
	d["water_level"] = -3.0
	for i in 20:
		d["strokes"].append(["raise", -110, -70, 40.0, 0.9])
		d["strokes"].append(["lower", 90, 70, 26.0, 0.6])
	for i in 40:
		d["strokes"].append(["paved", -40.0 + i * 2.0, 24.0, 4.0, 0.0])
	d["strokes"].append(["clear", 0, -60, 30.0, 0.0])
	for o: Array in [["gate_start", 0, -14, 0], ["gate_square", 24, -44, -40], ["gate_arch", 4, -78, 60], ["gate_tower", -34, -60, 130], ["gate_square", -34, -20, 180],
			["windmill", -60, -20, 30], ["barn", 52, -20, 90], ["street_lamp", 0, 30, 0], ["bus", 20, 24, 90], ["oak", 12, 6, 0], ["flag", 8, -30, 0]]:
		var object := ObjectCatalog.create(o[0])
		object["x"] = o[1]
		object["z"] = o[2]
		object["yaw"] = o[3]
		d["objects"].append(object)
	for o: Array in [["box", -14, 44, [10, 16, 10]], ["tunnel", 44, -64, [7, 5, 14]], ["ring", -8, -46, [7, 7, 0.8]], ["ramp", 34, 10, [6, 3, 8]]]:
		var block := ObjectCatalog.create(o[0])
		block["x"] = o[1]
		block["z"] = o[2]
		block["size"] = o[3]
		d["objects"].append(block)
	MapDesign.save_design(MapDesign.sanitize(d))
	return d["id"]


func _add_ground() -> StaticBody3D:
	# One-sided triangles, like the terrain: the hardest case for tunnelling.
	var body := StaticBody3D.new()
	var shape := ConcavePolygonShape3D.new()
	var s := 60.0
	shape.set_faces(PackedVector3Array([
		Vector3(-s, 0, -s), Vector3(s, 0, -s), Vector3(s, 0, s),
		Vector3(-s, 0, -s), Vector3(s, 0, s), Vector3(-s, 0, s)]))
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)
	add_child(body)
	return body
