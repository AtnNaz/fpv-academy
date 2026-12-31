class_name CityEnvironment
extends OutdoorEnvironment
## City centre: five by five blocks with towers, a park, a building site, a
## skybridge and an office block with an opening to fly through.

const PITCH := 56.0
const HALF_BLOCK := 20.0
const FRONTS: Array[String] = ["front_brick", "front_cream", "front_grey", "front_white", "front_glass", "front_glass_blue", "front_red"]

var _rng := RandomNumberGenerator.new()


func _build_structures() -> void:
	_rng.seed = 21
	_streets()
	for bx in range(-2, 3):
		for bz in range(-2, 3):
			_block(Vector2i(bx, bz), Vector3(bx * PITCH, IndustrialStructures.PAVING, bz * PITCH))
	_skybridge()
	_traffic()
	_skyline()
	_driving()
	add_pad()


func _streets() -> void:
	var kit := MeshKit.new()
	var half: Array = data["level_yard"]["half_size"]
	kit.box(mat("asphalt"), at(0, IndustrialStructures.PAVING - 0.5, 0), Vector3(half[0] * 2.0, 1.0, half[1] * 2.0), 0.0, true)
	var y := IndustrialStructures.PAVING + 0.012
	for i: float in [-1.5, -0.5, 0.5, 1.5]:
		var c := i * PITCH
		for k in 46:
			var d := -135.0 + k * 6.0
			if absf(fposmod(d - PITCH * 0.5, PITCH) - PITCH * 0.5) > PITCH * 0.5 - 9.0:
				continue
			kit.quad(mat("paint_white"), Vector3(c - 0.08, y, d - 1.5), Vector3(c + 0.08, y, d - 1.5), Vector3(c + 0.08, y, d + 1.5), Vector3(c - 0.08, y, d + 1.5), Vector3.UP)
			kit.quad(mat("paint_white"), Vector3(d - 1.5, y, c - 0.08), Vector3(d + 1.5, y, c - 0.08), Vector3(d + 1.5, y, c + 0.08), Vector3(d - 1.5, y, c + 0.08), Vector3.UP)
		for j: float in [-1.5, -0.5, 0.5, 1.5]:
			var e := j * PITCH
			for s: float in [-1.0, 1.0]:   # zebra crossings
				for k in 8:
					var o := -5.2 + k * 1.5
					kit.quad(mat("paint_white"), Vector3(c + o, y, e + s * 9.0 - 1.2), Vector3(c + o + 0.7, y, e + s * 9.0 - 1.2), Vector3(c + o + 0.7, y, e + s * 9.0 + 1.2), Vector3(c + o, y, e + s * 9.0 + 1.2), Vector3.UP)
					kit.quad(mat("paint_white"), Vector3(c + s * 9.0 - 1.2, y, e + o), Vector3(c + s * 9.0 + 1.2, y, e + o), Vector3(c + s * 9.0 + 1.2, y, e + o + 0.7), Vector3(c + s * 9.0 - 1.2, y, e + o + 0.7), Vector3.UP)
			props.put_at("traffic_light", Vector3(c + 7.6, y, e + 7.6), 0.0)
			props.put_at("traffic_light", Vector3(c - 7.6, y, e - 7.6), 180.0)
			add_night_lamp(Vector3(c, 9.0, e), 38.0, 11.0)
	kit.attach(self)


func _block(id: Vector2i, c: Vector3) -> void:
	var kit := MeshKit.new()
	kit.box(mat("concrete"), Transform3D(Basis.IDENTITY, c + Vector3.UP * 0.02), Vector3(HALF_BLOCK * 2.0 + 1.4, 0.26, HALF_BLOCK * 2.0 + 1.4), 0.04, true)
	var y := Vector3.UP * 0.14
	for s: float in [-1.0, 1.0]:
		for k: float in [-12.0, 12.0]:
			props.put_at("street_lamp", c + y + Vector3(s * 19.6, 0, k), -90.0 * s)
			if (id.x + id.y) % 2 == 0:
				props.put_at("bench", c + y + Vector3(k * 0.5, 0, s * 19.0), 0.0 if s < 0 else 180.0)
				props.put_at("litter_bin", c + y + Vector3(k * 0.5 + 1.6, 0, s * 19.0), 0.0)
	match id:
		Vector2i(0, 0):
			_park(kit, c)
		Vector2i(0, -1):
			_gate_building(kit, c + y)
		Vector2i(1, -1):
			_site(c + y)
		Vector2i(-1, 1):
			_plaza(kit, c + y)
		_:
			var kind := posmod(id.x * 3 + id.y * 5, 4)
			var turn := Basis(Vector3.UP, posmod(id.x + id.y * 2, 4) * PI * 0.5)
			var put := func(x: float, z: float, bays: Vector2i, floors: int) -> void:
				var n := _rng.randi()
				BlockBuilder.tower(kit, props, Transform3D(turn, c + y + turn * Vector3(x, 0, z)), bays, floors, FRONTS[n % FRONTS.size()], true, n % 97)
			match kind:
				0:  # one tall tower with a low neighbour
					put.call(-6.0, 0.0, Vector2i(6, 8), _rng.randi_range(13, 19))
					put.call(11.0, 0.0, Vector2i(4, 10), 3)
				1:  # four houses with alleys between them
					for q: Vector2 in [Vector2(-9.5, -9.5), Vector2(9.5, -9.5), Vector2(-9.5, 9.5), Vector2(9.5, 9.5)]:
						put.call(q.x, q.y, Vector2i(4, 4), _rng.randi_range(3, 9))
				2:  # two slabs with a yard to fly along
					put.call(-11.5, 0.0, Vector2i(4, 11), _rng.randi_range(5, 8))
					put.call(11.5, 0.0, Vector2i(4, 11), _rng.randi_range(7, 12))
				3:  # slab and tower
					put.call(0.0, -11.0, Vector2i(11, 4), _rng.randi_range(4, 6))
					put.call(8.0, 9.0, Vector2i(6, 5), _rng.randi_range(9, 15))
	kit.attach(self)


func _park(kit: MeshKit, c: Vector3) -> void:
	kit.box(mat("lawn"), Transform3D(Basis.IDENTITY, c + Vector3(0, 0.1, 0)), Vector3(35, 0.14, 35), 0.02)
	for q: Array in [[0, 0, 38, 4.0], [0, 0, 4.0, 38]]:
		kit.box(mat("concrete"), Transform3D(Basis.IDENTITY, c + Vector3(q[0], 0.115, q[1])), Vector3(q[2], 0.14, q[3]), 0.0)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		props.put_at("bench", c + Vector3(cos(a) * 9.5, 0.17, sin(a) * 9.5), rad_to_deg(atan2(cos(a), sin(a))))


## 52 m office block standing over a passage 15 m wide and 19 m high.
func _gate_building(kit: MeshKit, c: Vector3) -> void:
	for s: float in [-1.0, 1.0]:
		BlockBuilder.tower(kit, null, Transform3D(Basis.IDENTITY, c + Vector3(s * 13.5, 0, 0)), Vector2i(4, 6), 5, "front_glass_blue", true, 1)
	var x := Transform3D(Basis.IDENTITY, c + Vector3.UP * 20.5)
	BlockBuilder.walls(kit, "front_glass_blue", x, Vector3(39, 29.7, 18))
	kit.box(mat("paint_white"), x * at(0, 0.0, 0), Vector3(39.4, 0.5, 18.4), 0.02)
	kit.box(mat("concrete"), x * at(0, 29.6, 0), Vector3(39.4, 0.6, 18.4), 0.02)
	kit.solid(x * at(0, 14.8, 0), Vector3(39, 30.2, 18))
	for s: float in [-1.0, 1.0]:
		for h: float in [0.0, 20.0]:
			kit.box(mat("neon_white"), Transform3D(Basis.IDENTITY, c + Vector3(s * 7.4, 10.0, h * 0.9 - 9.05)), Vector3(0.12, 19.0, 0.1), 0.0)
	for i in 3:
		props.put_at("roof_unit", c + Vector3(-12 + i * 12, 50.5, 0), 0.0)


func _site(c: Vector3) -> void:
	var frame := IndustrialStructures.new()
	add_child(frame)
	frame._frame_building(c + Vector3(-3, 0, 5))
	props.put_at("tower_crane", c + Vector3(13, 0, -14), 60.0)
	for i in 5:
		props.put_at("barrier", c + Vector3(-16 + i * 3.4, 0, -18.5), 0.0, "paint_red" if i % 2 == 0 else "paint_white")
	props.put_at("container", c + Vector3(-14, 0, -13), 90.0, "box_blue")
	props.put_at("pallet_boxes", c + Vector3(-5, 0, -13), 20.0)
	props.put_at("forklift", c + Vector3(1, 0, -14), 120.0, "car_yellow")


## Open square with a sculpture made of rings.
func _plaza(kit: MeshKit, c: Vector3) -> void:
	for r in 3:
		var radius := 5.5 - r * 1.2
		var turn := Basis(Vector3.UP, r * 1.05)
		var points := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 41:
			points.append(c + turn * Vector3(cos(TAU * i / 40.0) * radius, 5.6 + r * 0.3 + sin(TAU * i / 40.0) * radius, 0))
			radii.append(0.22)
		kit.tube(mat("paint_red"), points, radii, 12, false)
		for i in 20:
			var a := points[i * 2]
			var b := points[i * 2 + 2]
			var y := (b - a).normalized()
			var side := turn.z
			kit.solid(Transform3D(Basis(y.cross(side), y, side), (a + b) * 0.5), Vector3(0.38, a.distance_to(b), 0.38))
	kit.lathe(mat("concrete"), Transform3D(Basis.IDENTITY, c), PackedVector2Array([Vector2(3.4, 0), Vector2(3.2, 0.5), Vector2(0, 0.5)]), 32)
	kit.solid_cylinder(c + Vector3.UP * 0.25, 3.2, 0.5)
	props.put_at("billboard", c + Vector3(0, 0, -15), 180.0)
	for i in 4:
		props.put_at("bench", c + Vector3(-9 + i * 6.0, 0, 12), 0.0)


## Glass bridge between the two towers west of the park.
func _skybridge() -> void:
	var kit := MeshKit.new()
	var x := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-PITCH * 1.0 - 11.0, 17.0, -PITCH * 0.5))
	kit.box(mat("steel_dark"), x * at(0, 0, 0), Vector3(22, 0.5, 4.2), 0.03, true)
	kit.box(mat("steel_dark"), x * at(0, 3.4, 0), Vector3(22, 0.3, 4.2), 0.03, true)
	for s: float in [-1.0, 1.0]:
		kit.box(mat("front_glass"), x * at(0, 1.7, s * 2.0), Vector3(22, 3.2, 0.1), 0.0, true)
		for i in 8:
			kit.rod(mat("paint_white"), x * Vector3(-10.5 + i * 3.0, 0.2, s * 2.12), x * Vector3(-9.0 + i * 3.0, 3.3, s * 2.12), 0.07, 6)
	kit.attach(self)


func _traffic() -> void:
	var y := IndustrialStructures.PAVING
	const COLORS: Array[String] = ["car_red", "car_white", "car_black", "car_silver", "car_blue"]
	for i: float in [-1.5, -0.5, 0.5, 1.5]:
		for k in 15:
			var d := -126.0 + k * 17.0 + _rng.randf_range(-3, 3)
			if absf(fposmod(d - PITCH * 0.5 + PITCH * 0.5, PITCH) - PITCH * 0.5) > PITCH * 0.5 - 11.0 or _rng.randf() < 0.35:
				continue
			var s := -1.0 if _rng.randf() < 0.5 else 1.0
			var kind: String = ["car", "car", "suv", "car", "van"][_rng.randi() % 5]
			var color: String = COLORS[_rng.randi() % COLORS.size()]
			# Parked at the kerb: the middle of the street stays free for racing.
			if k % 2 == 0:
				props.put_at(kind, Vector3(i * PITCH + s * 5.6, y, d), 0.0 if s > 0 else 180.0, color)
			else:
				props.put_at(kind, Vector3(d, y, i * PITCH + s * 5.6), 90.0 if s < 0 else -90.0, color)
	props.put_at("bus", Vector3(0.5 * PITCH + 5.4, y, 62), 0.0, "car_red")
	props.put_at("bus", Vector3(-62, y, 1.5 * PITCH - 5.4), 90.0, "car_blue")
	props.put_at("bus_stop", Vector3(0.5 * PITCH + 9.6, y + 0.1, 50), 90.0)
	props.put_at("bus_stop", Vector3(-50, y + 0.1, 1.5 * PITCH - 9.6), 180.0)


## Traffic on the outer ring, on the right-hand side in both directions.
func _driving() -> void:
	var y := IndustrialStructures.PAVING + 0.01
	const R := PITCH * 1.5
	var ring := func(r: float) -> Array[Vector3]:
		return [Vector3(-r, y, -r), Vector3(-r, y, r), Vector3(r, y, r), Vector3(r, y, -r)]
	add_mover(ring.call(R + 3.0), [["car", "car_red"], ["bus", "car_yellow"], ["suv", "car_black"], ["car", "car_white"], ["van", "car_silver"], ["car", "car_blue"]], 9.0, true, 0.0, 6.0)
	var other: Array[Vector3] = ring.call(R - 3.0)
	other.reverse()
	add_mover(other, [["car", "car_silver"], ["truck", "car_blue"], ["car", "car_yellow"], ["suv", "car_white"], ["car", "car_black"]], 8.0, true, 0.0, 5.0)


## Buildings beyond the flying area; no collision, no details.
func _skyline() -> void:
	var kit := MeshKit.new()
	for i in 260:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(190, 620)
		var p := Vector2.from_angle(a) * r
		if maxf(absf(p.x), absf(p.y)) < 172.0:
			continue
		var p2 := (p / 28.0).round() * 28.0
		var tall := _rng.randi_range(4, 12) if r > 420 or _rng.randf() < 0.6 else _rng.randi_range(12, 26)
		var size := Vector3(_rng.randi_range(4, 7) * 3.0, tall * BlockBuilder.FLOOR, _rng.randi_range(4, 7) * 3.0)
		var h := terrain.get_height(p2.x, p2.y) if maxf(absf(p2.x), absf(p2.y)) < 250.0 else terrain.far_height(p2.x, p2.y)
		var x := Transform3D(Basis.IDENTITY, Vector3(p2.x, h - 3.0, p2.y))
		BlockBuilder.walls(kit, FRONTS[_rng.randi() % FRONTS.size()], x, size)
		kit.box(mat("concrete"), x * at(0, size.y, 0), Vector3(size.x, 0.4, size.z), 0.0)
	kit.attach(self)
