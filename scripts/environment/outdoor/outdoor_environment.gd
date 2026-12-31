class_name OutdoorEnvironment
extends SimEnvironment
## Terrain, sky, plants and gates shared by all outdoor maps. A map only adds its
## own objects in _build_structures(). Looks come from the map file: theme, shape,
## vegetation, season, sky and water_level.

const AUTUMN := {TreeFactory.Kind.OAK: [Color("6e2f12"), Color("d98a2b")], TreeFactory.Kind.BIRCH: [Color("9a6a14"), Color("f0c53a")],
	TreeFactory.Kind.POPLAR: [Color("8a5a16"), Color("e6b13c")], TreeFactory.Kind.BUSH: [Color("5a2a14"), Color("b8642c")]}

## Per quality level, starting with very low.
const VEGETATION_DETAIL: Array[float] = [0.28, 0.45, 0.7, 1.0, 1.35]

var terrain := OutdoorTerrain.new()
var vegetation := OutdoorVegetation.new()
var sky := OutdoorSky.new()
var props := PropBatch.new()

var _flakes: GPUParticles3D
var _night_lights: Array[Light3D] = []


func build(map_data: Dictionary) -> void:
	data = map_data
	# Nothing here moves, so interpolation would only cost time.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var leaves := {}
	for kind: String in data.get("leaf_colors", {}):
		var pair: Array = data["leaf_colors"][kind]
		leaves[TreeFactory.NAMES.find(kind)] = [Color(pair[0]), Color(pair[1])]
	match data.get("theme", "meadow"):
		"snow": TreeFactory.set_season({}, Color.WHITE, 1.0)
		"desert": TreeFactory.set_season({TreeFactory.Kind.BUSH: [Color("5a5a34"), Color("a3a068")]})
		"ruins": TreeFactory.set_season(leaves, Color(0.62, 0.66, 0.52))
		"autumn": TreeFactory.set_season(AUTUMN, Color(1.5, 0.95, 0.6))
		_: TreeFactory.set_season(leaves)
	add_child(terrain)
	terrain.build(data)
	_build_structures()
	props.commit(self)
	for b: Dictionary in data.get("birds", []):
		var flock := Birds.new()
		add_child(flock)
		flock.setup(Vector3(b["at"][0], b["at"][1], b["at"][2]), b["radius"], b["count"], Color(b.get("color", "2b2b30")), int(b["at"][0]))
	_build_default_gates()
	add_child(vegetation)
	vegetation.build(terrain, data)
	add_child(sky)
	for key: String in data.get("sky", {}):
		var value: Variant = data["sky"][key]
		sky.overrides[key] = Color(value) if value is String else value
	sky.build()
	if data.get("snowfall", false):
		_build_snowfall()


func _build_structures() -> void:
	pass


func get_ground_height(x: float, z: float) -> float:
	var h := maxf(terrain.get_height(x, z), data.get("water_level", -1000.0))
	if data.has("level_yard") and data["level_yard"].get("paved", true):
		var half: Array = data["level_yard"]["half_size"]
		var middle: Array = data["level_yard"].get("center", [0, 0])
		if absf(x - middle[0]) < half[0] and absf(z - middle[1]) < half[1]:
			return maxf(h, IndustrialStructures.PAVING)
	return h


func is_inside_bounds(p: Vector3) -> bool:
	return super(p) and p.y > float(data.get("water_level", -1000.0)) + 0.1


func apply_quality(quality: int) -> void:
	terrain.set_grass_density(GraphicsQuality.pick([0.0, 0.22, 0.5, 0.8, 1.0], quality))
	vegetation.set_detail(GraphicsQuality.pick(VEGETATION_DETAIL, quality))
	props.set_reach(GraphicsQuality.pick([0.55, 1.0], quality))
	sky.apply_quality(quality)
	if _flakes != null:
		_flakes.amount_ratio = GraphicsQuality.pick([0.12, 0.25, 0.5, 0.8, 1.0], quality)
	for i in _night_lights.size():
		_night_lights[i].set_meta("allowed", quality >= 2 or i % 2 == 0 or _night_lights.size() < 8)
		_night_lights[i].visible = _is_night and _night_lights[i].get_meta("allowed")


var _is_night := false


func apply_weather(id: String) -> void:
	if id == "clear":
		id = data.get("usual_weather", "clear")
	_is_night = id == "night"
	sky.apply_weather(id)
	SurfaceLibrary.set_night(_is_night)
	for light in _night_lights:
		light.visible = _is_night and light.get_meta("allowed", true)


func set_visual_wind(wind: Vector3) -> void:
	terrain.set_wind(wind)
	TreeFactory.set_wind(wind)


func add_mover(points: Array[Vector3], items: Array, speed: float, closed := true, gap := 0.0, corner := 7.0, bob := 0.0) -> void:
	var mover := Mover.new()
	add_child(mover)
	mover.setup(points, items, speed, closed, gap, corner, bob)


## A lamp that only burns at night.
func add_night_lamp(at: Vector3, reach := 16.0, energy := 3.0, color := Color(1.0, 0.86, 0.66)) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = reach
	lamp.light_energy = energy
	lamp.light_color = color
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 90.0
	lamp.distance_fade_length = 30.0
	add_child(lamp)
	_night_lights.append(lamp)


func ground(x: float, z: float) -> Vector3:
	return Vector3(x, get_ground_height(x, z), z)


func add_pad() -> void:
	var pad := Node3D.new()
	var at: Array = data["spawn"]["position"]
	pad.transform = place(at, data["spawn"]["heading_deg"])
	add_child(pad)
	ParkStructures.add_launch_pad(pad, false)


static func mat(material_name: String) -> Material:
	return SurfaceLibrary.get_material(material_name)


static func at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


func _build_snowfall() -> void:
	_flakes = GPUParticles3D.new()
	_flakes.amount = 5000
	_flakes.lifetime = 9.0
	_flakes.preprocess = 9.0
	_flakes.local_coords = false
	_flakes.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 60, 80))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(34, 12, 34)
	process.gravity = Vector3.ZERO
	process.direction = Vector3(0.35, -1, 0.15)
	process.spread = 14.0
	process.initial_velocity_min = 1.1
	process.initial_velocity_max = 2.0
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.5
	process.turbulence_noise_scale = 3.0
	process.scale_min = 0.5
	process.scale_max = 1.3
	_flakes.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.035
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(0.96, 0.98, 1.0)
	quad.material = m
	_flakes.draw_pass_1 = quad
	_flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flakes)


func _process(_delta: float) -> void:
	if _flakes != null and get_viewport().get_camera_3d() != null:
		_flakes.global_position = get_viewport().get_camera_3d().global_position + Vector3.UP * 6.0
