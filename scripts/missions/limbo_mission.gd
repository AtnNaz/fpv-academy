extends MissionMode
## Fly under bars that hang lower and lower.

const HALF_WIDTH := 2.0

var _bars: Array[Transform3D] = []
var _gaps := PackedFloat32Array()
var _index := 0
var _before := Vector3.ZERO
var _lowest := INF


func _prepare() -> void:
	var count := int(by_level(6, 8, 10))
	time_limit = by_level(150, 150, 140)
	var spots := sort_route(find_landing_spots(count, 2.3, 8.0 if environment.is_indoor() else 17.0, false, 0.45), _spawn.origin)
	var smallest := drone.config.collision_size.y + by_level(0.95, 0.75, 0.6)
	var from := _spawn.origin
	for i in spots.size():
		var along := spots[i] - from
		along.y = 0.0
		var gap := lerpf(2.2, smallest, float(i) / maxi(spots.size() - 1, 1))
		var bar := Transform3D(Basis.looking_at(along.normalized()), spots[i])
		_bars.append(bar)
		_gaps.append(gap)
		_build(bar, gap)
		from = spots[i]
	_before = drone.global_position
	_show()


func _build(bar: Transform3D, gap: float) -> void:
	var kit := MeshKit.new()
	for s: float in [-1.0, 1.0]:
		kit.rod(SurfaceLibrary.get_material("steel_dark"), Vector3(s * HALF_WIDTH, 0, 0), Vector3(s * HALF_WIDTH, 2.9, 0), 0.05, 10, true)
		kit.box(SurfaceLibrary.get_material("foam_red"), Transform3D(Basis.IDENTITY, Vector3(s * HALF_WIDTH, 0.1, 0)), Vector3(0.5, 0.2, 0.9), 0.05, true)
	for i in 8:
		var x := -HALF_WIDTH + (i + 0.5) * HALF_WIDTH / 4.0
		kit.box(SurfaceLibrary.get_material("foam_red" if i % 2 == 0 else "foam_white"), Transform3D(Basis.IDENTITY, Vector3(x, gap + 0.09, 0)), Vector3(HALF_WIDTH / 4.0, 0.18, 0.18), 0.03)
	kit.solid(Transform3D(Basis.IDENTITY, Vector3(0, gap + 0.09, 0)), Vector3(HALF_WIDTH * 2.0, 0.18, 0.18))
	# A net above the bar leaves no doubt where the way leads.
	for i in 13:
		var x := -HALF_WIDTH + i * HALF_WIDTH / 6.0
		kit.rod(SurfaceLibrary.get_material("net"), Vector3(x, gap + 0.18, 0), Vector3(x, 2.9, 0), 0.006, 4)
	for i in int((2.9 - gap - 0.18) / 0.33) + 1:
		kit.rod(SurfaceLibrary.get_material("net"), Vector3(-HALF_WIDTH, 2.9 - i * 0.33, 0), Vector3(HALF_WIDTH, 2.9 - i * 0.33, 0), 0.006, 4)
	kit.solid(Transform3D(Basis.IDENTITY, Vector3(0, (gap + 3.08) * 0.5, 0)), Vector3(HALF_WIDTH * 2.0, 2.72 - gap, 0.05))
	var node := Node3D.new()
	add_child(node)
	node.global_transform = bar
	kit.attach(node)


func get_gap() -> float:
	return _gaps[_index]


func get_bar() -> Transform3D:
	return _bars[_index]


func _show() -> void:
	var c := get_bar() * Vector3(0, get_gap() * 0.5, 0)
	marker.show_sphere(c, minf(get_gap() * 0.4, 0.6), get_bar().origin.y)


func _tick(_delta: float) -> void:
	var here := drone.global_position
	var a := get_bar().affine_inverse() * _before
	var b := get_bar().affine_inverse() * here
	_before = here
	if signf(a.z) == signf(b.z) or a.distance_to(b) > 3.0:
		return
	var p := a.lerp(b, a.z / (a.z - b.z))
	if absf(p.x) > HALF_WIDTH or p.y > get_gap() or p.y < -0.5:
		return
	_lowest = minf(_lowest, get_gap())
	add_score(100 + int((2.4 - get_gap()) * 120.0), tr("LIMBO_DONE") % roundi(get_gap() * 100.0))
	sound.emit("gate")
	_index += 1
	if _index >= _bars.size():
		add_score(int(get_time_left()) * 10, tr("MISSION_TIME_BONUS"))
		finish(true)
	else:
		_show()


func _time_up_is_success() -> bool:
	return _index * 2 >= _bars.size()


func get_status() -> Array:
	return [tr("MISSION_SCORE_TIME") % [score, ceili(get_time_left())],
		tr("LIMBO_GO") % [mini(_index + 1, _bars.size()), _bars.size(), roundi(_gaps[mini(_index, _gaps.size() - 1)] * 100.0)], float(_index) / maxi(_bars.size(), 1)]


func _result_rows() -> Array:
	var rows := [["RESULT_BARS", "%d / %d" % [_index, _bars.size()]]]
	if _lowest < INF:
		rows.append(["RESULT_LOWEST", "%d cm" % roundi(_lowest * 100.0)])
	return rows
