class_name PropBatch
extends RefCounted
## Places objects made by tools/blender/props.py. Equal objects near each other
## share one MultiMesh, and all their collision shapes sit in one body.

const CELL := 96.0

static var _library := {}   # name -> {mesh, shapes, reach}
static var _painted := {}   # [name, colour] -> Mesh

var _groups := {}           # [name, colour, cell] -> Array[Transform3D]
var _limited := {}          # MultiMeshInstance3D -> distance at which it disappears


static func clear() -> void:
	_library.clear()
	_painted.clear()


## color: material of SurfaceLibrary for the painted parts ("body" in Blender).
func put(prop: String, xform: Transform3D, color := "car_red") -> void:
	var key := [prop, color, Vector2i((Vector2(xform.origin.x, xform.origin.z) / CELL).floor())]
	if not _groups.has(key):
		_groups[key] = []
	_groups[key].append(xform)


func put_at(prop: String, at: Vector3, heading := 0.0, color := "car_red", size := 1.0) -> void:
	put(prop, Transform3D(Basis(Vector3.UP, deg_to_rad(heading)).scaled(Vector3.ONE * size), at), color)


func commit(parent: Node3D) -> void:
	var body := StaticBody3D.new()
	for key: Array in _groups:
		var item := get_item(key[0])
		var transforms: Array = _groups[key]
		var visual := _get_visual(key[0], key[1])
		if visual == null:
			for t: Transform3D in transforms:
				add_shapes(body, item, t)
			continue
		var center := Vector3.ZERO
		for t: Transform3D in transforms:
			center += t.origin / transforms.size()
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = visual
		multimesh.instance_count = transforms.size()
		for i in transforms.size():
			var t: Transform3D = transforms[i]
			add_shapes(body, item, t)
			multimesh.set_instance_transform(i, Transform3D(t.basis, t.origin - center))
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.position = center
		if item["reach"] < 8.0:
			_limited[instance] = clampf(item["reach"] * 90.0, 90.0, 420.0) + CELL * 0.5
			instance.visibility_range_end = _limited[instance]
		parent.add_child(instance)
	parent.add_child(body)
	_groups.clear()


## The mesh that is drawn, or null for collision alone. The shapes always come from the object itself.
func _get_visual(prop: String, color: String) -> Mesh:
	return get_mesh(prop, color)


## Small objects disappear sooner on weak computers.
func set_reach(factor: float) -> void:
	for instance: MultiMeshInstance3D in _limited:
		instance.visibility_range_end = float(_limited[instance]) * factor


static func get_item(prop: String) -> Dictionary:
	if _library.has(prop):
		return _library[prop]
	var scene := (load("res://assets/models/props/%s.glb" % prop) as PackedScene).instantiate()
	var item := {"shapes": []}
	for node: Node in scene.find_children("*", "Node3D", true, false):
		var n := node as Node3D
		if n.name.begins_with("box_") or n.name.begins_with("cyl_"):
			item["shapes"].append([n.name.left(3), n.transform])
		elif n.name.begins_with("mesh_"):
			item["shapes"].append(["mesh", n.transform, (n as MeshInstance3D).mesh.get_faces()])
		elif n is MeshInstance3D:
			item["mesh"] = (n as MeshInstance3D).mesh
	var box: AABB = item["mesh"].get_aabb()
	item["reach"] = box.size.length()
	scene.free()
	_library[prop] = item
	return item


static func get_mesh(prop: String, color: String) -> Mesh:
	var key := [prop, color]
	if not _painted.has(key):
		var mesh: Mesh = get_item(prop)["mesh"].duplicate()
		for i in mesh.get_surface_count():
			var material_name := mesh.surface_get_material(i).resource_name
			if material_name.begins_with("own_"):
				mesh.surface_set_material(i, _borrowed(material_name.trim_prefix("own_")))
				continue
			mesh.surface_set_material(i, SurfaceLibrary.get_material(
				color if material_name == "body" or (material_name == "sandstone" and color == "rock") else material_name))
		_painted[key] = mesh
	return _painted[key]


## Material of a free model of somebody else, with pictures of its own.
static func _borrowed(material_name: String) -> Material:
	var material := ORMMaterial3D.new()
	var picture := func(tag: String) -> Texture2D:
		var path := "res://assets/textures/borrowed/%s_%s.webp" % [material_name, tag]
		return load(path) if ResourceLoader.exists(path) else null
	material.albedo_texture = picture.call("c")
	material.normal_texture = picture.call("n")
	material.normal_enabled = material.normal_texture != null
	material.orm_texture = picture.call("r")
	return material


static func add_shapes(body: PhysicsBody3D, item: Dictionary, xform: Transform3D) -> void:
	for s: Array in item["shapes"]:
		var t: Transform3D = xform * (s[1] as Transform3D)
		var node := CollisionShape3D.new()
		var size := t.basis.get_scale()
		match s[0]:
			"box":
				var box := BoxShape3D.new()
				box.size = size
				node.shape = box
			"cyl":
				var cylinder := CylinderShape3D.new()
				cylinder.radius = size.x * 0.5
				cylinder.height = size.y
				node.shape = cylinder
			"mesh":
				# A copy: packed arrays are shared, and the original serves every other instance.
				var faces: PackedVector3Array = s[2].duplicate()
				for i in faces.size():
					faces[i] = t.basis * faces[i]
				var concave := ConcavePolygonShape3D.new()
				concave.set_faces(faces)
				node.shape = concave
		node.transform = Transform3D(Basis.IDENTITY if s[0] == "mesh" else t.basis.orthonormalized(), t.origin)
		body.add_child(node)
