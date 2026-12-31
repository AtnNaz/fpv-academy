class_name GuideMarker
extends Node3D
## In-world guidance: a glowing gate opening, a target sphere or a ground zone.

const RED := Color(0.95, 0.16, 0.12)
const WHITE := Color(0.95, 0.95, 0.92)

var target := Vector3.ZERO     # what the HUD should point at
var active := false

var _mesh := MeshInstance3D.new()
var _beam := MeshInstance3D.new()
var _material := ShaderMaterial.new()
var _beam_material := ShaderMaterial.new()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for pair: Array in [[_mesh, _material], [_beam, _beam_material]]:
		pair[1].shader = preload("res://shaders/guide.gdshader")
		pair[0].material_override = pair[1]
		pair[0].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pair[0])
	hide()


func clear() -> void:
	active = false
	hide()


func show_gate(type: String, gate: Transform3D, color := RED) -> void:
	var quad := QuadMesh.new()
	quad.size = GateZone.get_size(type)
	_mesh.mesh = quad
	_material.set_shader_parameter("style", 0)
	_begin(GateZone.get_center(type, gate), color)
	global_basis = gate.basis
	_beam.hide()


func show_sphere(center: Vector3, radius: float, ground: float, color := RED) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	_mesh.mesh = sphere
	_material.set_shader_parameter("style", 1)
	_begin(center, color)
	# A thin post down to the ground helps to judge the position in depth.
	var post := CylinderMesh.new()
	post.top_radius = 0.025
	post.bottom_radius = 0.025
	post.height = maxf(center.y - radius - ground, 0.01)
	_beam.mesh = post
	_beam.position = Vector3.DOWN * (radius + post.height * 0.5)
	_beam_material.set_shader_parameter("style", 2)
	_beam.show()


## Ring wall on the ground, for landing.
func show_zone(center: Vector3, radius: float, color := WHITE) -> void:
	var wall := CylinderMesh.new()
	wall.top_radius = radius
	wall.bottom_radius = radius
	wall.height = 0.9
	wall.cap_top = false
	wall.cap_bottom = false
	_mesh.mesh = wall
	_material.set_shader_parameter("style", 2)
	_begin(center + Vector3.UP * 0.45, color)
	_beam.hide()


func _begin(center: Vector3, color: Color) -> void:
	global_transform = Transform3D(Basis.IDENTITY, center)
	target = center
	_material.set_shader_parameter("color", color)
	_beam_material.set_shader_parameter("color", color)
	active = true
	show()
