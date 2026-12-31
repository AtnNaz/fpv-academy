class_name CosbEnvironment
extends OutdoorEnvironment
## Çerkezköy OSB vocational school, outside only. Modelled from photographs,
## laid out from a satellite picture and an aerial video: the front looks towards +Z.

const FRONT := 85.0            # z of the front wall
const ROOF := 15.6


func _build_structures() -> void:
	add_pad()
	_ground()
	_buildings()
	_halls()
	_forecourt()
	_courts()
	_garden()
	_boundary()
	_entrance()
	_north_yard()
	_roadside()
	_neighbours()


## Map z for a distance measured from the front wall towards the back.
static func back(b: float) -> float:
	return FRONT - b


func _slab(kit: MeshKit, material: String, x0: float, x1: float, b0: float, b1: float, top := 0.06) -> void:
	kit.box(mat(material), at((x0 + x1) * 0.5, top - 0.25, back((b0 + b1) * 0.5)), Vector3(x1 - x0, 0.5, absf(b1 - b0)), 0.0, true)


func _ground() -> void:
	var kit := MeshKit.new()
	# Forecourt with rounded corners towards the drive.
	_slab(kit, "paver", -30, 33, -20, 9, 0.12)
	_slab(kit, "paver", 31.5, 37, -16, 60, 0.12)
	_slab(kit, "paver", -34, -30, -16, -6, 0.12)
	for side: float in [-1.0, 1.0]:
		var corner := PackedVector2Array([Vector2.ZERO])
		for i in 13:
			var q := Vector2.from_angle(PI * 0.5 * i / 12.0) * 4.0
			corner.append(Vector2(q.x * side, q.y))
		var cx := 33.0 if side > 0.0 else -30.0
		kit.plate(mat("paver"), at(cx, -0.13, back(-16)), corner, 0.5)
		for i in 8:
			var a := PI * 0.5 * (i + 0.5) / 8.0
			kit.box(mat("concrete"), Transform3D(Basis(Vector3.UP, -a if side > 0.0 else a), Vector3(cx + side * cos(a) * 4.1, 0.1, back(-16) + sin(a) * 4.1)), Vector3(0.22, 0.24, 0.84), 0.03)
	_slab(kit, "screed", -46.5, 45, -28, -20)                  # drive round the building
	_slab(kit, "screed", 32, 45, -20, 0)
	_slab(kit, "screed", 37, 45, 0, 131)
	_slab(kit, "screed", -46.5, -30, -20, -12)
	_slab(kit, "screed", -46.5, -40.5, -12, 134)
	_slab(kit, "screed", -40.5, 45, 131, 137.2)
	_slab(kit, "screed", -40.5, 1.4, 104, 131)                 # lanes round the island
	_slab(kit, "paver", -11.8, 6.5, 23, 104, 0.08)             # lane between halls and classrooms
	_slab(kit, "paver", -40.5, -38.2, -4, 104, 0.12)           # pavement along the west side
	_slab(kit, "paver", -48.0, -46.5, 48, 134, 0.12)
	_slab(kit, "screed", -40.5, -26, 52.6, 57.6, 0.07)         # yard of the second entrance
	_slab(kit, "screed", -66, -50, -26, 45)                    # west car park
	_slab(kit, "screed", -64, -46.5, 134, 192)                 # north car park
	_slab(kit, "paver", -15.8, -12.4, 137.5, 187, 0.1)
	_slab(kit, "paver", 21.6, 23.4, 137.5, 188, 0.1)
	for line: Array in [[-30, 33, -20.1, true], [37.1, -16, 60, false], [-34.1, -16, -6, false], [-40.6, -4, 52, false], [-40.6, 58, 104, false], [-46.4, 48, 134, false], [-46.4, -14, 45, false], [-50.1, -24, 45, false]]:
		if line[3]:
			kit.box(mat("concrete"), at((line[0] + line[1]) * 0.5, 0.1, back(line[2])), Vector3(line[1] - line[0], 0.24, 0.22), 0.03)
		else:
			kit.box(mat("concrete"), at(line[0], 0.1, back((line[1] + line[2]) * 0.5)), Vector3(0.22, 0.24, line[2] - line[1]), 0.03)
	for i in 8:
		kit.lathe(mat("steel_dark"), at(-26.0 + i * 8.5, 0.061, back(-23.5 + (i % 3) * 1.2)), PackedVector2Array([Vector2(0.36, 0), Vector2(0.35, 0.012), Vector2(0, 0.012)]), 20)
	for i in 9:
		kit.lathe(mat("steel_dark"), at(-39.4, 0.121, back(4.0 + i * 11.0)), PackedVector2Array([Vector2(0.4, 0), Vector2(0.38, 0.012), Vector2(0, 0.012)]), 20)
	# Yellow bays on both sides of the car park, blue ones at its ends.
	for i in 24:
		for x: float in [-65.6, -55.6]:
			_yellow(kit, Vector2(x, back(-22.0 + i * 2.7)), Vector2(x + 5.0, back(-22.8 + i * 2.7)))
	for i in 19:
		_yellow(kit, Vector2(-64, back(138.0 + i * 2.8)), Vector2(-59.2, back(138.0 + i * 2.8)))
	for i in 3:
		_yellow(kit, Vector2(-36.0 + i * 2.6, back(53.0)), Vector2(-36.0 + i * 2.6, back(57.2)))
	kit.box(mat("paint_cyan"), at(-61.2, 0.064, back(-23.4)), Vector3(8.6, 0.02, 4.6), 0.0)
	kit.box(mat("paint_cyan"), at(-60.0, 0.064, back(42.4)), Vector3(6.0, 0.02, 3.4), 0.0)
	# Speed humps.
	for h: Array in [[-43.5, 50.0, 5.6, 0.45], [-43.5, 28.0, 5.6, 0.45]]:
		kit.box(mat("paint_dark"), at(h[0], 0.08, back(h[1])), Vector3(h[2], 0.09, h[3]), 0.03, true)
		for i in 7:
			kit.box(mat("paint_yellow"), at(float(h[0]) - 2.4 + i * 0.8, 0.09, back(h[1])), Vector3(0.36, 0.085, 0.3), 0.0)
	kit.attach(self)


static func _yellow(kit: MeshKit, a: Vector2, b: Vector2) -> void:
	var side := (b - a).normalized().orthogonal() * 0.06
	kit.quad(mat("paint_yellow"), Vector3(a.x - side.x, 0.066, a.y - side.y), Vector3(b.x - side.x, 0.066, b.y - side.y),
		Vector3(b.x + side.x, 0.066, b.y + side.y), Vector3(a.x + side.x, 0.066, a.y + side.y), Vector3.UP)


func _buildings() -> void:
	props.put_at("cosb_front", Vector3(0, 0.1, back(2.0)), 180.0)
	var kit := MeshKit.new()
	# Classroom wing, link and the workshop wing.
	var block := func(x0: float, x1: float, b0: float, b1: float, h: float) -> void:
		var c := at((x0 + x1) * 0.5, h * 0.5, back((b0 + b1) * 0.5))
		kit.box(mat("panel_grey"), c, Vector3(x1 - x0, h, b1 - b0), 0.0, true)
		kit.box(mat("concrete"), at(c.origin.x, h + 0.02, c.origin.z), Vector3(x1 - x0 - 0.8, 0.06, b1 - b0 - 0.8), 0.0)
		for s: float in [-1.0, 1.0]:
			kit.box(mat("panel_dark"), at(c.origin.x + s * ((x1 - x0) * 0.5 - 0.15), h + 0.2, c.origin.z), Vector3(0.4, 0.6, b1 - b0), 0.0, true)
			kit.box(mat("panel_dark"), at(c.origin.x, h + 0.2, c.origin.z + s * ((b1 - b0) * 0.5 - 0.15)), Vector3(x1 - x0, 0.6, 0.4), 0.0, true)
	block.call(6.5, 31.6, 22.8, 56.5, ROOF)
	block.call(5.5, 28.6, 56.5, 77.0, 11.2)
	block.call(1.5, 28.0, 77.0, 131.0, 12.0)
	kit.box(mat("concrete"), at(0, ROOF + 0.12, back(12.5)), Vector3(32.0, 0.06, 20.0), 0.0)
	for s: float in [-1.0, 1.0]:
		kit.box(mat("concrete"), at(s * 24.0, ROOF + 0.10, back(15.8)), Vector3(14.6, 0.06, 13.6), 0.0)
		kit.box(mat("panel_dark"), at(s * 31.5, ROOF + 0.2, back(15.8)), Vector3(0.4, 0.6, 14.4), 0.0, true)
		kit.box(mat("panel_dark"), at(s * 26.8, ROOF + 0.2, back(8.7)), Vector3(9.8, 0.6, 0.4), 0.0, true)
	# Two raised skylights on each of the big roofs, and a joint across the north one.
	for d: Array in [[17, 88, 12.0], [15.2, 93, 12.0], [19, 33, ROOF], [18, 48, ROOF]]:
		kit.box(mat("panel_dark"), at(d[0], float(d[2]) + 0.4, back(d[1])), Vector3(2.6, 0.8, 1.7), 0.04, true)
		kit.box(mat("alu_dark"), at(d[0], float(d[2]) + 0.84, back(d[1])), Vector3(2.9, 0.1, 2.0), 0.02)
	kit.box(mat("steel_dark"), at(14.7, 12.07, back(104)), Vector3(25.6, 0.06, 0.25), 0.0)
	# Air handling plant behind the west tower: white cabinets, coolers, big ducts.
	var y := ROOF + 0.15
	kit.box(mat("alu_light"), at(-15.0, y + 1.0, back(20.4)), Vector3(9.0, 1.9, 2.0), 0.03, true)
	for i in 7:
		kit.box(mat("alu_dark"), at(-18.8 + i * 1.28, y + 1.0, back(19.38)), Vector3(0.06, 1.8, 0.04), 0.0)
	for i in 3:
		kit.box(mat("alu_light"), at(-28.8 + i * 1.75, y + 1.05, back(19.6)), Vector3(1.6, 2.1, 1.2), 0.04, true)
		kit.box(mat("paint_dark"), at(-28.8 + i * 1.75, y + 1.05, back(18.96)), Vector3(1.3, 1.7, 0.06), 0.0)
	kit.tube(mat("alu_light"), PackedVector3Array([Vector3(-29.5, y, back(22.0)), Vector3(-29.5, y + 1.8, back(22.0)), Vector3(-28.6, y + 2.7, back(22.0)), Vector3(-18.0, y + 2.6, back(22.0)), Vector3(-10.0, y + 2.5, back(22.0)), Vector3(-9.2, y + 1.8, back(22.0)), Vector3(-9.2, y, back(22.0))]),
		PackedFloat32Array([0.55, 0.55, 0.55, 0.55, 0.55, 0.55, 0.55]), 14)
	kit.solid(at(-19.4, y + 2.6, back(22.0)), Vector3(20.6, 1.1, 1.1))
	kit.rod(mat("steel"), Vector3(-30.9, y, back(10.0)), Vector3(-30.9, y + 5.5, back(10.0)), 0.05, 8, true)
	kit.box(mat("panel_dark"), at(-11.0, y + 0.25, back(15.0)), Vector3(0.3, 0.7, 14.0), 0.0, true)
	# Side entrance in the link, with steps and a ramp.
	kit.box(mat("panel_dark"), at(29.6, 3.3, back(66)), Vector3(2.6, 0.3, 5.0), 0.02, true)
	kit.box(mat("glass"), at(28.66, 1.6, back(66)), Vector3(0.1, 2.6, 3.2), 0.0)
	kit.box(mat("granite"), at(30.1, 0.2, back(66)), Vector3(3.2, 0.5, 6.0), 0.02, true)
	kit.attach(self)
	# Window columns. Turned so that the wall of each bay looks outwards.
	var bays := func(x: float, b0: float, b1: float, heading: float, prop := "cosb_bay", width := 4.75) -> void:
		var count := roundi(absf(b1 - b0) / width)
		for i in count:
			var turn := Basis(Vector3.UP, deg_to_rad(heading)) * Basis.from_scale(Vector3(absf(b1 - b0) / count / width, 1, 1))
			props.put(prop, Transform3D(turn, Vector3(x, 0.05, back(b0 + (i + 0.5) * (b1 - b0) / count))), "")
	bays.call(31.75, 9.6, 56.3, -90.0)
	bays.call(28.72, 56.7, 76.8, -90.0, "cosb_plain3", 9.0)
	bays.call(28.12, 77.2, 130.8, -90.0, "cosb_plain3", 9.0)
	bays.call(6.38, 24.0, 56.3, 90.0, "cosb_plain4", 9.0)
	bays.call(1.38, 77.2, 130.8, 90.0, "cosb_plain3", 9.0)
	bays.call(-31.8, 8.8, 23.0, 90.0)
	props.put_at("cosb_plain4", Vector3(-3.4, 0.05, back(23.12)), 0.0)
	for i in 3:
		props.put("cosb_plain3", Transform3D(Basis.from_scale(Vector3(0.975, 1, 1)), Vector3(5.9 + i * 8.8, 0.05, back(131.12))), "")
	for v: Array in [[20, 30, 0, ROOF], [24, 42, 90, ROOF], [12, 50, 0, ROOF], [22, 118, 90, 12.0], [9, 112, 0, 12.0], [18, 13, 0, ROOF], [-6, 16, 90, ROOF], [24, 60.5, 90, 11.1], [24, 73.5, 0, 11.1]]:
		props.put_at("roof_unit", Vector3(v[0], float(v[3]) + 0.1, back(v[1])), v[2], "")


## The two white-roofed halls on the west side, the stair block with the second
## entrance between them, and the annex north of the large hall.
func _halls() -> void:
	var kit := MeshKit.new()
	# x from, x to, b from, b to, eaves, rise, side element, its width
	for h: Array in [[-31.9, -10.0, 23.0, 52.4, 14.4, 1.5, "cosb_bay_hall", 3.7], [-36.4, -9.4, 58.0, 101.0, 11.8, 1.9, "cosb_gym", 8.6]]:
		var w: float = h[1] - h[0]
		var l: float = h[3] - h[2]
		var c := Vector3((h[0] + h[1]) * 0.5, 0, back((h[2] + h[3]) * 0.5))
		var eave: float = h[4]
		var rise: float = h[5]
		kit.box(mat("panel_grey"), at(c.x, eave * 0.5, c.z), Vector3(w, eave, l), 0.0, true)
		var angle := atan2(rise, w * 0.5)
		for s: float in [-1.0, 1.0]:
			kit.box(mat("roof_white"), Transform3D(Basis(Vector3.BACK, -s * angle), Vector3(c.x + s * w * 0.25, eave + rise * 0.5 + 0.02, c.z)), Vector3(w * 0.5 / cos(angle), 0.2, l), 0.0, true)
			var n := Vector3(0, 0, s)
			var z := c.z + s * l * 0.5
			kit.triangle(mat("panel_grey"), Vector3(c.x - w * 0.5, eave, z), Vector3(c.x + w * 0.5, eave, z), Vector3(c.x, eave + rise, z), n, n, n, Vector2(0, 0), Vector2(w, 0), Vector2(w * 0.5, rise))
			kit.box(mat("steel_dark"), at(c.x + s * (w * 0.5 + 0.1), eave + 0.06, c.z), Vector3(0.5, 0.16, l), 0.0)
			# Raised verge along the gables.
			for e: float in [-1.0, 1.0]:
				kit.box(mat("panel_dark"), Transform3D(Basis(Vector3.BACK, -e * angle), Vector3(c.x + e * w * 0.25, eave + rise * 0.5 + 0.2, z)), Vector3(w * 0.5 / cos(angle) + 0.1, 0.3, 0.35), 0.0)
			var wide: float = h[7]
			var count := roundi(l / wide)
			for i in count:
				var turn := Basis(Vector3.UP, -s * PI * 0.5) * Basis.from_scale(Vector3(l / count / wide, 1.0, 1.0))
				props.put(h[6], Transform3D(turn, Vector3(c.x + s * (w * 0.5 + 0.06), 0.0, c.z - l * 0.5 + (i + 0.5) * l / count)), "")
	# Entrance in the side of the large hall, with steps and a small roof.
	kit.box(mat("panel_dark"), at(-37.6, 3.2, back(70.0)), Vector3(2.2, 0.25, 3.4), 0.02, true)
	kit.box(mat("alu_light"), at(-36.56, 1.9, back(70.0)), Vector3(0.12, 2.2, 2.0), 0.02)
	kit.box(mat("glass"), at(-36.64, 1.9, back(70.0)), Vector3(0.1, 1.9, 1.7), 0.0)
	for i in 4:
		kit.box(mat("granite"), at(-37.3 - i * 0.18, 0.72 - i * 0.18 - 0.06, back(70.0)), Vector3(1.6 + i * 0.6, 0.18, 3.2 + i * 0.6), 0.01, true)
	# Stair block: four storeys towards the small hall, three towards the large one.
	kit.box(mat("panel_grey"), at(-18.0, 8.2, back(54.0)), Vector3(18.0, 16.4, 3.2), 0.0, true)
	kit.box(mat("panel_grey"), at(-18.0, 6.2, back(56.8)), Vector3(18.0, 12.4, 2.4), 0.0, true)
	kit.box(mat("concrete"), at(-18.0, 16.43, back(54.0)), Vector3(17.4, 0.06, 2.6), 0.0)
	kit.box(mat("concrete"), at(-18.0, 12.43, back(56.8)), Vector3(17.4, 0.06, 2.0), 0.0)
	for c: Array in [[54.0, 4, 16.4], [56.8, 3, 12.4]]:
		var floors: int = c[1]
		kit.box(mat("panel_sage"), at(-27.06, float(c[2]) * 0.5 + 1.6, back(c[0])), Vector3(0.12, float(c[2]) - 4.6, 1.5), 0.0)
		for e: float in [-0.85, 0.85]:
			kit.box(mat("fin_dark"), at(-27.12, float(c[2]) * 0.5 + 1.6, back(c[0]) + e), Vector3(0.3, float(c[2]) - 4.4, 0.18), 0.01)
		for k in range(1, floors):
			kit.box(mat("plastic_white"), at(-27.14, 2.0 + k * 3.6, back(c[0])), Vector3(0.12, 1.6, 1.4), 0.01)
			for e: float in [-0.33, 0.33]:
				kit.box(mat("glass"), at(-27.19, 2.0 + k * 3.6, back(c[0]) + e), Vector3(0.06, 1.4, 0.56), 0.0)
	kit.box(mat("panel_dark"), at(-28.0, 3.7, back(55.2)), Vector3(2.2, 0.35, 5.2), 0.02, true)
	kit.box(mat("glass"), at(-27.08, 2.0, back(55.2)), Vector3(0.1, 2.8, 4.8), 0.0)
	for i in 7:
		kit.box(mat("alu_light"), at(-27.14, 2.0, back(52.9 + i * 0.77)), Vector3(0.14, 2.8, 0.09), 0.0)
	for i in 3:
		kit.box(mat("granite"), at(-29.0 - i * 0.2, 0.42 - i * 0.14, back(55.2)), Vector3(4.2 + i * 0.4, 0.16, 5.0), 0.01, true)
	for r: float in [0.55, 1.0]:
		kit.rod(mat("steel"), Vector3(-37.5, r, back(52.75)), Vector3(-31.0, r + 0.4, back(52.75)), 0.03, 6, true)
	# Annex: porch on the ground floor, cooling plant on the terrace.
	kit.box(mat("panel_grey"), at(-25.4, 5.4, back(104.0)), Vector3(18.0, 4.2, 6.0), 0.0, true)
	kit.box(mat("panel_grey"), at(-25.4, 1.7, back(102.2)), Vector3(18.0, 3.4, 2.4), 0.0, true)
	for x: float in [-34.0, -29.6, -25.0, -20.6, -16.8]:
		kit.box(mat("panel_grey"), at(x, 1.7, back(106.5)), Vector3(0.9, 3.4, 0.9), 0.0, true)
	kit.box(mat("screed"), at(-25.4, 0.35, back(105.0)), Vector3(18.0, 0.6, 3.8), 0.02, true)
	kit.box(mat("concrete"), at(-25.4, 7.53, back(104.0)), Vector3(17.4, 0.06, 5.4), 0.0)
	for s: float in [-1.0, 1.0]:
		kit.box(mat("panel_grey"), at(-25.4 + s * 8.9, 7.9, back(104.0)), Vector3(0.25, 0.9, 6.0), 0.0, true)
	kit.box(mat("panel_grey"), at(-25.4, 7.9, back(106.9)), Vector3(18.0, 0.9, 0.25), 0.0, true)
	for i in 4:
		kit.box(mat("plastic_white"), at(-32.0 + i * 4.4, 5.6, back(107.02)), Vector3(1.5, 1.5, 0.12), 0.01)
		kit.box(mat("glass"), at(-32.0 + i * 4.4, 5.6, back(107.08)), Vector3(1.3, 1.3, 0.08), 0.0)
	kit.box(mat("plastic_white"), at(-34.42, 5.6, back(104.0)), Vector3(0.12, 1.5, 1.5), 0.01)
	kit.box(mat("glass"), at(-34.48, 5.6, back(104.0)), Vector3(0.08, 1.3, 1.3), 0.0)
	kit.tube(mat("alu_light"), PackedVector3Array([Vector3(-24.0, 9.6, back(104.2)), Vector3(-24.0, 11.0, back(104.0)), Vector3(-24.0, 11.4, back(102.8)), Vector3(-24.0, 11.2, back(100.8))]), PackedFloat32Array([0.6, 0.6, 0.6, 0.6]), 14)
	kit.tube(mat("alu_light"), PackedVector3Array([Vector3(-25.8, 8.2, back(103.6)), Vector3(-29.4, 8.2, back(103.4)), Vector3(-30.2, 8.9, back(102.6)), Vector3(-30.2, 9.4, back(100.8))]), PackedFloat32Array([0.6, 0.6, 0.6, 0.6]), 14)
	kit.attach(self)
	props.put_at("chiller", Vector3(-23.2, 7.56, back(104.4)), 0.0)


func _forecourt() -> void:
	# Bust and flags between the entrance and the east tower, as in the photographs.
	props.put_at("cosb_bust", Vector3(10.6, 0.1, back(-7.4)), 180.0)
	var kit := MeshKit.new()
	for f: Array in [["flag_blue", 12.3, 7.6, 1.15], ["flag_tr", 14.0, 10.2, 1.45], ["flag_school", 15.7, 7.8, 1.15]]:
		var base := Vector3(f[1], 0.35, back(-7.0))
		kit.rod(mat("steel"), base, base + Vector3.UP * float(f[2]), 0.05, 12, true)
		kit.lathe(mat("steel"), Transform3D(Basis.IDENTITY, base + Vector3.UP * float(f[2])), PackedVector2Array([Vector2(0.05, 0), Vector2(0.09, 0.08), Vector2(0, 0.17)]), 12)
		var cloth := MeshInstance3D.new()
		cloth.mesh = PropBatch.get_mesh(f[0], "")
		cloth.transform = Transform3D(Basis(Vector3.UP, 0.5).scaled(Vector3.ONE * float(f[3])), base + Vector3.UP * (float(f[2]) - float(f[3]) - 0.1) + Vector3(0.05, 0, 0))
		add_child(cloth)
	kit.attach(self)
	for l: Array in [[-9.5, -4.6, 0], [22.5, -9.0, 0], [35.4, 2, 90], [35.4, 24, 90], [35.4, 46, 90], [-47.2, -8, 90], [-47.2, 12, 90], [-47.2, 32, 90], [-47.2, 66, 90], [-47.2, 88, 90], [-47.2, 110, 90], [-2, 40, 0], [-2, 88, 0], [-6, -26.6, 0], [12, -26.6, 0], [30, -26.6, 0]]:
		props.put_at("lamp_grey", Vector3(l[0], 0.1, back(l[1])), 180.0 if l[2] == 0 else -90.0)
		add_night_lamp(Vector3(l[0], 5.4, back(l[1]) + (0.9 if l[2] == 0 else 0.0)), 17.0, 4.5)
	add_night_lamp(Vector3(2.0, 6.2, back(-5.5)), 13.0, 4.0)
	add_night_lamp(Vector3(11.0, 1.0, back(-9.6)), 5.0, 2.5)
	const COLORS: Array[String] = ["car_white", "car_black", "car_silver", "car_red", "car_blue"]
	for i in 23:
		for side in 2:
			if (i * 7 + side * 5) % 9 in [2, 5, 7] or i < 2:
				continue
			props.put_at(["car", "car", "suv", "van"][(i + side * 3) % 4], Vector3([-63.0, -53.0][side], 0.06, back(-21.0 + i * 2.7)), [81.0, -99.0][side], COLORS[(i + side * 2) % 5])
	props.put_at("van", Vector3(-4.5, 0.06, back(112.0)), 90.0, "car_white")
	for i in 3:
		props.put_at("bus", Vector3(-55.0, 0.06, back(150.0 + i * 15.0)), 0.0, ["car_white", "car_white", "car_yellow"][i])
	for b: Array in [[-20, -7.5], [-24, -7.5], [26, -7]]:
		props.put_at("bench", Vector3(b[0], 0.12, back(b[1])), 180.0)


## Chain-link fence between two map points, with green posts and rails.
func _net(kit: MeshKit, a: Vector2, b: Vector2, height: float, rails := 3) -> void:
	var along := (b - a).normalized()
	var count := maxi(roundi(a.distance_to(b) / 3.6), 1)
	var step := a.distance_to(b) / count
	var p0 := Vector3(a.x, 0, a.y)
	var p1 := Vector3(b.x, 0, b.y)
	for i in count + 1:
		var p := p0 + Vector3(along.x, 0, along.y) * step * i
		kit.rod(mat("fence_green"), p, p + Vector3.UP * height, 0.045, 8)
		kit.lathe(mat("steel_dark"), at(p.x, height, p.z), PackedVector2Array([Vector2(0.052, -0.03), Vector2(0.052, 0.01), Vector2(0, 0.045)]), 8)
		kit.box(mat("concrete"), at(p.x, 0.07, p.z), Vector3(0.3, 0.16, 0.3), 0.02)
		for r in rails:
			kit.box(mat("steel"), at(p.x, height * (r + 1.0) / rails - 0.03, p.z), Vector3(0.115, 0.05, 0.115))
	for r in rails:
		var h := height * (r + 1.0) / rails - 0.03
		kit.rod(mat("fence_green"), p0 + Vector3.UP * h, p1 + Vector3.UP * h, 0.03, 6)
	kit.rod(mat("fence_green"), p0 + Vector3.UP * 0.17, p1 + Vector3.UP * 0.17, 0.02, 6)
	# Diagonal braces in the first and the last bay.
	if count > 2 and height > 3.0:
		var bay := Vector3(along.x, 0, along.y) * step
		kit.rod(mat("fence_green"), p0 + Vector3.UP * 0.2, p0 + bay + Vector3.UP * (height / rails), 0.024, 6)
		kit.rod(mat("fence_green"), p1 + Vector3.UP * 0.2, p1 - bay + Vector3.UP * (height / rails), 0.024, 6)
	var n := Vector3(-along.y, 0, along.x)
	kit.quad(mat("fence_net"), p0 + Vector3.UP * 0.05, p1 + Vector3.UP * 0.05, p1 + Vector3.UP * height, p0 + Vector3.UP * height, n)
	kit.solid(Transform3D(Basis(Vector3(along.x, 0, along.y), Vector3.UP, n), (p0 + p1) * 0.5 + Vector3.UP * height * 0.5), Vector3(a.distance_to(b), height, 0.08))


func _courts() -> void:
	var kit := MeshKit.new()
	# Football: x -12..21, 138..187 m behind the front. Striped artificial turf.
	var z0 := back(187.0)
	var z1 := back(138.0)
	_slab(kit, "rubber_red", -12, 21.4, 138, 187, 0.09)
	for i in 14:
		var d := (z1 - z0 - 3.0) / 14.0
		kit.box(mat("turf_light" if i % 2 == 0 else "turf_dark"), at(4.7, 0.0, z0 + 1.5 + (i + 0.5) * d), Vector3(30.6, 0.22, d), 0.0, true)
	var c := Vector2(4.7, (z0 + z1) * 0.5)
	var h := Vector2(14.9, (z1 - z0) * 0.5 - 2.0)
	const Y := 0.125
	for s: float in [-1.0, 1.0]:
		CampusEnvironment._line(kit, c + Vector2(-h.x, s * h.y), c + Vector2(h.x, s * h.y), Y)
		CampusEnvironment._line(kit, c + Vector2(s * h.x, -h.y), c + Vector2(s * h.x, h.y), Y)
		CampusEnvironment._line(kit, c + Vector2(-7.5, s * (h.y - 7.0)), c + Vector2(7.5, s * (h.y - 7.0)), Y)
		for e: float in [-7.5, 7.5]:
			CampusEnvironment._line(kit, c + Vector2(e, s * h.y), c + Vector2(e, s * (h.y - 7.0)), Y)
		props.put_at("goal", Vector3(c.x, 0.11, c.y + s * h.y), 0.0 if s > 0 else 180.0, "", 0.86)
	CampusEnvironment._line(kit, c + Vector2(-h.x, 0), c + Vector2(h.x, 0), Y)
	for i in 24:
		CampusEnvironment._line(kit, c + Vector2.from_angle(TAU * i / 24.0) * 3.5, c + Vector2.from_angle(TAU * (i + 1) / 24.0) * 3.5, Y)
	# Six metres of fence all round. The gate in the south side and the space
	# above are left open so that a drone can get in; the real cage has a net roof.
	_net(kit, Vector2(-12, z0), Vector2(21.4, z0), 6.0)
	_net(kit, Vector2(-12, z0), Vector2(-12, z1), 6.0)
	_net(kit, Vector2(21.4, z0), Vector2(21.4, z1), 6.0)
	_net(kit, Vector2(-12, z1), Vector2(1.7, z1), 6.0)
	_net(kit, Vector2(7.7, z1), Vector2(21.4, z1), 6.0)
	for x: float in [-13.4, 22.5]:
		for b: float in [140.0, 162.5, 185.0]:
			kit.rod(mat("alu"), Vector3(x, 0, back(b)), Vector3(x, 9.0, back(b)), 0.09, 10, true)
			for s: float in [-0.4, 0.4]:
				kit.box(mat("steel_dark"), Transform3D(Basis(Vector3.BACK, signf(x) * 0.6), Vector3(x - signf(x) * 0.35, 9.0, back(b) + s)), Vector3(0.5, 0.12, 0.6), 0.03)
				kit.box(mat("lamp_light"), Transform3D(Basis(Vector3.BACK, signf(x) * 0.6), Vector3(x - signf(x) * 0.33, 8.92, back(b) + s)), Vector3(0.4, 0.03, 0.5), 0.0)
			add_night_lamp(Vector3(x - signf(x) * 4.0, 9.0, back(b)), 26.0, 6.0, Color(0.95, 0.98, 1.0))
	# Basketball, lengthwise like the football pitch.
	var m := Vector2(-26.2, back(153.5))
	_slab(kit, "court_sage", -35.6, -16.8, 137.5, 169.5, 0.1)
	for s: float in [-1.0, 1.0]:
		kit.box(mat("court_wine"), at(m.x, 0.02, m.y + s * 11.1), Vector3(4.9, 0.18, 5.8), 0.0)
		for i in 20:
			var a0 := PI * i / 20.0
			var a1 := PI * (i + 1) / 20.0
			CampusEnvironment._line(kit, m + Vector2(cos(a0) * 6.75, s * (12.4 - sin(a0) * 6.75)), m + Vector2(cos(a1) * 6.75, s * (12.4 - sin(a1) * 6.75)), 0.118)
		CampusEnvironment._line(kit, m + Vector2(-7.5, s * 14), m + Vector2(7.5, s * 14), 0.118)
		CampusEnvironment._line(kit, m + Vector2(s * 7.5, -14), m + Vector2(s * 7.5, 14), 0.118)
		props.put_at("basket", Vector3(m.x, 0.1, m.y + s * 13.4), 0.0 if s > 0 else 180.0)
	var disc := PackedVector2Array()
	for i in 32:
		disc.append(Vector2.from_angle(TAU * i / 32.0) * 1.8)
		CampusEnvironment._line(kit, m + Vector2.from_angle(TAU * i / 32.0) * 1.8, m + Vector2.from_angle(TAU * (i + 1) / 32.0) * 1.8, 0.118)
	kit.plate(mat("court_wine"), at(m.x, 0.055, m.y), disc, 0.12)
	CampusEnvironment._line(kit, m + Vector2(-7.5, 0), m + Vector2(7.5, 0), 0.118)
	for x: float in [-35.9, -16.5]:
		_net(kit, Vector2(x, back(169.8)), Vector2(x, back(137.4)), 4.0, 2)
	_net(kit, Vector2(-35.9, back(169.8)), Vector2(-16.5, back(169.8)), 4.0, 2)
	_net(kit, Vector2(-35.9, back(137.4)), Vector2(-29.0, back(137.4)), 4.0, 2)
	_net(kit, Vector2(-23.4, back(137.4)), Vector2(-16.5, back(137.4)), 4.0, 2)
	# Long jump: concrete run-up and sand pit in the grass east of the pitch.
	_slab(kit, "screed", 28.0, 29.4, 146, 184, 0.05)
	_slab(kit, "hay", 26.9, 30.5, 184, 191, 0.04)
	kit.attach(self)


func _garden() -> void:
	# Retaining wall with lamps along the lawn on the east side, hedges behind it.
	var kit := MeshKit.new()
	kit.box(mat("concrete"), at(37.5, 0.35, back(168)), Vector3(0.35, 0.8, 62), 0.02, true)
	kit.lathe(mat("paint_red"), at(26, 0, back(141)), PackedVector2Array([Vector2(0.16, 0), Vector2(0.12, 0.1), Vector2(0.1, 0.55), Vector2(0.14, 0.6), Vector2(0.1, 0.78), Vector2(0, 0.82)]), 14)
	# Long island with rounded ends behind the halls, ringed by a pavement.
	for ring: Array in [["paver", 15.6, 6.6, 0.26, 0.05], ["concrete", 13.9, 4.9, 0.32, 0.05], ["lawn", 13.6, 4.6, 0.34, 0.06]]:
		var shape := PackedVector2Array()
		var straight := float(ring[1]) - float(ring[2])
		for i in 40:
			var a := TAU * (i + 0.5) / 40.0
			shape.append(Vector2(cos(a) * float(ring[2]) + signf(cos(a)) * straight, sin(a) * float(ring[2])))
		kit.plate(mat(ring[0]), at(-23.0, ring[4], back(120.6)), shape, ring[3])
	# Lawn with trees in front of the west end, and the strips along the drives.
	for g: Array in [[-40.4, -34.2, -12, -4], [-34, -23, -5.5, 6.5], [-38.2, -32.2, 6.5, 50.5], [-38.2, -36.6, 59, 101], [-50, -46.5, -14, 45], [42.6, 45.5, -26, 58], [-8.5, 34, -28.6, -26.6]]:
		kit.box(mat("lawn"), at((g[0] + g[1]) * 0.5, 0.0, back((float(g[2]) + float(g[3])) * 0.5)), Vector3(float(g[1]) - float(g[0]), 0.3, float(g[3]) - float(g[2])), 0.03)
	kit.lathe(mat("paint_red"), at(-33.2, 0.15, back(-5.0)), PackedVector2Array([Vector2(0.16, 0), Vector2(0.12, 0.1), Vector2(0.1, 0.55), Vector2(0.14, 0.6), Vector2(0.1, 0.78), Vector2(0, 0.82)]), 14)
	kit.attach(self)
	for i in 5:
		props.put_at("lamp_grey", Vector3(37.5, 0.7, back(142.0 + i * 13.0)), 90.0)
	for i in 3:
		props.put_at("lamp_grey", Vector3(-14.0, 0.1, back(146.0 + i * 16.0)), 90.0)
	for p: Array in [[-14.6, 139], [24, 146], [24, 176], [32.6, -4]]:
		props.put_at("litter_bin", Vector3(p[0], 0.1, back(p[1])), 0.0)
	for p: Array in [[-14.6, 143], [-14.6, 158], [22.9, 170]]:
		props.put_at("bench", Vector3(p[0], 0.1, back(p[1])), 90.0)


## Fence line as in the aerial photographs: it steps in behind the west car park,
## runs along the halls and steps out again round the north car park.
## Points are [x, metres behind the front wall].
const FENCE := [
	[[-32.2, -29.0], [-67.4, -29.0], [-67.4, 46.5], [-49.6, 46.5], [-49.6, 133.4], [-66.5, 133.4], [-66.5, 203.0], [-58.4, 203.0]],
	[[-50.8, 203.0], [46.5, 203.0], [46.5, -29.0], [-8.6, -29.0]]]
## Clipped hedges just inside it: from x, b to x, b, height, depth.
const HEDGES := [
	[-66.0, -28.15, -33.0, -28.15, 2.35, 1.0], [-66.55, -27.6, -66.55, 45.9, 2.3, 0.95], [-66.0, 45.7, -52.6, 45.7, 2.2, 0.85],
	[-48.85, 47.2, -48.85, 132.8, 2.1, 0.7], [-49.4, 134.3, -65.0, 134.3, 2.1, 0.8], [-65.55, 134.8, -65.55, 202.2, 2.2, 0.95],
	[-65.0, 202.1, -59.2, 202.1, 2.2, 0.95], [-50.0, 202.1, 45.9, 202.1, 2.2, 1.0],
	[45.6, 201.5, 45.6, 70.4, 2.3, 1.0], [45.6, 57.6, 45.6, -27.6, 2.3, 1.0],
	[45.1, -28.15, 39.6, -28.15, 2.35, 1.0], [36.6, -28.15, -7.9, -28.15, 2.35, 1.0],
	[-45.2, 139.5, -45.2, 200.0, 1.7, 0.9]]


func _boundary() -> void:
	for line: Array in FENCE:
		for i in line.size() - 1:
			# One mesh per side, so that sides out of view are not drawn.
			var side := MeshKit.new()
			var a := Vector2(line[i][0], back(line[i][1]))
			var b := Vector2(line[i + 1][0], back(line[i + 1][1]))
			FenceBuilder.panel_fence(side, a, b)
			FenceBuilder.pier(side, a)
			if i == line.size() - 2:
				FenceBuilder.pier(side, b)
			side.attach(self)
	for h: Array in HEDGES:
		FenceBuilder.hedge(props, Vector2(h[0], back(h[1])), Vector2(h[2], back(h[3])), h[4], h[5], 0.04)
	_streets()
	# Generator on the east side, inside its own fence.
	props.put_at("generator", Vector3(44.0, 0.06, back(64.0)), 90.0)
	var pen := MeshKit.new()
	FenceBuilder.panel_fence(pen, Vector2(42.2, back(59.8)), Vector2(42.2, back(68.2)), 0.12, 1.9)
	FenceBuilder.panel_fence(pen, Vector2(42.2, back(59.8)), Vector2(46.5, back(59.8)), 0.12, 1.9)
	FenceBuilder.panel_fence(pen, Vector2(42.2, back(68.2)), Vector2(46.5, back(68.2)), 0.12, 1.9)
	pen.attach(self)
	_building_site()


func _streets() -> void:
	var kit := MeshKit.new()
	# The street in front and its pavement.
	kit.box(mat("asphalt"), at(0, -0.2, back(-40)), Vector3(420, 0.5, 9.0), 0.0, true)
	kit.box(mat("asphalt"), at(64, -0.2, back(110)), Vector3(9, 0.5, 290), 0.0, true)
	kit.box(mat("asphalt"), at(0, -0.2, back(214)), Vector3(420, 0.5, 9.0), 0.0, true)
	for i in 40:
		for b: float in [-40.0, 214.0]:
			kit.quad(mat("paint_white"), Vector3(-150 + i * 8.0, 0.062, back(b) - 0.07), Vector3(-147 + i * 8.0, 0.062, back(b) - 0.07), Vector3(-147 + i * 8.0, 0.062, back(b) + 0.07), Vector3(-150 + i * 8.0, 0.062, back(b) + 0.07), Vector3.UP)
	kit.attach(self)


func _building_site() -> void:
	# Building site to the west.
	for c: Array in [["container", -92, 100, 20, "box_white"], ["container", -98, 74, 80, "box_red"], ["container", -95, 71, 82, "box_red"], ["forklift", -86, 88, 40, "car_yellow"], ["truck", -84, 112, 150, "car_white"],
			["boulder_a", -80, 78, 0, "sandstone"], ["boulder_b", -83, 70, 40, "sandstone"], ["pallet_boxes", -90, 92, 10, ""]]:
		props.put_at(c[0], Vector3(c[1], terrain.get_height(c[1], back(c[2])) + 0.02, back(c[2])), c[3], c[4])


## Gatehouse, sliding gate, barrier and the paved mouth towards the street.
func _entrance() -> void:
	var kit := MeshKit.new()
	for x: float in [-24.0, -9.0]:
		kit.box(mat("panel_dark"), at(x, 1.3, back(-29)), Vector3(0.7, 2.6, 0.7), 0.03, true)
		kit.box(mat("alu_light"), at(x, 2.64, back(-29)), Vector3(0.82, 0.08, 0.82), 0.02)
		kit.lathe(mat("plastic_orange"), at(x, 2.68, back(-29)), PackedVector2Array([Vector2(0.07, 0), Vector2(0.07, 0.1), Vector2(0.04, 0.15), Vector2(0, 0.16)]), 12)
	# Intercom on the pillar beside the gatehouse.
	kit.box(mat("alu"), at(-23.63, 1.35, back(-29)), Vector3(0.05, 0.34, 0.2), 0.01)
	kit.box(mat("glass"), at(-23.6, 1.43, back(-29)), Vector3(0.02, 0.1, 0.13))
	# Dark gatehouse with a planted roof and an awning towards the entrance.
	kit.box(mat("panel_dark"), at(-28.6, 1.6, back(-25.0)), Vector3(6.4, 3.2, 4.4), 0.03, true)
	kit.box(mat("panel_dark"), at(-28.6, 3.3, back(-25.0)), Vector3(6.8, 0.5, 4.8), 0.03, true)
	kit.box(mat("sedum"), at(-28.6, 3.54, back(-25.0)), Vector3(6.3, 0.08, 4.3), 0.0)
	kit.box(mat("alu_light"), at(-29.6, 3.9, back(-24.6)), Vector3(0.9, 0.7, 0.5), 0.04, true)
	kit.box(mat("glass"), at(-25.36, 1.75, back(-25.0)), Vector3(0.08, 1.3, 3.0), 0.0)
	kit.box(mat("glass"), at(-28.0, 1.75, back(-22.78)), Vector3(3.0, 1.2, 0.08), 0.0)
	for z: float in [-26.5, -25.0, -23.5]:
		kit.box(mat("alu_light"), at(-25.33, 1.75, back(z)), Vector3(0.08, 1.4, 0.06), 0.01)
	for y: float in [1.07, 2.43]:
		kit.box(mat("alu_light"), at(-25.33, y, back(-25.0)), Vector3(0.1, 0.06, 3.1), 0.01)
	kit.box(mat("plaster_white"), Transform3D(Basis(Vector3.BACK, -0.35), Vector3(-24.4, 2.9, back(-25.0))), Vector3(2.0, 0.06, 4.2), 0.0, true)
	# Green screen on a low wall between the gatehouse and the street.
	kit.box(mat("concrete"), at(-28.2, 0.12, back(-29)), Vector3(7.6, 0.56, 0.24), 0.02, true)
	FenceBuilder.bars(kit, Vector2(-32.0, back(-29)), Vector2(-24.36, back(-29)), 0.42, 2.0)
	# Sliding gate in two leaves, pushed open in front of the hedge on the right.
	for leaf: Array in [[-9.4, -29.62], [-8.7, -29.78]]:
		FenceBuilder.bars(kit, Vector2(leaf[0], back(leaf[1])), Vector2(leaf[0] + 7.6, back(leaf[1])), 0.16, 1.95)
		kit.box(mat("steel"), at(-12.6, 0.085, back(leaf[1])), Vector3(23.0, 0.03, 0.05))
		for x: float in [0.5, 7.1]:
			var wheel := Vector3(leaf[0] + x, 0.15, back(leaf[1]))
			kit.rod(mat("steel_dark"), wheel - Vector3(0, 0, 0.03), wheel + Vector3(0, 0, 0.03), 0.07, 12)
	for x: float in [-8.3, -1.4]:
		kit.box(mat("steel_dark"), at(x, 1.1, back(-29.42)), Vector3(0.1, 2.2, 0.1), 0.01, true)
		kit.box(mat("steel_dark"), at(x, 2.12, back(-29.66)), Vector3(0.1, 0.08, 0.5), 0.01)
	kit.box(mat("alu_light"), at(-8.0, 0.32, back(-30.1)), Vector3(0.42, 0.56, 0.3), 0.04, true)
	# Barrier: red and white boom on a yellow post, resting in a fork.
	kit.solid(at(-16.6, 1.05, back(-27.6)), Vector3(11.0, 0.1, 0.1))
	for i in 11:
		kit.box(mat("paint_red" if i % 2 == 0 else "paint_white"), at(-21.6 + i, 1.05, back(-27.6)), Vector3(1.0, 0.1, 0.05))
	kit.box(mat("steel_dark"), at(-23.05, 1.05, back(-27.6)), Vector3(0.7, 0.2, 0.12), 0.02)
	kit.box(mat("paint_yellow"), at(-22.6, 0.6, back(-27.6)), Vector3(0.35, 1.2, 0.35), 0.02, true)
	kit.box(mat("paint_dark"), at(-22.6, 1.22, back(-27.6)), Vector3(0.38, 0.05, 0.38), 0.01)
	kit.rod(mat("steel_dark"), Vector3(-11.3, 0.05, back(-27.6)), Vector3(-11.3, 0.92, back(-27.6)), 0.035, 8, true)
	for s: float in [-0.07, 0.07]:
		kit.rod(mat("steel_dark"), Vector3(-11.3, 0.9, back(-27.6)), Vector3(-11.3, 1.12, back(-27.6) + s), 0.015, 6)
	# Paved mouth of the entrance.
	kit.box(mat("screed"), at(-16.5, -0.17, back(-31.8)), Vector3(14.0, 0.5, 8.2), 0.0, true)
	# Switch cabinet in the gap of the front hedge.
	var line := back(-28.2)
	kit.box(mat("concrete"), at(38.1, 0.1, line), Vector3(1.8, 0.3, 0.75), 0.02, true)
	kit.box(mat("fence_green"), at(38.1, 1.0, line), Vector3(1.6, 1.5, 0.55), 0.02, true)
	kit.box(mat("fence_green"), at(38.1, 1.79, line), Vector3(1.74, 0.07, 0.7), 0.02)
	for s: float in [-1.0, 1.0]:
		for face: float in [-1.0, 1.0]:
			kit.box(mat("fence_green"), at(38.1 + s * 0.39, 1.0, line + face * 0.28), Vector3(0.74, 1.36, 0.02), 0.006)
			kit.box(mat("steel_dark"), at(38.1 + s * 0.09, 1.0, line + face * 0.3), Vector3(0.03, 0.16, 0.03), 0.005)
			for i in 4:
				kit.box(mat("paint_dark"), at(38.1 + s * 0.42, 1.42 + i * 0.05, line + face * 0.293), Vector3(0.4, 0.016, 0.008))
	kit.attach(self)


## North car park: its own gate, the open shelter and the white container.
func _north_yard() -> void:
	var kit := MeshKit.new()
	_slab(kit, "screed", -58.0, -51.2, 191.5, 209.6)
	for x: float in [-58.4, -50.8]:
		FenceBuilder.pier(kit, Vector2(x, back(203)), 2.45, 0.5)
	FenceBuilder.bars(kit, Vector2(-58.1, back(203)), Vector2(-54.63, back(203)), 0.14, 2.2)
	FenceBuilder.bars(kit, Vector2(-54.57, back(203)), Vector2(-51.1, back(203)), 0.14, 2.2)
	kit.box(mat("steel"), at(-54.6, 1.15, back(202.94)), Vector3(0.24, 0.14, 0.06), 0.01)
	# Shelter with a sheet roof on six posts.
	var c := Vector2(-49.4, back(142.5))
	for x: float in [-2.2, 2.2]:
		for d: float in [-2.8, 0.0, 2.8]:
			var foot := Vector3(c.x + x, 0.06, c.y + d)
			kit.box(mat("steel_dark"), Transform3D(Basis.IDENTITY, foot + Vector3.UP * 1.3), Vector3(0.1, 2.6, 0.1), 0.01, true)
			kit.box(mat("steel"), Transform3D(Basis.IDENTITY, foot + Vector3.UP * 0.01), Vector3(0.24, 0.02, 0.24))
		kit.box(mat("steel_dark"), at(c.x + x, 2.62, c.y), Vector3(0.08, 0.14, 6.2), 0.01)
	for d: float in [-2.8, -1.4, 0.0, 1.4, 2.8]:
		kit.box(mat("steel_dark"), at(c.x, 2.68, c.y + d), Vector3(4.8, 0.1, 0.06), 0.01)
	kit.box(mat("container_dark"), at(c.x, 2.78, c.y), Vector3(5.2, 0.06, 6.6), 0.0, true)
	kit.attach(self)
	props.put_at("container", Vector3(-61.4, 0.06, back(141.0)), 0.0, "box_white")


## Verge, pavement and street furniture between the fence and the road.
func _roadside() -> void:
	var kit := MeshKit.new()
	for part: Array in [[-110.0, -24.6], [-8.4, 58.0]]:
		var count := roundi((float(part[1]) - float(part[0])) / 4.0)
		var step := (float(part[1]) - float(part[0])) / count
		kit.box(mat("paver"), at((part[0] + part[1]) * 0.5, -0.1, back(-34.35)), Vector3(float(part[1]) - float(part[0]), 0.4, 1.6), 0.0, true)
		for i in count:
			var x: float = part[0] + (i + 0.5) * step
			kit.box(mat("concrete"), at(x, 0.0, back(-35.27)), Vector3(step - 0.02, 0.3, 0.22), 0.03)
			kit.box(mat("concrete"), at(x, 0.0, back(-33.5)), Vector3(step - 0.02, 0.24, 0.1), 0.015)
	# Concrete chambers with steel covers in the grass.
	for p: Array in [[3.5, -31.7], [33.0, -31.5], [-48.5, -31.8]]:
		kit.box(mat("concrete"), at(p[0], 0.1, back(p[1])), Vector3(1.3, 0.5, 0.95), 0.03, true)
		kit.box(mat("steel_dark"), at(p[0], 0.36, back(p[1])), Vector3(0.7, 0.03, 0.6), 0.008)
	for i in 3:
		_dumpster(kit, Vector3(-43.6 + i * 1.75, 0.02, back(-32.2)), [0.05, -0.04, 0.09][i])
	kit.attach(self)
	for x: float in [-56.0, -37.0, 8.0, 43.0]:
		props.put_at("street_lamp", Vector3(x, 0.0, back(-32.9)), 180.0)
		add_night_lamp(Vector3(x, 7.6, back(-34.7)), 18.0, 4.0)
	# Lamps outside the east fence, looking into the school grounds.
	for b: float in [-14.0, 22.0, 54.0, 90.0, 126.0]:
		props.put_at("lamp_grey", Vector3(47.3, 0.0, back(b)), 90.0)


## Waste container on wheels, 1.3 m wide, open side towards the street.
func _dumpster(kit: MeshKit, foot: Vector3, turn: float) -> void:
	var x := Transform3D(Basis(Vector3.UP, turn), foot)
	var body := PackedVector2Array([Vector2(-0.42, 0.22), Vector2(0.42, 0.22), Vector2(0.52, 1.05), Vector2(-0.52, 1.05)])
	# The outline lies in local XZ; standing it up makes the trough shape.
	kit.plate(mat("plastic_black"), x * Transform3D(Basis(Vector3.BACK, Vector3.RIGHT, Vector3.UP), Vector3.ZERO), body, 1.24)
	kit.box(mat("plastic_black"), x * at(0, 1.06, 0), Vector3(1.36, 0.07, 1.14), 0.02)
	kit.box(mat("steel_dark"), x * Transform3D(Basis(Vector3.RIGHT, 0.06), Vector3(0, 1.13, 0)), Vector3(1.32, 0.06, 1.1), 0.02)
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.32, 0.32]:
			kit.rod(mat("rubber"), x * Vector3(sx - 0.03, 0.1, sz), x * Vector3(sx + 0.03, 0.1, sz), 0.1, 12)
			kit.box(mat("steel"), x * at(sx, 0.2, sz), Vector3(0.09, 0.08, 0.09))
	for sx: float in [-0.7, 0.7]:
		kit.rod(mat("steel"), x * Vector3(sx, 0.92, -0.2), x * Vector3(sx, 0.92, 0.2), 0.02, 6)
	kit.solid(x * at(0, 0.6, 0), Vector3(1.36, 1.2, 1.14))


## Blocks of flats to the north and east, works buildings to the south and west.
func _neighbours() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 19
	var kit := MeshKit.new()
	for n: Array in [[-120, 246, 26, 5, 5, "front_grey"], [-52, 262, 10, 5, 9, "front_white"], [-8, 250, 8, 6, 5, "front_white"], [34, 268, 8, 6, 8, "front_grey"], [78, 256, 9, 6, 10, "front_white"],
			[116, 246, 7, 7, 12, "front_grey"], [116, 200, 7, 7, 11, "front_white"], [146, 170, 7, 7, 12, "front_grey"], [128, 130, 7, 6, 10, "front_white"], [170, 236, 8, 6, 12, "front_white"]]:
		var x := at(n[0], terrain.get_height(n[0], back(n[1])) - 0.4, back(n[1]))
		var top := BlockBuilder.tower(kit, null, x, Vector2i(n[2], n[3]), n[4], n[5], n[4] < 7, rng.randi() % 50)
		kit.box(mat("roof_red" if n[4] > 7 else "roof_slate"), x * at(0, top + 1.0, 0), Vector3(n[2] * 3.0 + 0.8, 0.4, n[3] * 3.0 + 0.8), 0.0)
	# More of the town further off; it can not be reached, so it does not collide.
	for i in 34:
		var a := rng.randf_range(-2.75, 0.25)
		var p := Vector2.from_angle(a) * rng.randf_range(290, 520)
		var size := Vector3(rng.randi_range(5, 9) * 3.0, rng.randi_range(5, 13) * BlockBuilder.FLOOR, rng.randi_range(4, 7) * 3.0)
		var x := Transform3D(Basis(Vector3.UP, rng.randf_range(-0.3, 0.3)), Vector3(p.x, terrain.far_height(p.x, p.y) - 2.0, p.y))
		BlockBuilder.walls(kit, ["front_white", "front_grey", "front_cream", "front_white"][i % 4], x, size)
		kit.box(mat("roof_red"), x * at(0, size.y + 0.6, 0), Vector3(size.x + 0.8, 1.4, size.z + 0.8), 0.0)
	for w: Array in [[-132, 40, 22, 84, 9.0], [-60, -74, 70, 46, 10.0], [30, -78, 62, 44, 9.0], [112, -72, 60, 40, 11.0]]:
		var g := terrain.get_height(w[0], back(w[1]))
		kit.box(mat("hall_wall"), at(w[0], g + float(w[4]) * 0.5, back(w[1])), Vector3(w[2], w[4], w[3]), 0.0, true)
		kit.box(mat("concrete"), at(w[0], g + float(w[4]), back(w[1])), Vector3(float(w[2]) + 0.4, 0.7, float(w[3]) + 0.4), 0.0)
	kit.attach(self)
	add_mover([Vector3(-190, 0.07, back(-42)), Vector3(190, 0.07, back(-42)), Vector3(190, 0.07, back(-38)), Vector3(-190, 0.07, back(-38))], [["car", "car_white"], ["truck", "car_red"], ["car", "car_black"], ["van", "car_silver"], ["bus", "car_white"]], 10.0, true, 0.0, 1.6)
	for v: Array in [["bus", 60, 70, 0, "car_white"], ["truck", 90, 74, 20, "car_red"], ["car", 84, 60, 80, "car_yellow"], ["car", 84, 56, 80, "car_yellow"], ["suv", 96, 50, 60, "car_white"]]:
		props.put_at(v[0], Vector3(v[1], terrain.get_height(v[1], back(v[2])) + 0.06, back(v[2])), v[3], v[4])
