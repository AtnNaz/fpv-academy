class_name HarbourEnvironment
extends OutdoorEnvironment
## Container port: gantry cranes over a moored ship, a maze of containers, a
## fishing pier and a lighthouse.

const COLORS: Array[String] = ["box_red", "box_grey", "box_white", "box_dark", "box_blue"]
const Y := IndustrialStructures.PAVING

var _rng := RandomNumberGenerator.new()


func _build_structures() -> void:
	_rng.seed = 14
	_quay()
	for c: Array in [[-52, "paint_blue"], [8, "paint_red"], [66, "paint_blue"]]:
		props.put_at("harbour_crane", Vector3(c[0], Y, -4), 0.0, c[1])
	_ship()
	_stacks()
	_breakwater()
	_pier()
	var sheds := IndustrialStructures.new()
	add_child(sheds)
	sheds._warehouse(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-64, Y, 104)), "container_dark")
	sheds._warehouse(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-16, Y, 104)), "metal_sheet")
	for v: Array in [["truck", 24, 12, 90, "car_red"], ["truck", -30, 14, -90, "car_white"], ["truck", 60, 96, 90, "car_blue"], ["truck", 60, 104, 90, "car_red"], ["forklift", -70, 14, 30, "car_yellow"],
			["forklift", 30, 88, 160, "car_yellow"], ["van", 92, 60, 0, "car_white"], ["car", 100, 90, 90, "car_silver"], ["car", 100, 95, 90, "car_black"], ["suv", 100, 100, 90, "car_red"]]:
		props.put_at(v[0], Vector3(v[1], Y, v[2]), v[3], v[4])
	for x: float in [-84.0, -20.0, 40.0, 92.0]:
		props.put_at("flood_tower", Vector3(x, Y, 82), 0.0)
		add_night_lamp(Vector3(x, 20, 76), 60.0, 9.0, Color(1.0, 0.93, 0.8))
	for x: float in [-52.0, 8.0, 66.0]:
		add_night_lamp(Vector3(x, 22, -12), 45.0, 6.0, Color(1.0, 0.93, 0.8))
	add_pad()


func _quay() -> void:
	var kit := MeshKit.new()
	var half: Array = data["level_yard"]["half_size"]
	var middle: Array = data["level_yard"]["center"]
	kit.box(mat("asphalt"), at(middle[0], Y - 0.5, middle[1]), Vector3(half[0] * 2.0, 1.0, half[1] * 2.0), 0.0, true)
	var shore: float = data["shore_z"]
	kit.box(mat("concrete"), at(0, Y - 5.0, shore + 1.0), Vector3(300, 10.0, 6.0), 0.05, true)
	kit.box(mat("paint_yellow"), at(0, Y + 0.02, shore - 1.6), Vector3(300, 0.06, 0.4), 0.0)
	for x: float in [-10.9, 2.9]:   # crane rails, along the quay
		kit.box(mat("steel"), at(0, Y + 0.02, x), Vector3(240, 0.06, 0.12), 0.0)
	for i in 24:
		var x := -138.0 + i * 12.0
		kit.lathe(mat("steel_dark"), at(x, Y, shore - 0.6), PackedVector2Array([Vector2(0.28, 0), Vector2(0.22, 0.3), Vector2(0.36, 0.45), Vector2(0.3, 0.6), Vector2(0, 0.62)]), 14)
		kit.rod(mat("rubber"), Vector3(x + 6.0, -2.2, shore - 2.4), Vector3(x + 6.0, -0.2, shore - 2.4), 0.45, 12)
	# Lane markings.
	for i in 30:
		var x := -116.0 + i * 8.0
		for z: float in [36.0, 58.0]:
			kit.quad(mat("paint_white"), Vector3(x, Y + 0.012, z - 0.08), Vector3(x + 3.0, Y + 0.012, z - 0.08), Vector3(x + 3.0, Y + 0.012, z + 0.08), Vector3(x, Y + 0.012, z + 0.08), Vector3.UP)
	kit.attach(self)


## 86 m freighter; one hold is empty and makes a gap to fly through.
func _ship() -> void:
	var sea: float = data["water_level"]
	var x := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(4, sea, float(data["shore_z"]) - 11.5))
	props.put("cargo_ship", x, "paint_blue")
	for bay in 5:
		if bay == 2:
			continue
		for row in 5:
			var levels: int = [3, 2, 0, 4, 2][bay] + _rng.randi_range(-1, 0)
			for level in maxi(levels, 1):
				props.put("container", x * Transform3D(Basis.IDENTITY, Vector3((row - 2) * 2.5, 7.15 + level * 2.6, -(25.0 - bay * 11.0))), COLORS[_rng.randi() % 5])


func _stacks() -> void:
	var turn := Basis(Vector3.UP, PI * 0.5)
	for z: float in [23.5, 26.0, 46.0, 48.5, 68.0, 70.5]:
		for i in 22:
			if i % 6 == 5:
				continue
			var x := -72.0 + i * 6.5
			var high := _rng.randi_range(1, 4)
			var tunnel := _rng.randf() < 0.14
			for level in high:
				props.put("container_open" if tunnel and level == high - 1 else "container", Transform3D(turn, Vector3(x, Y + level * 2.6, z)), COLORS[_rng.randi() % 5])


func _breakwater() -> void:
	var kit := MeshKit.new()
	var end := Vector3(-118, 0, -92)
	for i in 34:
		var t := i / 33.0
		var p := Vector3(-118, -1.9, -22).lerp(end, t)
		for k in 3:
			props.put_at("boulder_a" if (i + k) % 2 == 0 else "boulder_b", p + Vector3((k - 1) * 3.4 + _rng.randf_range(-0.6, 0.6), -0.3 if k != 1 else 0.3, _rng.randf_range(-1, 1)), _rng.randf() * 360.0, "rock", _rng.randf_range(1.1, 1.6))
	kit.box(mat("concrete"), at(-118, -4.6, -56), Vector3(4.4, 10.0, 72.0), 0.05, true)
	kit.box(mat("concrete"), at(-118, -4.3, -96), Vector3(15, 10.6, 15), 0.1, true)
	kit.attach(self)
	props.put_at("lighthouse", Vector3(-118, 1.0, -96), 180.0)
	add_night_lamp(Vector3(-118, 24, -96), 70.0, 10.0, Color(1.0, 0.95, 0.8))


func _pier() -> void:
	var kit := MeshKit.new()
	var sea: float = data["water_level"]
	for x: float in [100.0, 122.0]:
		kit.box(mat("wood_light"), at(x, -0.35, -44), Vector3(3.0, 0.2, 46), 0.0, true)
		for i in 10:
			for s: float in [-1.5, 1.5]:
				kit.rod(mat("wood_dark"), Vector3(x + s, -9, -23.0 - i * 4.8), Vector3(x + s, 0.7, -23.0 - i * 4.8), 0.16, 8, true)
	kit.attach(self)
	for b: Array in [[105, -36, 5, "paint_blue"], [94.8, -44, 178, "paint_red"], [105, -56, -3, "paint_green"], [116.8, -34, 182, "paint_white"], [127, -48, 0, "paint_blue"]]:
		props.put_at("boat", Vector3(b[0], sea, b[1]), b[2], b[3])
	add_mover([Vector3(-90, sea, -78), Vector3(70, sea, -72), Vector3(84, sea, -120), Vector3(-70, sea, -128)], [["boat", "paint_red"], ["boat", "paint_green"], ["boat", "paint_white"]], 3.4, true, 0.0, 16.0, 0.12)
	for b: Array in [[-80, -62], [80, -76], [-30, -104], [20, -70]]:
		props.put_at("buoy", Vector3(b[0], sea, b[1]), 0.0, "paint_red" if b[0] < 0 else "paint_green")
