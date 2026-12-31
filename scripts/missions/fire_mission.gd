extends MissionMode
## Put out fires with water from the start pad. The tank has real mass, and it
## gets lighter while the water runs. Fires left alone grow again.

const REACH := 2.6
const CEILING := 9.0
const TANK := 7.0              # seconds of water
const NEED := 3.2              # seconds to put one out

var _fires: Array[Node3D] = []
var _total := 0
var _water := 0.0
var _depot := Vector3.ZERO
var _load := 0.0
var _spray := CPUParticles3D.new()
var _pouring := false


func _prepare() -> void:
	_total = int(by_level(3, 5, 7))
	time_limit = by_level(300, 300, 280)
	_depot = _spawn.origin
	var ratio := 4.0 * drone.config.motor_max_thrust / (drone.config.mass * 9.81)
	_load = drone.config.mass * clampf((ratio - 1.9) * 0.25, 0.08, 0.9)
	var spots := find_landing_spots(_total, 0.9, 9.0 if environment.is_indoor() else 24.0, level == Level.HARD, 0.55 if environment.is_indoor() else 0.42)
	_total = spots.size()
	for p in spots:
		_fires.append(_fire(p))
	_spray.emitting = false
	_spray.amount = 90
	_spray.lifetime = 0.8
	_spray.direction = Vector3.DOWN
	_spray.spread = 11.0
	_spray.initial_velocity_min = 3.0
	_spray.initial_velocity_max = 5.0
	_spray.mesh = _dot(Color(0.75, 0.9, 1.0, 0.75), 0.06, false)
	add_child(_spray)


static func _dot(color: Color, size: float, glow: bool) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	if glow:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	soft.gradient = Gradient.new()
	soft.gradient.set_color(0, Color.WHITE)
	soft.gradient.set_color(1, Color(1, 1, 1, 0))
	m.albedo_texture = soft
	quad.material = m
	return quad


func _fire(at: Vector3) -> Node3D:
	var node := Node3D.new()
	add_child(node)
	node.global_position = at
	node.set_meta("heat", 1.0)
	var kit := MeshKit.new()
	for i in 5:
		var a := TAU * i / 5.0
		kit.rod(SurfaceLibrary.get_material("bark"), Vector3(cos(a) * 0.55, 0.06, sin(a) * 0.55), Vector3(-cos(a) * 0.12, 0.42, -sin(a) * 0.12), 0.07, 7)
	kit.attach(node)
	for smoke: bool in [false, true]:
		var p := CPUParticles3D.new()
		p.name = "smoke" if smoke else "flames"
		p.amount = 26 if smoke else 44
		p.lifetime = 3.6 if smoke else 0.9
		p.preprocess = 2.0
		p.mesh = _dot(Color.WHITE, 1.5 if smoke else 0.75, not smoke)
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.38
		p.direction = Vector3.UP
		p.spread = 10.0
		p.gravity = Vector3(0.4, 0.6, 0.1) if smoke else Vector3(0, 2.0, 0)
		p.initial_velocity_min = 1.2
		p.initial_velocity_max = 2.4
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.3
		var ramp := Gradient.new()
		if smoke:
			ramp.set_color(0, Color(0.10, 0.09, 0.09, 0.0))
			ramp.set_color(1, Color(0.35, 0.35, 0.36, 0.0))
			ramp.add_point(0.25, Color(0.13, 0.12, 0.12, 0.42))
		else:
			ramp.set_color(0, Color(1.0, 0.75, 0.25, 0.85))
			ramp.set_color(1, Color(0.8, 0.10, 0.02, 0.0))
			ramp.add_point(0.45, Color(1.0, 0.36, 0.06, 0.6))
		p.color_ramp = ramp
		node.add_child(p)
	var glow := OmniLight3D.new()
	glow.name = "glow"
	glow.position.y = 1.0
	glow.light_color = Color(1.0, 0.5, 0.2)
	glow.omni_range = 7.0
	node.add_child(glow)
	return node


func _nearest() -> Node3D:
	var best: Node3D = null
	for f in _fires:
		if best == null or f.global_position.distance_squared_to(drone.global_position) < best.global_position.distance_squared_to(drone.global_position):
			best = f
	return best


func _tick(delta: float) -> void:
	var here := drone.global_position
	var fire := _nearest()
	if fire == null:
		return
	_pouring = false
	if _water <= 0.0:
		marker.show_zone(_depot, 1.6, GuideMarker.WHITE)
		if Vector2(here.x - _depot.x, here.z - _depot.z).length() < 1.8 and here.y - _depot.y < 2.4 and drone.get_speed() < 2.0:
			_water = TANK
			message.emit(tr("FIRE_FILLED") % roundi(_load * 1000.0), 1.8)
			sound.emit("step")
	else:
		marker.show_zone(fire.global_position, REACH, GuideMarker.RED)
		var flat := Vector2(here.x - fire.global_position.x, here.z - fire.global_position.z).length()
		var above := here.y - fire.global_position.y
		_pouring = flat < REACH and above > 0.6 and above < CEILING
	if drone.is_crashed:
		_water = 0.0
	if _pouring:
		_water = maxf(_water - delta, 0.0)
		fire.set_meta("heat", float(fire.get_meta("heat")) - delta / NEED)
	drone.set_payload(_load * _water / TANK)
	_spray.emitting = _pouring
	_spray.global_position = here + Vector3.DOWN * 0.1
	for f in _fires:
		var heat: float = f.get_meta("heat")
		if heat < 1.0 and not (_pouring and f == fire):
			heat = minf(heat + delta * by_level(0.01, 0.02, 0.035), 1.0)
			f.set_meta("heat", heat)
		(f.get_node("flames") as CPUParticles3D).scale = Vector3.ONE * lerpf(0.35, 1.0, heat)
		(f.get_node("glow") as OmniLight3D).light_energy = heat * (2.4 + sin(clock * 17.0 + f.global_position.x) * 0.5)
	if float(fire.get_meta("heat")) <= 0.0:
		_fires.erase(fire)
		(fire.get_node("flames") as CPUParticles3D).emitting = false
		(fire.get_node("smoke") as CPUParticles3D).emitting = false
		(fire.get_node("glow") as OmniLight3D).visible = false
		add_score(400, tr("FIRE_OUT"))
		sound.emit("success")
		if _fires.is_empty():
			_spray.emitting = false
			add_score(int(get_time_left()) * 5, tr("MISSION_TIME_BONUS"))
			finish(true)


func _time_up_is_success() -> bool:
	return (_total - _fires.size()) * 2 >= _total


func get_status() -> Array:
	return [tr("MISSION_SCORE_TIME") % [score, ceili(get_time_left())],
		tr("FIRE_GO") % [_total - _fires.size(), _total] if _water > 0.0 else tr("FIRE_FETCH"), _water / TANK]


func _result_rows() -> Array:
	return [["RESULT_FIRES", "%d / %d" % [_total - _fires.size(), _total]]]
