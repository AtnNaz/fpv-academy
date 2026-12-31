class_name CampusEnvironment
extends OutdoorEnvironment
## School grounds in autumn: main building with a passage, sports fields, a
## sports hall, a car park and a drone practice corner.


func _build_structures() -> void:
	_school()
	_football()
	_basketball(Vector3(38, 0, 14))
	_parking(Vector3(48, 0, 58))
	_practice(Vector3(-62, 0, -12))
	var hall := ParkStructures.new()
	add_child(hall)
	var node := Node3D.new()
	node.transform = place([76, -14], -90)
	hall.add_child(node)
	hall._hangar(node)
	add_pad()


func _school() -> void:
	var kit := MeshKit.new()
	var ground_floor := 0.3
	# Main wing in two halves, joined above an open passage 9 m wide.
	for s: float in [-1.0, 1.0]:
		_wing(kit, Transform3D(Basis.IDENTITY, Vector3(s * 18.0, ground_floor, -50)), Vector2i(9, 5), 3)
		_wing(kit, Transform3D(Basis.IDENTITY, Vector3(s * 39.0, ground_floor, -38)), Vector2i(5, 13), 3)
	BlockBuilder.walls(kit, "front_cream", at(0, ground_floor + 6.0, -50), Vector3(9, 3.9, 15))
	kit.solid(at(0, ground_floor + 7.95, -50), Vector3(9, 3.9, 15))
	kit.box(mat("concrete"), at(0, ground_floor + 5.9, -50), Vector3(9.0, 0.3, 15.2), 0.0)
	kit.box(mat("concrete"), at(0, 0.1, -50), Vector3(96, 0.4, 17), 0.03, true)
	for s: float in [-1.0, 1.0]:
		kit.box(mat("concrete"), at(s * 39.0, 0.1, -38), Vector3(17, 0.4, 41), 0.03, true)
		for z: float in [-43.2, -56.8]:
			kit.box(mat("paint_red"), at(s * 4.3, 3.1, z), Vector3(0.7, 5.8, 0.7), 0.03, true)
	for s: float in [-1.0, 1.0]:
		kit.box(mat("paint_white"), at(0, 8.3, -50 + s * 7.6), Vector3(8.6, 1.7, 0.16), 0.03)
		var sign := Label3D.new()
		sign.text = "FPV AKADEMİ OKULU"
		sign.font = UIStyle.bold()
		sign.font_size = 140
		sign.pixel_size = 0.0045
		sign.outline_size = 0
		sign.modulate = Color("a3201c")
		sign.shaded = true
		sign.transform = Transform3D(Basis(Vector3.UP, 0.0 if s > 0 else PI), Vector3(0, 8.3, -50 + s * 7.7))
		add_child(sign)
	# Courtyard with paving, trees and benches.
	kit.box(mat("concrete"), at(0, 0.03, -31), Vector3(6, 0.1, 24), 0.0)
	kit.box(mat("concrete"), at(0, 0.03, -31), Vector3(60, 0.1, 5), 0.0)
	kit.attach(self)
	for s: float in [-1.0, 1.0]:
		for z: float in [-26.0, -36.0]:
			props.put_at("bench", Vector3(s * 5.0, 0.08, z), 90.0 * s)
		props.put_at("litter_bin", Vector3(s * 4.6, 0.08, -31), 0.0)
		add_night_lamp(Vector3(s * 14.0, 6.0, -34), 24.0, 4.0)


func _wing(kit: MeshKit, x: Transform3D, bays: Vector2i, floors: int) -> void:
	var size := Vector3(bays.x * 3.0, floors * BlockBuilder.FLOOR, bays.y * 3.0)
	BlockBuilder.walls(kit, "front_cream", x, size)
	kit.solid(x * at(0, size.y * 0.5, 0), size)
	kit.box(mat("brick"), x * at(0, 0.4, 0), Vector3(size.x + 0.12, 0.8, size.z + 0.12), 0.0)
	# Hipped roof: gable form along the longer side.
	var along := size.x >= size.z
	var turn := Basis.IDENTITY if along else Basis(Vector3.UP, PI * 0.5)
	var length := maxf(size.x, size.z) + 1.4
	var half := minf(size.x, size.z) * 0.5 + 0.8
	var rise := 3.0
	var angle := atan2(rise, half)
	for s: float in [-1.0, 1.0]:
		var slope := turn * Basis(Vector3.RIGHT, s * angle)
		var middle := x * (Vector3(0, size.y + rise * 0.5 + 0.05, 0) + turn * Vector3(0, 0, s * half * 0.5))
		kit.box(mat("roof_red"), Transform3D(slope, middle), Vector3(length, 0.18, half / cos(angle) + 0.1), 0.0, true)
		for e: float in [-1.0, 1.0]:
			var n := turn * Vector3(e, 0, 0)
			var o := x.origin + Vector3.UP * size.y + n * (length * 0.5 - 0.7)
			var side := turn * Vector3(0, 0, half - 0.8)
			kit.triangle(mat("plaster_warm"), o - side, o + side, o + Vector3.UP * (rise - 0.25), n, n, n, Vector2(0, 0), Vector2(half * 2, 0), Vector2(half, rise))


func _football() -> void:
	var kit := MeshKit.new()
	var field: Dictionary = data["flight_field"]
	var c := Vector2(field["center"][0], field["center"][1])
	var h := Vector2(field["half_size"][0] - 3.0, field["half_size"][1] - 3.0)
	_line(kit, c + Vector2(-h.x, -h.y), c + Vector2(h.x, -h.y))
	_line(kit, c + Vector2(-h.x, h.y), c + Vector2(h.x, h.y))
	for x: float in [-h.x, 0.0, h.x]:
		_line(kit, c + Vector2(x, -h.y), c + Vector2(x, h.y))
	for s: float in [-1.0, 1.0]:
		_line(kit, c + Vector2(s * h.x, -7), c + Vector2(s * (h.x - 6), -7))
		_line(kit, c + Vector2(s * h.x, 7), c + Vector2(s * (h.x - 6), 7))
		_line(kit, c + Vector2(s * (h.x - 6), -7), c + Vector2(s * (h.x - 6), 7))
		props.put_at("goal", Vector3(c.x + s * h.x, 0, c.y), 90.0 * s)
	for i in 28:
		_line(kit, c + Vector2.from_angle(TAU * i / 28.0) * 5.0, c + Vector2.from_angle(TAU * (i + 1) / 28.0) * 5.0)
	kit.attach(self)


static func _line(kit: MeshKit, a: Vector2, b: Vector2, y := 0.045, width := 0.06) -> void:
	var side := (b - a).normalized().orthogonal() * width
	kit.quad(mat("paint_white"), Vector3(a.x - side.x, y, a.y - side.y), Vector3(b.x - side.x, y, b.y - side.y),
		Vector3(b.x + side.x, y, b.y + side.y), Vector3(a.x + side.x, y, a.y + side.y), Vector3.UP)


func _basketball(c: Vector3) -> void:
	var kit := MeshKit.new()
	kit.box(mat("court_green"), Transform3D(Basis.IDENTITY, c), Vector3(32, 0.1, 19), 0.0, true)
	kit.box(mat("court_red"), Transform3D(Basis.IDENTITY, c + Vector3.UP * 0.01), Vector3(28, 0.1, 15), 0.0)
	var m := Vector2(c.x, c.z)
	const T := 0.066
	for s: float in [-1.0, 1.0]:
		_line(kit, m + Vector2(-14, s * 7.5), m + Vector2(14, s * 7.5), T)
		_line(kit, m + Vector2(s * 14, -7.5), m + Vector2(s * 14, 7.5), T)
		for k: float in [-2.45, 2.45]:
			_line(kit, m + Vector2(s * 14, k), m + Vector2(s * 8.2, k), T)
		_line(kit, m + Vector2(s * 8.2, -2.45), m + Vector2(s * 8.2, 2.45), T)
		for i in 16:
			var a0 := PI * 0.5 + PI * i / 16.0
			var a1 := PI * 0.5 + PI * (i + 1) / 16.0
			_line(kit, m + Vector2(s * (12.4 + cos(a0) * 6.75), sin(a0) * 6.75), m + Vector2(s * (12.4 + cos(a1) * 6.75), sin(a1) * 6.75), T)
		props.put_at("basket", c + Vector3(s * 12.8, 0.05, 0), 90.0 * s)
	_line(kit, m + Vector2(0, -7.5), m + Vector2(0, 7.5), T)
	for i in 24:
		_line(kit, m + Vector2.from_angle(TAU * i / 24.0) * 1.8, m + Vector2.from_angle(TAU * (i + 1) / 24.0) * 1.8, T)
	kit.attach(self)


func _parking(c: Vector3) -> void:
	var kit := MeshKit.new()
	kit.box(mat("asphalt"), Transform3D(Basis.IDENTITY, c), Vector3(52, 0.1, 26), 0.0, true)
	for i in 14:
		_line(kit, Vector2(c.x - 22 + i * 2.9, c.z - 12.5), Vector2(c.x - 22 + i * 2.9, c.z - 7.5), 0.066)
	kit.attach(self)
	for i in 13:
		if i in [3, 7, 8]:
			continue
		props.put_at(["car", "suv", "car", "van"][i % 4], c + Vector3(-20.55 + i * 2.9, 0.05, -10), 180.0 if i % 3 else 0.0, ["car_red", "car_white", "car_silver", "car_blue", "car_black"][i % 5])
	for i in 3:
		props.put_at("bus", c + Vector3(-15 + i * 13.5, 0.05, 8.5), 90.0, ["car_yellow", "car_yellow", "car_white"][i])
	props.put_at("bus_stop", c + Vector3(-22, 0.05, 1), 90.0)
	add_night_lamp(c + Vector3(0, 7.5, 0), 34.0, 5.0)


## Slalom of cones and foam posts for beginners.
func _practice(c: Vector3) -> void:
	var kit := MeshKit.new()
	for i in 6:
		var x := c.x + (1.6 if i % 2 == 0 else -1.6)
		var z := c.z - 14.0 + i * 5.5
		for k in 4:
			kit.lathe(mat("foam_red" if k % 2 == 0 else "foam_white"), at(x, k * 0.9, z), PackedVector2Array([Vector2(0.17, 0), Vector2(0.2, 0.04), Vector2(0.2, 0.86), Vector2(0.17, 0.9), Vector2(0, 0.9)]), 16)
		kit.solid_cylinder(Vector3(x, 1.8, z), 0.2, 3.6)
	kit.attach(self)
	for i in 10:
		props.put_at("cone", c + Vector3(-7, 0, -16 + i * 3.6), 0.0)
		props.put_at("cone", c + Vector3(7, 0, -16 + i * 3.6), 0.0)
