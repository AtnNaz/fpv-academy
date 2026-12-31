extends MissionMode
## Map a field from the air: fly over every square at the right height. Straight,
## even lines are the quickest way, exactly as in real surveying.

const LOW := 1.5
const HIGH := 6.5

var _cells: Array[Vector3] = []
var _open: Array[bool] = []
var _left := 0
var _size := 6.0
var _tiles := MultiMeshInstance3D.new()
var _high := HIGH


func _prepare() -> void:
	var side := int(by_level(5, 6, 7))
	time_limit = by_level(150, 150, 140)
	_size = 4.0 if environment.is_indoor() else 7.0
	_high = float(environment.data.get("air_top_m", HIGH)) + 0.4 if environment.is_indoor() else HIGH
	var ahead := -_spawn.basis.z
	var best: Array[Vector3] = []
	# Try fields around the start and take the one with the most usable squares.
	for shift: Vector2 in [Vector2(0, 0.5), Vector2(0, 0.1), Vector2(-0.7, 0.4), Vector2(0.7, 0.4), Vector2(0, -0.5), Vector2(-0.7, -0.3), Vector2(0.7, -0.3)]:
		var middle := _spawn.origin + (ahead * shift.y + ahead.cross(Vector3.UP) * shift.x) * side * _size
		var usable: Array[Vector3] = []
		for i in side:
			for k in side:
				var p := middle + Vector3((i - (side - 1) * 0.5) * _size, 0, (k - (side - 1) * 0.5) * _size)
				p.y = environment.get_ground_height(p.x, p.z)
				if environment.is_inside_bounds(p + Vector3.UP * 3.0) and _has_room(p):
					usable.append(p)
		if usable.size() > best.size():
			best = usable
	_cells = best
	_left = _cells.size()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * (_size - 0.35)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = false
	plane.material = m
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = plane
	multimesh.instance_count = _cells.size()
	for i in _cells.size():
		_open.append(true)
		var n := Vector3(environment.get_ground_height(_cells[i].x - 2, _cells[i].z) - environment.get_ground_height(_cells[i].x + 2, _cells[i].z), 4.0,
			environment.get_ground_height(_cells[i].x, _cells[i].z - 2) - environment.get_ground_height(_cells[i].x, _cells[i].z + 2)).normalized()
		var right := n.cross(Vector3.BACK).normalized()
		multimesh.set_instance_transform(i, Transform3D(Basis(right, n, right.cross(n)), _cells[i] + Vector3.UP * 0.25))
		multimesh.set_instance_color(i, Color(0.86, 0.14, 0.12, 0.34))
	_tiles.multimesh = multimesh
	_tiles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tiles)


func _has_room(p: Vector3) -> bool:
	var top := minf(_high, 5.0)
	return _cast(p + Vector3.UP * top, p + Vector3.UP * 1.2).is_empty() and _cast(p + Vector3(1.2, 2.2, 0), p + Vector3(-1.2, 2.2, 0)).is_empty() \
		and _cast(p + Vector3(0, 2.2, 1.2), p + Vector3(0, 2.2, -1.2)).is_empty()


func _height_ok() -> bool:
	var h := get_altitude()
	return h > LOW - 0.3 and h < _high


func _tick(_delta: float) -> void:
	if not _height_ok():
		return
	var here := drone.global_position
	for i in _cells.size():
		if _open[i] and absf(here.x - _cells[i].x) < _size * 0.42 and absf(here.z - _cells[i].z) < _size * 0.42:
			_open[i] = false
			_left -= 1
			_tiles.multimesh.set_instance_color(i, Color(0.2, 0.85, 0.45, 0.16))
			add_score(50)
			sound.emit("step" if _left % 6 == 0 else "shutter")
			if _left == 0:
				add_score(int(get_time_left()) * 20, tr("MISSION_TIME_BONUS"))
				finish(true)
				return


func get_target() -> Variant:
	var best: Variant = null
	var nearest := INF
	for i in _cells.size():
		var d := Vector2(_cells[i].x - drone.global_position.x, _cells[i].z - drone.global_position.z).length()
		if _open[i] and d < nearest:
			nearest = d
			best = _cells[i] + Vector3.UP * minf(3.5, _high - 0.8)
	return best


func _time_up_is_success() -> bool:
	return _left * 4 <= _cells.size()


func get_status() -> Array:
	return [tr("MISSION_SCORE_TIME") % [score, ceili(get_time_left())],
		tr("SURVEY_GO") % roundi(100.0 * (_cells.size() - _left) / maxi(_cells.size(), 1)) if _height_ok() or clock < 3.0 else tr("SURVEY_HEIGHT") % [LOW, _high],
		float(_cells.size() - _left) / maxi(_cells.size(), 1)]


func _result_rows() -> Array:
	return [["RESULT_AREA", "%d m²  (%%%d)" % [roundi((_cells.size() - _left) * _size * _size), roundi(100.0 * (_cells.size() - _left) / maxi(_cells.size(), 1))]]]
