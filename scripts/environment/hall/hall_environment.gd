class_name HallEnvironment
extends SimEnvironment
## Indoor training hall, 66 x 46 m and 12 m high, with marked training zones.

const HALF_X := 33.0
const HALF_Z := 23.0
const HEIGHT := 11.5

var _sun := DirectionalLight3D.new()
var _environment := Environment.new()
var _lamps: Array[OmniLight3D] = []


func build(map_data: Dictionary) -> void:
	data = map_data
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_shell()
	_floor_markings()
	_obstacles()
	_furniture()
	_build_default_gates()
	var pad := Node3D.new()
	pad.position = Vector3(data["spawn"]["position"][0], 0, data["spawn"]["position"][1])
	add_child(pad)
	ParkStructures.add_launch_pad(pad, false)
	_lighting()


func apply_quality(quality: int) -> void:
	_environment.ssao_enabled = quality >= 1
	_environment.glow_enabled = quality >= 1
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if quality <= 0 \
		else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	for i in _lamps.size():
		_lamps[i].visible = quality >= 2 or i % 2 == 0


static func _mat(material_name: String) -> Material:
	return SurfaceLibrary.get_material(material_name)


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


func _shell() -> void:
	var kit := MeshKit.new()
	kit.box(_mat("hall_floor"), _at(0, -0.5, 0), Vector3(HALF_X * 2.0 + 1.0, 1.0, HALF_Z * 2.0 + 1.0), 0.0, true)
	for s: float in [-1.0, 1.0]:
		for long: bool in [true, false]:
			var turn := Basis.IDENTITY if long else Basis(Vector3.UP, PI * 0.5)
			var length := HALF_X * 2.0 if long else HALF_Z * 2.0
			var place_wall := Transform3D(turn, Vector3(0, 0, s * HALF_Z) if long else Vector3(s * HALF_X, 0, 0))
			var inward := -s if long else s * -1.0
			kit.box(_mat("block_wall"), place_wall * _at(0, 1.5, 0), Vector3(length, 3.0, 0.4), 0.0)
			kit.box(_mat("paint_red"), place_wall * _at(0, 3.06, 0), Vector3(length, 0.14, 0.46), 0.0)
			kit.box(_mat("hall_wall"), place_wall * _at(0, 5.0, 0), Vector3(length, 3.8, 0.3), 0.0)
			kit.box(_mat("window_light"), place_wall * _at(0, 7.9, 0), Vector3(length, 2.0, 0.16), 0.0)
			kit.box(_mat("hall_wall"), place_wall * _at(0, 10.3, 0), Vector3(length, 2.8, 0.3), 0.0)
			var bars := int(length / 2.2)
			for i in bars + 1:
				kit.box(_mat("steel_dark"), place_wall * _at(-length * 0.5 + i * length / bars, 7.9, 0), Vector3(0.08, 2.0, 0.26), 0.0)
			kit.solid(place_wall * _at(0, 6.0, 0), Vector3(length + 1.0, 13.0, 0.5))
			# Columns with padded bases.
			var columns := 7 if long else 5
			for i in columns:
				var p := place_wall * _at(-length * 0.5 + (i + 0.5) * length / columns, 0, 0)
				var at := p.origin + (Vector3(0, 0, inward) if long else Vector3(inward, 0, 0)) * 0.35
				kit.box(_mat("steel_dark"), _at(at.x, HEIGHT * 0.5, at.z), Vector3(0.35, HEIGHT, 0.35), 0.0, true)
				kit.box(_mat("foam_red" if i % 2 == 0 else "foam_white"), _at(at.x, 1.1, at.z), Vector3(0.6, 2.2, 0.6), 0.06, true)
	kit.attach(self)

	# The roof casts no shadow: the "sun" stands in for the lamps above, and its
	# shadow on the floor is what lets a pilot judge height.
	var roof := MeshKit.new()
	roof.box(_mat("hall_wall"), _at(0, HEIGHT + 0.9, 0), Vector3(HALF_X * 2.0 + 1.0, 0.2, HALF_Z * 2.0 + 1.0), 0.0, true)
	for i in 9:
		var x := -HALF_X + 4.0 + i * 7.25
		for y: float in [HEIGHT - 0.6, HEIGHT + 0.6]:
			roof.box(_mat("steel_dark"), _at(x, y, 0), Vector3(0.16, 0.16, HALF_Z * 2.0), 0.0)
		roof.solid(_at(x, HEIGHT, 0), Vector3(0.18, 1.3, HALF_Z * 2.0))
		for k in 18:
			var z := -HALF_Z + k * HALF_Z / 9.0
			roof.rod(_mat("steel_dark"), Vector3(x, HEIGHT - 0.6, z), Vector3(x, HEIGHT + 0.6, z + HALF_Z / 18.0), 0.04, 5, false)
			roof.rod(_mat("steel_dark"), Vector3(x, HEIGHT + 0.6, z + HALF_Z / 18.0), Vector3(x, HEIGHT - 0.6, z + HALF_Z / 9.0), 0.04, 5, false)
	for z: float in [-15.0, -5.0, 5.0, 15.0]:
		for i in 8:
			var x := -HALF_X + 7.6 + i * 7.25
			roof.box(_mat("steel_dark"), _at(x, HEIGHT - 0.75, z), Vector3(2.6, 0.12, 0.5), 0.03)
			roof.box(_mat("lamp_light"), _at(x, HEIGHT - 0.82, z), Vector3(2.4, 0.04, 0.38), 0.0)
	var instance := roof.attach(self)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _floor_markings() -> void:
	var kit := MeshKit.new()
	const Y := 0.006
	var strip := func(material: String, center: Vector2, size: Vector2) -> void:
		var h := size * 0.5
		kit.quad(_mat(material), Vector3(center.x - h.x, Y, center.y - h.y), Vector3(center.x + h.x, Y, center.y - h.y),
			Vector3(center.x + h.x, Y, center.y + h.y), Vector3(center.x - h.x, Y, center.y + h.y), Vector3.UP)
	var frame := func(material: String, c: Vector2, size: Vector2, width: float) -> void:
		for s: float in [-0.5, 0.5]:
			strip.call(material, c + Vector2(0, s * size.y), Vector2(size.x + width, width))
			strip.call(material, c + Vector2(s * size.x, 0), Vector2(width, size.y))
	frame.call("paint_yellow", Vector2.ZERO, Vector2(HALF_X * 2.0 - 5.0, HALF_Z * 2.0 - 5.0), 0.12)
	frame.call("paint_red", Vector2(0, 14), Vector2(12, 9), 0.14)
	frame.call("paint_white", Vector2(-20, -8), Vector2(18, 20), 0.12)
	frame.call("paint_white", Vector2(20, -8), Vector2(18, 20), 0.12)
	strip.call("paint_white", Vector2(0, -5), Vector2(0.1, 26))
	kit.attach(self)
	for zone: Array in [["A", Vector2(0, 17.2), 0.0], ["B", Vector2(-20, 3.6), 0.0], ["C", Vector2(20, 3.6), 0.0]]:
		var letter := Label3D.new()
		letter.text = zone[0]
		letter.font_size = 220
		letter.pixel_size = 0.0075
		letter.outline_size = 0
		letter.modulate = Color(0.93, 0.92, 0.9)
		letter.shaded = true
		letter.transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3(zone[1].x, 0.012, zone[1].y))
		add_child(letter)


## Foam pillars and hanging hoops in zone C, away from the lesson routes.
func _obstacles() -> void:
	var kit := MeshKit.new()
	for i in 4:
		var x := 14.5 + (i % 2) * 4.0 + (i / 2) * 3.6
		var z := -4.0 + (i / 2) * -3.5 - (i % 2) * 3.0
		for k in 4:
			kit.lathe(_mat("foam_red" if k % 2 == 0 else "foam_white"), _at(x, k * 1.1, z), PackedVector2Array([
				Vector2(0.27, 0.0), Vector2(0.3, 0.04), Vector2(0.3, 1.06), Vector2(0.27, 1.1), Vector2(0, 1.1)]), 20)
		kit.solid_cylinder(Vector3(x, 2.2, z), 0.3, 4.4)
	for hoop: Array in [[Vector3(28.0, 3.2, -6.0), 0.0], [Vector3(28.0, 4.6, -13.0), 0.35]]:
		var c: Vector3 = hoop[0]
		var points := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 33:
			var a := TAU * i / 32.0
			points.append(c + Vector3(cos(a) * 1.25, sin(a) * 1.25, 0).rotated(Vector3.UP, hoop[1]))
			radii.append(0.08)
		kit.tube(_mat("paint_red"), points, radii, 10, false)
		for i in 16:
			var chord := points[i * 2 + 2] - points[i * 2]
			var y := chord.normalized()
			var x := y.cross(Vector3.BACK.rotated(Vector3.UP, hoop[1])).normalized()
			kit.solid(Transform3D(Basis(x, y, x.cross(y)), (points[i * 2] + points[i * 2 + 2]) * 0.5), Vector3(0.14, chord.length(), 0.14))
		for s: float in [-0.7, 0.7]:
			var top := c + Vector3(s, 1.05, 0).rotated(Vector3.UP, hoop[1])
			kit.rod(_mat("steel_dark"), top, Vector3(top.x, HEIGHT - 0.6, top.z), 0.012, 5)
	kit.attach(self)


func _furniture() -> void:
	var kit := MeshKit.new()
	# Spectator stand along the start side.
	for step in 4:
		var z := HALF_Z - 0.9 - (3 - step) * 0.8
		kit.box(_mat("steel_dark"), _at(-18, 0.22 + step * 0.42, z), Vector3(16, 0.08, 0.8), 0.01)
		for i in 14:
			kit.box(_mat("plastic_red" if (i + step) % 5 != 0 else "paint_white"), _at(-25.2 + i * 1.1, 0.48 + step * 0.42, z + 0.05), Vector3(0.48, 0.06, 0.42), 0.02)
			kit.box(_mat("plastic_red" if (i + step) % 5 != 0 else "paint_white"), _at(-25.2 + i * 1.1, 0.72 + step * 0.42, z + 0.27), Vector3(0.48, 0.42, 0.05), 0.02)
		kit.solid(_at(-18, 0.3 + step * 0.42, z), Vector3(16, 0.6, 0.8))
	# Work benches, cabinets and crates on the other side.
	for x: float in [14.0, 18.5, 23.0]:
		kit.box(_mat("wood_light"), _at(x, 0.92, HALF_Z - 1.3), Vector3(3.6, 0.07, 1.1), 0.01)
		kit.box(_mat("paint_red"), _at(x, 0.45, HALF_Z - 1.3), Vector3(3.2, 0.86, 0.8), 0.02)
		kit.solid(_at(x, 0.5, HALF_Z - 1.3), Vector3(3.6, 0.95, 1.1))
		kit.box(_mat("paint_dark"), _at(x - 0.6, 1.25, HALF_Z - 1.15), Vector3(0.75, 0.48, 0.05), 0.01)
		kit.box(_mat("glass"), _at(x - 0.6, 1.25, HALF_Z - 1.18), Vector3(0.7, 0.43, 0.02), 0.0)
	for z: float in [18.0, 19.6]:
		ParkStructures._crate(kit, Vector3(30.2, 0, z), 1.2)
	kit.box(_mat("paint_dark"), _at(0, 5.0, HALF_Z - 0.22), Vector3(13, 1.7, 0.1), 0.02)
	kit.attach(self)
	var title := Label3D.new()
	title.text = "FPV ACADEMY"
	title.font_size = 160
	title.pixel_size = 0.0085
	title.outline_size = 0
	title.modulate = Color(0.95, 0.94, 0.92)
	title.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 5.0, HALF_Z - 0.3))
	add_child(title)


func _lighting() -> void:
	_sun.rotation_degrees = Vector3(-78, 25, 0)
	_sun.light_color = Color(1.0, 0.97, 0.92)
	_sun.light_energy = 0.75
	_sun.shadow_enabled = true
	_sun.shadow_blur = 1.8
	_sun.directional_shadow_max_distance = 60.0
	add_child(_sun)
	for x: float in [-22.0, 0.0, 22.0]:
		for z: float in [-11.0, 11.0]:
			var lamp := OmniLight3D.new()
			lamp.position = Vector3(x, 8.5, z)
			lamp.omni_range = 24.0
			lamp.light_energy = 1.6
			lamp.light_color = Color(1.0, 0.96, 0.9)
			add_child(lamp)
			_lamps.append(lamp)
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.75, 0.78, 0.8)
	sky_material.sky_horizon_color = Color(0.62, 0.64, 0.66)
	sky_material.ground_bottom_color = Color(0.32, 0.32, 0.33)
	sky_material.ground_horizon_color = Color(0.5, 0.5, 0.5)
	sky_material.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.ambient_light_energy = 0.62
	_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_environment.tonemap_exposure = 1.1
	_environment.ssao_radius = 1.2
	_environment.ssao_intensity = 2.0
	_environment.glow_intensity = 0.3
	_environment.adjustment_enabled = true
	_environment.adjustment_contrast = 1.1
	_environment.adjustment_saturation = 1.1
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
