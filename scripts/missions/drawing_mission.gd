extends MissionMode
## Draw figures in the sky: fly from dot to dot and a glowing line follows.
## Under low ceilings the figure lies flat instead of standing upright.

const SHAPES := {
	"star": [Vector2(0, 1), Vector2(0.24, 0.31), Vector2(0.95, 0.31), Vector2(0.38, -0.12), Vector2(0.59, -0.81), Vector2(0, -0.38), Vector2(-0.59, -0.81), Vector2(-0.38, -0.12), Vector2(-0.95, 0.31), Vector2(-0.24, 0.31), Vector2(0, 1)],
	"heart": [Vector2(0, -0.95), Vector2(0.55, -0.35), Vector2(0.95, 0.2), Vector2(0.9, 0.65), Vector2(0.5, 0.85), Vector2(0.15, 0.7), Vector2(0, 0.4), Vector2(-0.15, 0.7), Vector2(-0.5, 0.85), Vector2(-0.9, 0.65), Vector2(-0.95, 0.2), Vector2(-0.55, -0.35), Vector2(0, -0.95)],
	"house": [Vector2(-0.7, -0.9), Vector2(-0.7, 0.2), Vector2(0, 0.95), Vector2(0.7, 0.2), Vector2(0.7, -0.9), Vector2(-0.7, -0.9)],
	"eight": [Vector2(0, 0), Vector2(0.45, 0.25), Vector2(0.5, 0.65), Vector2(0, 0.95), Vector2(-0.5, 0.65), Vector2(-0.45, 0.25), Vector2(0, 0), Vector2(0.55, -0.3), Vector2(0.6, -0.7), Vector2(0, -0.95), Vector2(-0.6, -0.7), Vector2(-0.55, -0.3), Vector2(0, 0)],
}
const REACH := 1.15

var _names: Array = []
var _figure := 0
var _dots: Array[Vector3] = []
var _index := 0
var _size := 7.0
var _frame := Transform3D.IDENTITY
var _guide := MultiMeshInstance3D.new()
var _line := Node3D.new()
var _last := Vector3.ZERO
var _done := 0


func _prepare() -> void:
	_names = SHAPES.keys()
	for i in range(_names.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t: String = _names[i]
		_names[i] = _names[j]
		_names[j] = t
	_names.resize(int(by_level(2, 3, 4)))
	time_limit = by_level(180, 180, 190)
	_find_place()
	var ball := SphereMesh.new()
	ball.radius = 0.16
	ball.height = 0.32
	ball.radial_segments = 10
	ball.rings = 6
	ball.material = flat_material(Color("f1f0ed"), 0.7)
	_guide.multimesh = MultiMesh.new()
	_guide.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_guide.multimesh.mesh = ball
	add_child(_guide)
	add_child(_line)
	_show_figure()


## An open area ahead of the start; smaller figures where there is little room.
func _find_place() -> void:
	var flat := environment.data.has("air_top_m")
	var sizes: Array = [4.2, 3.6, 3.0] if environment.is_indoor() else [8.0, 6.5, 5.0]
	for size: float in sizes:
		for attempt in 160:
			var ahead := -_spawn.basis.z.rotated(Vector3.UP, rng.randf_range(-1.4, 1.4) * minf(attempt / 60.0, 1.0))
			var p := _spawn.origin + ahead * (size * 1.1 + 5.0 + attempt * 0.12)
			var y := environment.get_ground_height(p.x, p.z) + (float(environment.data.get("air_top_m", 3.0)) - 0.7 if flat else size + 1.8)
			var turn := Basis.looking_at(ahead) if not flat else Basis(Vector3.RIGHT, -PI * 0.5)
			var frame := Transform3D(turn, Vector3(p.x, y, p.z))
			if _fits(frame, size):
				_size = size
				_frame = frame
				return
	_size = 3.0
	_frame = Transform3D(Basis.IDENTITY, _spawn.origin + Vector3.UP * 5.0)


func _fits(frame: Transform3D, size: float) -> bool:
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p := frame * (Vector3(c.x, c.y, 0) * size * 1.12)
		if not environment.is_inside_bounds(p) or p.y < environment.get_ground_height(p.x, p.z) + 0.9:
			return false
	var box := BoxShape3D.new()
	box.size = Vector3(size * 2.2, size * 2.2, 2.4)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = frame
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty() \
		and _cast(_spawn.origin + Vector3.UP * 2.0, frame.origin).is_empty()


func _show_figure() -> void:
	_index = 0
	_dots.clear()
	for child in _line.get_children():
		child.queue_free()
	var path: Array = SHAPES[_names[_figure]]
	for i in path.size() - 1:
		var a: Vector2 = path[i] * _size
		var b: Vector2 = path[i + 1] * _size
		var steps := maxi(roundi(a.distance_to(b) / 2.2), 1)
		for k in steps:
			var p := a.lerp(b, float(k) / steps)
			_dots.append(_frame * Vector3(p.x, p.y, 0))
	_dots.append(_dots[0])
	_guide.multimesh.instance_count = _dots.size()
	for i in _dots.size():
		_guide.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, _dots[i]))
	message.emit(tr("DRAW_NOW") % tr("SHAPE_" + (_names[_figure] as String).to_upper()), 2.5)


func _tick(_delta: float) -> void:
	marker.show_sphere(_dots[_index], REACH * 0.7, environment.get_ground_height(_dots[_index].x, _dots[_index].z))
	if drone.global_position.distance_to(_dots[_index]) > REACH + drone.config.arm_length * 0.5:
		return
	if _index > 0:
		_draw(_last, _dots[_index])
	_last = _dots[_index]
	_guide.multimesh.set_instance_transform(_index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.01), _dots[_index]))
	add_score(20)
	_index += 1
	if _index % 4 == 0:
		sound.emit("step")
	if _index < _dots.size():
		return
	_done += 1
	add_score(250, tr("DRAW_DONE"))
	sound.emit("success")
	_figure += 1
	if _figure >= _names.size():
		_index = _dots.size() - 1
		add_score(int(get_time_left()) * 10, tr("MISSION_TIME_BONUS"))
		finish(true)
	else:
		_show_figure()


func _draw(a: Vector3, b: Vector3) -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = 0.07
	tube.bottom_radius = 0.07
	tube.height = a.distance_to(b)
	tube.radial_segments = 8
	tube.rings = 1
	var node := MeshInstance3D.new()
	node.mesh = tube
	var glow := flat_material([Color("ff3b2f"), Color("ffc21c"), Color("3aa0ff"), Color("59d98c")][_figure % 4], 1.6)
	# Fades out right in front of the camera, where it would hide the next dot.
	glow.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	glow.distance_fade_min_distance = 0.8
	glow.distance_fade_max_distance = 3.5
	node.material_override = glow
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line.add_child(node)
	var y := (b - a).normalized()
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.BACK).normalized()
	node.global_transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)


func _time_up_is_success() -> bool:
	return _done > 0


func get_status() -> Array:
	return [tr("MISSION_SCORE_TIME") % [score, ceili(get_time_left())], tr("DRAW_GO") % [mini(_figure + 1, _names.size()), _names.size(), tr("SHAPE_" + (_names[mini(_figure, _names.size() - 1)] as String).to_upper())],
		float(_index) / maxi(_dots.size(), 1)]


func _result_rows() -> Array:
	return [["RESULT_FIGURES", "%d / %d" % [_done, _names.size()]]]
