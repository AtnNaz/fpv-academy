extends MissionMode
## Land on pads that get smaller. Precision and a soft touch both count.

var _pads: Array[Vector3] = []
var _sizes: Array[float] = []
var _index := 0
var _touch_speed := 0.0
var _was_grounded := true
var _rest := 0.0


func _prepare() -> void:
	var count := int(by_level(4, 6, 8))
	time_limit = by_level(260, 280, 280)
	_pads = sort_route(find_landing_spots(count, 1.7, 8.0 if environment.is_indoor() else 20.0, level != Level.EASY, 0.5), _spawn.origin)
	var kit := MeshKit.new()
	var dark := flat_material(Color("1c1e21"))
	var white := flat_material(Color("f1f0ed"), 0.2)
	var red := flat_material(Color("e22b23"), 0.3)
	for ring: Array in [[dark, 0.0, 1.0, 0.012], [red, 0.90, 1.0, 0.018], [white, 0.42, 0.50, 0.018], [red, 0.0, 0.13, 0.018]]:
		var r0: float = ring[1]
		var r1: float = ring[2]
		for i in 40:
			var a := Vector3(cos(TAU * i / 40.0), 0, sin(TAU * i / 40.0))
			var b := Vector3(cos(TAU * (i + 1) / 40.0), 0, sin(TAU * (i + 1) / 40.0))
			var y := Vector3.UP * float(ring[3])
			if r0 > 0.0:
				kit.quad(ring[0], a * r0 + y, b * r0 + y, b * r1 + y, a * r1 + y, Vector3.UP)
			else:
				kit.triangle(ring[0], y, a * r1 + y, b * r1 + y, Vector3.UP, Vector3.UP, Vector3.UP)
	var mesh := kit.build_mesh()
	for i in _pads.size():
		var size := lerpf(1.5, by_level(0.9, 0.65, 0.45), float(i) / maxi(_pads.size() - 1, 1)) * maxf(drone.config.arm_length / 0.11, 0.8)
		_sizes.append(size)
		add_mesh(mesh, null, _pads[i]).scale = Vector3(size, 1, size)
	marker.show_zone(_pads[0], _sizes[0])


func _tick(delta: float) -> void:
	if not drone.grounded:
		_touch_speed = maxf(-drone.linear_velocity.y, 0.0)
	var here := drone.global_position
	var pad := _pads[_index]
	var off := Vector2(here.x - pad.x, here.z - pad.z).length()
	var on_pad := drone.grounded and off <= _sizes[_index] and absf(here.y - pad.y) < 0.6 and drone.global_basis.y.y > 0.85
	_rest = _rest + delta if on_pad and drone.get_speed() < 0.25 else 0.0
	if _rest < 0.5:
		return
	_rest = 0.0
	var precision := 1.0 - off / _sizes[_index]
	var soft := clampf(1.0 - (_touch_speed - 0.4) / 2.0, 0.0, 1.0)
	add_score(100 + int(precision * 200.0) + int(soft * 100.0), tr("LANDING_DONE") % [roundi(off * 100.0), _touch_speed])
	sound.emit("step")
	_index += 1
	if _index >= _pads.size():
		add_score(int(get_time_left()) * 3, tr("MISSION_TIME_BONUS"))
		finish(true)
	else:
		marker.show_zone(_pads[_index], _sizes[_index])


func _time_up_is_success() -> bool:
	return _index * 2 >= _pads.size()


func get_status() -> Array:
	return [tr("MISSION_SCORE_TIME") % [score, ceili(get_time_left())], tr("LANDING_GO") % [_index + 1, _pads.size()], _rest / 0.5]


func _result_rows() -> Array:
	return [["RESULT_LANDINGS", "%d / %d" % [_index, _pads.size()]]]
