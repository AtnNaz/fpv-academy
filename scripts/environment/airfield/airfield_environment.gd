class_name AirfieldEnvironment
extends OutdoorEnvironment
## Small airport: runway with lights, a jet and light aircraft on the apron,
## hangars, a control tower, and one aeroplane flying circuits.

const LENGTH := 360.0
const WIDTH := 26.0


func _build_structures() -> void:
	add_pad()
	_runway()
	props.put_at("airliner", ground(62, 26), 62.0, "car_red")
	for p: Array in [["plane", 48, -34, 100, "car_blue"], ["plane", 50, -52, 80, "car_yellow"], ["plane", 62, -74, 130, "car_red"], ["helicopter", 46, 78, 60, "car_yellow"],
			["bus", 34, 52, 0, "car_white"], ["truck", 40, 4, 160, "car_yellow"], ["van", 36, 14, 20, "car_white"], ["suv", 84, 74, 90, "car_black"], ["car", 84, 78, 90, "car_red"], ["car", 84, 82, 90, "car_silver"]]:
		props.put_at(p[0], ground(p[1], p[2]) + Vector3.UP * 0.04, p[3], p[4])
	props.put_at("control_tower", ground(92, -4), 90.0)
	var halls := ParkStructures.new()
	add_child(halls)
	for z: float in [-36.0, -58.0, -80.0]:
		var node := Node3D.new()
		node.transform = place([96, z], -90)
		halls.add_child(node)
		halls._hangar(node)
	for z: float in [-90.0, -30.0, 40.0, 90.0]:
		props.put_at("flood_tower", ground(106, z), 90.0)
		add_night_lamp(ground(90, z) + Vector3.UP * 14.0, 50.0, 8.0, Color(1.0, 0.95, 0.85))
	# One aeroplane keeps practising circuits.
	add_mover([Vector3(-6, 44, 190), Vector3(-6, 30, 0), Vector3(-6, 48, -190), Vector3(-130, 58, -190), Vector3(-150, 58, 0), Vector3(-130, 52, 190)], [["plane", "car_yellow"]], 27.0, true, 0.0, 60.0)


func _runway() -> void:
	var kit := MeshKit.new()
	var y := 0.03
	kit.box(mat("asphalt"), at(0, y - 0.25, 0), Vector3(WIDTH, 0.5, LENGTH), 0.0, true)
	kit.box(mat("concrete"), at(62, y - 0.25, 0), Vector3(66, 0.5, 190), 0.0, true)
	for z: float in [-60.0, 70.0]:
		kit.box(mat("asphalt"), at(21, y - 0.24, z), Vector3(18, 0.5, 12), 0.0, true)
	var strip := func(x: float, z: float, w: float, l: float, material := "paint_white") -> void:
		kit.quad(mat(material), Vector3(x - w * 0.5, y + 0.012, z - l * 0.5), Vector3(x + w * 0.5, y + 0.012, z - l * 0.5),
			Vector3(x + w * 0.5, y + 0.012, z + l * 0.5), Vector3(x - w * 0.5, y + 0.012, z + l * 0.5), Vector3.UP)
	for i in 9:
		strip.call(0.0, -128.0 + i * 32.0, 0.5, 18.0)
	for s: float in [-1.0, 1.0]:
		strip.call(s * (WIDTH * 0.5 - 0.8), 0.0, 0.5, LENGTH - 6.0)
		for i in 4:
			strip.call(s * (2.2 + i * 2.4), LENGTH * 0.5 - 14.0, 1.4, 18.0)
			strip.call(s * (2.2 + i * 2.4), -LENGTH * 0.5 + 14.0, 1.4, 18.0)
		for z: float in [-1.0, 1.0]:
			strip.call(s * 5.5, z * 118.0, 3.0, 26.0)
		for i in 19:
			var z := -LENGTH * 0.5 + i * 20.0
			for x: float in [s * (WIDTH * 0.5 + 1.0)]:
				kit.lathe(mat("steel_dark"), at(x, y, z), PackedVector2Array([Vector2(0.14, 0), Vector2(0.1, 0.16), Vector2(0, 0.16)]), 10)
				kit.lathe(mat("neon_white" if absi(i - 9) < 9 else "neon_red"), at(x, y + 0.16, z), PackedVector2Array([Vector2(0.09, 0), Vector2(0.07, 0.12), Vector2(0, 0.15)]), 10)
	# Yellow taxi lines.
	strip.call(38.0, 0.0, 0.25, 180.0, "paint_yellow")
	for z: float in [-60.0, 70.0]:
		strip.call(25.0, z, 26.0, 0.25, "paint_yellow")
	kit.attach(self)
	for s: float in [-1.0, 1.0]:
		var number := Label3D.new()
		number.text = "18" if s < 0 else "36"
		number.font = UIStyle.bold()
		number.font_size = 256
		number.pixel_size = 0.03
		number.outline_size = 0
		number.shaded = true
		number.transform = Transform3D(Basis(Vector3.UP, PI if s < 0 else 0.0) * Basis(Vector3.RIGHT, -PI * 0.5), Vector3(0, y + 0.02, s * (LENGTH * 0.5 - 34.0)))
		add_child(number)
