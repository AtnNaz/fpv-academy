extends MissionMode
## Speed trap: two gates on the longest open line of the map. The average speed
## between them counts, best of three runs.

var _width := 7.0
var _height := 6.0

var _a := Transform3D.IDENTITY
var _b := Transform3D.IDENTITY
var _length := 0.0
var _runs := 0
var _best := 0.0
var _entered := 0.0
var _inside := 0          # +1 from a to b, -1 from b to a
var _last_position := Vector3.ZERO


func _prepare() -> void:
	time_limit = by_level(150, 120, 100)
	_last_position = drone.global_position
	if environment.speed_course != null:
		# The map brings its own timed straight, portals included.
		var trap := environment.speed_course.trap
		time_limit += 60.0
		_width = SpeedCourse.HALF_WIDTH * 2.0
		_height = SpeedCourse.HEIGHT
		_a = Transform3D(Basis.IDENTITY, Vector3(0, 0, trap))
		_b = Transform3D(Basis.IDENTITY, Vector3(0, 0, -trap))
		_length = trap * 2.0
		return
	_find_line()
	for t: Transform3D in [_a, _b]:
		var kit := MeshKit.new()
		var red := flat_material(Color("ff3b2f"), 1.4)
		var white := flat_material(Color("f1f0ed"), 0.6)
		for s: float in [-1.0, 1.0]:
			for i in 6:
				kit.box(red if i % 2 == 0 else white, Transform3D(Basis.IDENTITY, Vector3(s * _width * 0.5, i + 0.5, 0)), Vector3(0.24, 1.0, 0.24), 0.02)
		for i in 7:
			kit.box(white if i % 2 == 0 else red, Transform3D(Basis.IDENTITY, Vector3(i - 3.0, _height + 0.12, 0)), Vector3(1.0, 0.24, 0.24), 0.02)
		var node := add_mesh(kit.build_mesh(), null, t.origin)
		node.global_transform = t


## Tries many lines and keeps the longest one that is free of obstacles.
func _find_line() -> void:
	var best := 0.0
	for attempt in 900:
		var from := _random_ground(0.7)
		var direction := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
		var length := rng.randf_range(35.0, 90.0)
		if length <= best:
			continue
		var to := from + direction * length
		if not environment.is_inside_bounds(to * 1.12 + Vector3.UP * 5.0):
			continue
		var free := true
		var side := direction.cross(Vector3.UP) * _width * 0.5
		for q: Array in [[0.0, 2.0], [1.0, 2.0], [-1.0, 2.0], [0.0, 4.5]]:
			var steps := 6
			for i in steps:
				var p := from.lerp(to, float(i) / steps) + side * float(q[0])
				var r := from.lerp(to, float(i + 1) / steps) + side * float(q[0])
				p.y = environment.get_ground_height(p.x, p.z) + float(q[1])
				r.y = environment.get_ground_height(r.x, r.z) + float(q[1])
				free = free and _cast(p, r).is_empty()
		if free:
			best = length
			from.y = environment.get_ground_height(from.x, from.z)
			to.y = environment.get_ground_height(to.x, to.z)
			_a = Transform3D(Basis.looking_at(direction), from)
			_b = Transform3D(Basis.looking_at(direction), to)
			_length = from.distance_to(to)


func _through(gate: Transform3D, from: Vector3, to: Vector3) -> int:
	var inverse := gate.affine_inverse()
	var a := inverse * from
	var b := inverse * to
	if (a.z > 0.0) == (b.z > 0.0):
		return 0
	var p := a.lerp(b, a.z / (a.z - b.z))
	return (1 if b.z < a.z else -1) if absf(p.x) < _width * 0.5 and p.y > 0.0 and p.y < _height else 0


func _tick(_delta: float) -> void:
	var here := drone.global_position
	var at_a := _through(_a, _last_position, here)
	var at_b := _through(_b, _last_position, here)
	_last_position = here
	if _inside == 0 or clock - _entered > 15.0:
		_inside = 1 if at_a == 1 else (-1 if at_b == -1 else 0)
		if _inside != 0:
			_entered = clock
			sound.emit("beep")
		return
	if (_inside == 1 and at_b == 1) or (_inside == -1 and at_a == -1):
		var speed := _length / maxf(clock - _entered, 0.05) * 3.6
		_inside = 0
		_runs += 1
		_best = maxf(_best, speed)
		score = roundi(_best * 10.0)
		message.emit(tr("SPEED_RUN") % [_runs, speed], 2.5)
		sound.emit("lap")
		if _runs >= 3:
			finish(true)
	elif at_a != 0 or at_b != 0:
		_inside = 0


func get_target() -> Variant:
	var a := _a.origin + Vector3.UP * 3.0
	var b := _b.origin + Vector3.UP * 3.0
	if _inside != 0:
		return b if _inside == 1 else a
	return a if drone.global_position.distance_to(a) < drone.global_position.distance_to(b) else b


func get_status() -> Array:
	return [tr("SPEED_TITLE") % [_runs, ceili(get_time_left())], tr("SPEED_BEST") % _best if _best > 0.0 else tr("SPEED_HINT") % roundi(_length), -1.0]


func _time_up_is_success() -> bool:
	return _runs > 0


func _result_rows() -> Array:
	return [["SPEED_RESULT", "%d km/h" % roundi(_best)], ["RESULT_RUNS", str(_runs)]]
