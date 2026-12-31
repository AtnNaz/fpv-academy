class_name GateBuilder
extends RefCounted
## Racing gates and flags with collision. A gate faces local -Z and its base is
## at y = 0. Gates are standalone so races and the track editor can reuse them.

const OPENING := 2.6   # metres, wide enough for learners
const TYPES: Array[String] = ["square", "start", "arch", "tower"]


static func create(type: String) -> Node3D:
	var gate := Node3D.new()
	gate.name = "Gate_" + type
	var kit := MeshKit.new()
	match type:
		"arch":
			_arch(kit)
		"tower":
			_panel_frame(kit, 0.35, "gate_fabric")
			_panel_frame(kit, 0.35 + OPENING + 0.62, "gate_fabric")
		"start":
			_panel_frame(kit, 0.35, "gate_start", 5.2)
		_:
			_panel_frame(kit, 0.9, "gate_fabric")
	kit.attach_collision(gate)
	_dress(gate, "gate_" + (type if type in TYPES else "square"))
	return gate


## The visible model; the boxes above only collide.
static func _dress(node: Node3D, model: String) -> void:
	var skin := MeshInstance3D.new()
	skin.mesh = PropBatch.get_mesh(model, "")
	node.add_child(skin)


## Steel tube frame dressed with fabric panels, opening from `bottom` upwards.
static func _panel_frame(kit: MeshKit, bottom: float, fabric: String, width := OPENING) -> void:
	var steel := SurfaceLibrary.get_material("steel_dark")
	var cloth := SurfaceLibrary.get_material(fabric)
	var w := 0.42            # fabric width
	var t := 0.05            # fabric thickness
	var half := width * 0.5
	var middle := bottom + OPENING * 0.5
	var top := bottom + OPENING
	for side: float in [-1.0, 1.0]:
		var x := side * (half + w * 0.5)
		kit.box(cloth, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, middle, 0)),
			Vector3(OPENING + w * 2.0, w, t), 0.015)
		kit.solid(Transform3D(Basis.IDENTITY, Vector3(x, middle, 0)), Vector3(w, OPENING + w * 2.0, 0.08))
		var pole := side * (half + w + 0.03)
		kit.rod(steel, Vector3(pole, 0, 0), Vector3(pole, top + w + 0.08, 0), 0.032, 10, true)
		kit.rod(steel, Vector3(pole, 0.03, -0.75), Vector3(pole, 0.03, 0.75), 0.03)
		for z: float in [-0.7, 0.7]:
			kit.rod(steel, Vector3(pole, 0.05, z), Vector3(pole, 1.0, 0), 0.018, 8)
	kit.box(cloth, Transform3D(Basis.IDENTITY, Vector3(0, top + w * 0.5, 0)), Vector3(width, w, t), 0.015)
	kit.solid(Transform3D(Basis.IDENTITY, Vector3(0, top + w * 0.5, 0)), Vector3(width, w, 0.08))
	if bottom > 0.3:
		kit.box(cloth, Transform3D(Basis.IDENTITY, Vector3(0, bottom - w * 0.5 + 0.1, 0)),
			Vector3(width, w - 0.2 if bottom < 0.45 else w, t), 0.015)
		kit.solid(Transform3D(Basis.IDENTITY, Vector3(0, bottom - w * 0.5 + 0.1, 0)), Vector3(width, w - 0.2, 0.08))


## Inflatable-style arch made of alternating red and white segments.
static func _arch(kit: MeshKit) -> void:
	var red := SurfaceLibrary.get_material("paint_red")
	var white := SurfaceLibrary.get_material("paint_white")
	const RADIUS := 1.85
	const TUBE := 0.24
	var points := PackedVector3Array()
	points.append(Vector3(RADIUS, 0, 0))
	points.append(Vector3(RADIUS, 0.8, 0))
	points.append(Vector3(RADIUS, 1.6, 0))
	for i in range(1, 12):
		var a := PI * i / 12.0
		points.append(Vector3(cos(a) * RADIUS, 1.6 + sin(a) * RADIUS, 0))
	points.append(Vector3(-RADIUS, 1.6, 0))
	points.append(Vector3(-RADIUS, 0.8, 0))
	points.append(Vector3(-RADIUS, 0, 0))
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		# Each segment bulges a little, like a pressurised chamber.
		var before := points[maxi(i - 1, 0)]
		var after := points[mini(i + 2, points.size() - 1)]
		var bend := ((a - before) - (after - b)) * 0.125
		kit.tube(red if i % 2 == 0 else white,
			PackedVector3Array([a, a.lerp(b, 0.25) + bend * 0.75, a.lerp(b, 0.5) + bend, a.lerp(b, 0.75) + bend * 0.75, b]),
			PackedFloat32Array([TUBE * 0.86, TUBE * 0.98, TUBE, TUBE * 0.98, TUBE * 0.86]), 16, false)
		var y := (b - a).normalized()
		kit.solid(Transform3D(Basis(y.cross(Vector3.BACK), y, Vector3.BACK), (a + b) * 0.5),
			Vector3(TUBE * 1.7, a.distance_to(b) + 0.05, TUBE * 1.7))


## Curved "feather" flag that marks a turn.
static func create_flag() -> Node3D:
	var flag := Node3D.new()
	var kit := MeshKit.new()
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 9:
		var t := i / 8.0
		points.append(Vector3(pow(t, 3.0) * 0.75, 3.6 * t - 0.25 * pow(t, 4.0), 0))
		radii.append(lerpf(0.022, 0.008, t))
	kit.tube(SurfaceLibrary.get_material("steel_dark"), points, radii, 8)
	var red := SurfaceLibrary.get_material("paint_red")
	var white := SurfaceLibrary.get_material("paint_white")
	for i in range(2, 8):
		var a := points[i]
		var b := points[i + 1]
		var wa := 0.62 * sin(PI * clampf((i - 1.2) / 7.5, 0, 1)) + 0.12
		var wb := 0.62 * sin(PI * clampf((i - 0.2) / 7.5, 0, 1)) + 0.12
		for n: Vector3 in [Vector3.BACK, Vector3.FORWARD]:
			kit.quad(white if i == 4 else red, a + n * 0.004, a + Vector3(wa, -0.05, 0) + n * 0.004,
				b + Vector3(wb, -0.05, 0) + n * 0.004, b + n * 0.004, n)
	kit.solid(Transform3D(Basis.IDENTITY, Vector3(0.05, 1.7, 0)), Vector3(0.06, 3.4, 0.06))
	kit.attach_collision(flag)
	_dress(flag, "gate_flag")
	return flag
