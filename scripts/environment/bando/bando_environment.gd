class_name BandoEnvironment
extends OutdoorEnvironment
## The abandoned works. Buildings, rubble and their light come from
## tools/blender/bando.py; this script gives them their surfaces, plants and glass.

const MODEL := "res://assets/models/bando/bando.glb"
const TEXTURES := "res://assets/textures/worn/"
const LIGHT_SIZE := 180.0        # the ground's light map, see bando.py
## Material in the model -> [texture, metres per repeat, tint].
const SURFACES := {
	"concrete": ["concrete_old", 4.0, Color.WHITE], "floor": ["concrete_floor", 4.0, Color.WHITE],
	"brick": ["brick_old", 2.0, Color.WHITE], "plaster": ["plaster_peel", 4.0, Color.WHITE],
	"sheet": ["corrugated", 2.0, Color.WHITE], "rust": ["rust", 2.0, Color.WHITE], "wood": ["wood_old", 2.0, Color.WHITE],
	"asphalt": ["asphalt_old", 4.0, Color.WHITE], "dirt": ["ground_dirt", 4.0, Color.WHITE],
	"white": ["paint_chipped", 2.0, Color("f0ece2")], "orange": ["paint_chipped", 2.0, Color("b8573a")],
	"yellow": ["paint_chipped", 2.0, Color("cf9a36")], "blue": ["paint_chipped", 2.0, Color("4d7ba6")],
	"green": ["paint_chipped", 2.0, Color("5f8a6c")], "dark": ["rust", 2.0, Color("4a4744")], "rubber": ["rust", 1.0, Color("6a6460")]}
## Light of the sky compared with a clear day, for which it was worked out.
const SKY_LIGHT := {"clear": Color(0.62, 0.62, 0.62), "overcast": Color(0.60, 0.62, 0.65), "sunset": Color(0.54, 0.42, 0.36),
	"mist": Color(0.66, 0.68, 0.70), "night": Color(0.035, 0.05, 0.10)}
const DETAIL_REACH: Array[float] = [55.0, 80.0, 130.0, 190.0, 300.0]
const WEED_REACH: Array[float] = [26.0, 45.0, 75.0, 110.0, 160.0]

var panes: Array[GlassPane] = []
var _materials := {}
var _lit: Array[ShaderMaterial] = []      # everything that uses the stored light
var _details: Array[GeometryInstance3D] = []
var _weeds: Array[GeometryInstance3D] = []


func _build_structures() -> void:
	var extra := SaveManager.load_json("res://data/maps/detail/bando.json")
	var yard_light := load("res://assets/models/bando/yard_light.webp") as Texture2D
	var ground := terrain.ground_material
	for part: String in ["moss", "dirt"]:
		ground.set_shader_parameter(part + "_c", load(TEXTURES + "ground_%s_c.webp" % part))
		ground.set_shader_parameter(part + "_n", load(TEXTURES + "ground_%s_n.webp" % part))
	ground.set_shader_parameter("light_tex", yard_light)
	ground.set_shader_parameter("light_size", LIGHT_SIZE)
	_lit.append(ground)
	_build_model()
	_plant(extra.get("plants", []), yard_light)
	for p: Array in extra.get("panes", []):
		var pane := GlassPane.new()
		pane.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(p[3])), Vector3(p[0], p[2], -p[1]))
		add_child(pane)
		pane.setup(Vector2(p[4], p[5]), panes.size())
		panes.append(pane)
	for v: Array in [["truck", 21.0, 48.5, 98.0], ["car", -14.0, 57.5, 96.0], ["van", 45.0, 52.0, 8.0], ["car", 18.0, 25.0, 140.0], ["tractor", -24.0, -4.0, 30.0]]:
		props.put_at(v[0], ground_at(v[1], v[2]), v[3], "rust")


func ground_at(x: float, z: float) -> Vector3:
	return Vector3(x, get_ground_height(x, z), z)


func _build_model() -> void:
	var scene := (load(MODEL) as PackedScene).instantiate() as Node3D
	var body := StaticBody3D.new()
	add_child(body)
	for node: Node in scene.find_children("*", "Node3D", true, false):
		var n := node as Node3D
		if n.name.begins_with("box_"):
			var box := BoxShape3D.new()
			box.size = n.transform.basis.get_scale()
			_add_shape(body, box, Transform3D(n.transform.basis.orthonormalized(), n.transform.origin))
		elif n is MeshInstance3D:
			var instance := n as MeshInstance3D
			var mesh := instance.mesh
			for i in mesh.get_surface_count():
				instance.set_surface_override_material(i, _surface(mesh.surface_get_material(i).resource_name))
			if n.name.begins_with("detail"):
				_details.append(instance)
			if not n.name.begins_with("soft"):
				_add_shape(body, _solid_part(mesh), n.transform)
	add_child(scene)


func _add_shape(body: StaticBody3D, shape: Shape3D, at_place: Transform3D) -> void:
	if shape == null:
		return
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = at_place
	body.add_child(node)


## All but the splinters of glass.
func _solid_part(mesh: Mesh) -> Shape3D:
	var part := ArrayMesh.new()
	for i in mesh.get_surface_count():
		if mesh.surface_get_material(i).resource_name != "glass":
			var arrays := mesh.surface_get_arrays(i)
			var bare := []
			bare.resize(Mesh.ARRAY_MAX)
			bare[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
			bare[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX]
			part.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bare)
	return part.create_trimesh_shape() if part.get_surface_count() > 0 else null


func _surface(surface: String) -> Material:
	if _materials.has(surface):
		return _materials[surface]
	var material: Material
	if surface == "glass":
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.42, 0.50, 0.48, 0.42)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		glass.roughness = 0.25
		material = glass
	else:
		var look: Array = SURFACES[surface]
		var worn := ShaderMaterial.new()
		worn.shader = preload("res://shaders/worn.gdshader")
		for map: Array in [["color_tex", "c"], ["normal_tex", "n"], ["rough_tex", "r"]]:
			worn.set_shader_parameter(map[0], load(TEXTURES + "%s_%s.webp" % [look[0], map[1]]))
		worn.set_shader_parameter("light_tex", load("res://assets/models/bando/light.webp"))
		worn.set_shader_parameter("noise_tex", SurfaceLibrary.get_noise())
		worn.set_shader_parameter("metres", look[1])
		worn.set_shader_parameter("tint", look[2])
		_lit.append(worn)
		material = worn
	_materials[surface] = material
	return material


# --- plants ------------------------------------------------------------------------

## plants: [[kind, x, north, height, turn, size], ...]
func _plant(plants: Array, yard_light: Texture2D) -> void:
	var meshes: Array[ArrayMesh] = [_cards(0, 3, Vector2(0.95, 0.85)), _cards(1, 3, Vector2(1.0, 0.85)), _ivy(), _bush()]
	var materials: Array[ShaderMaterial] = []
	for hanging: float in [0.0, 1.0]:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/weeds.gdshader")
		m.set_shader_parameter("picture", load(TEXTURES + "weeds.png"))
		m.set_shader_parameter("light_tex", yard_light)
		m.set_shader_parameter("light_size", LIGHT_SIZE)
		m.set_shader_parameter("hanging", hanging)
		materials.append(m)
		_lit.append(m)
	var groups := {}
	for p: Array in plants:
		var kind := int(p[0])
		var place := Vector3(p[1], p[3], -p[2])
		if absf(place.y) < 0.01:
			place.y = get_ground_height(place.x, place.z) - 0.03
		var key := [kind, Vector2i((Vector2(place.x, place.z) / 24.0).floor())]
		if not groups.has(key):
			groups[key] = []
		# Turn counts clockwise from north, seen from above.
		groups[key].append(Transform3D(Basis(Vector3.UP, -deg_to_rad(p[4])).scaled(Vector3.ONE * float(p[5])), place))
	for key: Array in groups:
		var transforms: Array = groups[key]
		var center := Vector3.ZERO
		for t: Transform3D in transforms:
			center += t.origin / transforms.size()
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = meshes[key[0]]
		many.instance_count = transforms.size()
		for i in transforms.size():
			many.set_instance_transform(i, Transform3D(transforms[i].basis, transforms[i].origin - center))
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = many
		instance.material_override = materials[1 if key[0] == 2 else 0]
		instance.position = center
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key[0] >= 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		instance.set_meta("reach", 2.2 if key[0] >= 2 else 1.0)
		add_child(instance)
		_weeds.append(instance)


static func _quad(tool: SurfaceTool, quarter: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, low := 0.0, high := 1.0) -> void:
	var o := Vector2(quarter % 2, quarter / 2) * 0.5
	for v: Array in [[a, Vector2(0, 0.5), low], [b, Vector2(0.5, 0.5), low], [c, Vector2(0.5, 0), high], [a, Vector2(0, 0.5), low], [c, Vector2(0.5, 0), high], [d, Vector2(0, 0), high]]:
		tool.set_normal(normal)
		tool.set_uv(o + v[1])
		tool.set_uv2(Vector2(0, v[2]))
		tool.add_vertex(v[0])


static func _cards(quarter: int, count: int, size: Vector2) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in count:
		var side := Vector3.RIGHT.rotated(Vector3.UP, PI * i / count + 0.2) * size.x * 0.5
		var up := Vector3.UP * size.y
		# Lit like the ground it grows from.
		_quad(tool, quarter, -side, side, side + up, -side + up, (Vector3.UP * 3.0 + side.cross(Vector3.UP)).normalized())
	return tool.commit()


## Hangs on a wall that faces -Z here.
static func _ivy() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.95
	for layer: float in [0.03, 0.10]:
		_quad(tool, 2, Vector3(w, -w, -layer), Vector3(-w, -w, -layer - 0.03), Vector3(-w, w, -layer), Vector3(w, w, -layer - 0.05), Vector3(0, 0.25, -1).normalized())
	return tool.commit()


static func _bush() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 13:
		var a := TAU * i / 13.0 + rng.randf() * 0.4
		var out := Vector3(cos(a), 0, sin(a))
		var side := out.cross(Vector3.UP).rotated(out, rng.randf_range(-0.4, 0.4)) * rng.randf_range(0.7, 1.0)
		var lean := (Vector3.UP * rng.randf_range(0.9, 1.6) + out * rng.randf_range(0.2, 0.9))
		var foot := out * rng.randf_range(0.0, 0.35) - Vector3.UP * 0.08
		_quad(tool, 3, foot - side, foot + side, foot + side + lean, foot - side + lean, (Vector3.UP + out * 0.8).normalized())
	return tool.commit()


# --- settings -----------------------------------------------------------------------

func apply_quality(quality: int) -> void:
	super(quality)
	for node in _details:
		node.visibility_range_end = GraphicsQuality.pick(DETAIL_REACH, quality)
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if quality >= 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for node in _weeds:
		node.visibility_range_end = float(GraphicsQuality.pick(WEED_REACH, quality)) * float(node.get_meta("reach"))


func apply_weather(id: String) -> void:
	super(id)
	var tone: Color = SKY_LIGHT.get(id, Color.WHITE)
	for material in _lit:
		material.set_shader_parameter("sky_light", Vector3(tone.r, tone.g, tone.b))


func set_visual_wind(wind: Vector3) -> void:
	super(wind)
	for material in _lit:
		if material.shader == preload("res://shaders/weeds.gdshader"):
			material.set_shader_parameter("wind", wind)
