class_name CanyonEnvironment
extends OutdoorEnvironment
## Desert canyon: a winding gorge with a ring around a mesa, natural arches, an
## old mine and a railway bridge from rim to rim.

const RIM := 38.0


func _build_structures() -> void:
	add_pad()
	for a: Array in data["arches"]:
		props.put("rock_arch", Transform3D(Basis(Vector3.UP, deg_to_rad(a[2])).scaled(Vector3.ONE * float(a[3])), ground(a[0], a[1]) - Vector3.UP * 1.2))
	for s: Array in data["spires"]:
		props.put_at("rock_spire", ground(s[0], s[1]) - Vector3.UP, s[2], "", s[3])
	_bridge(data["bridge_z"])
	_mine()
	_oasis()
	_scatter()


func _scatter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var taken: Array[Vector2] = []
	for o: Array in data["arches"] + data["spires"]:
		taken.append(Vector2(o[0], o[1]))
	for i in 900:
		var p := Vector2(rng.randf_range(-190, 190), rng.randf_range(-210, 190))
		if taken.any(func(q: Vector2) -> bool: return q.distance_to(p) < 9.0) or not _is_open(p):
			continue
		var h := terrain.get_height(p.x, p.y)
		# Rubble gathers where the wall begins, cacti prefer level ground.
		var slope := 0.0
		for d: Vector2 in [Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5)]:
			slope = maxf(slope, absf(terrain.get_height(p.x + d.x, p.y + d.y) - h))
		if slope > 2.0 and slope < 9.0 and rng.randf() < 0.45:
			var size := rng.randf_range(0.5, 1.5)
			props.put_at("boulder_a" if rng.randf() < 0.5 else "boulder_b", Vector3(p.x, h - 0.25, p.y), rng.randf() * 360.0, "", size)
			taken.append(p)
		elif slope < 0.8 and rng.randf() < 0.35:
			props.put_at("cactus_a" if rng.randf() < 0.55 else "cactus_b", Vector3(p.x, h - 0.05, p.y), rng.randf() * 360.0, "", rng.randf_range(0.65, 1.15))
			taken.append(p)


## Clear of the race line, the launch pad and the buildings.
func _is_open(p: Vector2) -> bool:
	var spawn: Array = data["spawn"]["position"]
	if p.distance_to(Vector2(spawn[0], spawn[1])) < 12.0:
		return false
	for b: Dictionary in data["buildings"]:
		if p.distance_to(Vector2(b["position"][0], b["position"][1])) < float(b["pad_radius"]) + 2.0:
			return false
	var gates: Array = data["gates"]
	for i in gates.size():
		var a: Array = gates[i]["position"]
		var b: Array = gates[(i + 1) % gates.size()]["position"]
		if Geometry2D.get_closest_point_to_segment(p, Vector2(a[0], a[1]), Vector2(b[0], b[1])).distance_to(p) < 6.5:
			return false
	return true


## Timber trestle; the bents stand 9 m apart, wide enough to weave through.
func _bridge(z: float) -> void:
	var kit := MeshKit.new()
	var wood := mat("wood_dark")
	var a := ground(data["bridge_x"][0], z)
	var b := ground(data["bridge_x"][1], z)
	var top := minf(a.y, b.y) + 0.35
	var length := b.x - a.x
	var bays := int(length / 9.0)
	for i in bays + 1:
		var x := a.x + length * i / bays
		var floor_y := terrain.get_height(x, z)
		var drop := top - 0.9 - floor_y
		if drop > 1.5:
			for s: float in [-1.0, 1.0]:
				kit.rod(wood, Vector3(x, floor_y - 0.4, z + s * (1.3 + drop * 0.14)), Vector3(x, top - 0.7, z + s * 1.3), 0.2, 8, true)
			var tiers := int(drop / 5.0)
			for k in tiers:
				var y0 := floor_y + (k + 0.35) * drop / (tiers + 0.35)
				var half := 1.3 + (top - 0.9 - y0) * 0.14
				kit.box(wood, at(x, y0, z), Vector3(0.18, 0.26, half * 2.0 + 0.5), 0.02, true)
				if k < tiers - 1:
					var y1 := floor_y + (k + 1.35) * drop / (tiers + 0.35)
					var upper := 1.3 + (top - 0.9 - y1) * 0.14
					for s: float in [-1.0, 1.0]:
						kit.rod(wood, Vector3(x + s * 0.14, y0, z - s * half), Vector3(x + s * 0.14, y1, z + s * upper), 0.08, 6)
		kit.box(wood, at(x, top - 0.6, z), Vector3(0.4, 0.4, 3.8), 0.02)
	for s: float in [-1.0, 1.0]:
		kit.box(wood, at((a.x + b.x) * 0.5, top - 0.25, z + s * 1.1), Vector3(length, 0.36, 0.3), 0.0)
		kit.box(mat("rust"), at((a.x + b.x) * 0.5, top + 0.22, z + s * 0.55), Vector3(length, 0.14, 0.07), 0.0)
		kit.box(wood, at((a.x + b.x) * 0.5, top + 1.15, z + s * 1.75), Vector3(length, 0.12, 0.1), 0.0, true)
		for i in int(length / 3.0) + 1:
			kit.box(wood, at(a.x + i * 3.0, top + 0.6, z + s * 1.75), Vector3(0.12, 1.2, 0.12), 0.0)
	for i in int(length / 0.7):
		kit.box(mat("wood_light" if i % 5 == 0 else "wood_dark"), at(a.x + 0.3 + i * 0.7, top + 0.05, z), Vector3(0.34, 0.16, 3.7), 0.0)
	kit.solid(at((a.x + b.x) * 0.5, top - 0.2, z), Vector3(length, 0.7, 3.7))
	kit.attach(self)
	add_mover([Vector3(a.x + 3.0, top + 0.27, z), Vector3(b.x - 3.0, top + 0.27, z)], [["mine_cart", ""], ["mine_cart", ""], ["mine_cart", ""], ["mine_cart", ""]], 2.6, false, 2.1)


func _mine() -> void:
	for b: Dictionary in data["buildings"]:
		var p: Array = b["position"]
		if b["type"] in ["headframe", "water_tower"]:
			props.put_at(b["type"], ground(p[0], p[1]), b["heading_deg"])
	var kit := MeshKit.new()
	# Weathered shed next to the tower.
	var node := place(data["shed"], data["shed_heading"])
	for s: float in [-1.0, 1.0]:
		kit.box(mat("wood_light"), node * at(s * 3.0, 1.6, 0), Vector3(0.14, 3.2, 8.0), 0.0, true)
		kit.box(mat("metal_sheet"), node * Transform3D(Basis(Vector3.BACK, -s * 0.42), Vector3(s * 1.65, 3.95, 0)), Vector3(3.9, 0.08, 8.8), 0.0, true)
		for e: float in [-1.0, 1.0]:
			kit.box(mat("wood_dark"), node * at(s * 3.0, 1.6, e * 4.0), Vector3(0.24, 3.3, 0.24), 0.01, true)
			kit.box(mat("wood_light"), node * at(s * 2.3, 1.6, e * 4.0), Vector3(1.3, 3.2, 0.1), 0.0, true)
	kit.box(mat("wood_dark"), node * at(0, 3.2, -4.0), Vector3(6.0, 0.22, 0.2), 0.0, true)
	kit.box(mat("wood_dark"), node * at(0, 3.2, 4.0), Vector3(6.0, 0.22, 0.2), 0.0, true)
	kit.attach(self)


func _oasis() -> void:
	var p: Array = data["oasis"]
	var disc := CylinderMesh.new()
	disc.top_radius = 7.0
	disc.bottom_radius = 7.0
	disc.height = 0.1
	disc.radial_segments = 40
	var water := ShaderMaterial.new()
	water.shader = preload("res://shaders/water.gdshader")
	water.set_shader_parameter("noise_tex", SurfaceLibrary.get_noise())
	disc.material = water
	var pond := MeshInstance3D.new()
	pond.mesh = disc
	pond.position = ground(p[0], p[1]) + Vector3.UP * 0.03
	add_child(pond)
	for i in 14:
		var a := TAU * i / 14.0
		var q := Vector2(p[0], p[1]) + Vector2.from_angle(a) * (7.3 + fmod(i * 1.7, 1.2))
		props.put_at("boulder_a", ground(q.x, q.y) - Vector3.UP * 0.1, i * 77.0, "", 0.28 + fmod(i * 0.31, 0.3))
