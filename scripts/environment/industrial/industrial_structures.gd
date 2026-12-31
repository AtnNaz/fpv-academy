class_name IndustrialStructures
extends Node3D
## Everything built in the industrial yard. Coordinates are map coordinates.

const PAVING := 0.06

var props: PropBatch


func build(data: Dictionary) -> void:
	_yard(data["level_yard"]["half_size"])
	_warehouse(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-46, PAVING, -8)), "metal_sheet")
	_warehouse(Transform3D(Basis.IDENTITY, Vector3(76, PAVING, 56)), "container_dark")
	_frame_building(Vector3(-44, PAVING, 52))
	_silos(Vector3(26, PAVING, -66))
	_gantry(Vector3(0, PAVING, -14))
	_pipe_rack()
	_chimney(Vector3(-82, PAVING, -66))
	_tank_farm(Vector3(-52, PAVING, -66))
	_containers()
	_loading_dock(Vector3(88, PAVING, -40))
	_fence(data["level_yard"]["half_size"])
	_lamps_and_barriers()
	_cable_drums()
	var pad := Node3D.new()
	var at: Array = data["spawn"]["position"]
	pad.position = Vector3(at[0], PAVING, at[1])
	add_child(pad)
	ParkStructures.add_launch_pad(pad, false)


static func _mat(material_name: String) -> Material:
	return SurfaceLibrary.get_material(material_name)


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


static func _drum(kit: MeshKit, material: String, base: Vector3, radius: float, height: float, sides := 28) -> void:
	kit.lathe(_mat(material), Transform3D(Basis.IDENTITY, base), PackedVector2Array([
		Vector2(radius, 0), Vector2(radius, height), Vector2(0, height)]), sides)
	kit.solid_cylinder(base + Vector3.UP * height * 0.5, radius, height)


func _yard(half: Array) -> void:
	var kit := MeshKit.new()
	var w: float = half[0]
	var d: float = half[1]
	kit.box(_mat("asphalt"), _at(0, PAVING - 0.5, 0), Vector3(w * 2.0, 1.0, d * 2.0), 0.0, true)
	var y := PAVING + 0.012
	var stripe := func(material: String, x: float, z: float, sx: float, sz: float) -> void:
		kit.quad(_mat(material), Vector3(x - sx, y, z - sz), Vector3(x + sx, y, z - sz),
			Vector3(x + sx, y, z + sz), Vector3(x - sx, y, z + sz), Vector3.UP)
	# Two crossing roads with dashed centre lines and solid edges.
	for i in 26:
		stripe.call("paint_white", 0.0, -d + 6.0 + i * 7.2, 0.08, 1.6)
		stripe.call("paint_white", -w + 6.0 + i * 8.4, 12.0, 1.8, 0.08)
	for s: float in [-1.0, 1.0]:
		stripe.call("paint_yellow", s * 5.0, -d * 0.5 + 4.0, 0.07, d * 0.5 - 6.0)
		stripe.call("paint_yellow", s * 5.0, d * 0.5 + 9.0, 0.07, d * 0.5 - 11.0)
	# Storage bays in front of the containers and hatched safety areas.
	for i in 9:
		stripe.call("paint_white", 20.0 + i * 3.6, 66.0, 0.06, 4.0)
	for i in 10:
		var x := -30.0 + i * 1.3
		kit.quad(_mat("paint_yellow"), Vector3(x, y, 20), Vector3(x + 0.35, y, 20), Vector3(x + 1.6, y, 22.4), Vector3(x + 1.25, y, 22.4), Vector3.UP)
	# Concrete aprons.
	for apron: Rect2 in [Rect2(-64, -28, 14, 40), Rect2(56, 44, 40, 4), Rect2(8, -78, 40, 24), Rect2(-66, -80, 34, 28)]:
		kit.box(_mat("concrete"), _at(apron.get_center().x, PAVING + 0.0, apron.get_center().y), Vector3(apron.size.x, 0.03, apron.size.y), 0.0)
	kit.attach(self)


## Hall 34 x 20 m, 9 m to the eaves, open through both gable ends.
func _warehouse(xform: Transform3D, cladding: String) -> void:
	var kit := MeshKit.new()
	const L := 34.0
	const W := 20.0
	const H := 9.0
	const DOOR := 9.0
	const DOOR_H := 6.0
	kit.box(_mat("concrete"), _at(0, 0.02, 0), Vector3(W, 0.04, L), 0.0)
	for s: float in [-1.0, 1.0]:
		var x := s * W * 0.5
		kit.box(_mat("brick"), _at(x, 0.7, 0), Vector3(0.34, 1.4, L), 0.0)
		kit.box(_mat(cladding), _at(x, H * 0.5, 0), Vector3(0.24, H, L), 0.0, true)
		for i in 6:
			var z := -L * 0.5 + 3.4 + i * 5.45
			kit.box(_mat("window_light"), _at(x, H - 2.0, z), Vector3(0.3, 1.3, 3.6), 0.0)
			for m: float in [-1.2, 0.0, 1.2]:
				kit.box(_mat("steel_dark"), _at(x, H - 2.0, z + m), Vector3(0.34, 1.3, 0.07), 0.0)
		var zg := s * L * 0.5
		var side := (W - DOOR) * 0.5
		for e: float in [-1.0, 1.0]:
			kit.box(_mat(cladding), _at(e * (DOOR + side) * 0.5, H * 0.5, zg), Vector3(side, H, 0.24), 0.0, true)
			kit.box(_mat("paint_yellow"), _at(e * DOOR * 0.5, DOOR_H * 0.5, zg), Vector3(0.22, DOOR_H, 0.34), 0.02, true)
		kit.box(_mat(cladding), _at(0, (H + DOOR_H) * 0.5, zg), Vector3(DOOR, H - DOOR_H, 0.24), 0.0, true)
		kit.box(_mat("paint_yellow"), _at(0, DOOR_H + 0.1, zg), Vector3(DOOR + 0.22, 0.22, 0.34), 0.02)
		kit.box(_mat("steel"), _at(0, DOOR_H + 0.55, zg + s * 0.25), Vector3(DOOR + 0.6, 0.6, 0.5), 0.04)
		var top := Vector3(0, H + 2.4, zg)
		for n: Vector3 in [Vector3.BACK * s, Vector3.FORWARD * s]:
			kit.triangle(_mat(cladding), Vector3(-W * 0.5, H, zg) + n * 0.1, Vector3(W * 0.5, H, zg) + n * 0.1, top + n * 0.1,
				n, n, n, Vector2(0, 0), Vector2(W, 0), Vector2(W * 0.5, 2.4))
	# Roof: two slopes on trusses.
	var angle := atan2(2.4, W * 0.5)
	var run := W * 0.5 / cos(angle) + 0.5
	for s: float in [-1.0, 1.0]:
		var b := Basis(Vector3.BACK, -s * angle)
		var middle := Vector3(0, H + 2.4, 0) + b * Vector3(s * run * 0.5, 0.08, 0)
		# Turned by 90 degrees, so the ribs run down the slope.
		kit.box(_mat("container_grey"), Transform3D(b, middle), Vector3(run, 0.14, L + 1.0), 0.0, true)
	for i in 7:
		var z := -L * 0.5 + 2.0 + i * 5.0
		kit.rod(_mat("steel_dark"), Vector3(-W * 0.5, H - 0.1, z), Vector3(W * 0.5, H - 0.1, z), 0.08, 6, true)
		for k in 4:
			var x0 := -W * 0.5 + k * 5.0
			var peak := H + 2.4 * (1.0 - absf(x0 + 2.5) / (W * 0.5)) - 0.1
			kit.rod(_mat("steel_dark"), Vector3(x0, H - 0.1, z), Vector3(x0 + 2.5, peak, z), 0.045, 5)
			kit.rod(_mat("steel_dark"), Vector3(x0 + 2.5, peak, z), Vector3(x0 + 5.0, H - 0.1, z), 0.045, 5)
		for s: float in [-1.0, 1.0]:
			kit.box(_mat("steel_dark"), _at(s * (W * 0.5 - 0.3), H * 0.5, z), Vector3(0.24, H, 0.24), 0.0, true)
	# Goods inside, leaving the middle aisle free.
	for z: float in [-11.0, -5.5, 6.0, 11.5]:
		ParkStructures._crate(kit, Vector3(-7.4, 0.04, z), 1.5)
		ParkStructures._crate(kit, Vector3(-7.4, 1.6, z), 1.1)
		_shelf(kit, Vector3(7.6, 0.04, z))
	kit.attach(self, xform)


static func _shelf(kit: MeshKit, base: Vector3) -> void:
	for x: float in [-0.5, 0.5]:
		for z: float in [-1.8, 1.8]:
			kit.box(_mat("paint_red"), _at(base.x + x, base.y + 2.0, base.z + z), Vector3(0.09, 4.0, 0.09), 0.0)
	for level in 3:
		var y := base.y + 0.3 + level * 1.4
		kit.box(_mat("paint_yellow"), _at(base.x, y, base.z), Vector3(1.1, 0.1, 3.7), 0.0)
		for k in 3:
			kit.box(_mat("wood_light" if (k + level) % 2 == 0 else "paint_white"), _at(base.x, y + 0.45, base.z - 1.15 + k * 1.15), Vector3(0.85, 0.75, 0.9), 0.01)
	kit.solid(_at(base.x, base.y + 2.0, base.z), Vector3(1.1, 4.0, 3.7))


## Unfinished concrete frame, four open storeys: the main freestyle spot.
func _frame_building(origin: Vector3) -> void:
	var kit := MeshKit.new()
	const NX := 4
	const NZ := 3
	const BAY := 6.5
	const STOREY := 4.4
	const FLOORS := 4
	var w := NX * BAY
	var d := NZ * BAY
	for level in FLOORS:
		var y := level * STOREY
		for ix in NX + 1:
			for iz in NZ + 1:
				if level == FLOORS - 1 and (ix + iz) % 3 == 0:
					continue
				var tall := STOREY if level < FLOORS - 1 else 1.6
				kit.box(_mat("concrete"), _at(ix * BAY - w * 0.5, y + tall * 0.5, iz * BAY - d * 0.5), Vector3(0.5, tall, 0.5), 0.02, true)
		for ix in NX:
			for iz in NZ:
				# Openings in the slabs line up into a shaft to dive through.
				if (ix == 1 and iz == 1) or (level == FLOORS - 2 and ix == 3 and iz == 0) or level == FLOORS - 1:
					continue
				kit.box(_mat("concrete"), _at((ix + 0.5) * BAY - w * 0.5, y + STOREY - 0.15, (iz + 0.5) * BAY - d * 0.5),
					Vector3(BAY + 0.5, 0.3, BAY + 0.5), 0.0, true)
	# A few infill walls, one with a window to fly through.
	for wall: Array in [[0, 0, 0], [3, 0, 2], [2, 1, 0], [0, 2, 2]]:
		var x: float = (wall[0] + 0.5) * BAY - w * 0.5
		var z: float = wall[2] * BAY + (0.0 if wall[2] == 0 else BAY) - d * 0.5
		var y: float = wall[1] * STOREY
		kit.box(_mat("brick"), _at(x, y + 0.6, z), Vector3(BAY - 0.5, 1.2, 0.22), 0.0, true)
		kit.box(_mat("brick"), _at(x, y + 3.75, z), Vector3(BAY - 0.5, 0.7, 0.22), 0.0, true)
		for s: float in [-1.0, 1.0]:
			kit.box(_mat("brick"), _at(x + s * 2.3, y + 2.3, z), Vector3(1.4, 2.2, 0.22), 0.0, true)
	# Reinforcement bars on the top, red safety rails on the edges.
	for ix in NX + 1:
		for iz in NZ + 1:
			for o: Vector2 in [Vector2(-0.15, -0.15), Vector2(0.15, 0.15)]:
				var p := Vector3(ix * BAY - w * 0.5 + o.x, (FLOORS - 1) * STOREY, iz * BAY - d * 0.5 + o.y)
				kit.rod(_mat("steel_dark"), p, p + Vector3(o.x * 0.3, 2.5, 0), 0.018, 4)
	for level in range(1, FLOORS):
		var y := level * STOREY + 1.0
		for s: float in [-1.0, 1.0]:
			kit.rod(_mat("paint_red"), Vector3(-w * 0.5, y, s * d * 0.5), Vector3(w * 0.5, y, s * d * 0.5), 0.03, 6, true)
	# Scaffold on the south side.
	for i in 5:
		var x := -w * 0.5 + i * BAY
		for z: float in [d * 0.5 + 0.9, d * 0.5 + 2.1]:
			kit.rod(_mat("steel"), Vector3(x, 0, z), Vector3(x, 13.4, z), 0.045, 6, true)
	for level in 3:
		kit.box(_mat("wood_light"), _at(0, level * STOREY + 4.3, d * 0.5 + 1.5), Vector3(w, 0.06, 1.1), 0.0, true)
		kit.rod(_mat("steel"), Vector3(-w * 0.5, level * STOREY + 5.3, d * 0.5 + 2.1), Vector3(w * 0.5, level * STOREY + 5.3, d * 0.5 + 2.1), 0.03, 6, true)
	kit.attach(self, Transform3D(Basis.IDENTITY, origin))


func _silos(origin: Vector3) -> void:
	var kit := MeshKit.new()
	for i in 4:
		var p := Vector3(i * 8.4 - 12.6, 0, 0)
		var legs := 2.6
		for k in 6:
			var a := TAU * k / 6.0
			var foot := p + Vector3(cos(a), 0, sin(a)) * 3.0
			kit.rod(_mat("steel_dark"), foot, foot + Vector3.UP * (legs + 0.6), 0.14, 8, true)
		kit.lathe(_mat("metal_sheet"), Transform3D(Basis.IDENTITY, p + Vector3.UP * legs), PackedVector2Array([
			Vector2(0.5, -1.4), Vector2(3.3, 0.6), Vector2(3.3, 12.0), Vector2(0.5, 13.8), Vector2(0.5, 14.3), Vector2(0, 14.3)]), 32)
		kit.solid_cylinder(p + Vector3.UP * (legs + 6.6), 3.3, 12.4)
		for y: float in [3.0, 6.5, 10.0]:
			kit.lathe(_mat("steel"), Transform3D(Basis.IDENTITY, p + Vector3.UP * (legs + y)), PackedVector2Array([
				Vector2(3.32, -0.08), Vector2(3.4, -0.08), Vector2(3.4, 0.08), Vector2(3.32, 0.08)]), 32)
	# Catwalk across the tops.
	kit.box(_mat("steel_dark"), _at(0, 17.2, 0), Vector3(29.0, 0.1, 1.2), 0.0, true)
	for s: float in [-0.6, 0.6]:
		for h: float in [0.55, 1.1]:
			kit.rod(_mat("paint_yellow"), Vector3(-14.5, 17.2 + h, s), Vector3(14.5, 17.2 + h, s), 0.025, 6, true)
		for i in 16:
			kit.rod(_mat("paint_yellow"), Vector3(-14.5 + i * 1.93, 17.2, s), Vector3(-14.5 + i * 1.93, 18.3, s), 0.025, 5)
	kit.attach(self, Transform3D(Basis.IDENTITY, origin))


## Rail-mounted crane spanning the main road, 13 m clear height.
func _gantry(origin: Vector3) -> void:
	var kit := MeshKit.new()
	const SPAN := 13.0
	const H := 13.5
	for s: float in [-1.0, 1.0]:
		var x := s * SPAN
		kit.box(_mat("steel"), _at(x, 0.05, 0), Vector3(0.2, 0.12, 40.0), 0.0)
		kit.box(_mat("paint_yellow"), _at(x, 0.55, 0), Vector3(0.7, 0.8, 8.0), 0.06, true)
		for z: float in [-3.2, 3.2]:
			kit.rod(_mat("paint_yellow"), Vector3(x, 0.8, z), Vector3(x, H, z * 0.35), 0.28, 8, true)
		kit.rod(_mat("paint_yellow"), Vector3(x, 5.5, -2.3), Vector3(x, 5.5, 2.3), 0.16, 8, true)
	for z: float in [-1.0, 1.0]:
		kit.box(_mat("paint_yellow"), _at(0, H + 0.5, z), Vector3(SPAN * 2.0 + 6.0, 1.1, 0.5), 0.05, true)
	for i in 15:
		kit.rod(_mat("steel_dark"), Vector3(-15.0 + i * 2.1, H + 0.5, -0.8), Vector3(-14.0 + i * 2.1, H + 0.5, 0.8), 0.05, 5)
	kit.box(_mat("paint_red"), _at(4.5, H + 1.35, 0), Vector3(2.6, 0.7, 2.6), 0.06, true)
	kit.box(_mat("paint_white"), _at(-SPAN + 1.6, H - 1.3, 0), Vector3(1.8, 2.0, 1.6), 0.08, true)
	kit.box(_mat("glass"), _at(-SPAN + 2.52, H - 1.1, 0), Vector3(0.05, 1.2, 1.3), 0.0)
	for z: float in [-0.35, 0.35]:
		kit.rod(_mat("steel_dark"), Vector3(4.5, H, z), Vector3(4.5, 8.0, z), 0.03, 5)
	kit.solid(_at(4.5, 10.7, 0), Vector3(0.12, 5.4, 0.8))
	kit.box(_mat("paint_yellow"), _at(4.5, 7.7, 0), Vector3(0.8, 0.8, 1.0), 0.06, true)
	kit.attach(self, Transform3D(Basis.IDENTITY, origin))


## Elevated pipe bridge along the east side with free space underneath.
func _pipe_rack() -> void:
	var kit := MeshKit.new()
	const X := 66.0
	for i in 8:
		var z := -62.0 + i * 12.0
		for s: float in [-2.2, 2.2]:
			kit.box(_mat("steel_dark"), _at(X + s, 3.6, z), Vector3(0.3, 7.2, 0.3), 0.0, true)
		for y: float in [5.2, 7.2]:
			kit.box(_mat("steel_dark"), _at(X, y, z), Vector3(4.9, 0.26, 0.26), 0.0, true)
	for pipe: Array in [[-1.5, 5.55, 0.24, "steel"], [-0.7, 5.5, 0.18, "paint_red"], [0.1, 5.55, 0.24, "steel"], [1.2, 5.65, 0.34, "paint_white"],
			[-1.2, 7.6, 0.32, "steel"], [0.0, 7.5, 0.2, "paint_yellow"], [1.1, 7.6, 0.3, "steel"]]:
		var a := Vector3(X + float(pipe[0]), pipe[1], -64.0)
		kit.rod(_mat(pipe[3]), a, a + Vector3(0, 0, 88.0), pipe[2], 12, true)
	kit.attach(self)


func _chimney(origin: Vector3) -> void:
	var kit := MeshKit.new()
	kit.box(_mat("concrete"), _at(0, 0.5, 0), Vector3(7, 1.0, 7), 0.05, true)
	for i in 8:
		var y0 := 1.0 + i * 5.0
		var r0 := lerpf(2.1, 1.2, i / 8.0)
		var r1 := lerpf(2.1, 1.2, (i + 1) / 8.0)
		var band := "concrete" if i < 4 else ("paint_red" if i % 2 == 0 else "paint_white")
		kit.lathe(_mat(band), Transform3D(Basis.IDENTITY, Vector3.UP * y0), PackedVector2Array([Vector2(r0, 0), Vector2(r1, 5.0)]), 28)
		kit.solid_cylinder(Vector3.UP * (y0 + 2.5), r0, 5.0)
	kit.lathe(_mat("steel_dark"), Transform3D(Basis.IDENTITY, Vector3.UP * 41.0), PackedVector2Array([
		Vector2(1.2, 0), Vector2(1.35, 0), Vector2(1.35, 0.3), Vector2(1.0, 0.3), Vector2(0.9, -1.0), Vector2(0, -1.0)]), 28)
	for y: float in [20.0, 34.0]:
		kit.lathe(_mat("steel_dark"), Transform3D(Basis.IDENTITY, Vector3.UP * y), PackedVector2Array([
			Vector2(1.4, 0), Vector2(2.8, 0), Vector2(2.8, 0.12), Vector2(1.4, 0.12)]), 28)
		kit.solid_cylinder(Vector3(0, y + 0.06, 0), 2.8, 0.14)
	kit.attach(self, Transform3D(Basis.IDENTITY, origin))


func _tank_farm(origin: Vector3) -> void:
	var kit := MeshKit.new()
	for i in 3:
		var x := -9.0 + i * 9.5
		_drum(kit, "paint_white", Vector3(x, 0, -6), 4.0, 6.5, 36)
		kit.lathe(_mat("paint_red"), _at(x, 5.4, -6), PackedVector2Array([Vector2(4.02, 0), Vector2(4.03, 0.5)]), 36)
		kit.rod(_mat("steel"), Vector3(x, 0.6, -2.0), Vector3(x, 0.6, 5.0), 0.16, 10, true)
	# Horizontal tanks on saddles.
	for z: float in [7.0, 11.0]:
		var turn := Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(8.0, 2.1, z))
		kit.lathe(_mat("steel"), turn, PackedVector2Array([Vector2(0, -0.5), Vector2(0.9, -0.3), Vector2(1.35, 0), Vector2(1.35, 16.0), Vector2(0.9, 16.3), Vector2(0, 16.5)]), 24)
		kit.solid(_at(0, 2.1, z), Vector3(16.6, 2.2, 2.2))
		for x: float in [-5.5, 0.0, 5.5]:
			kit.box(_mat("concrete"), _at(x, 0.55, z), Vector3(0.6, 1.1, 2.2), 0.03, true)
	kit.attach(self, Transform3D(Basis.IDENTITY, origin))


## Shipping containers: stacks, a tunnel and a bridge.
func _containers() -> void:
	const COLORS: Array[String] = ["box_red", "box_grey", "box_white", "box_dark"]
	var index := 0
	for c: Array in [
			# x, level, z, turned 90 degrees, open at both ends
			[24, 0, 58, false, false], [27, 0, 58, false, false], [24, 1, 58, false, false], [34, 0, 58, false, true],
			[37, 0, 58, false, false], [37, 1, 58, false, false], [37, 2, 58, false, false], [34, 1, 58, false, false],
			[44, 0, 58, false, false], [30.5, 2, 58, true, true],
			[-20, 0, -40, true, true], [-20, 0, -44, true, false], [-20, 1, -42, true, false], [-9, 0, -44, true, false],
			[84, 0, -8, false, true], [84, 0, 6, false, false], [87, 0, 6, false, false], [84, 1, 4, false, true],
			[-90, 0, 20, false, false], [-90, 1, 20, false, false], [-86, 0, 24, false, true], [-90, 0, 34, false, false],
			[-88, 0, -18, true, false], [-88, 0, -21, true, true], [-88, 1, -19.5, true, false], [-81, 0, -20, true, false],
			[-96, 0, 66, false, false], [-93, 0, 66, false, false], [-96, 1, 66, false, true], [-84, 0, 78, true, false], [-77, 0, 78, true, false],
			[34, 0, -80, true, false], [44, 0, -82, true, true], [96, 0, -70, false, false], [99, 0, -70, false, false], [96, 1, -70, false, true],
			[14, 0, 82, true, false], [22, 0, 82, true, false], [18, 1, 82, true, true], [102, 0, 16, false, false], [102, 0, 24, false, true], [102, 1, 20, false, false]]:
		var turn := Basis(Vector3.UP, PI * 0.5) if c[3] else Basis.IDENTITY
		props.put("container_open" if c[4] else "container", Transform3D(turn, Vector3(c[0], PAVING + float(c[1]) * 2.6, c[2])), COLORS[index % 4])
		index += 1
	# Vehicles stand clear of the race line.
	for v: Array in [["truck", 88, -27, 90, "car_red"], ["truck", 100, 40, 0, "car_white"], ["forklift", 30, 50, 200, "car_yellow"], ["forklift", -58, -20, 20, "car_yellow"],
			["van", -70, 40, 90, "car_white"], ["van", 60, 74, 0, "car_blue"], ["car", -28, 86, 90, "car_silver"], ["car", -34, 86, 90, "car_black"], ["suv", -40, 86, 90, "car_red"],
			["pallet_boxes", 33, 47, 20, ""], ["pallet_boxes", 35, 46, 80, ""], ["pallet_boxes", -60, -24, 10, ""], ["pallet_boxes", 90, -22, 0, ""]]:
		props.put_at(v[0], Vector3(v[1], PAVING, v[2]), v[3], v[4])


## Raised platform with a ramp and a canopy: a change of level.
func _loading_dock(origin: Vector3) -> void:
	var kit := MeshKit.new()
	kit.box(_mat("concrete"), _at(0, 1.1, 0), Vector3(20, 2.2, 14), 0.04, true)
	kit.box(_mat("paint_yellow"), _at(-9.9, 2.12, 0), Vector3(0.24, 0.18, 14), 0.02)
	var angle := atan2(2.2, 9.0)
	kit.box(_mat("concrete"), Transform3D(Basis(Vector3.BACK, angle), Vector3(-14.4, 1.03, -4)), Vector3(9.3, 0.2, 4.5), 0.0, true)
	for x: float in [-7.0, 0.0, 7.0]:
		for z: float in [-5.5, 5.5]:
			kit.box(_mat("steel_dark"), _at(x, 4.9, z), Vector3(0.28, 5.4, 0.28), 0.0, true)
	kit.box(_mat("container_grey"), _at(0, 7.7, 0), Vector3(18, 0.2, 13.5), 0.0, true)
	kit.box(_mat("paint_red"), _at(0, 7.7, 0), Vector3(18.1, 0.36, 13.6), 0.02)
	ParkStructures._crate(kit, Vector3(4, 2.2, 2), 1.6)
	ParkStructures._crate(kit, Vector3(6, 2.2, -1.5), 1.3)
	for i in 3:
		_drum(kit, "paint_red", Vector3(-3.0 + i * 0.95, 2.2, 3.4), 0.3, 0.9, 16)
	kit.attach(self, Transform3D(Basis.IDENTITY, origin))


## Concrete panel wall around the yard.
func _fence(half: Array) -> void:
	var kit := MeshKit.new()
	var w: float = half[0] - 1.0
	var d: float = half[1] - 1.0
	for side: Array in [[Vector3(-w, 0, -d), Vector3(w, 0, -d)], [Vector3(-w, 0, d), Vector3(w, 0, d)],
			[Vector3(-w, 0, -d), Vector3(-w, 0, d)], [Vector3(w, 0, -d), Vector3(w, 0, d)]]:
		var a: Vector3 = side[0]
		var b: Vector3 = side[1]
		var along := (b - a).normalized()
		var length := a.distance_to(b)
		var count := int(length / 8.0)
		var basis := Basis(along, Vector3.UP, along.cross(Vector3.UP))
		for i in count:
			var middle := a + along * (i + 0.5) * length / count
			# Entrance where the main road leaves the yard.
			if absf(middle.x) < 8.0 and middle.z > 0.0 and absf(along.x) > 0.5:
				continue
			kit.box(_mat("concrete"), Transform3D(basis, middle + Vector3.UP * 1.15), Vector3(length / count, 2.3, 0.14), 0.0)
			kit.box(_mat("concrete"), Transform3D(basis, a + along * i * length / count + Vector3.UP * 1.25), Vector3(0.28, 2.5, 0.28), 0.02)
			kit.solid(Transform3D(basis, middle + Vector3.UP * 1.15), Vector3(length / count, 2.3, 0.2))
	kit.attach(self)


## Wooden cable drums and pipe stacks: low obstacles in the open areas.
func _cable_drums() -> void:
	var kit := MeshKit.new()
	for p: Array in [[-18, 66, 0.4], [-15.5, 69, 1.2], [-20, 70.5, 2.2], [36, 8, 0.9], [38.5, 10, 2.0], [-70, 26, 0.3], [-72, 29.5, 1.0], [-28, -78, 1.7], [18, -50, 0.2]]:
		var side := Vector3(cos(p[2]), 0, sin(p[2]))
		var center := Vector3(p[0], PAVING + 1.0, p[1])
		for s: float in [-0.55, 0.55]:
			kit.rod(_mat("wood_light"), center + side * (s - 0.05), center + side * (s + 0.05), 1.0, 22)
		kit.rod(_mat("paint_dark"), center - side * 0.5, center + side * 0.5, 0.62, 18)
		kit.solid(Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), center), Vector3(1.2, 1.9, 1.7))
	for stack: Vector2 in [Vector2(-64, 12), Vector2(28, -46), Vector2(74, 28)]:
		for row in 3:
			for i in 4 - row:
				var a := Vector3(stack.x - 0.9 + i * 0.62 + row * 0.31, PAVING + 0.32 + row * 0.54, stack.y)
				kit.rod(_mat("steel" if row != 1 else "concrete"), a - Vector3(0, 0, 3.5), a + Vector3(0, 0, 3.5), 0.3, 14)
		kit.solid(_at(stack.x, PAVING + 0.8, stack.y), Vector3(2.3, 1.6, 7.0))
	kit.attach(self)


func _lamps_and_barriers() -> void:
	var kit := MeshKit.new()
	for p: Vector2 in [Vector2(-8, 56), Vector2(8, 56), Vector2(-8, 18), Vector2(-8, -36), Vector2(9, -44), Vector2(58, 20), Vector2(-26, 78), Vector2(58, -78)]:
		var base := Vector3(p.x, PAVING, p.y)
		kit.rod(_mat("steel"), base, base + Vector3.UP * 11.0, 0.11, 8, true)
		for s: float in [-0.8, 0.8]:
			kit.rod(_mat("steel"), base + Vector3.UP * 10.8, base + Vector3(s, 11.0, 0), 0.05, 6)
			kit.box(_mat("steel_dark"), Transform3D(Basis(Vector3.BACK, -signf(s) * 0.3), base + Vector3(s * 1.2, 11.0, 0)), Vector3(0.9, 0.12, 0.4), 0.03)
			kit.box(_mat("lamp_light"), Transform3D(Basis(Vector3.BACK, -signf(s) * 0.3), base + Vector3(s * 1.2, 10.93, 0)), Vector3(0.7, 0.03, 0.3), 0.0)
	for i in 7:
		var x := -26.0 + i * 2.6
		kit.box(_mat("paint_red" if i % 2 == 0 else "paint_white"), _at(x, PAVING + 0.15, 25), Vector3(2.4, 0.3, 0.6), 0.04)
		kit.box(_mat("paint_red" if i % 2 == 0 else "paint_white"), _at(x, PAVING + 0.55, 25), Vector3(2.4, 0.55, 0.26), 0.04)
		kit.solid(_at(x, PAVING + 0.4, 25), Vector3(2.5, 0.8, 0.45))
	kit.attach(self)
