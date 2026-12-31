extends MissionMode
## Pop every balloon before the time runs out.

const COLORS: Array[Color] = [Color("e22b23"), Color("f2b81c"), Color("2f7fd6"), Color("f1f0ed"), Color("ee6a1e")]
const RADIUS := 0.42

var _balloons: Array[Node3D] = []
var _total := 0


func _prepare() -> void:
	var indoor := environment.is_indoor()
	_total = int(by_level(12, 18, 25))
	time_limit = by_level(150, 135, 120)
	var points := find_air_points(_total, 1.6, 7.0 if indoor else 14.0, 1.3, 4.0 if indoor else 11.0, 0.5)
	_total = points.size()
	var body := MeshKit.new()
	var skin := StandardMaterial3D.new()
	var profile := PackedVector2Array([Vector2(0.03, -0.50), Vector2(0.05, -0.46), Vector2(0.10, -0.42)])
	for i in 13:
		var a := lerpf(-1.2, PI * 0.5, i / 12.0)
		profile.append(Vector2(cos(a) * 0.40, sin(a) * 0.46 + (0.02 if a < 0.0 else 0.0)))
	body.lathe(skin, Transform3D.IDENTITY, profile, 22)
	body.rod(skin, Vector3(0, -0.5, 0), Vector3(0, -1.35, 0), 0.006, 4)
	var mesh := body.build_mesh()
	for i in points.size():
		var color := COLORS[i % COLORS.size()]
		var m := flat_material(color, 0.18)
		m.clearcoat_enabled = true
		m.rim_enabled = true
		var b := add_mesh(mesh, m, points[i])
		b.set_meta("color", color)
		b.set_meta("home", points[i])
		_balloons.append(b)


func _tick(_delta: float) -> void:
	for b in _balloons:
		var home: Vector3 = b.get_meta("home")
		var sway := clock + home.x
		b.global_position = home + Vector3(sin(sway * 0.8) * 0.18, sin(sway * 1.1) * 0.12, cos(sway * 0.7) * 0.18)
	for i in range(_balloons.size() - 1, -1, -1):
		var b := _balloons[i]
		if b.global_position.distance_to(drone.global_position) < RADIUS + drone.config.arm_length:
			burst(b.global_position, b.get_meta("color"))
			_balloons.remove_at(i)
			b.queue_free()
			sound.emit("pop")
			add_score(100)
			if _balloons.is_empty():
				add_score(int(get_time_left()) * 25, tr("MISSION_TIME_BONUS"))
				finish(true)
				return


func _time_up_is_success() -> bool:
	return _balloons.size() <= _total / 2


func get_target() -> Variant:
	var best: Variant = null
	for b in _balloons:
		if best == null or b.global_position.distance_squared_to(drone.global_position) < (best as Vector3).distance_squared_to(drone.global_position):
			best = b.global_position
	return best


func get_status() -> Array:
	return [tr("MISSION_SCORE_TIME") % [score, ceili(get_time_left())], tr("BALLOON_STATUS") % [_total - _balloons.size(), _total],
		float(_total - _balloons.size()) / maxi(_total, 1)]


func _result_rows() -> Array:
	return [["RESULT_BALLOONS", "%d / %d" % [_total - _balloons.size(), _total]]]
