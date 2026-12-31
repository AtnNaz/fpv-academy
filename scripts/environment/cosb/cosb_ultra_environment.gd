class_name CosbUltraEnvironment
extends CosbEnvironment
## The school in detail, for powerful computers. Ground, course, gates and every collision
## shape are those of the standard map; only the surfaces and the models of the front, the
## towers and the east side differ. Everything heavy is loaded here by name, when the map
## opens, and nothing of it is kept in a shared store.
## Models and light come from tools/blender/cosb_ultra.py, textures from cosb_ultra_textures.py.

const MODELS := "res://assets/models/cosb_ultra/"
const TEXTURES := "res://assets/textures/cosb_ultra/"
const SHADERS := "res://shaders/ultra/"

## Light of the sky and of the sun that the light maps are multiplied with, by weather.
const LIGHT := {
	"clear": [Color(0.64, 0.73, 0.88), 1.0, Color(1.0, 0.94, 0.84), 1.9],
	"overcast": [Color(0.94, 0.97, 1.0), 1.30, Color(0.88, 0.92, 1.0), 0.55],
	"sunset": [Color(0.66, 0.68, 0.84), 0.80, Color(1.0, 0.74, 0.50), 0.3],
	"mist": [Color(0.90, 0.92, 0.95), 1.1, Color(0.96, 0.95, 0.92), 0.7],
	"night": [Color(0.32, 0.42, 0.72), 0.16, Color(0.62, 0.74, 1.0), 0.0],
}

## Colour, roughness, metal, joints (upright, level), dust.
const CLADDING := {
	"dark": [Color("373a3f"), 0.46, 0.20, Vector2(0.014, 0.010), 0.5],
	"green": [Color("12544f"), 0.42, 0.10, Vector2(0.012, 0.010), 0.4],
	"brown": [Color("74492f"), 0.50, 0.0, Vector2(0.012, 0.012), 0.4],
	"cream": [Color("a7a280"), 0.48, 0.10, Vector2(0.012, 0.010), 0.5],
	"grey": [Color("7b8187"), 0.46, 0.20, Vector2(0.014, 0.010), 0.6],
	"alu": [Color("888b90"), 0.44, 0.40, Vector2.ZERO, 0.35],
	"fin": [Color("73767a"), 0.40, 0.55, Vector2.ZERO, 0.4],
	"gold": [Color("b89e39"), 0.42, 0.25, Vector2.ZERO, 0.25],
	"gold_dark": [Color("63501c"), 0.50, 0.20, Vector2.ZERO, 0.3],
	"pvc": [Color("e6e7e8"), 0.30, 0.0, Vector2.ZERO, 0.25],
	"steel": [Color("b4b7ba"), 0.24, 1.0, Vector2.ZERO, 0.1],
	"soffit": [Color("43464b"), 0.50, 0.15, Vector2(0.010, 0.010), 0.1],
	"letters": [Color("eceef0"), 0.40, 0.0, Vector2.ZERO, 0.1],
	"door": [Color("8f9397"), 0.38, 0.55, Vector2.ZERO, 0.25],
	"grille": [Color("8e9092"), 0.60, 0.1, Vector2.ZERO, 0.3],
	"black": [Color("1c1d1f"), 0.45, 0.0, Vector2.ZERO, 0.2],
	"white": [Color("dcdcda"), 0.45, 0.0, Vector2.ZERO, 0.4],
	"skylight": [Color("8fb0b4"), 0.12, 0.35, Vector2.ZERO, 0.4],
	"roof": [Color("9b9890"), 0.90, 0.0, Vector2.ZERO, 0.6],
	"sedum": [Color("66613a"), 0.95, 0.0, Vector2.ZERO, 0.0],
}

var _lit: Array[ShaderMaterial] = []       # follow the light of the weather
var _panes: Array[ShaderMaterial] = []
var _lamps := {}                            # material -> brightness at night
var _probes: Array[ReflectionProbe] = []


func _init() -> void:
	props = CosbUltraProps.new()


func _build_structures() -> void:
	var own := props as CosbUltraProps
	own.visuals = {"cosb_front": null, "cosb_bay": _load_bay()}
	own.replacements = {"granite": _yard(3, "granite", 2.0, 1.35)}
	super()
	_add_front()
	_add_grass()
	_add_probes()


## The usual ground with other surfaces.
func _ground() -> void:
	SurfaceLibrary.replacements = {
		"paver": _yard(0, "paver", 2.0, 0.82),
		"screed": _yard(1, "drive", 4.0, 0.70),
		"concrete": _yard(2, "drive", 4.0, 1.0),
		"steel_dark": _yard(4, "drive", 4.0),
	}
	super()
	SurfaceLibrary.replacements = {}


func _buildings() -> void:
	SurfaceLibrary.replacements = {"panel_dark": _clad("dark", false, true), "granite": _yard(3, "granite", 2.0, 1.35)}
	super()
	SurfaceLibrary.replacements = {}


func _load_mesh(file: String) -> ArrayMesh:
	var scene := (load(MODELS + file) as PackedScene).instantiate()
	var mesh: ArrayMesh = (scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.duplicate()
	scene.free()
	return mesh


func _load_bay() -> Mesh:
	var mesh := _load_mesh("bay.glb")
	for i in mesh.get_surface_count():
		mesh.surface_set_material(i, _get_facade(mesh.surface_get_material(i).resource_name, false))
	return mesh


func _add_front() -> void:
	var scene := (load(MODELS + "front.glb") as PackedScene).instantiate()
	add_child(scene)
	for node: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		for i in node.mesh.get_surface_count():
			node.set_surface_override_material(i, _get_facade(node.mesh.surface_get_material(i).resource_name, true))


var _facade := {}


func _get_facade(material_name: String, baked: bool) -> Material:
	var key := [material_name, baked]
	if not _facade.has(key):
		match material_name:
			"pane": _facade[key] = _glass()
			"granite": _facade[key] = _yard(3, "granite", 2.0, 1.35, baked)
			"lamp": _facade[key] = _lamp()
			_: _facade[key] = _clad(material_name, baked)
	return _facade[key]


func _shader(file: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = load(SHADERS + file + ".gdshader")
	material.set_shader_parameter("noise_tex", SurfaceLibrary.get_noise())
	return material


func _clad(material_name: String, baked: bool, metres := false) -> ShaderMaterial:
	var d: Array = CLADDING[material_name]
	var material := _shader("cladding")
	material.set_shader_parameter("color", d[0])
	material.set_shader_parameter("rough", d[1])
	material.set_shader_parameter("metal", d[2])
	material.set_shader_parameter("joint", d[3])
	material.set_shader_parameter("dust", d[4])
	material.set_shader_parameter("metres", metres)
	if material_name == "brown":
		material.set_shader_parameter("printed", true)
		material.set_shader_parameter("print_c", load(TEXTURES + "laminate_c.webp"))
	material.set_shader_parameter("planted", 1.0 if material_name == "sedum" else 0.0)
	if material_name == "letters":
		_lamps[material] = 0.35
	_set_light(material, baked)
	return material


func _set_light(material: ShaderMaterial, baked: bool) -> void:
	material.set_shader_parameter("baked", baked)
	if baked:
		material.set_shader_parameter("light_sky", load(MODELS + "light_sky.webp"))
		material.set_shader_parameter("light_sun", load(MODELS + "light_sun.webp"))
	_lit.append(material)


func _yard(kind: int, texture: String, metres: float, tone := 1.0, baked := false) -> ShaderMaterial:
	var material := _shader("yard")
	material.set_shader_parameter("kind", kind)
	material.set_shader_parameter("tone", tone)
	material.set_shader_parameter("metres", metres)
	for part: String in ["c", "n", "r"]:
		material.set_shader_parameter("surface_" + part, load(TEXTURES + "%s_%s.webp" % [texture, part]))
	material.set_shader_parameter("yard_sky", load(MODELS + "yard_sky.webp"))
	material.set_shader_parameter("yard_sun", load(MODELS + "yard_sun.webp"))
	_set_light(material, baked)
	return material


func _glass() -> ShaderMaterial:
	var material := _shader("pane")
	_panes.append(material)
	return material


## Lights in the ceiling of the entrance and on the towers.
func _lamp() -> ShaderMaterial:
	var material := _clad("white", false)
	_lamps[material] = 5.0
	return material


## The strip of lawn along the east wall and a few weeds where the kerb meets the drive.
## Only to look at: it lies flat on the paving, whose collision stays as it is.
func _add_grass() -> void:
	var material := _shader("blades")
	var soil := StandardMaterial3D.new()
	soil.albedo_color = Color("3d4522")
	soil.roughness = 1.0
	soil.metallic_specular = 0.2
	var strip := Rect2(31.95, back(55.0), 2.35, 41.6)
	var kit := MeshKit.new()
	kit.box(soil, at(strip.get_center().x, 0.10, strip.get_center().y), Vector3(strip.size.x, 0.07, strip.size.y), 0.02)
	kit.attach(self)
	var rng := RandomNumberGenerator.new()
	rng.seed = 59
	var tuft := _make_tuft(material, rng)
	const LENGTH := 5.2
	for k in roundi(strip.size.y / LENGTH):
		var places: Array[Transform3D] = []
		for i in int(LENGTH * strip.size.x * 230.0):
			var p := Vector3(rng.randf_range(0.04, strip.size.x - 0.04), 0.13, rng.randf_range(0.0, LENGTH))
			places.append(_tuft_at(p, rng.randf_range(0.75, 1.25), rng))
		_plant(tuft, places, Vector3(strip.position.x, 0, strip.position.y + k * LENGTH), 70.0)
	var weeds: Array[Transform3D] = []
	for i in 90:
		# In small groups at the joints between the stones.
		var x := roundf(rng.randf_range(-29.0, 32.0)) + 0.5
		for j in rng.randi_range(2, 9):
			weeds.append(_tuft_at(Vector3(x + rng.randfn(0.0, 0.05), 0.06, back(-20.23) + rng.randf() * 0.02), rng.randf_range(0.35, 1.0), rng))
	for i in 60:
		var z := roundf(rng.randf_range(back(58.0), back(-15.0))) + 0.5
		for j in rng.randi_range(2, 8):
			weeds.append(_tuft_at(Vector3(37.23 + rng.randf() * 0.02, 0.06, z + rng.randfn(0.0, 0.05)), rng.randf_range(0.35, 0.9), rng))
	_plant(tuft, weeds, Vector3.ZERO, 0.0)


static func _tuft_at(p: Vector3, size: float, rng: RandomNumberGenerator) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * size), p)


func _plant(mesh: Mesh, places: Array[Transform3D], origin: Vector3, reach: float) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = places.size()
	for i in places.size():
		multimesh.set_instance_transform(i, places[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.position = origin
	instance.visibility_range_end = reach
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## Nine bent blades, up to 9 cm high.
static func _make_tuft(material: Material, rng: RandomNumberGenerator) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var side := Vector3.RIGHT.rotated(Vector3.UP, rng.randf() * TAU)
		var lean := side.cross(Vector3.UP).rotated(Vector3.UP, rng.randf_range(-0.6, 0.6)) * rng.randf_range(0.01, 0.045)
		var root := Vector3(rng.randf_range(-0.05, 0.05), 0, rng.randf_range(-0.05, 0.05))
		var height := rng.randf_range(0.045, 0.09)
		var normal := side.cross(Vector3.UP)
		var points: Array[Vector3] = [root - side * 0.0028, root + side * 0.0028,
			root + lean * 0.35 + Vector3.UP * height * 0.55 - side * 0.0024, root + lean * 0.35 + Vector3.UP * height * 0.55 + side * 0.0024,
			root + lean + Vector3.UP * height]
		var tint := rng.randf()
		for index: int in [0, 1, 2, 2, 1, 3, 2, 3, 4]:
			tool.set_normal(normal)
			tool.set_uv(Vector2(tint, [0.0, 0.0, 0.55, 0.55, 1.0][index]))
			tool.add_vertex(points[index])
	tool.set_material(material)
	return tool.commit()


## What the panes, sheets and polished stones reflect: the school's own yard.
func _add_probes() -> void:
	for p: Array in [[Vector3(0, 9, 100), Vector3(100, 26, 44), Vector3(0, -4.5, 2)], [Vector3(41, 9, 50), Vector3(26, 26, 100), Vector3(1, -5, 0)],
			[Vector3(0.4, 4.3, 88), Vector3(9.4, 8.4, 11.6), Vector3(-1.2, -1.6, 1.5)]]:
		var probe := ReflectionProbe.new()
		probe.position = p[0]
		probe.size = p[1]
		probe.origin_offset = p[2]
		probe.max_distance = 220.0
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.enable_shadows = true
		probe.box_projection = p[1].x < 20.0   # under the canopy
		add_child(probe)
		_probes.append(probe)


func build(map_data: Dictionary) -> void:
	super(map_data)
	# The colours of the photographs: calmer than on the painted maps.
	var look: Environment = sky._environment
	look.adjustment_saturation = 1.02
	look.adjustment_contrast = 1.10
	# Fine shadows near the eye, for blades, frames and sills.
	sky._sun.directional_shadow_split_1 = 0.055
	sky._sun.directional_shadow_split_2 = 0.16
	sky._sun.directional_shadow_split_3 = 0.42


func apply_weather(id: String) -> void:
	super(id)
	if id == "overcast":
		sky._environment.tonemap_exposure *= 1.12
	_apply_light(id)


## "sun": part of the light thrown back by the yard, for a sun that stands elsewhere than in the light map.
func _apply_light(id: String, sun := 1.0) -> void:
	var light: Array = LIGHT.get(id, LIGHT["clear"])
	for material in _lit:
		material.set_shader_parameter("sky_color", _vector(light[0]) * float(light[1]))
		material.set_shader_parameter("sun_color", _vector(light[2]) * float(light[3]) * sun / PI)
	for material in _panes:
		material.set_shader_parameter("night", 1.0 if _is_night else 0.0)
		material.set_shader_parameter("daylight", 0.0 if _is_night else (0.75 if id in ["overcast", "mist"] else 1.0))
	for material: ShaderMaterial in _lamps:
		material.set_shader_parameter("glow", _lamps[material] if _is_night else 0.0)
	# Moving a probe a little makes it look again.
	for probe in _probes:
		probe.origin_offset.x += 0.001


static func _vector(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)
