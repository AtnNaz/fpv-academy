class_name AncientEnvironment
extends OutdoorEnvironment
## Ruins of an ancient city: a colonnaded street, a temple, a theatre and an
## aqueduct with two storeys of arches.

var _rng := RandomNumberGenerator.new()


func _build_structures() -> void:
	_rng.seed = 33
	add_pad()
	_street()
	_temple(data["temple"])
	_theatre(data["theatre"])
	_aqueduct(data["aqueduct"])
	_gateway(data["gateway"])
	for i in 46:
		var p := Vector2(_rng.randf_range(-105, 105), _rng.randf_range(-120, 70))
		if _is_clear(p, 7.0):
			props.put_at(["ruin_block", "column_drum", "ruin_block"][i % 3], ground(p.x, p.y) - Vector3.UP * 0.05, _rng.randf() * 360.0, "", _rng.randf_range(0.8, 1.25))


func _is_clear(p: Vector2, room: float) -> bool:
	if absf(p.x) < 14.0 and p.y < 45.0 and p.y > -75.0:
		return false
	for b: Dictionary in data["buildings"]:
		if p.distance_to(Vector2(b["position"][0], b["position"][1])) < float(b["pad_radius"]) + 2.0:
			return false
	var gates: Array = data["gates"]
	for i in gates.size():
		var a: Array = gates[i]["position"]
		var b: Array = gates[(i + 1) % gates.size()]["position"]
		if Geometry2D.get_closest_point_to_segment(p, Vector2(a[0], a[1]), Vector2(b[0], b[1])).distance_to(p) < room:
			return false
	return true


## Paved street between two rows of columns, some of them broken.
func _street() -> void:
	var kit := MeshKit.new()
	for i in 34:
		var z := 28.0 - i * 3.0
		for k in 4:
			var x := -4.5 + k * 3.0
			var p := ground(x, z)
			kit.box(mat("limestone"), Transform3D(Basis(Vector3.UP, _rng.randf_range(-0.02, 0.02)), p + Vector3.UP * _rng.randf_range(-0.03, 0.03)), Vector3(2.94, 0.2, 2.94), 0.04)
	kit.attach(self)
	for i in 17:
		for s: float in [-1.0, 1.0]:
			var z := 26.0 - i * 6.0
			var chance := _rng.randf()
			var kind := "column" if chance < 0.55 else ("column_broken_a" if chance < 0.8 else "column_broken_b")
			props.put_at(kind, ground(s * 8.0, z), _rng.randi_range(0, 3) * 90.0)


## Six by eleven columns. Part of the beams and the front gable still stand.
func _temple(t: Array) -> void:
	var kit := MeshKit.new()
	var x := place([t[0], t[1]], t[2])
	for step in 3:
		kit.box(mat("marble"), x * at(0, 0.2 + step * 0.4, 0), Vector3(19.5 - step * 1.4, 0.4, 34.5 - step * 1.4), 0.03, true)
	const TOP := 1.2 + 7.0
	for i in 6:
		for k in 11:
			if i != 0 and i != 5 and k != 0 and k != 10:
				continue
			var fallen := k > 6 and (i + k) % 3 == 0
			props.put("column_broken_a" if fallen else "column", x * Transform3D(Basis.IDENTITY, Vector3(-7.5 + i * 3.0, 1.2, -15.0 + k * 3.0)), "")
	for i in 5:
		kit.box(mat("marble"), x * at(-6.0 + i * 3.0, TOP + 0.5, -15.0), Vector3(3.0, 1.0, 1.2), 0.04, true)
	for k in 6:
		for s: float in [-1.0, 1.0]:
			kit.box(mat("marble"), x * at(s * 7.5, TOP + 0.5, -13.5 + k * 3.0), Vector3(1.2, 1.0, 3.0), 0.04, true)
	var rise := 2.6
	for s: float in [-1.0, 1.0]:
		var angle := atan2(rise, 8.4)
		kit.box(mat("marble"), x * Transform3D(Basis(Vector3.BACK, -s * angle), Vector3(s * 4.2, TOP + 1.0 + rise * 0.5 + 0.2, -15.0)), Vector3(8.4 / cos(angle) + 0.3, 0.5, 1.5), 0.04, true)
		var n := x.basis * Vector3(0, 0, s)
		kit.triangle(mat("marble"), x * Vector3(-8.0, TOP + 1.0, -15.0 + s * 0.4), x * Vector3(8.0, TOP + 1.0, -15.0 + s * 0.4), x * Vector3(0, TOP + 1.0 + rise, -15.0 + s * 0.4), n, n, n,
			Vector2(0, 0), Vector2(16, 0), Vector2(8, rise))
	kit.solid(x * at(0, TOP + 1.9, -15.0), Vector3(8.0, 1.8, 0.8))
	# Low remains of the inner room, with its doorway.
	for s: float in [-1.0, 1.0]:
		kit.box(mat("limestone"), x * at(s * 3.6, 2.4, 1.0), Vector3(0.6, 2.4, 17.0), 0.03, true)
		kit.box(mat("limestone"), x * at(s * 2.6, 3.2, -7.5), Vector3(1.6, 4.0, 0.7), 0.03, true)
	kit.attach(self)


## Half round theatre: 14 rows and the lower storey of the stage wall.
func _theatre(t: Array) -> void:
	var kit := MeshKit.new()
	var x := place([t[0], t[1]], t[2])
	const ROWS := 14
	const PARTS := 26
	for r in ROWS:
		var inner := 11.0 + r * 1.15
		var h := 0.55 + r * 0.55
		for i in PARTS:
			# Gangways between the blocks of seats.
			var gangway := i % 6 == 5
			var a := -0.1 + (PI + 0.2) * (i + 0.5) / PARTS
			var width := (inner + 1.0) * (PI + 0.2) / PARTS + 0.06
			var tall := h - (0.25 if gangway else 0.0)
			kit.box(mat("limestone" if gangway else "marble"), x * Transform3D(Basis(Vector3.UP, -a + PI * 0.5), Vector3(cos(a) * (inner + 0.57), tall * 0.5, sin(a) * (inner + 0.57))), Vector3(width, tall, 1.18), 0.03, true)
	for i in 9:
		var px := -14.0 + i * 3.5
		if i in [2, 4, 6]:
			kit.box(mat("limestone"), x * at(px, 5.6, -6.0), Vector3(3.5, 1.6, 1.3), 0.03, true)
			continue
		kit.box(mat("limestone"), x * at(px, 3.2 if i != 8 else 1.8, -6.0), Vector3(3.5, 6.4 if i != 8 else 3.6, 1.3), 0.03, true)
	kit.box(mat("marble"), x * at(0, 0.5, -3.4), Vector3(26, 1.0, 4.0), 0.04, true)
	kit.attach(self)
	for i in 5:
		props.put("column" if i % 2 == 0 else "column_broken_b", x * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.62), Vector3(-10.5 + i * 5.25, 1.0, -4.6)), "")


func _aqueduct(t: Array) -> void:
	for i in int(t[3]):
		var turn := Basis(Vector3.UP, deg_to_rad(t[2]))
		var p := Vector2(t[0], t[1]) + Vector2(turn.x.x, turn.x.z) * 8.0 * i
		# Level top: deeper foundations where the ground falls away.
		props.put("aqueduct", Transform3D(turn, Vector3(p.x, float(t[4]), p.y)), "")


func _gateway(t: Array) -> void:
	var kit := MeshKit.new()
	var x := place([t[0], t[1]], t[2])
	for s: float in [-1.0, 1.0]:
		kit.box(mat("limestone"), x * at(s * 5.2, 4.0, 0), Vector3(3.4, 8.0, 3.0), 0.04, true)
		kit.box(mat("marble"), x * at(s * 5.2, 0.4, 0), Vector3(3.8, 0.8, 3.4), 0.04, true)
		kit.box(mat("marble"), x * at(s * 5.2, 5.6, 0), Vector3(3.8, 0.4, 3.4), 0.04)
	const N := 13
	for i in N:
		var a := PI * (i + 0.5) / N
		kit.box(mat("limestone"), x * Transform3D(Basis(Vector3.BACK, a - PI * 0.5), Vector3(cos(a) * 4.0, 5.6 + sin(a) * 4.0, 0)), Vector3(1.05, 1.1, 2.8), 0.04, true)
	kit.box(mat("limestone"), x * at(0, 10.7, 0), Vector3(13.8, 1.2, 3.0), 0.04, true)
	kit.box(mat("marble"), x * at(0, 11.5, 0), Vector3(14.6, 0.5, 3.6), 0.04, true)
	kit.box(mat("limestone"), x * at(0, 12.5, 0), Vector3(9.0, 1.6, 2.4), 0.04, true)
	for s: float in [-1.0, 1.0]:
		kit.box(mat("limestone"), x * at(s * 5.2, 9.0, 0), Vector3(3.4, 2.4, 2.9), 0.02, true)
	kit.attach(self)
