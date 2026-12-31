class_name GarageEnvironment
extends SimEnvironment
## Multi-storey car park, three levels with a shaft in the middle. Low ceilings
## and rows of pillars: a place for small drones and steady hands.

const HALF := Vector2(36, 26)
const STOREY := 4.4
const SLAB := 0.3
const LEVELS := 3
const SHAFT := Rect2(-8, -6, 16, 12)
const PILLARS_X: Array[float] = [-27.0, -9.0, 9.0, 27.0]
const PILLARS_Z: Array[float] = [-19.0, -7.0, 7.0, 19.0]

var _environment := Environment.new()
var _lamps: Array[OmniLight3D] = []
var _props := PropBatch.new()


func build(map_data: Dictionary) -> void:
	data = map_data
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for level in LEVELS:
		_level(level)
	_shell()
	_ramp(33.4, 0, 1.0)
	_ramp(-33.4, 1, -1.0)
	_cars()
	_props.commit(self)
	_build_default_gates()
	var pad := Node3D.new()
	pad.position = Vector3(data["spawn"]["position"][0], 0, data["spawn"]["position"][1])
	pad.rotation_degrees.y = data["spawn"]["heading_deg"]
	add_child(pad)
	ParkStructures.add_launch_pad(pad, false)
	_lighting()


static func _mat(material_name: String) -> Material:
	return SurfaceLibrary.get_material(material_name)


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


## Rectangles that fill the floor plan around the holes.
static func _pieces(holes: Array[Rect2]) -> Array[Rect2]:
	var xs: Array[float] = [-HALF.x, HALF.x]
	var zs: Array[float] = [-HALF.y, HALF.y]
	for h in holes:
		xs.append_array([h.position.x, h.end.x])
		zs.append_array([h.position.y, h.end.y])
	xs.sort()
	zs.sort()
	var out: Array[Rect2] = []
	for i in xs.size() - 1:
		for k in zs.size() - 1:
			var r := Rect2(xs[i], zs[k], xs[i + 1] - xs[i], zs[k + 1] - zs[k])
			if r.size.x > 0.01 and r.size.y > 0.01 and not holes.any(func(h: Rect2) -> bool: return h.has_point(r.get_center())):
				out.append(r)
	return out


func _level(level: int) -> void:
	var kit := MeshKit.new()
	var y := level * STOREY
	var holes: Array[Rect2] = []
	if level > 0:
		holes.append(SHAFT)
		holes.append(Rect2(30.8 if level == 1 else -36.0, -14, 5.2, 24))
	for r in _pieces(holes):
		var c := r.get_center()
		kit.box(_mat("hall_floor"), _at(c.x, y - SLAB * 0.5, c.y), Vector3(r.size.x, SLAB, r.size.y), 0.0, true)
	for x in PILLARS_X:
		for z in PILLARS_Z:
			kit.box(_mat("concrete"), _at(x, y + (STOREY - SLAB) * 0.5, z), Vector3(0.6, STOREY - SLAB, 0.6), 0.03, true)
			kit.box(_mat("gate_fabric" if level == 0 else "paint_yellow"), _at(x, y + 0.6, z), Vector3(0.64, 1.0, 0.64), 0.03)
	# Beams, pipes and light strips under the ceiling.
	var top := y + STOREY - SLAB
	for z in PILLARS_Z:
		if absf(z) > 8.0:
			kit.box(_mat("concrete"), _at(0, top - 0.12, z), Vector3(HALF.x * 2.0, 0.24, 0.4), 0.0, true)
	for z: float in [-13.0, 13.0]:
		for i in 9:
			kit.box(_mat("steel_dark"), _at(-28.0 + i * 7.0, top - 0.06, z), Vector3(3.2, 0.1, 0.2), 0.01)
			kit.box(_mat("neon_white"), _at(-28.0 + i * 7.0, top - 0.13, z), Vector3(3.0, 0.05, 0.12), 0.0)
	for x: float in [-18.0, 18.0]:
		for i in 3:
			kit.box(_mat("neon_white"), _at(x, top - 0.1, -6.5 + i * 6.5), Vector3(0.12, 0.05, 3.0), 0.0)
	for p: Array in [[-24.2, "paint_red", 0.09], [-23.9, "steel", 0.06], [24.0, "steel", 0.14]]:
		kit.rod(_mat(p[1]), Vector3(-HALF.x, top - 0.25, p[0]), Vector3(HALF.x, top - 0.25, p[0]), p[2], 8)
	# Bays and direction arrows.
	var strip := func(cx: float, cz: float, sx: float, sz: float, material := "paint_white") -> void:
		var h := Vector3(sx * 0.5, 0, sz * 0.5)
		var c := Vector3(cx, y + 0.007, cz)
		kit.quad(_mat(material), c + Vector3(-h.x, 0, -h.z), c + Vector3(h.x, 0, -h.z), c + Vector3(h.x, 0, h.z), c + Vector3(-h.x, 0, h.z), Vector3.UP)
	for i in 22:
		for s: float in [-1.0, 1.0]:
			strip.call(-29.0 + i * 2.75, s * 22.8, 0.1, 5.0)
	for s: float in [-1.0, 1.0]:
		for i in 5:
			var x := s * (-24.0 + i * 11.0)
			strip.call(x, s * 13.0, 1.8, 0.16, "paint_yellow")
			var n := Vector3(x + s * 1.5, y + 0.007, s * 13.0)
			kit.triangle(_mat("paint_yellow"), n, n + Vector3(-s * 0.8, 0, 0.45), n + Vector3(-s * 0.8, 0, -0.45), Vector3.UP, Vector3.UP, Vector3.UP)
	# Railing round the shaft.
	if level > 0:
		for h: float in [0.5, 1.0]:
			for s: float in [-1.0, 1.0]:
				kit.rod(_mat("paint_red"), Vector3(SHAFT.position.x, y + h, s * 6.1), Vector3(SHAFT.end.x, y + h, s * 6.1), 0.035, 6, true)
				kit.rod(_mat("paint_red"), Vector3(s * 8.1, y + h, -6), Vector3(s * 8.1, y + h, 6), 0.035, 6, true)
		for i in 9:
			for s: float in [-1.0, 1.0]:
				kit.rod(_mat("paint_red"), Vector3(-8.0 + i * 2.0, y, s * 6.1), Vector3(-8.0 + i * 2.0, y + 1.0, s * 6.1), 0.03, 5)
	kit.attach(self)
	for s: float in [-1.0, 1.0]:
		var sign := Label3D.new()
		sign.text = "P%d" % (level + 1)
		sign.font = UIStyle.bold()
		sign.font_size = 260
		sign.pixel_size = 0.0085
		sign.outline_size = 0
		sign.modulate = Color("d6281f")
		sign.transform = Transform3D(Basis(Vector3.UP, 0.0 if s < 0 else PI), Vector3(s * 22.0, y + 2.6, s * (HALF.y - 0.25)))
		add_child(sign)


func _shell() -> void:
	var kit := MeshKit.new()
	var high := LEVELS * STOREY
	kit.box(_mat("concrete"), _at(0, high - SLAB * 0.5, 0), Vector3(HALF.x * 2 + 0.8, SLAB, HALF.y * 2 + 0.8), 0.0, true)
	for s: float in [-1.0, 1.0]:
		kit.box(_mat("concrete"), _at(0, high * 0.5, s * (HALF.y + 0.2)), Vector3(HALF.x * 2 + 0.8, high, 0.4), 0.0, true)
		kit.box(_mat("concrete"), _at(s * (HALF.x + 0.2), high * 0.5, 0), Vector3(0.4, high, HALF.y * 2 + 0.8), 0.0, true)
		for level in LEVELS:
			kit.box(_mat("paint_red"), _at(0, level * STOREY + 0.9, s * (HALF.y - 0.01)), Vector3(HALF.x * 2, 0.35, 0.03), 0.0)
			kit.box(_mat("paint_red"), _at(s * (HALF.x - 0.01), level * STOREY + 0.9, 0), Vector3(0.03, 0.35, HALF.y * 2), 0.0)
	kit.attach(self)


## Ramp of 24 m from `level` to the next one, 5 m wide.
func _ramp(x: float, level: int, direction: float) -> void:
	var kit := MeshKit.new()
	var y := level * STOREY
	var angle := atan2(STOREY, 24.0) * direction
	var length := Vector2(24.0, STOREY).length()
	kit.box(_mat("asphalt"), Transform3D(Basis(Vector3.RIGHT, angle), Vector3(x, y + STOREY * 0.5 - 0.12, -2.0)), Vector3(5.0, 0.24, length), 0.0, true)
	for s: float in [-1.0, 1.0]:
		kit.box(_mat("paint_yellow"), Transform3D(Basis(Vector3.RIGHT, angle), Vector3(x + s * 2.45, y + STOREY * 0.5 + 0.12, -2.0)), Vector3(0.1, 0.24, length), 0.0)
	kit.attach(self)


func _cars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	const COLORS: Array[String] = ["car_red", "car_white", "car_black", "car_silver", "car_blue"]
	for level in LEVELS:
		for i in 21:
			for s: float in [-1.0, 1.0]:
				if rng.randf() < 0.42:
					continue
				var kind: String = ["car", "suv", "car"][rng.randi() % 3]
				_props.put_at(kind, Vector3(-27.6 + i * 2.75, level * STOREY, s * 22.9), 0.0 if rng.randf() < 0.5 else 180.0, COLORS[rng.randi() % 5])
	for p: Array in [[-12, 8], [12, 8], [12, -8], [-12, -8]]:
		_props.put_at("cone", Vector3(p[0], 0, p[1]), 0.0)
	_props.put_at("barrier", Vector3(0, 0, 0), 90.0, "paint_red")


func _lighting() -> void:
	for level in LEVELS:
		for x: float in [-24.0, 0.0, 24.0]:
			for z: float in [-13.0, 13.0]:
				var lamp := OmniLight3D.new()
				lamp.position = Vector3(x, level * STOREY + 3.4, z)
				lamp.omni_range = 17.0
				lamp.light_energy = 1.5
				lamp.light_color = Color(0.93, 0.97, 1.0)
				add_child(lamp)
				_lamps.append(lamp)
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = Color(0.02, 0.022, 0.025)
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color(0.62, 0.68, 0.75)
	_environment.ambient_light_energy = 0.34
	_environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	_environment.tonemap_exposure = 1.25
	_environment.ssao_radius = 1.2
	_environment.ssao_intensity = 2.4
	_environment.glow_intensity = 0.5
	_environment.fog_enabled = true
	_environment.fog_light_color = Color(0.35, 0.40, 0.46)
	_environment.fog_density = 0.006
	_environment.adjustment_enabled = true
	_environment.adjustment_contrast = 1.12
	_environment.adjustment_saturation = 1.1
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)


func apply_quality(quality: int) -> void:
	_environment.ssao_enabled = quality >= 1
	_environment.glow_enabled = quality >= 1
	for i in _lamps.size():
		_lamps[i].shadow_enabled = quality >= 3 and i < 6
