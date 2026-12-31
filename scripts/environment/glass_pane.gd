class_name GlassPane
extends Node3D
## A sheet of glass that bursts when a drone flies through it. It does not stop the
## drone, and is whole again once the drone has been gone for a while.

const MENDS_AFTER := 20.0
const FAR_ENOUGH := 12.0
const SHARDS := 90
const FALL := 2.6            # s, how long the shards are seen

static var _material: StandardMaterial3D
static var _shard: ArrayMesh

var broken := false
var size := Vector2(2, 2)

var _whole := MeshInstance3D.new()
var _rest := MeshInstance3D.new()       # what stays in the frame
var _shards := MultiMeshInstance3D.new()
var _motion := []                       # [place, speed, axis, turn, scale]
var _time := 0.0
var _visitor: Node3D


static func clear() -> void:
	_material = null
	_shard = null


func setup(new_size: Vector2, seed_value: int) -> void:
	size = new_size
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_color = Color(0.55, 0.68, 0.70, 0.17)
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_material.roughness = 0.08
		_material.metallic_specular = 0.8
		_shard = _build([Vector2(-0.5, -0.4), Vector2(0.55, -0.25), Vector2(-0.1, 0.6)])
	var h := size * 0.5
	_whole.mesh = _build([-h, Vector2(h.x, -h.y), h, Vector2(-h.x, h.y)])
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	_rest.mesh = _build_rest(rng)
	_rest.hide()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _shard
	many.instance_count = SHARDS
	_shards.multimesh = many
	_shards.hide()
	_shards.custom_aabb = AABB(Vector3(-15, -25, -15), Vector3(30, 40, 30))
	for part: GeometryInstance3D in [_whole, _rest, _shards]:
		part.material_override = _material
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(part)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, size.y, 0.3)
	shape.shape = box
	area.add_child(shape)
	area.body_entered.connect(func(body: Node3D) -> void:
		if body is Drone:
			shatter(body))
	add_child(area)
	set_process(false)


func shatter(by: Drone) -> void:
	if broken:
		return
	broken = true
	_visitor = by
	_time = 0.0
	_whole.hide()
	_rest.show()
	_shards.show()
	var into := global_transform.affine_inverse()
	var at := into * by.global_position
	var speed := into.basis * by.linear_velocity
	_motion.clear()
	var rng := RandomNumberGenerator.new()
	for i in SHARDS:
		var p := Vector2(rng.randf_range(-0.47, 0.47) * size.x, rng.randf_range(-0.47, 0.47) * size.y)
		var away := p - Vector2(at.x, at.y)
		var near := exp(-away.length_squared() * 0.8)
		var push := Vector3(away.x, away.y, 0).normalized() * rng.randf_range(0.4, 2.4) * near
		push += Vector3(0, 0, speed.z) * near * rng.randf_range(0.15, 0.6) + Vector3(rng.randfn(0, 0.3), rng.randfn(0, 0.3), rng.randfn(0, 0.4))
		var axis := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		_motion.append([Vector3(p.x, p.y, 0), push, axis, rng.randf_range(3, 14), rng.randf_range(0.08, 0.34)])
	AudioManager.play("glass", clampf(by.get_speed() / 12.0, 0.45, 1.0), rng.randf_range(0.92, 1.08))
	set_process(true)


func mend() -> void:
	broken = false
	_whole.show()
	_rest.hide()
	_shards.hide()
	set_process(false)


func _process(delta: float) -> void:
	_time += delta
	if _time < FALL:
		var down := global_basis.inverse() * Vector3.DOWN * 9.81
		for i in SHARDS:
			var s: Array = _motion[i]
			var place: Vector3 = s[0] + s[1] * _time + down * 0.5 * _time * _time
			var shrink := 1.0 - smoothstep(FALL - 0.5, FALL, _time)
			_shards.multimesh.set_instance_transform(i, Transform3D(Basis(s[2], s[3] * _time).scaled(Vector3.ONE * float(s[4]) * shrink), place))
	else:
		_shards.hide()
	if _time > MENDS_AFTER and (not is_instance_valid(_visitor) or _visitor.global_position.distance_to(global_position) > FAR_ENOUGH):
		mend()


## Teeth along the frame.
func _build_rest(rng: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.BACK)
	var h := size * 0.5
	var corners := [Vector2(-h.x, -h.y), Vector2(h.x, -h.y), Vector2(h.x, h.y), Vector2(-h.x, h.y)]
	for side in 4:
		var a: Vector2 = corners[side]
		var b: Vector2 = corners[(side + 1) % 4]
		var inward := (b - a).orthogonal().normalized() * -1.0
		if inward.dot(-(a + b)) < 0.0:
			inward = -inward
		var count := maxi(int(a.distance_to(b) / 0.32), 2)
		for i in count:
			if rng.randf() < 0.25:
				continue
			var p := a.lerp(b, float(i) / count)
			var q := a.lerp(b, float(i + 1) / count)
			var tip := p.lerp(q, rng.randf_range(0.2, 0.8)) + inward * rng.randf_range(0.08, 0.42)
			for v: Vector2 in [p, q, tip]:
				tool.add_vertex(Vector3(v.x, v.y, 0))
	return tool.commit()


static func _build(outline: Array) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_normal(Vector3.BACK)
	for i in range(1, outline.size() - 1):
		for v: Vector2 in [outline[0], outline[i], outline[i + 1]]:
			tool.add_vertex(Vector3(v.x, v.y, 0))
	return tool.commit()
