extends MissionMode
## Pylon turns: round the first post to the left, the second to the right, and so
## on. The figure of eight trains coordinated turns on both sides.

var _posts: Array[Vector3] = []
var _index := 0
var _total := 0
var _turned := 0.0
var _last := 0.0
var _started := 0.0
var _fastest := INF
var _reach := 14.0
var _height := 6.0


func _prepare() -> void:
	_total = int(by_level(6, 10, 14))
	time_limit = by_level(150, 150, 140)
	var indoor := environment.is_indoor()
	_reach = 8.0 if indoor else 15.0
	_height = minf(float(environment.data.get("air_top_m", 9.0)) + 0.6, 4.5 if indoor else 7.0)
	var spots := find_landing_spots(70, 1.0, 5.0 if indoor else 9.0, false, 0.45)
	var best := -INF
	for a in spots:
		for b in spots:
			var d := a.distance_to(b)
			if d < (12.0 if indoor else 22.0) or d > (24.0 if indoor else 38.0):
				continue
			var value := _room(a) + _room(b) - _spawn.origin.distance_to((a + b) * 0.5) * 0.12
			if not _cast(a + Vector3.UP * 2.5, b + Vector3.UP * 2.5).is_empty():
				value -= 30.0
			if value > best:
				best = value
				_posts = [a, b]
	if _posts.is_empty():
		_posts = [_spawn.origin + Vector3(-8, 0, -8), _spawn.origin + Vector3(8, 0, -8)]
	if _posts[1].distance_to(_spawn.origin) < _posts[0].distance_to(_spawn.origin):
		_posts.reverse()
	for i in 2:
		var kit := MeshKit.new()
		for k in int(_height / 0.9):
			kit.lathe(SurfaceLibrary.get_material(["foam_red", "foam_white"][k % 2] if i == 0 else ["plastic_blue", "foam_white"][k % 2]), Transform3D(Basis.IDENTITY, Vector3.UP * k * 0.9),
				PackedVector2Array([Vector2(0.2, 0), Vector2(0.24, 0.05), Vector2(0.24, 0.85), Vector2(0.2, 0.9), Vector2(0, 0.9)]), 18)
		kit.solid_cylinder(Vector3.UP * _height * 0.5, 0.24, _height)
		var node := Node3D.new()
		add_child(node)
		node.global_position = _posts[i]
		kit.attach(node)
	_show()


## How far one can circle here, up to 8 m in every direction.
func _room(p: Vector3) -> float:
	var sum := 0.0
	for i in 12:
		var d := Vector3(cos(TAU * i / 12.0), 0, sin(TAU * i / 12.0))
		var hit := _cast(p + Vector3.UP * 2.2, p + Vector3.UP * 2.2 + d * 8.0)
		sum += (8.0 if hit.is_empty() else p.distance_to(hit["position"])) / 12.0 * 6.0
	return sum


func get_post() -> Vector3:
	return _posts[_index % 2]


## 1 = anticlockwise seen from above (left turns), -1 = clockwise.
func get_side() -> float:
	return 1.0 if _index % 2 == 0 else -1.0


func _show() -> void:
	marker.show_zone(get_post(), 1.0, GuideMarker.RED if _index % 2 == 0 else GuideMarker.WHITE)
	_turned = 0.0
	_last = NAN
	_started = clock


func _tick(_delta: float) -> void:
	var offset := drone.global_position - get_post()
	offset.y = 0.0
	if offset.length() > _reach or get_altitude() > _height + 4.0:
		_last = NAN
		return
	var angle := atan2(-offset.z, offset.x)
	if not is_nan(_last):
		_turned = maxf(_turned + wrapf(angle - _last, -PI, PI) * get_side(), -0.5)
	_last = angle
	if _turned < TAU * 0.8:
		return
	var time := clock - _started
	_fastest = minf(_fastest, time)
	add_score(100 + int(clampf(12.0 - time, 0.0, 10.0) * 20.0), tr("PYLON_DONE") % time)
	sound.emit("gate")
	_index += 1
	if _index >= _total:
		add_score(int(get_time_left()) * 10, tr("MISSION_TIME_BONUS"))
		finish(true)
	else:
		_show()


func _time_up_is_success() -> bool:
	return _index * 2 >= _total


func get_status() -> Array:
	return [tr("MISSION_SCORE_TIME") % [score, ceili(get_time_left())], tr("PYLON_LEFT" if get_side() > 0.0 else "PYLON_RIGHT") % [_index + 1, _total],
		clampf(_turned / (TAU * 0.8), 0.0, 1.0)]


func _result_rows() -> Array:
	var rows := [["RESULT_TURNS", "%d / %d" % [_index, _total]]]
	if _fastest < INF:
		rows.append(["RESULT_FASTEST_TURN", "%.1f s" % _fastest])
	return rows
