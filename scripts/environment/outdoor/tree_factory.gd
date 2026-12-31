class_name TreeFactory
extends RefCounted
## Hands out tree meshes with their materials. The shapes come from
## tools/blender/trees.py: two detailed levels per tree, and for the distance a
## single card with a photograph of the tree that turns towards the camera.

enum Kind { OAK, BIRCH, PINE, BUSH, POPLAR, PALM, LINDEN }

const NAMES: Array[String] = ["oak", "birch", "pine", "bush", "poplar", "palm", "linden"]
## Files of the shapes; a linden is an oak with its own colour.
const SHAPES: Array[String] = ["oak", "birch", "pine", "bush", "poplar", "palm", "oak"]
const HEIGHTS := { Kind.OAK: 9.5, Kind.BIRCH: 11.0, Kind.PINE: 14.0, Kind.BUSH: 1.5, Kind.POPLAR: 13.0, Kind.PALM: 8.0, Kind.LINDEN: 9.5 }
const TRUNK_RADII := { Kind.OAK: 0.27, Kind.BIRCH: 0.14, Kind.PINE: 0.22, Kind.BUSH: 0.0, Kind.POPLAR: 0.20, Kind.PALM: 0.16, Kind.LINDEN: 0.27 }
## Leaf colours [dark, light]; a map may replace them, for example for autumn.
const COLORS := {
	Kind.OAK: [Color("1f3a0e"), Color("7c9c3a")], Kind.BIRCH: [Color("34501a"), Color("a3b84c")],
	Kind.PINE: [Color("132a1b"), Color("4f7442")], Kind.BUSH: [Color("243f15"), Color("77983c")],
	Kind.POPLAR: [Color("27451a"), Color("86a544")], Kind.PALM: [Color("24401a"), Color("86a04a")],
	Kind.LINDEN: [Color("3f6a1c"), Color("a4c84a")]}

static var _leaf_materials := {}
static var _far_materials := {}
static var _meshes := {}
static var _tint := {}         # Kind -> [dark, light], replaces COLORS
static var _far_tint := Color.WHITE
static var _snow := 0.0
static var _wind := Vector3.ZERO


static func clear() -> void:
	_leaf_materials.clear()
	_far_materials.clear()
	_meshes.clear()


## Colours for the map about to be built. Empty restores the normal greens.
static func set_season(tint: Dictionary, far_tint := Color.WHITE, snow := 0.0) -> void:
	_snow = snow
	_tint = tint
	_far_tint = far_tint
	clear()


static func set_wind(wind: Vector3) -> void:
	_wind = wind
	for key: Variant in _leaf_materials:
		_leaf_materials[key].set_shader_parameter("wind", wind)


## lod 0 and 1 are real trees, 2 is the distant card. variant: 0 or 1.
static func create(kind: Kind, lod: int, variant: int) -> Mesh:
	var key := [kind, lod, variant % 2]
	if not _meshes.has(key):
		_meshes[key] = _far_card(kind, variant % 2) if lod == 2 else _load(kind, lod, variant % 2)
	return _meshes[key]


static func _load(kind: Kind, lod: int, variant: int) -> Mesh:
	var scene := (load("res://assets/models/trees/%s_%d.glb" % [SHAPES[kind], variant]) as PackedScene).instantiate()
	var source := scene.find_child("*_lod%d" % lod, true, false) as MeshInstance3D
	var mesh: Mesh = source.mesh.duplicate()
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i).resource_name == "bark":
			mesh.surface_set_material(i, SurfaceLibrary.get_material("bark_birch" if kind == Kind.BIRCH else "bark"))
		else:
			mesh.surface_set_material(i, _leaf_material(kind))
	scene.free()
	return mesh


static func _leaf_material(kind: Kind) -> ShaderMaterial:
	if _leaf_materials.has(kind):
		return _leaf_materials[kind]
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/foliage.gdshader")
	m.set_shader_parameter("leaf_tex", load("res://assets/textures/foliage/twig_%s.png" % SHAPES[kind]))
	m.set_shader_parameter("tree_height", HEIGHTS[kind])
	var colors: Array = _tint.get(kind, COLORS[kind])
	m.set_shader_parameter("color_dark", colors[0])
	m.set_shader_parameter("color_light", colors[1])
	m.set_shader_parameter("sway", 0.03 if kind == Kind.BUSH else 0.14)
	m.set_shader_parameter("wind", _wind)
	m.set_shader_parameter("snow", _snow)
	_leaf_materials[kind] = m
	return m


static func _far_card(kind: Kind, variant: int) -> Mesh:
	var span := float(HEIGHTS[kind]) * 1.06
	var quad := QuadMesh.new()
	quad.size = Vector2(span, span)
	quad.center_offset = Vector3(0, span * 0.5 - float(HEIGHTS[kind]) * 0.02, 0)
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/far_tree.gdshader")
	m.set_shader_parameter("photo", load("res://assets/textures/foliage/far_%s_%d.png" % [SHAPES[kind], variant]))
	m.set_shader_parameter("tint", _far_tint)
	m.set_shader_parameter("snow", _snow)
	_far_materials[[kind, variant]] = m
	quad.material = m
	return quad
