extends MissionMode
## Endless rings. Each ring buys time, and every one buys a little less.

const RADIUS := 1.5

var _ring: MeshInstance3D
var _next: MeshInstance3D
var _count := 0
var _last_position := Vector3.ZERO
var _budget := 0.0
var _heading := Vector3.FORWARD
var _points: Array[Vector3] = []


func _prepare() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = RADIUS
	torus.outer_radius = RADIUS + 0.16
	torus.rings = 40
	torus.ring_segments = 12
	_ring = add_mesh(torus, flat_material(Color("ff3b2f"), 1.6), Vector3.ZERO)
	_next = add_mesh(torus, flat_material(Color("f1f0ed"), 0.5), Vector3.ZERO)
	_heading = -_spawn.basis.z
	_budget = by_level(26, 20, 16)
	time_limit = _budget
	_points = [_spawn.origin + _heading * 12.0 + Vector3.UP * 2.6]
	if not _is_clear(_points[0]):
		_points = [_step_from(_spawn.origin + Vector3.UP * 2.6)]
	_points.append(_step_from(_points[0]))
	_last_position = drone.global_position
	_show()


## A reachable spot some way ahead: seen from the last ring, with room around it.
func _step_from(from: Vector3) -> Vector3:
	var reach := 11.0 if environment.is_indoor() else 24.0
	var high := float(environment.data.get("air_top_m", 7.5)) if environment.is_indoor() else 16.0
	for attempt in 160:
		var spread := lerpf(0.5, PI, attempt / 160.0)
		var direction := _heading.rotated(Vector3.UP, rng.randf_range(-spread, spread))
		var p := from + direction * reach * rng.randf_range(0.7, 1.15) * lerpf(1.0, 0.6, attempt / 160.0)
		p.y = environment.get_ground_height(p.x, p.z) + clampf(from.y - environment.get_ground_height(from.x, from.z) + rng.randf_range(-4, 5), 2.0, high)
		if environment.is_inside_bounds(p + direction * 6.0) and Vector2(p.x, p.z).length() < float(environment.data.get("bounds_radius_m", 999.0)) * 0.75 \
				and _is_clear(p) and _cast(from, p).is_empty():
			_heading = direction
			return p
	return from + Vector3.UP * 3.0


func _is_clear(p: Vector3) -> bool:
	var shape := SphereShape3D.new()
	shape.radius = RADIUS + 0.4
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, p)
	query.collision_mask = 1
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


func _show() -> void:
	for pair: Array in [[_ring, _points[0], _points[1]], [_next, _points[1], _points[1] * 2.0 - _points[0]]]:
		var ring: MeshInstance3D = pair[0]
		var facing: Vector3 = (pair[2] - pair[1]).normalized()
		if absf(facing.y) > 0.95:
			facing = Vector3.FORWARD
		ring.global_transform = Transform3D(Basis.looking_at(facing) * Basis(Vector3.RIGHT, PI * 0.5), pair[1])


func _tick(_delta: float) -> void:
	var here := drone.global_position
	var frame := Transform3D(_ring.global_basis.orthonormalized(), _points[0]).affine_inverse()
	var a := frame * _last_position
	var b := frame * here
	_last_position = here
	if (a.y > 0.0) != (b.y > 0.0) and a.distance_to(b) < 8.0:
		var p := a.lerp(b, a.y / (a.y - b.y))
		if Vector2(p.x, p.z).length() < RADIUS:
			_count += 1
			var bonus := maxf(by_level(7.0, 5.5, 4.5) - _count * 0.09, 2.0)
			time_limit = minf(time_limit + bonus, clock + _budget * 1.5)
			add_score(100 + _count * 5)
			burst(_points[0], Color("ff6a5f"), 18, 0.05)
			sound.emit("gate")
			_points.remove_at(0)
			_points.append(_step_from(_points[0]))
			_show()


func get_target() -> Variant:
	return _points[0]


func get_status() -> Array:
	return [tr("RING_TITLE") % [_count, score], tr("MISSION_TIME_LEFT") % get_time_left(), get_time_left() / (_budget * 1.5)]


func _result_rows() -> Array:
	return [["RESULT_RINGS", str(_count)]]
