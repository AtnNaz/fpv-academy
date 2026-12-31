class_name MotionEffect
extends CanvasLayer
## Speed blur at the edge of the FPV picture. Skipped entirely when not visible.

var drone: Drone
var camera: CameraManager
var _rect := ColorRect.new()
var _material := ShaderMaterial.new()


func _ready() -> void:
	layer = 0
	_material.shader = preload("res://shaders/motion.gdshader")
	_rect.material = _material
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)


func _process(_delta: float) -> void:
	var amount: float = SettingsManager.get_value("motion_effects")
	var strength := amount * smoothstep(6.0, 35.0, drone.get_speed()) * 0.11
	_rect.visible = strength > 0.002 and camera.view == CameraManager.View.FPV \
		and SettingsManager.get_value("graphics_quality") > 0
	if _rect.visible:
		_material.set_shader_parameter("strength", strength)
