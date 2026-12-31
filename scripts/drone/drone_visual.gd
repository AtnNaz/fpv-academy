class_name DroneVisual
extends Node3D
## Model of the quad. Purely cosmetic: it follows the body's interpolated
## transform every rendered frame and spins the propellers from simulated RPM.
##
## Frames and propellers come from tools/blender/drones.py. All are modelled at
## the size of a 5-inch quad and scaled to the real arm length here.

const LAYER := 2   # render layer, so the FPV camera can leave the model out
const REFERENCE_ARM := 0.11
const PROPELLER_HEIGHT := 0.0135
const PROPELLER_RADIUS := 0.0645
const MODELS := "res://assets/models/drones/"

## Material names in the Blender files -> SurfaceLibrary, "%s" is the accent colour.
const MATERIALS := {"carbon": "carbon", "accent": "plastic_%s", "metal_accent": "motor_%s", "black": "plastic_black",
	"rubber": "rubber", "steel": "steel", "copper": "copper", "pcb": "pcb", "gold": "gold", "label": "paint_white",
	"battery": "battery_wrap", "wire_red": "wire_red", "lens": "lens", "led": "led_red",
	"neon": "neon_white", "tank": "tank", "white": "plastic_white"}

static var _meshes := {}
static var _blade_materials := {}

var drone: Drone
## Larger than life, for demonstrations seen from a distance.
var magnify := 1.0
## Speed of the propellers in the picture; 0 while a replay stands still.
var pace := 1.0

var _propellers: Array[Node3D] = []
var _blur_discs: Array[MeshInstance3D] = []
var _blur_materials: Array[StandardMaterial3D] = []
var _size := 1.0
var _parts: Node3D


static func clear() -> void:
	_meshes.clear()
	_blade_materials.clear()


func setup(target: Drone) -> void:
	drone = target
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	rebuild(DroneLibrary.get_frame("freestyle_x"))


## frame: entry of frames.json; accent: a colour from SurfaceLibrary; blades: 2..4;
## look: colours and parts chosen by the user (body, prop, prop_rear, led, equipment).
func rebuild(frame: Dictionary, accent := "red", blades := 3, look := {}) -> void:
	if _parts != null:
		_parts.queue_free()
	_parts = Node3D.new()
	add_child(_parts)
	_propellers.clear()
	_blur_discs.clear()
	_blur_materials.clear()
	_size = drone.config.arm_length / REFERENCE_ARM

	var body := MeshInstance3D.new()
	body.mesh = get_frame_mesh(frame["model"])
	for i in body.mesh.get_surface_count():
		var slot := body.mesh.surface_get_material(i).resource_name
		var wanted: String = MATERIALS.get(slot, "plastic_black")
		if look.get("body", "carbon") != "carbon" and slot in (["carbon", "white"] if frame["model"] == "folding" else ["carbon"]):
			wanted = "plastic_" + look["body"]
		elif slot in ["led", "neon"] and look.has("led"):
			wanted = "led_" + look["led"]
		body.set_surface_override_material(i, SurfaceLibrary.get_material(wanted % accent if "%s" in wanted else wanted))
	_parts.add_child(body)
	var front: String = look.get("prop", "") if look.get("prop", "") != "" else accent
	var rear: String = look.get("prop_rear", "") if look.get("prop_rear", "") != "" else front
	for i in 4:   # motors 0 and 1 are in front
		_add_propeller(i, blades, front if i < 2 else rear)
	if not look.get("equipment", []).is_empty():
		_add_equipment(look, accent, body.mesh.get_aabb())
	_set_layers(_parts)


func _process(delta: float) -> void:
	if drone == null:
		return
	global_transform = drone.get_global_transform_interpolated() * Transform3D(Basis.from_scale(Vector3.ONE * _size * magnify))
	for i in 4:
		var motor := drone.model.motors[i]
		# Real propellers turn several times per frame; the visible angle is
		# limited so they do not appear to stand still, and a blur disc fades in.
		var turn := minf(motor.get_rps() * TAU * delta, 1.9) * minf(pace, 1.0)
		_propellers[i].rotate_y(turn * motor.spin)
		var blur := smoothstep(0.04, 0.2, motor.speed)
		_blur_materials[i].albedo_color.a = blur * 0.30
		_blur_discs[i].visible = blur > 0.01


static func get_frame_mesh(model: String) -> Mesh:
	if not _meshes.has(model):
		var scene := (load(MODELS + model + ".glb") as PackedScene).instantiate()
		_meshes[model] = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh
		scene.free()
	return _meshes[model]


func _add_propeller(index: int, blades: int, accent: String) -> void:
	var motor := drone.model.motors[index]
	var hub := Node3D.new()
	hub.position = motor.position / _size + Vector3.UP * PROPELLER_HEIGHT
	_parts.add_child(hub)
	_propellers.append(hub)
	var color := (SurfaceLibrary.DEFINITIONS["plastic_" + accent][1] as Color)
	if accent == "black":
		color = Color(0.30, 0.31, 0.33)
	if not _blade_materials.has(accent):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(color, 0.88)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.2
		_blade_materials[accent] = m
	var blade := MeshInstance3D.new()
	blade.mesh = get_frame_mesh("prop%d_%s" % [blades, "ccw" if motor.spin > 0.0 else "cw"])
	blade.material_override = _blade_materials[accent]
	hub.add_child(blade)

	var blur := StandardMaterial3D.new()
	blur.albedo_color = Color(color.r, color.g, color.b, 0.0)
	blur.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blur.cull_mode = BaseMaterial3D.CULL_DISABLED
	blur.roughness = 0.4
	_blur_materials.append(blur)
	var disc := MeshKit.new()
	disc.lathe(blur, Transform3D.IDENTITY, PackedVector2Array([Vector2(PROPELLER_RADIUS, 0), Vector2(0.008, 0.0004)]), 40)
	var instance := MeshInstance3D.new()
	instance.mesh = disc.build_mesh()
	instance.position = hub.position
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parts.add_child(instance)
	_blur_discs.append(instance)


## Parts of a design. They keep their real size, whatever the size of the frame.
func _add_equipment(look: Dictionary, accent: String, frame: AABB) -> void:
	var kit := MeshKit.new()
	var real := 1.0 / _size          # metres in the scaled model
	var top := frame.end.y
	var low := frame.position.y
	var black := SurfaceLibrary.get_material("plastic_black")
	var steel := SurfaceLibrary.get_material("steel_dark")
	var color := SurfaceLibrary.get_material("plastic_" + accent)
	var lens := SurfaceLibrary.get_material("lens")
	var at := func(x: float, y: float, z: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(x, y, z))
	for part: String in look["equipment"]:
		match part:
			"action_cam":
				var c := Vector3(0, top + 0.021 * real, frame.position.z * 0.35)
				kit.box(black, at.call(c.x, (top + frame.end.y * 0.35) * 0.5, c.z), Vector3(0.022 * real, top - frame.end.y * 0.35, 0.02 * real), 0.0)
				kit.box(color, at.call(c.x, top + 0.002 * real, c.z), Vector3(0.05, 0.006, 0.034) * real, 0.002 * real)
				kit.box(black, at.call(c.x, c.y + 0.003 * real, c.z), Vector3(0.055, 0.036, 0.028) * real, 0.003 * real)
				kit.lathe(lens, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), c + Vector3(0.013, 0.008, -0.014) * real),
					_scaled([Vector2(0.010, 0), Vector2(0.010, 0.005), Vector2(0.0, 0.006)], real), 20)
			"gps":
				var z := frame.end.z * 0.5
				kit.rod(steel, Vector3(0, top * 0.6, z), Vector3(0, top + 0.035 * real, z), 0.002 * real, 8)
				kit.lathe(black, at.call(0, top + 0.035 * real, z), _scaled([Vector2(0.013, 0), Vector2(0.013, 0.007),
					Vector2(0.0, 0.009)], real), 20)
			"antenna":
				for side: float in [-1.0, 1.0]:
					var root := Vector3(side * 0.008 * real, top * 0.4, frame.end.z * 0.7)
					var tip := root + Vector3(side * 0.03, 0.055, 0.025) * real
					kit.rod(black, root, tip, 0.0013 * real, 6)
					kit.rod(color, tip, tip + (tip - root).normalized() * 0.016 * real, 0.003 * real, 8)
			"legs":
				for m in drone.model.motors:
					var foot := m.position / _size * 0.86
					kit.rod(black, Vector3(foot.x, 0, foot.z), Vector3(foot.x * 1.12, low - 0.03 * real, foot.z * 1.12), 0.0025 * real, 8)
					kit.rod(color, Vector3(foot.x * 1.12, low - 0.03 * real, foot.z * 1.12), Vector3(foot.x * 1.12, low - 0.035 * real, foot.z * 1.12), 0.005 * real, 10)
			"led_strip":
				var glow := SurfaceLibrary.get_material("led_" + str(look.get("led", "red")))
				for m in drone.model.motors:
					var end := m.position / _size
					for k: float in [0.42, 0.55, 0.68]:
						kit.box(glow, Transform3D(Basis(Vector3.UP, atan2(end.x, end.z)), Vector3(end.x * k, minf(low * 0.2, -0.004) - 0.002, end.z * k)),
							Vector3(0.006, 0.0025, 0.009), 0.0005)
			"thermal_cam":
				var c := Vector3(0, low - 0.026 * real, frame.position.z * 0.45)
				kit.rod(steel, Vector3(0, low * 0.5, c.z), c, 0.004 * real, 8)
				kit.box(black, Transform3D(Basis.IDENTITY, c), Vector3(0.05, 0.042, 0.045) * real, 0.005 * real)
				for side: float in [-1.0, 1.0]:
					kit.lathe(lens, Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), c + Vector3(side * 0.011, 0, -0.0225) * real),
						_scaled([Vector2(0.008, 0), Vector2(0.008, 0.005), Vector2(0.0, 0.006)], real), 18)
			"parcel":
				var c := Vector3(0, low - 0.048 * real, 0.01 * real)
				kit.box(SurfaceLibrary.get_material("cardboard"), Transform3D(Basis.IDENTITY, c), Vector3(0.12, 0.085, 0.12) * real, 0.002 * real)
				kit.box(color, Transform3D(Basis.IDENTITY, c), Vector3(0.022, 0.087, 0.122) * real, 0.0)
				kit.rod(steel, Vector3(0, low * 0.4, 0), Vector3(0, low - 0.006 * real, 0), 0.004 * real, 8)
	var instance := MeshInstance3D.new()
	instance.mesh = kit.build_mesh()
	_parts.add_child(instance)


static func _scaled(profile: Array, factor: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for p: Vector2 in profile:
		points.append(p * factor)
	return points


func _set_layers(node: Node) -> void:
	if node is VisualInstance3D:
		node.layers = LAYER
	for child in node.get_children():
		_set_layers(child)
