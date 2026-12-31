class_name SaltEnvironment
extends SimEnvironment
## Dry salt lake with a dead straight two-kilometre course. Made for one thing:
## finding out how fast a drone is.

const GROUND := 7000.0
const COLLISION_TILE := 500.0

var sky := OutdoorSky.new()
var props := PropBatch.new()

var _half_length := 1000.0
var _trap := 100.0
var _hills: MeshInstance3D
var _screens: Array[Label3D] = []
var _records: Array[Label3D] = []
var _lamps: Array[Light3D] = []


func build(map_data: Dictionary) -> void:
	data = map_data
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_half_length = data["course"]["half_length"]
	_trap = data["course"]["trap_half_length"]
	_ground()
	_mountains()
	_portals()
	_course_side()
	_screens_and_stands()
	_camp()
	props.commit(self)
	for b: Dictionary in data.get("birds", []):
		var flock := Birds.new()
		add_child(flock)
		flock.setup(Vector3(b["at"][0], b["at"][1], b["at"][2]), b["radius"], b["count"], Color(b["color"]), int(b["at"][0]))
	_build_default_gates()
	add_child(sky)
	for key: String in data.get("sky", {}):
		var value: Variant = data["sky"][key]
		sky.overrides[key] = Color(value) if value is String else value
	sky.build()
	speed_course = SpeedCourse.new()
	speed_course.trap = _trap
	add_child(speed_course)
	speed_course.passed.connect(func(speed: float, _record: bool, _valid: bool) -> void: _show_speed(speed))


func apply_quality(quality: int) -> void:
	sky.apply_quality(quality)
	props.set_reach(GraphicsQuality.pick([0.55, 1.0], quality))
	for i in _lamps.size():
		_lamps[i].set_meta("allowed", quality >= 2 or i % 2 == 0)
		_lamps[i].visible = _is_night and _lamps[i].get_meta("allowed")


var _is_night := false


func apply_weather(id: String) -> void:
	_is_night = id == "night"
	sky.apply_weather(id)
	SurfaceLibrary.set_night(_is_night)
	for lamp in _lamps:
		lamp.visible = _is_night and lamp.get_meta("allowed", true)


func _process(_delta: float) -> void:
	# The mountains keep their distance: nobody can reach them, and the camera
	# never sees further than they stand.
	var view := get_viewport().get_camera_3d()
	if view != null:
		_hills.position = Vector3(view.global_position.x, 0, view.global_position.z) * 0.72


func _show_speed(speed: float) -> void:
	for s in _screens:
		s.text = "%d" % roundi(speed * 3.6)
	refresh_record()


## The boards show the record of the drone being flown.
func refresh_record() -> void:
	if speed_course.drone == null:
		return
	var best := ProfileManager.get_best_speed(speed_course.drone.config.id)
	for r in _records:
		r.text = (tr("COURSE_BOARD_RECORD") % roundi(best * 3.6)) if best > 0.0 else tr("COURSE_BOARD_NONE")


static func _mat(material_name: String) -> Material:
	return SurfaceLibrary.get_material(material_name)


static func _at(x: float, y: float, z: float) -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(x, y, z))


func _ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * GROUND
	plane.subdivide_width = 13
	plane.subdivide_depth = 13
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/salt.gdshader")
	material.set_shader_parameter("noise_tex", SurfaceLibrary.get_noise())
	material.set_shader_parameter("half_length", _half_length)
	material.set_shader_parameter("trap", _trap)
	plane.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = plane
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	# Many thick boxes: exact contacts even two kilometres from the origin, and
	# nothing falls through at 300 km/h.
	var kit := MeshKit.new()
	for x in range(-1, 2):
		for z in range(-3, 4):
			kit.solid(_at(x * COLLISION_TILE, -5.0, z * COLLISION_TILE), Vector3(COLLISION_TILE, 10.0, COLLISION_TILE))
	kit.attach_collision(self)


func _mountains() -> void:
	const SIDES := 220
	const RINGS := 9
	const INNER := 1750.0
	const DEPTH := 850.0
	var noise := FastNoiseLite.new()
	noise.seed = 27
	noise.frequency = 0.0017
	noise.fractal_octaves = 5
	var height := func(ring: int, side: int) -> float:
		var a := TAU * side / SIDES
		var part := float(ring) / (RINGS - 1)
		var r := INNER + DEPTH * part
		var n := 1.0 - absf(noise.get_noise_2d(cos(a) * r, sin(a) * r)) * 2.2
		var massif := smoothstep(-0.25, 0.45, noise.get_noise_2d(cos(a) * 700.0 + 3000.0, sin(a) * 700.0))
		return -6.0 + pow(part, 1.25) * (50.0 + maxf(n, 0.0) * 250.0 * massif)
	var point := func(ring: int, side: int) -> Vector3:
		var a := TAU * side / SIDES
		var r := INNER + DEPTH * ring / (RINGS - 1)
		return Vector3(cos(a) * r, height.call(ring, posmod(side, SIDES)), sin(a) * r)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for ring in RINGS - 1:
		for side in SIDES:
			var a: Vector3 = point.call(ring, side)
			var b: Vector3 = point.call(ring, side + 1)
			var c: Vector3 = point.call(ring + 1, side + 1)
			var d: Vector3 = point.call(ring + 1, side)
			for v: Vector3 in [a, b, c, a, c, d]:
				tool.add_vertex(v)
	tool.index()
	tool.generate_normals()
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/salt_hills.gdshader")
	material.set_shader_parameter("noise_tex", SurfaceLibrary.get_noise())
	_hills = MeshInstance3D.new()
	_hills.mesh = tool.commit()
	_hills.material_override = material
	_hills.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_hills)


## Light barriers at both ends of the measured stretch.
func _portals() -> void:
	var kit := MeshKit.new()
	var half := SpeedCourse.HALF_WIDTH + 0.6
	var top := SpeedCourse.HEIGHT + 0.6
	for z: float in [-_trap, _trap]:
		for s: float in [-1.0, 1.0]:
			var x := s * half
			for dx: float in [-0.45, 0.45]:
				for dz: float in [-0.45, 0.45]:
					kit.rod(_mat("alu"), Vector3(x + dx, 0, z + dz), Vector3(x + dx, top + 0.45, z + dz), 0.05, 8)
			for i in 9:
				var y := 0.2 + i * 1.42
				var turn := 1.0 if i % 2 == 0 else -1.0
				for d: float in [-0.45, 0.45]:
					kit.rod(_mat("alu"), Vector3(x - 0.45 * turn, y, z + d), Vector3(x + 0.45 * turn, y + 1.42, z + d), 0.028, 6)
					kit.rod(_mat("alu"), Vector3(x + d, y, z - 0.45 * turn), Vector3(x + d, y + 1.42, z + 0.45 * turn), 0.028, 6)
			kit.box(_mat("neon_red"), _at(x - s * 0.52, top * 0.5, z), Vector3(0.07, top - 0.6, 0.22), 0.0)
			kit.box(_mat("concrete"), _at(x, 0.2, z), Vector3(1.8, 0.4, 1.8), 0.04, true)
			kit.solid(_at(x, top * 0.5, z), Vector3(1.0, top + 1.0, 1.0))
			_lamp(Vector3(x - s * 2.0, 5.0, z), 26.0, 4.0, Color(1.0, 0.35, 0.25))
		for dy: float in [-0.45, 0.45]:
			for dz: float in [-0.45, 0.45]:
				kit.rod(_mat("alu"), Vector3(-half, top + dy, z + dz), Vector3(half, top + dy, z + dz), 0.05, 8)
		kit.box(_mat("paint_red"), _at(0, top + 0.1, z), Vector3(half * 2.0 - 1.4, 1.9, 0.6), 0.03)
		kit.box(_mat("neon_red"), _at(0, top - 0.92, z), Vector3(half * 2.0 - 1.4, 0.10, 0.4), 0.0)
		kit.solid(_at(0, top + 0.1, z), Vector3(half * 2.0, 1.9, 1.0))
		for face: float in [-1.0, 1.0]:
			# Seen when flying in, or when leaving.
			var text := "COURSE_IN" if signf(z) == face else "COURSE_OUT"
			_text(self, text, Vector3(0, top + 0.1, z + face * 0.56), 0.0 if face > 0.0 else PI, 1.35)
	kit.attach(self)


## Distance boards, cones and striped poles: without them speed cannot be felt.
func _course_side() -> void:
	var kit := MeshKit.new()
	var steps := int(_half_length / 100.0)
	for i in range(-steps, steps + 1):
		var z := i * 100.0
		if absf(absf(z) - _trap) < 1.0:
			continue
		for s: float in [-1.0, 1.0]:
			# Right-hand side for either direction, counted from that start.
			var x := s * 16.0
			for d: float in [-0.8, 0.8]:
				kit.rod(_mat("steel_dark"), Vector3(x + d, 0, z), Vector3(x + d, 2.7, z), 0.045, 8, true)
			kit.box(_mat("paint_dark"), _at(x, 2.0, z), Vector3(2.3, 1.3, 0.08), 0.02, true)
			kit.box(_mat("paint_yellow"), _at(x, 1.38, z), Vector3(2.3, 0.1, 0.1), 0.0)
			_text(self, "%d" % roundi(_half_length - z * s), Vector3(x, 2.06, z + s * 0.055), 0.0 if s > 0.0 else PI, 0.78)
	var count := int(_half_length * 2.0 / 25.0)
	for i in count + 1:
		var z := -_half_length + i * 25.0
		if absf(z) <= _trap:
			continue
		for s: float in [-1.0, 1.0]:
			props.put_at("cone", Vector3(s * 12.6, 0, z), 0.0)
	var poles := int(_trap / 10.0)
	for i in range(-poles + 1, poles):
		for s: float in [-1.0, 1.0]:
			var p := Vector3(s * 14.0, 0, i * 10.0)
			for k in 6:
				kit.rod(_mat("paint_red" if k % 2 == 0 else "paint_white"), p + Vector3.UP * k * 0.6, p + Vector3.UP * (k + 1) * 0.6, 0.05, 8)
			kit.solid_cylinder(p + Vector3.UP * 1.8, 0.05, 3.6)
	kit.attach(self)


func _screens_and_stands() -> void:
	var kit := MeshKit.new()
	for s: float in [-1.0, 1.0]:
		# Ahead on the left when leaving the measured stretch.
		var frame := Transform3D(Basis(Vector3.UP, (0.0 if s < 0.0 else PI) + 0.30), Vector3(s * 31.0, 0, s * (_trap + 62.0)))
		for x: float in [-6.0, 6.0]:
			kit.box(_mat("steel_dark"), frame * _at(x, 5.0, -0.5), Vector3(0.5, 10.0, 0.5), 0.03, true)
			kit.box(_mat("concrete"), frame * _at(x, 0.3, -0.5), Vector3(1.8, 0.6, 2.4), 0.05, true)
		kit.box(_mat("paint_dark"), frame * _at(0, 7.6, 0), Vector3(16.0, 8.4, 0.5), 0.05, true)
		kit.box(_mat("paint_red"), frame * _at(0, 12.1, 0), Vector3(16.0, 0.6, 0.6), 0.04)
		var holder := Node3D.new()
		holder.transform = frame
		add_child(holder)
		var speed := _text(holder, "---", Vector3(-1.9, 8.5, 0.28), 0.0, 5.0)
		speed.modulate = Color("ffb52e")
		_screens.append(speed)
		_text(holder, "km/h", Vector3(5.3, 7.3, 0.28), 0.0, 1.1)
		_records.append(_text(holder, "COURSE_BOARD_NONE", Vector3(0, 4.45, 0.28), 0.0, 1.0))
		_lamp(frame * Vector3(0, 9.0, 5.0), 18.0, 2.0, Color(1.0, 0.8, 0.5))
	kit.attach(self)
	for z: float in [-28.0, 28.0]:
		props.put_at("grandstand", Vector3(40, 0, z), 90.0)
	for z: float in [-60.0, 0.0, 60.0]:
		props.put_at("flag_tr", Vector3(26.0, 0, z), 90.0)
	props.put_at("van", Vector3(-24, 0, 8), 20.0, "car_white")
	props.put_at("suv", Vector3(-26, 0, -6), -60.0, "car_black")


## Teams, tents and trucks round the launch pad.
func _camp() -> void:
	var start: float = data["spawn"]["position"][1]
	var pad := Node3D.new()
	pad.transform = place(data["spawn"]["position"], data["spawn"]["heading_deg"])
	add_child(pad)
	ParkStructures.add_launch_pad(pad, false)
	for p: Array in [["truck", 30, 22, -90, "car_white"], ["truck", 30, 4, -90, "car_red"], ["van", 27, -14, -70, "car_blue"], ["bus", -33, 14, 4, "car_white"],
			["suv", -25, -12, 60, "car_red"], ["car", -31, -20, 80, "car_yellow"], ["car", -31, -26, 95, "car_silver"], ["helicopter", -52, -24, 40, "car_yellow"]]:
		props.put_at(p[0], Vector3(p[1], 0, start + p[2]), p[3], p[4])
	props.put_at("generator", Vector3(21, 0, start + 30), 0.0)
	for z: float in [-26.0, 34.0]:
		for s: float in [-1.0, 1.0]:
			props.put_at("flag_tr" if s > 0.0 else "flag_blue", Vector3(s * 18.0, 0, start + z), 0.0)
	var kit := MeshKit.new()
	for t: Array in [[-20.0, 6.0, "foam_red"], [-20.0, 16.0, "foam_white"], [19.0, 12.0, "foam_red"], [19.0, 2.0, "foam_white"]]:
		var o := Vector3(t[0], 0, start + t[1])
		for dx: float in [-1.0, 1.0]:
			for dz: float in [-1.0, 1.0]:
				kit.rod(_mat("alu"), o + Vector3(dx * 2.4, 0, dz * 2.4), o + Vector3(dx * 2.4, 2.4, dz * 2.4), 0.04, 8, true)
		var peak := o + Vector3.UP * 3.9
		for i in 4:
			var a := o + Vector3(2.6, 2.35, 0).rotated(Vector3.UP, i * PI * 0.5) + Vector3(0, 0, 2.6).rotated(Vector3.UP, i * PI * 0.5)
			var b := o + Vector3(2.6, 2.35, 0).rotated(Vector3.UP, i * PI * 0.5) - Vector3(0, 0, 2.6).rotated(Vector3.UP, i * PI * 0.5)
			var n := Vector3(0.5, 0.86, 0).rotated(Vector3.UP, i * PI * 0.5)
			kit.triangle(_mat(t[2]), a, b, peak, n, n, n)
			kit.triangle(_mat(t[2]), a - Vector3.UP * 0.02, b - Vector3.UP * 0.02, peak - Vector3.UP * 0.02, -n, -n, -n)
			var side := Vector3(1, 0, 0).rotated(Vector3.UP, i * PI * 0.5)
			kit.quad(_mat(t[2]), a, b, b - Vector3.UP * 0.35, a - Vector3.UP * 0.35, side)
			kit.quad(_mat(t[2]), a, b, b - Vector3.UP * 0.35, a - Vector3.UP * 0.35, -side)
		kit.solid(_at(o.x, 3.0, o.z), Vector3(4.6, 1.2, 4.6))
		kit.box(_mat("wood_light"), _at(o.x, 0.75, o.z), Vector3(2.4, 0.06, 0.9), 0.01, true)
		for dx: float in [-1.0, 1.0]:
			kit.box(_mat("steel_dark"), _at(o.x + dx, 0.37, o.z), Vector3(0.06, 0.74, 0.8), 0.0)
		kit.box(_mat("paint_dark"), _at(o.x + 0.5, 0.92, o.z), Vector3(0.5, 0.28, 0.35), 0.02)
		_lamp(o + Vector3.UP * 2.2, 14.0, 2.5)
	# Start line banner behind the pad.
	for s: float in [-1.0, 1.0]:
		kit.rod(_mat("alu"), Vector3(s * 9.0, 0, start + 9.0), Vector3(s * 9.0, 5.2, start + 9.0), 0.09, 10, true)
	kit.box(_mat("paint_red"), _at(0, 4.5, start + 9.0), Vector3(18.0, 1.4, 0.12), 0.02, true)
	_text(self, "MAP_SALT", Vector3(0, 4.5, start + 9.08), 0.0, 0.85)
	_text(self, "MAP_SALT", Vector3(0, 4.5, start + 8.92), PI, 0.85)
	kit.attach(self)


## size: height of the letters in metres.
func _text(parent: Node3D, key: String, at: Vector3, yaw: float, size: float) -> Label3D:
	var label := Label3D.new()
	label.text = key
	label.font = UIStyle.bold()
	label.font_size = 128
	label.pixel_size = size / 92.0
	label.outline_size = 0
	label.double_sided = false
	label.modulate = Color(0.95, 0.94, 0.92)
	label.position = at
	label.rotation.y = yaw
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	parent.add_child(label)
	return label


func _lamp(at: Vector3, reach: float, energy: float, color := Color(1.0, 0.86, 0.66)) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.omni_range = reach
	lamp.light_energy = energy
	lamp.light_color = color
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 260.0
	lamp.distance_fade_length = 60.0
	lamp.visible = false
	add_child(lamp)
	_lamps.append(lamp)
