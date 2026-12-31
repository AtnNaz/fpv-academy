class_name FarmEnvironment
extends OutdoorEnvironment
## Village farm: windmills and wind turbines that really turn, a barn to fly
## through, sunflowers, wheat and a tractor at work.


func _build_structures() -> void:
	add_pad()
	for b: Dictionary in data["buildings"]:
		var x := place(b["position"], b["heading_deg"])
		match b["type"]:
			"windmill":
				props.put("windmill", x, "")
				_spin("windmill_sails", x * Transform3D(Basis.IDENTITY, Vector3(0, 8.6, -3.35)), 0.55)
			"turbine":
				props.put("turbine", x, "")
				_spin("turbine_rotor", x * Transform3D(Basis.IDENTITY, Vector3(0, 42, -2.6)), 0.95)
			_:
				props.put(b["type"], x, "car_red")
	_crops("sunflower", data["sunflowers"], 0.95, 0.9)
	_crops("wheat", data["wheat"], 0.62, 1.0)
	var t: Array = data["tractor"]
	var loop: Array[Vector3] = []
	for p: Array in t:
		loop.append(ground(p[0], p[1]) + Vector3.UP * 0.05)
	add_mover(loop, [["tractor", "car_red"]], 2.4, true, 0.0, 5.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for h: Array in data["hay"]:
		props.put_at("hay_round", ground(h[0], h[1]), rng.randf() * 360.0)
	_fences()
	props.put_at("tractor", ground(-18, -26), 40.0, "paint_green")
	props.put_at("van", ground(-16, 38), 100.0, "car_white")


func _spin(prop: String, at: Transform3D, speed: float) -> void:
	var rotor := Spinner.new()
	add_child(rotor)
	rotor.setup(prop, at, speed)


## Rows of plants. Drawn in strips, so distant ones can be left out.
func _crops(prop: String, field: Array, spacing: float, size: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	const STRIP := 12.0
	var x0 := float(field[0]) - float(field[2])
	while x0 < float(field[0]) + float(field[2]):
		var list: Array[Transform3D] = []
		var middle := ground(x0 + STRIP * 0.5, field[1])
		var x := x0
		while x < x0 + STRIP:
			var z := float(field[1]) - float(field[3])
			while z < float(field[1]) + float(field[3]):
				var p := ground(x + rng.randf_range(-0.12, 0.12), z + rng.randf_range(-0.2, 0.2))
				var turn := Basis(Vector3.UP, rng.randf_range(-0.35, 0.35) + (PI if prop == "sunflower" else rng.randf() * TAU))
				list.append(Transform3D(turn.scaled(Vector3.ONE * size * rng.randf_range(0.85, 1.15)), p - middle - Vector3.UP * 0.03))
				z += spacing
			x += spacing
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = PropBatch.get_mesh(prop, "")
		multimesh.instance_count = list.size()
		for i in list.size():
			multimesh.set_instance_transform(i, list[i])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.position = middle
		instance.visibility_range_end = 170.0
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(instance)
		x0 += STRIP


func _fences() -> void:
	var kit := MeshKit.new()
	for line: Array in data["fences"]:
		var a := Vector2(line[0], line[1])
		var b := Vector2(line[2], line[3])
		var count := int(a.distance_to(b) / 3.0)
		var before := Vector3.INF
		for i in count + 1:
			var q := a.lerp(b, float(i) / count)
			var p := ground(q.x, q.y)
			kit.box(mat("wood_dark"), Transform3D(Basis.IDENTITY, p + Vector3.UP * 0.5), Vector3(0.12, 1.2, 0.12), 0.01, true)
			if before != Vector3.INF:
				for h: float in [0.45, 0.9]:
					kit.rod(mat("wood_light"), before + Vector3.UP * h, p + Vector3.UP * h, 0.045, 5, true)
			before = p
	kit.attach(self)
