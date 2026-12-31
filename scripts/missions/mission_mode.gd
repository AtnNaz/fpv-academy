class_name MissionMode
extends Node3D
## Base of every mission. A mission reads the drone's real state, keeps score and
## time, and tells the HUD what to show. Maps are not prepared for missions:
## positions are searched on the map itself, so every mission runs on every map.

signal message(text: String, seconds: float)
signal sound(id: String)
signal finished(result: Dictionary)

enum Level { EASY, NORMAL, HARD }

var id := ""
var level := Level.NORMAL
var drone: Drone
var environment: SimEnvironment
var camera: CameraManager

var running := false
var score := 0
var clock := 0.0
var time_limit := 0.0          # 0 = no limit
var crashes := 0
var rng := RandomNumberGenerator.new()

var marker := GuideMarker.new()
var _spawn := Transform3D.IDENTITY


func begin(new_drone: Drone, new_environment: SimEnvironment, new_camera: CameraManager, seed_value: int) -> void:
	drone = new_drone
	environment = new_environment
	camera = new_camera
	rng.seed = seed_value
	_spawn = environment.get_spawn()
	add_child(marker)
	drone.crashed.connect(_on_crash)
	_prepare()
	running = true


func _exit_tree() -> void:
	if drone != null and drone.crashed.is_connected(_on_crash):
		drone.crashed.disconnect(_on_crash)
		drone.set_payload(0.0)


func _physics_process(delta: float) -> void:
	if not running or drone.is_teleporting():
		return
	if drone.armed or clock > 0.0:
		clock += delta          # the clock waits for the first take-off
	_tick(delta)
	if running and time_limit > 0.0 and clock >= time_limit:
		finish(_time_up_is_success())


# --- for the missions to fill in ---------------------------------------------

func _prepare() -> void:
	pass


func _tick(_delta: float) -> void:
	pass


func _time_up_is_success() -> bool:
	return true


## Rows for the result screen: [[label key or text, value], ...].
func _result_rows() -> Array:
	return []


## [headline, instruction, progress 0..1 or -1 to hide the bar]
func get_status() -> Array:
	return ["", "", -1.0]


## World position the HUD should point at, or null.
func get_target() -> Variant:
	return marker.target if marker.active else null


func _on_crash() -> void:
	crashes += 1


# --- tools --------------------------------------------------------------------

func finish(success: bool) -> void:
	if not running:
		return
	running = false
	drone.set_payload(0.0)
	marker.clear()
	finished.emit({"mission": id, "score": maxi(score, 0), "success": success, "time": clock, "level": level, "rows": _result_rows()})


func add_score(points: int, text := "") -> void:
	score += points
	if text != "":
		message.emit("%s   %+d" % [text, points], 1.6)


func by_level(easy: float, normal: float, hard: float) -> float:
	return [easy, normal, hard][level]


func get_time_left() -> float:
	return maxf(time_limit - clock, 0.0)


func get_altitude() -> float:
	return drone.global_position.y - environment.get_ground_height(drone.global_position.x, drone.global_position.z)


## Free points in the air, away from walls and from each other.
func find_air_points(count: int, low: float, high: float, clearance: float, spacing: float, reach := 0.72) -> Array[Vector3]:
	var found: Array[Vector3] = []
	var shape := SphereShape3D.new()
	var query := PhysicsShapeQueryParameters3D.new()
	query.collision_mask = 1
	var space := get_world_3d().direct_space_state
	for attempt in 4000:
		if found.size() >= count:
			break
		# Slowly settle for less room when the map is crowded.
		var ease := 1.0 - minf(attempt / 4000.0, 0.6)
		var p := _random_ground(reach)
		p.y = environment.get_ground_height(p.x, p.z) + rng.randf_range(low, maxf(minf(high, environment.data.get("air_top_m", high)), low))
		if not environment.is_inside_bounds(p) or not _is_apart(p, found, spacing * ease):
			continue
		shape.radius = clearance * ease
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, p)
		if space.intersect_shape(query, 1).is_empty() and not _is_covered(p):
			found.append(p)
	return found


## Flat places to land on, roofs included when allowed.
func find_landing_spots(count: int, radius: float, spacing: float, roofs: bool, reach := 0.7) -> Array[Vector3]:
	var found: Array[Vector3] = []
	for attempt in 6000:
		if found.size() >= count:
			break
		var ease := 1.0 - minf(attempt / 6000.0, 0.6)
		var p := _random_ground(reach)
		var ground := environment.get_ground_height(p.x, p.z)
		var top := minf(float(environment.data.get("ceiling_m", 100.0)) - 2.6, ground + 60.0)
		if environment.is_indoor():
			top = ground + float(environment.data.get("air_top_m", 6.0))
		var hit := _cast(Vector3(p.x, top, p.z), Vector3(p.x, ground - 2.0, p.z))
		if hit.is_empty() or hit["normal"].y < 0.985:
			continue
		var at: Vector3 = hit["position"]
		if at.y < ground - 0.5:
			continue  # sea bed
		if (not roofs and at.y > ground + 0.4) or not environment.is_inside_bounds(at + Vector3.UP) or not _is_apart(at, found, spacing * ease):
			continue
		var level_ground := true
		for i in 8:
			var edge := at + Vector3(cos(TAU * i / 8.0), 0, sin(TAU * i / 8.0)) * radius
			var e := _cast(edge + Vector3.UP * 5.0, edge + Vector3.DOWN * 1.0)
			if e.is_empty() or absf(e["position"].y - at.y) > 0.22:
				level_ground = false
				break
		if level_ground:
			found.append(at)
	return found


func _random_ground(reach: float) -> Vector3:
	if environment.data.has("bounds_half_size_m"):
		var half: Array = environment.data["bounds_half_size_m"]
		return Vector3(rng.randf_range(-1, 1) * (float(half[0]) - 2.5), 0, rng.randf_range(-1, 1) * (float(half[1]) - 2.5))
	var radius := float(environment.data.get("mission_radius_m", float(environment.data.get("bounds_radius_m", 200.0)) * reach))
	# A map that starts far from its middle can name the middle of its missions.
	var middle: Array = environment.data.get("mission_center", [0, 0])
	var a := rng.randf() * TAU
	var r := sqrt(rng.randf()) * radius
	return Vector3(middle[0] + cos(a) * r, 0, middle[1] + sin(a) * r)


func _is_apart(p: Vector3, others: Array[Vector3], spacing: float) -> bool:
	if p.distance_to(_spawn.origin) < 6.0:
		return false
	return others.all(func(o: Vector3) -> bool: return o.distance_to(p) >= spacing)


## Under a low roof or within a closed building: unfair to ask for.
func _is_covered(p: Vector3) -> bool:
	if environment.is_indoor():
		return false
	var above := _cast(p, p + Vector3.UP * 40.0)
	if above.is_empty():
		# Walls and roofs are solid from outside only. A roof seen from above but not from
		# below means that the place is inside a building.
		return not _cast(p + Vector3.UP * 60.0, p).is_empty()
	var open := 0
	for i in 8:
		if _cast(p, p + Vector3(cos(TAU * i / 8.0), 0, sin(TAU * i / 8.0)) * 14.0).is_empty():
			open += 1
	return open < 2


func _cast(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


## Visits points in a sensible order: always the nearest one next.
static func sort_route(points: Array[Vector3], from: Vector3) -> Array[Vector3]:
	var left := points.duplicate()
	var route: Array[Vector3] = []
	var here := from
	while not left.is_empty():
		var best := 0
		for i in left.size():
			if left[i].distance_squared_to(here) < left[best].distance_squared_to(here):
				best = i
		here = left[best]
		route.append(here)
		left.remove_at(best)
	return route


## Short burst of coloured scraps.
func burst(at: Vector3, color: Color, amount := 26, size := 0.07) -> void:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = m
	p.mesh = quad
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 6.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.5
	add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)


static func flat_material(color: Color, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.35
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m


func add_mesh(mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)
	node.global_position = at
	return node
