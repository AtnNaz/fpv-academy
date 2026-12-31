class_name ParkStructures
extends Node3D
## Buildings and street furniture of the outdoor park. Every building stands on
## y = 0 of its own node and faces local +Z.

var _terrain: OutdoorTerrain


func build(terrain: OutdoorTerrain, data: Dictionary) -> void:
	_terrain = terrain
	for b: Dictionary in data.get("buildings", []):
		var node := _anchor(b["position"], b["heading_deg"])
		match b["type"]:
			"clubhouse": _clubhouse(node)
			"hangar": _hangar(node)
			"tower": _tower(node)
			"pavilion": _pavilion(node)
			_: push_error("ParkStructures: unknown building " + str(b["type"]))
	add_launch_pad(_anchor(data["spawn"]["position"], data["spawn"]["heading_deg"]), true)
	_field_fence(data["flight_field"])
	_path_furniture(data)


## Position on the ground at map coordinates (x, z).
func _place(p: Array, heading: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(heading)),
		Vector3(p[0], _terrain.get_height(p[0], p[1]), p[1]))


func _anchor(p: Array, heading: float) -> Node3D:
	var node := Node3D.new()
	node.transform = _place(p, heading)
	add_child(node)
	return node


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


static func _mat(material_name: String) -> Material:
	return SurfaceLibrary.get_material(material_name)


## Framed window on a wall. `out` is the wall's outward normal.
static func _window(kit: MeshKit, center: Vector3, out: Vector3, width: float, height: float) -> void:
	var b := Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out)
	var frame := _mat("paint_white")
	kit.box(_mat("glass"), Transform3D(b, center + out * 0.01), Vector3(width, height, 0.04))
	for s: float in [-1.0, 1.0]:
		kit.box(frame, Transform3D(b, center + b.x * s * width * 0.5 + out * 0.03), Vector3(0.09, height + 0.09, 0.09), 0.012)
		kit.box(frame, Transform3D(b, center + b.y * s * height * 0.5 + out * 0.03), Vector3(width + 0.09, 0.09, 0.09), 0.012)
	kit.box(frame, Transform3D(b, center + out * 0.03), Vector3(0.05, height, 0.06), 0.01)
	kit.box(frame, Transform3D(b, center + b.y * height * 0.18 + out * 0.03), Vector3(width, 0.05, 0.06), 0.01)
	kit.box(_mat("concrete"), Transform3D(b, center - b.y * (height * 0.5 + 0.09) + out * 0.07), Vector3(width + 0.3, 0.08, 0.2), 0.015)


static func _door(kit: MeshKit, base: Vector3, out: Vector3, width: float, material: String) -> void:
	var b := Basis(Vector3.UP.cross(out).normalized(), Vector3.UP, out)
	kit.box(_mat(material), Transform3D(b, base + Vector3.UP * 1.05 + out * 0.03), Vector3(width, 2.1, 0.07), 0.01)
	kit.box(_mat("glass"), Transform3D(b, base + Vector3.UP * 1.55 + out * 0.055), Vector3(width * 0.6, 0.7, 0.05))
	for s: float in [-1.0, 1.0]:
		kit.box(_mat("paint_white"), Transform3D(b, base + b.x * s * (width * 0.5 + 0.05) + Vector3.UP * 1.08 + out * 0.04), Vector3(0.1, 2.2, 0.12), 0.012)
	kit.box(_mat("paint_white"), Transform3D(b, base + Vector3.UP * 2.17 + out * 0.04), Vector3(width + 0.2, 0.12, 0.12), 0.012)
	kit.rod(_mat("steel"), base + b.x * width * 0.36 + Vector3.UP * 0.95 + out * 0.12,
		base + b.x * width * 0.36 + Vector3.UP * 1.15 + out * 0.12, 0.014, 8)


## Gable roof along local X, with overhang and closed gable walls.
static func _gable_roof(kit: MeshKit, center: Vector3, length: float, depth: float, eave: float, rise: float,
		roof: String, wall: String) -> void:
	const OVERHANG := 0.55
	var half := depth * 0.5
	var angle := atan2(rise, half)
	var slope := (half + OVERHANG) / cos(angle)
	for s: float in [-1.0, 1.0]:
		var b := Basis(Vector3.RIGHT, s * angle)
		var middle := center + Vector3(0, eave + rise, 0) + b * Vector3(0, 0.07, s * slope * 0.5)
		# Tiles need V to run down the slope, so the top face is drawn separately.
		kit.box(_mat("wood_dark"), Transform3D(b, middle), Vector3(length + OVERHANG * 2.0, 0.1, slope), 0.0, true)
		var up := b * Vector3.UP
		var x := Vector3.RIGHT * (length * 0.5 + OVERHANG + 0.03)
		var ridge := middle + up * 0.075 - b * Vector3(0, 0, s * slope * 0.5)
		var edge := middle + up * 0.075 + b * Vector3(0, 0, s * (slope * 0.5 + 0.04))
		kit.quad(_mat(roof), edge - x, edge + x, ridge + x, ridge - x, up)
		kit.box(_mat("paint_white"), Transform3D(b, edge - up * 0.06), Vector3(length + OVERHANG * 2.0 + 0.1, 0.18, 0.04))
		var gable_x := s * length * 0.5
		var n := Vector3.RIGHT * s
		var a := center + Vector3(gable_x, eave, -half)
		var c := center + Vector3(gable_x, eave, half)
		var top := center + Vector3(gable_x, eave + rise, 0)
		kit.triangle(_mat(wall), a, c, top, n, n, n, Vector2(0, 0), Vector2(depth, 0), Vector2(half, rise))
	kit.rod(_mat(roof), center + Vector3(-length * 0.5 - OVERHANG, eave + rise + 0.13, 0),
		center + Vector3(length * 0.5 + OVERHANG, eave + rise + 0.13, 0), 0.11, 10)


func _clubhouse(node: Node3D) -> void:
	var kit := MeshKit.new()
	const L := 15.0
	const D := 8.0
	const H := 3.2
	kit.box(_mat("concrete"), _at(0, 0.05, 0.9), Vector3(L + 1.6, 0.7, D + 4.4), 0.03, true)
	kit.box(_mat("brick"), _at(0, 0.75, 0), Vector3(L + 0.12, 0.8, D + 0.12), 0.0)
	kit.box(_mat("plaster_white"), _at(0, H * 0.5 + 0.4, 0), Vector3(L, H, D), 0.02, true)
	_gable_roof(kit, Vector3.ZERO, L, D, H + 0.4, 2.3, "roof_red", "wood_light")
	for x: float in [-5.4, -2.6, 2.6, 5.4]:
		_window(kit, Vector3(x, 2.1, D * 0.5), Vector3.BACK, 1.5, 1.35)
	for x: float in [-5.0, 0.0, 5.0]:
		_window(kit, Vector3(x, 2.1, -D * 0.5), Vector3.FORWARD, 1.7, 1.2)
	for s: float in [-1.0, 1.0]:
		_window(kit, Vector3(s * L * 0.5, 2.1, -1.2), Vector3.RIGHT * s, 1.4, 1.3)
	_door(kit, Vector3(0, 0.4, D * 0.5), Vector3.BACK, 1.25, "paint_red")
	# Veranda.
	for x: float in [-7.0, -3.5, 3.5, 7.0]:
		kit.box(_mat("wood_dark"), _at(x, 1.75, D * 0.5 + 2.3), Vector3(0.18, 2.7, 0.18), 0.02, true)
	kit.box(_mat("wood_dark"), _at(0, 3.12, D * 0.5 + 2.3), Vector3(14.4, 0.2, 0.2), 0.02, true)
	var tilt := Basis(Vector3.RIGHT, 0.16)
	kit.box(_mat("wood_light"), Transform3D(tilt, Vector3(0, 3.38, D * 0.5 + 1.25)), Vector3(15.2, 0.08, 2.9), 0.0, true)
	var up := tilt * Vector3.UP
	var c := Vector3(0, 3.38, D * 0.5 + 1.25) + up * 0.05
	var along := tilt * Vector3(0, 0, 1.47)
	kit.quad(_mat("roof_red"), c + along - Vector3(7.62, 0, 0), c + along + Vector3(7.62, 0, 0),
		c - along + Vector3(7.62, 0, 0), c - along - Vector3(7.62, 0, 0), up)
	for side: float in [-1.0, 1.0]:
		for i in 13:
			kit.box(_mat("wood_dark"), _at(side * (3.5 + 3.5 * i / 12.0), 0.86, D * 0.5 + 2.3), Vector3(0.05, 0.85, 0.05), 0.0)
		kit.box(_mat("wood_dark"), _at(side * 5.25, 1.3, D * 0.5 + 2.3), Vector3(3.5, 0.07, 0.1), 0.01, true)
	kit.box(_mat("brick"), _at(4.6, 5.6, -1.4), Vector3(0.8, 2.6, 0.8), 0.0, true)
	kit.box(_mat("concrete"), _at(4.6, 6.95, -1.4), Vector3(1.0, 0.12, 1.0), 0.02)
	kit.box(_mat("paint_dark"), _at(0, 2.85, D * 0.5 + 2.42), Vector3(4.6, 0.62, 0.06), 0.01)
	kit.attach(node)
	var sign_text := Label3D.new()
	sign_text.text = "FPV ACADEMY"
	sign_text.font_size = 96
	sign_text.pixel_size = 0.0045
	sign_text.outline_size = 0
	sign_text.modulate = Color(0.95, 0.94, 0.92)
	sign_text.position = Vector3(0, 2.85, D * 0.5 + 2.46)
	node.add_child(sign_text)


## Arched hangar, open at both ends: a large fly-through.
func _hangar(node: Node3D) -> void:
	var kit := MeshKit.new()
	const R := 7.6
	const L := 24.0
	const BASE := 1.2
	const SEGMENTS := 18
	kit.box(_mat("concrete"), _at(0, -0.12, 0), Vector3(R * 2.0 + 1.6, 0.34, L + 3.0), 0.02, true)
	for s: float in [-1.0, 1.0]:
		kit.box(_mat("concrete"), _at(s * R, BASE * 0.5, 0), Vector3(0.35, BASE, L), 0.02, true)
	var inside := _mat("metal_sheet")
	var outside := _mat("metal_red")
	for i in SEGMENTS:
		var a0 := PI * i / SEGMENTS
		var a1 := PI * (i + 1) / SEGMENTS
		var d0 := Vector3(cos(a0), sin(a0) * 0.86, 0)
		var d1 := Vector3(cos(a1), sin(a1) * 0.86, 0)
		var n := Vector3((d0.x + d1.x), (d0.y + d1.y) / 0.74, 0).normalized()
		var up := Vector3.UP * BASE
		var z := Vector3.BACK * L * 0.5
		var arc0 := R * a0
		for layer: Array in [[outside, R, n], [inside, R - 0.12, -n]]:
			var p0: Vector3 = d0 * float(layer[1]) + up
			var p1: Vector3 = d1 * float(layer[1]) + up
			kit.quad(layer[0], p0 - z, p0 + z, p1 + z, p1 - z, layer[2], Vector2(0, arc0))
		var chord := (d1 - d0) * (R - 0.06)
		var along := chord.normalized()
		kit.solid(Transform3D(Basis(along, Vector3.BACK.cross(along), Vector3.BACK),
			(d0 + d1) * 0.5 * (R - 0.06) + up), Vector3(chord.length() + 0.05, 0.14, L))
	for r in 7:
		var z := lerpf(-L * 0.5, L * 0.5, r / 6.0)
		var points := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in SEGMENTS + 1:
			var a := PI * i / SEGMENTS
			var ends := 0.08 if r in [0, 6] else -0.2
			points.append(Vector3(cos(a) * (R + ends), sin(a) * 0.86 * (R + ends) + BASE, z))
			radii.append(0.13 if r in [0, 6] else 0.07)
		kit.tube(_mat("steel_dark"), points, radii, 8)
	# Hanging lamps and workshop furniture along the walls.
	for z: float in [-7.0, 0.0, 7.0]:
		kit.rod(_mat("steel_dark"), Vector3(0, BASE + R * 0.84, z), Vector3(0, BASE + R * 0.66, z), 0.02, 6)
		kit.lathe(_mat("paint_dark"), _at(0, BASE + R * 0.58, z), PackedVector2Array([Vector2(0.45, 0), Vector2(0.4, 0.12), Vector2(0.12, 0.38), Vector2(0, 0.42)]), 16)
	for z: float in [-8.0, -4.5, 5.0]:
		_crate(kit, Vector3(-R + 1.3, 0.05, z), 1.0 + fposmod(z, 0.4))
	_crate(kit, Vector3(-R + 1.2, 1.15, -8.0), 0.7)
	kit.box(_mat("wood_light"), _at(R - 1.4, 0.95, 2.0), Vector3(1.0, 0.08, 4.4), 0.01, true)
	for p: Vector2 in [Vector2(-0.4, 0.0), Vector2(0.4, 0.0), Vector2(-0.4, 4.0), Vector2(0.4, 4.0)]:
		kit.box(_mat("steel_dark"), _at(R - 1.4 + p.x, 0.48, p.y), Vector3(0.07, 0.86, 0.07), 0.0)
	kit.attach(node)


static func _crate(kit: MeshKit, base: Vector3, size: float) -> void:
	kit.box(_mat("wood_light"), _at(base.x, base.y + size * 0.5, base.z), Vector3.ONE * size * 0.94, 0.0, true)
	for x: float in [-0.5, 0.5]:
		for z: float in [-0.5, 0.5]:
			kit.box(_mat("wood_dark"), _at(base.x + x * size * 0.94, base.y + size * 0.5, base.z + z * size * 0.94), Vector3(0.09, size, 0.09), 0.01)
	for y: float in [0.05, 0.95]:
		for s: float in [-0.5, 0.5]:
			kit.box(_mat("wood_dark"), _at(base.x + s * size * 0.94, base.y + y * size, base.z), Vector3(0.08, 0.09, size), 0.01)
			kit.box(_mat("wood_dark"), _at(base.x, base.y + y * size, base.z + s * size * 0.94), Vector3(size, 0.09, 0.08), 0.01)


## Lattice observation tower, 14 m to the platform.
func _tower(node: Node3D) -> void:
	var kit := MeshKit.new()
	const H := 14.0
	const BOTTOM := 2.6
	const TOP := 1.5
	var steel := _mat("steel_dark")
	var corner := func(i: int, y: float) -> Vector3:
		var w := lerpf(BOTTOM, TOP, y / H)
		var signs: Vector2 = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)][i % 4]
		return Vector3(signs.x * w, y, signs.y * w)
	for i in 4:
		var foot: Vector3 = corner.call(i, 0.0)
		kit.box(_mat("concrete"), _at(foot.x, 0.1, foot.z), Vector3(0.9, 0.6, 0.9), 0.05, true)
		kit.rod(steel, foot, corner.call(i, H), 0.1, 8, true)
		for level in 5:
			var y0 := H * level / 5.0
			var y1 := H * (level + 1) / 5.0
			kit.rod(steel, corner.call(i, y1), corner.call(i + 1, y1), 0.05, 6, true)
			kit.rod(steel, corner.call(i, y0), corner.call(i + 1, y1), 0.032, 6, true)
			kit.rod(steel, corner.call(i + 1, y0), corner.call(i, y1), 0.032, 6, true)
	kit.box(_mat("wood_dark"), _at(0, H + 0.08, 0), Vector3(5.0, 0.16, 5.0), 0.02, true)
	for i in 4:
		var signs: Vector2 = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)][i]
		var next: Vector2 = [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)][i]
		var a := Vector3(signs.x * 2.4, H + 0.16, signs.y * 2.4)
		var b := Vector3(next.x * 2.4, H + 0.16, next.y * 2.4)
		kit.rod(_mat("wood_dark"), a, a + Vector3.UP * 2.8, 0.08, 8, true)
		for h: float in [0.45, 0.8, 1.1]:
			kit.rod(_mat("paint_red") if h > 1.0 else steel, a + Vector3.UP * h, b + Vector3.UP * h, 0.04 if h > 1.0 else 0.02, 6, h > 1.0)
	_hip_roof(kit, H + 2.95, 3.0, 1.7, "roof_slate")
	kit.rod(steel, Vector3(0, H + 4.5, 0), Vector3(0, H + 7.0, 0), 0.03, 6)
	for i in 40:   # ladder
		var y := i * H / 40.0
		kit.rod(steel, Vector3(-0.25, y, 0.6), Vector3(0.25, y, 0.6), 0.014, 5)
	for s: float in [-0.25, 0.25]:
		kit.rod(steel, Vector3(s, 0, 0.6), Vector3(s, H, 0.6), 0.025, 6)
	kit.solid(_at(0, H * 0.5, 0.6), Vector3(0.55, H, 0.08))
	kit.attach(node)


static func _hip_roof(kit: MeshKit, eave: float, half: float, rise: float, roof: String) -> void:
	for i in 4:
		var turn := Basis(Vector3.UP, PI * 0.5 * i)
		var a := turn * Vector3(-half, 0, half) + Vector3.UP * eave
		var b := turn * Vector3(half, 0, half) + Vector3.UP * eave
		var top := Vector3.UP * (eave + rise)
		var n := (turn * Vector3(0, half, rise)).normalized()
		var run := Vector2(half, rise).length()
		kit.triangle(_mat(roof), a, b, top, n, n, n, Vector2(0, 0), Vector2(half * 2.0, 0), Vector2(half, run))
		var low := Vector3.UP * 0.05
		kit.triangle(_mat("wood_light"), a - low, b - low, top - low, -n, -n, -n, Vector2(0, 0), Vector2(half * 2.0, 0), Vector2(half, run))
		kit.quad(_mat("wood_dark"), a - low * 3.0, b - low * 3.0, b, a, turn * Vector3.BACK)
		var middle := (a + b) * 0.25 + top * 0.5
		kit.solid(Transform3D(turn * Basis(Vector3.RIGHT, atan2(rise, half)), middle), Vector3(half * 1.1, 0.1, run))
	kit.solid(_at(0, eave + 0.1, 0), Vector3(half * 1.9, 0.15, half * 1.9))


func _pavilion(node: Node3D) -> void:
	var kit := MeshKit.new()
	kit.box(_mat("concrete"), _at(0, -0.05, 0), Vector3(7.6, 0.36, 7.6), 0.03, true)
	for x: float in [-3.0, 3.0]:
		for z: float in [-3.0, 3.0]:
			kit.box(_mat("wood_dark"), _at(x, 1.5, z), Vector3(0.22, 2.8, 0.22), 0.025, true)
			for d: Vector3 in [Vector3(-signf(x), 0, 0), Vector3(0, 0, -signf(z))]:
				kit.rod(_mat("wood_dark"), Vector3(x, 2.1, z), Vector3(x, 2.85, z) + d * 0.75, 0.05, 6)
		kit.box(_mat("wood_dark"), _at(x, 2.92, 0), Vector3(0.2, 0.22, 6.6), 0.02)
		kit.box(_mat("wood_dark"), _at(0, 2.92, x), Vector3(6.6, 0.22, 0.2), 0.02)
	_hip_roof(kit, 3.05, 4.1, 1.9, "roof_slate")
	for z: float in [-1.4, 1.4]:
		_picnic_table(kit, Vector3(0, 0.13, z))
	kit.attach(node)


static func _picnic_table(kit: MeshKit, base: Vector3) -> void:
	var wood := _mat("wood_light")
	for i in 4:
		kit.box(wood, _at(base.x, base.y + 0.75, base.z - 0.3 + i * 0.2), Vector3(2.0, 0.045, 0.18), 0.008)
	for s: float in [-1.0, 1.0]:
		kit.box(wood, _at(base.x, base.y + 0.45, base.z + s * 0.72), Vector3(2.0, 0.045, 0.26), 0.008)
		kit.box(_mat("wood_dark"), _at(base.x + s * 0.7, base.y + 0.4, base.z), Vector3(0.07, 0.09, 1.6), 0.008)
		for l: float in [-1.0, 1.0]:
			kit.rod(_mat("wood_dark"), base + Vector3(s * 0.7, 0, l * 0.62), base + Vector3(s * 0.7, 0.73, l * 0.22), 0.04, 6)
	kit.solid(_at(base.x, base.y + 0.4, base.z), Vector3(2.0, 0.76, 0.8))


static func add_launch_pad(node: Node3D, with_furniture: bool) -> void:
	var kit := MeshKit.new()
	var disc := PackedVector2Array()
	for i in 40:
		disc.append(Vector2.from_angle(TAU * i / 40.0) * 1.5)
	kit.plate(_mat("paint_dark"), _at(0, 0.0, 0), disc, 0.06)
	var ring := func(inner: float, outer: float, material: String) -> void:
		for i in 48:
			var a := Vector3(cos(TAU * i / 48.0), 0, sin(TAU * i / 48.0))
			var b := Vector3(cos(TAU * (i + 1) / 48.0), 0, sin(TAU * (i + 1) / 48.0))
			var y := Vector3.UP * 0.034
			kit.quad(_mat(material), a * inner + y, b * inner + y, b * outer + y, a * outer + y, Vector3.UP)
	ring.call(1.28, 1.42, "paint_red")
	ring.call(0.62, 0.68, "paint_white")
	# Arrow showing the take-off direction.
	var y := Vector3.UP * 0.036
	kit.triangle(_mat("paint_white"), Vector3(0, 0, -1.15) + y, Vector3(0.2, 0, -0.82) + y, Vector3(-0.2, 0, -0.82) + y,
		Vector3.UP, Vector3.UP, Vector3.UP)
	kit.solid(_at(0, -0.07, 0), Vector3(2.4, 0.2, 2.4))
	if not with_furniture:
		kit.attach(node)
		return
	# Pilot bench and windsock behind the pad.
	_picnic_table(kit, Vector3(-4.5, 0, 6.0))
	kit.rod(_mat("paint_white"), Vector3(-8, 0, 5), Vector3(-8, 5.0, 5), 0.045, 10, true)
	kit.attach(node)
	var sock := MeshKit.new()
	for i in 5:
		sock.lathe(_mat("paint_red" if i % 2 == 0 else "paint_white"),
			Transform3D(Basis(Vector3.BACK, -PI * 0.5 - 0.35), Vector3.ZERO),
			PackedVector2Array([Vector2(0.24 - i * 0.025, i * 0.36), Vector2(0.24 - (i + 1) * 0.025, (i + 1) * 0.36)]), 14)
	sock.attach(node, _at(-7.95, 4.85, 5))


## Low post-and-rail fence on the two long sides of the flying field.
func _field_fence(field: Dictionary) -> void:
	var kit := MeshKit.new()
	var c := Vector2(field["center"][0], field["center"][1])
	var half := Vector2(field["half_size"][0], field["half_size"][1])
	for side: float in [-1.0, 1.0]:
		var previous := Vector3.INF
		for i in 25:
			var x := c.x + side * (half.x + 2.5)
			var z := c.y - half.y + half.y * 2.0 * i / 24.0
			# Leave gaps where the paths and gates cross.
			if _terrain.get_splat(x, z).r > 0.05 or absf(z + 58.0) < 7.0 or absf(z + 92.0) < 7.0 or absf(z + 34.0) < 7.0:
				previous = Vector3.INF
				continue
			var p := Vector3(x, _terrain.get_height(x, z), z)
			kit.box(_mat("wood_dark"), _at(p.x, p.y + 0.42, p.z), Vector3(0.11, 1.1, 0.11), 0.015, true)
			if previous != Vector3.INF:
				for h: float in [0.42, 0.82]:
					var a := previous + Vector3.UP * h
					var b := p + Vector3.UP * h
					var f := (b - a).normalized()
					var r := Vector3.UP.cross(f).normalized()
					kit.box(_mat("wood_light"), Transform3D(Basis(f.cross(Vector3.UP).normalized() * -1.0, f.cross(r), f), (a + b) * 0.5),
						Vector3(0.045, 0.12, a.distance_to(b)), 0.008, true)
			previous = p
	kit.attach(self)


## Lamp posts and benches along the paths.
func _path_furniture(data: Dictionary) -> void:
	var kit := MeshKit.new()
	for path: Dictionary in data.get("paths", []):
		var points: Array = path["points"]
		for i in points.size() - 1:
			var a := Vector2(points[i][0], points[i][1])
			var b := Vector2(points[i + 1][0], points[i + 1][1])
			var along := (b - a).normalized()
			var side := along.orthogonal()
			var count := int(a.distance_to(b) / 26.0)
			for k in count:
				var middle := a.lerp(b, (k + 0.5) / count)
				var p := middle + side * (float(path["width"]) * 0.5 + 2.2)
				if _terrain.get_splat(p.x, p.y).r > 0.3 or _terrain.get_splat(p.x, p.y).g > 0.1 or _blocked(p, data):
					continue
				var base := Vector3(p.x, _terrain.get_height(p.x, p.y), p.y)
				if (i + k) % 2 == 0:
					_lamp(kit, base, Vector3(-side.x, 0, -side.y))
				else:
					_bench(kit, base, Vector3(-side.x, 0, -side.y))
	kit.attach(self)


func _blocked(p: Vector2, data: Dictionary) -> bool:
	for g: Dictionary in data.get("gates", []):
		if p.distance_to(Vector2(g["position"][0], g["position"][1])) < 9.0:
			return true
	return false


static func _lamp(kit: MeshKit, base: Vector3, toward: Vector3) -> void:
	var steel := _mat("steel_dark")
	kit.rod(steel, base - Vector3.UP * 0.2, base + Vector3.UP * 0.5, 0.09, 10)
	kit.rod(steel, base, base + Vector3.UP * 4.3, 0.05, 10, true)
	kit.tube(steel, PackedVector3Array([base + Vector3.UP * 4.25, base + Vector3.UP * 4.5 + toward * 0.25, base + Vector3.UP * 4.5 + toward * 0.8]),
		PackedFloat32Array([0.045, 0.04, 0.035]), 8)
	kit.lathe(steel, Transform3D(Basis.IDENTITY, base + Vector3.UP * 4.32 + toward * 0.8),
		PackedVector2Array([Vector2(0.24, 0), Vector2(0.2, 0.1), Vector2(0.06, 0.2), Vector2(0, 0.22)]), 14)
	kit.lathe(_mat("paint_white"), Transform3D(Basis.IDENTITY, base + Vector3.UP * 4.25 + toward * 0.8),
		PackedVector2Array([Vector2(0, 0), Vector2(0.12, 0.02), Vector2(0.17, 0.08)]), 14)


static func _bench(kit: MeshKit, base: Vector3, toward: Vector3) -> void:
	var b := Basis(Vector3.UP.cross(toward), Vector3.UP, toward)
	var wood := _mat("wood_light")
	for i in 3:
		kit.box(wood, Transform3D(b, base + b * Vector3(0, 0.45, -0.16 + i * 0.15)), Vector3(1.7, 0.04, 0.13), 0.008)
	for i in 2:
		kit.box(wood, Transform3D(b * Basis(Vector3.RIGHT, -0.2), base + b * Vector3(0, 0.65 + i * 0.18, -0.27 - i * 0.035)), Vector3(1.7, 0.14, 0.035), 0.008)
	for s: float in [-0.65, 0.65]:
		kit.box(_mat("steel_dark"), Transform3D(b, base + b * Vector3(s, 0.2, 0.12)), Vector3(0.05, 0.5, 0.05), 0.0)
		kit.box(_mat("steel_dark"), Transform3D(b, base + b * Vector3(s, 0.42, -0.24)), Vector3(0.05, 0.94, 0.05), 0.0)
	kit.solid(Transform3D(b, base + Vector3.UP * 0.4), Vector3(1.7, 0.8, 0.5))
