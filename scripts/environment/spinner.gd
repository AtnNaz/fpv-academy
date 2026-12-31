class_name Spinner
extends AnimatableBody3D
## A solid rotor, for example of a windmill. Turns about its own Z axis.

var speed := 1.0               # radians per second
var _rest := Transform3D.IDENTITY
var _angle := 0.0


func setup(prop: String, at: Transform3D, turning: float, color := "") -> void:
	speed = turning
	_rest = at
	collision_layer = Mover.LAYER
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	var skin := MeshInstance3D.new()
	skin.mesh = PropBatch.get_mesh(prop, color)
	add_child(skin)
	PropBatch.add_shapes(self, PropBatch.get_item(prop), Transform3D.IDENTITY)
	transform = at


func _physics_process(delta: float) -> void:
	_angle = fposmod(_angle + speed * delta, TAU)
	transform = _rest * Transform3D(Basis(Vector3.BACK, _angle), Vector3.ZERO)
