class_name Mover
extends Node3D
## Objects travelling round a closed path, or to and fro along an open one.
## They are solid: a drone can hit them, and they do not stop for it.

## Moving bodies have a layer of their own: the drone hits them, but searches for
## free places on the map do not depend on where they happen to be.
const LAYER := 16

var _curve := Curve3D.new()
var _bodies: Array[AnimatableBody3D] = []
var _offsets := PackedFloat32Array()
var _speed := 0.0
var _closed := true
var _travelled := 0.0
var _bob := 0.0
var _length := 0.0


## items: [[prop, colour], ...] spread evenly, or `gap` metres apart when given.
func setup(points: Array[Vector3], items: Array, speed: float, closed := true, gap := 0.0, corner := 7.0, bob := 0.0) -> void:
	_speed = speed
	_closed = closed
	_bob = bob
	var n := points.size()
	for i in n:
		if not closed and (i == 0 or i == n - 1):
			_curve.add_point(points[i])
			continue
		# Rounded corners.
		var p := points[i]
		var back := (points[i - 1] - p).limit_length(corner)
		var ahead := (points[(i + 1) % n] - p).limit_length(corner)
		_curve.add_point(p + back, Vector3.ZERO, -back * 0.55)
		_curve.add_point(p + ahead, -ahead * 0.55, Vector3.ZERO)
	if closed:
		_curve.add_point(_curve.get_point_position(0))
	_curve.bake_interval = 0.5
	_length = _curve.get_baked_length()
	for i in items.size():
		var body := AnimatableBody3D.new()
		body.collision_layer = LAYER
		body.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		var skin := MeshInstance3D.new()
		skin.mesh = PropBatch.get_mesh(items[i][0], items[i][1])
		body.add_child(skin)
		PropBatch.add_shapes(body, PropBatch.get_item(items[i][0]), Transform3D.IDENTITY)
		add_child(body)
		_bodies.append(body)
		_offsets.append(i * (gap if gap > 0.0 else _length / items.size()))
	_place()


func _physics_process(delta: float) -> void:
	_travelled += delta * _speed
	_place()


func _place() -> void:
	for i in _bodies.size():
		var s := _travelled + _offsets[i]
		var turn := 1.0
		if _closed:
			s = fposmod(s, _length)
		else:
			# The whole train reverses together at the ends.
			var span := maxf(_length - _offsets[-1], 1.0)
			s = pingpong(_travelled, span) + _offsets[i]
		var here := _curve.sample_baked(s)
		var ahead := _curve.sample_baked(fposmod(s + 0.6, _length) if _closed else minf(s + 0.6, _length))
		var way := (ahead - here) * turn
		if way.length() < 0.05:
			way = here - _curve.sample_baked(maxf(s - 0.6, 0.0))
		var t := Transform3D(Basis.looking_at(way.normalized()), here)
		if _bob > 0.0:
			var wave := _travelled * 0.5 + i * 2.1
			t = t.translated(Vector3.UP * sin(wave) * _bob) * Transform3D(Basis(Vector3.BACK, sin(wave * 0.8) * _bob * 0.35), Vector3.ZERO)
		_bodies[i].transform = t
