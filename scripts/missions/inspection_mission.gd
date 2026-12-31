extends MissionMode
## Photograph inspection marks on buildings and structures. The FPV camera must
## hold the mark near the centre, close enough and not too much from the side.

const HOLD := 1.1

var _marks: Array[Node3D] = []
var _index := 0
var _hold := 0.0
var _quality := 0.0
var _far := 9.0


func _prepare() -> void:
	var count := int(by_level(4, 7, 10))
	time_limit = by_level(240, 260, 260)
	_far = by_level(11.0, 9.0, 7.0)
	var spots := _find_walls(count)
	if spots.size() < count:
		spots.append_array(_place_boards(count - spots.size()))
	var order: Array[Vector3] = []
	order.assign(spots.map(func(s: Array) -> Vector3: return s[0]))
	for p in sort_route(order, _spawn.origin):
		for s: Array in spots:
			if s[0] == p:
				_marks.append(_mark(s[0], s[1], _marks.size() + 1))
	_highlight()


## Upright surfaces with free space in front, found by looking sideways from open air.
func _find_walls(count: int) -> Array:
	var found: Array = []
	var taken: Array[Vector3] = []
	for attempt in 6000:
		if found.size() >= count:
			break
		var from := _random_ground(0.6)
		var ground := environment.get_ground_height(from.x, from.z)
		from.y = ground + rng.randf_range(1.6, float(environment.data.get("air_top_m", 6.0)) if environment.is_indoor() else 14.0)
		var direction := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
		var hit := _cast(from, from + direction * 25.0)
		if hit.is_empty() or absf(hit["normal"].y) > 0.25 or _is_covered(from) or not _is_open_above(hit["position"] + (hit["normal"] as Vector3) * 4.0) \
				or _is_covered(hit["position"] + (hit["normal"] as Vector3) * 4.0):
			continue
		var n: Vector3 = hit["normal"]
		var at: Vector3 = hit["position"] + n * 0.03
		if at.y < environment.get_ground_height(at.x, at.z) + 1.0 or not _is_apart(at, taken, 6.0 if environment.is_indoor() else 14.0):
			continue
		# The plate must lie flat against the surface, and the drone needs room.
		var side := n.cross(Vector3.UP).normalized()
		var flat := _cast(at + n * 5.0, at + n * 0.3).is_empty() and _cast(at + n * 1.0, at + n * 1.0 + Vector3.UP * 0.8).is_empty()
		for s: float in [-0.45, 0.45]:
			for axis: Vector3 in [side, Vector3.UP]:
				var back := _cast(at + axis * s + n * 0.6, at + axis * s - n * 0.3)
				flat = flat and not back.is_empty()
		if flat:
			taken.append(at)
			found.append([at, n])
	return found


## On maps with few walls the rest of the plates stand on posts in the open.
func _place_boards(count: int) -> Array:
	var boards := []
	for spot in find_landing_spots(count, 1.2, 8.0 if environment.is_indoor() else 22.0, false, 0.5):
		var facing := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
		var kit := MeshKit.new()
		for s: float in [-0.35, 0.35]:
			kit.rod(SurfaceLibrary.get_material("steel_dark"), Vector3(s, 0, -0.06), Vector3(s, 2.1, -0.06), 0.035, 8, true)
		kit.solid(Transform3D(Basis.IDENTITY, Vector3(0, 1.6, -0.05)), Vector3(1.0, 1.0, 0.06))
		var holder := Node3D.new()
		add_child(holder)
		holder.global_transform = Transform3D(Basis.looking_at(-facing), spot)
		kit.attach(holder)
		boards.append([spot + Vector3.UP * 1.6 + facing * 0.03, facing])
	return boards


func _is_open_above(p: Vector3) -> bool:
	return environment.is_indoor() or _cast(p, p + Vector3.UP * 30.0).is_empty()


func _mark(at: Vector3, normal: Vector3, number: int) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	node.global_transform = Transform3D(Basis.looking_at(-normal), at)
	var kit := MeshKit.new()
	var white := flat_material(Color("f4f2ec"), 0.15)
	var red := flat_material(Color("d6281f"), 0.35)
	kit.box(red, Transform3D(Basis.IDENTITY, Vector3.ZERO), Vector3(1.0, 1.0, 0.04), 0.01)
	kit.box(white, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.012)), Vector3(0.84, 0.84, 0.04), 0.01)
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, 1)]:
		kit.box(red, Transform3D(Basis.IDENTITY, Vector3(q.x * 0.31, q.y * 0.31, 0.02)), Vector3(0.2, 0.2, 0.04), 0.0)
	var plate := MeshInstance3D.new()
	plate.mesh = kit.build_mesh()
	node.add_child(plate)
	var label := Label3D.new()
	label.text = str(number)
	label.font_size = 128
	label.pixel_size = 0.004
	label.outline_size = 0
	label.modulate = Color("1b1e22")
	label.position.z = 0.05
	node.add_child(label)
	return node


func _highlight() -> void:
	if _index < _marks.size():
		var m := _marks[_index]
		var ground := environment.get_ground_height(m.global_position.x, m.global_position.z)
		marker.show_sphere(m.global_position + m.global_basis.z * 0.1, 0.85, ground)


func _tick(delta: float) -> void:
	if _index >= _marks.size():
		return
	var m := _marks[_index]
	var eye := camera.get_fpv_transform()
	var offset := m.global_position - eye.origin
	var distance := offset.length()
	var centred := rad_to_deg((-eye.basis.z).angle_to(offset))
	var slant := rad_to_deg(m.global_basis.z.angle_to(-offset))
	var seen := _cast(eye.origin, m.global_position + m.global_basis.z * 0.15).is_empty()
	var good := seen and distance < _far and distance > 0.8 and centred < 16.0 and slant < 55.0
	_quality = clampf(1.0 - centred / 32.0 - slant / 160.0, 0.0, 1.0) if good else 0.0
	_hold = _hold + delta if good else maxf(_hold - delta, 0.0)
	if _hold >= HOLD:
		_hold = 0.0
		add_score(150 + int(_quality * 150.0), tr("INSPECT_SHOT") % (_index + 1))
		sound.emit("shutter")
		_index += 1
		if _index >= _marks.size():
			add_score(int(get_time_left()) * 5, tr("MISSION_TIME_BONUS"))
			finish(true)
		else:
			_highlight()


func _time_up_is_success() -> bool:
	return _index * 2 >= _marks.size()


func get_status() -> Array:
	return [tr("MISSION_SCORE_TIME") % [score, ceili(get_time_left())], tr("INSPECT_GO") % [_index + 1, _marks.size()], _hold / HOLD]


func _result_rows() -> Array:
	return [["RESULT_PHOTOS", "%d / %d" % [_index, _marks.size()]]]
