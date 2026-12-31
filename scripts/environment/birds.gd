class_name Birds
extends MultiMeshInstance3D
## A flock circling over the map. Only for the eye: no collision.

var center := Vector3.ZERO
var radius := 40.0
var _clock := 0.0
var _seeds := PackedVector3Array()


func setup(at: Vector3, wide: float, count: int, color: Color, seed_value: int) -> void:
	center = at
	radius = wide
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var vertices := PackedVector3Array()
	var weights := PackedVector2Array()   # x = distance along the wing, for the flapping
	for s: float in [-1.0, 1.0]:
		for t: Array in [[Vector3(0, 0, -0.22), Vector3(s * 0.32, 0, -0.10), Vector3(0, 0, 0.12)], [Vector3(s * 0.32, 0, -0.10), Vector3(s * 0.68, 0, 0.10), Vector3(0, 0, 0.12)]]:
			for v: Vector3 in t:
				vertices.append(v)
				weights.append(Vector2(absf(v.x) / 0.68, 0))
	for t: Array in [[Vector3(-0.05, 0, 0.05), Vector3(0.05, 0, 0.05), Vector3(0, 0, -0.38)], [Vector3(0, 0, 0.05), Vector3(0.1, 0, 0.34), Vector3(-0.1, 0, 0.34)]]:
		for v: Vector3 in t:
			vertices.append(v)
			weights.append(Vector2.ZERO)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = weights
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/bird.gdshader")
	material.set_shader_parameter("color", color)
	mesh.surface_set_material(0, material)
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = count
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(at - Vector3(wide * 2, 30, wide * 2), Vector3(wide * 4, 60, wide * 4))
	for i in count:
		_seeds.append(Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(0.72, 1.25), rng.randf_range(-5, 5)))


func _process(delta: float) -> void:
	_clock += delta
	for i in _seeds.size():
		var here := _at(i, _clock)
		var way := _at(i, _clock + 0.2) - here
		multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(way.normalized()), here))


func _at(i: int, t: float) -> Vector3:
	var s := _seeds[i]
	var a := t * 7.0 / radius + s.x + sin(t * 0.21 + i) * 0.08
	var r := radius * s.y * (1.0 + 0.25 * sin(a * 2.0 + 0.7))
	return center + Vector3(cos(a) * r, s.z + sin(t * 0.4 + i * 1.3) * 1.6, sin(a) * r * 0.75)
