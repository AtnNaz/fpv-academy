class_name ReplayPlayer
extends Node3D
## Plays a FlightRecording in the 3D world: moves a ReplayDrone along it and films
## it with five cameras. Has its own clock, so it can run slowly, stop and jump.

signal view_changed(view: View)
signal playing_changed(playing: bool)

## TV: cameras beside the path that follow the drone, one after the other.
enum View { TV, FPV, CHASE, TOP, ORBIT }

const SPEEDS: Array[float] = [0.1, 0.25, 0.5, 1.0, 2.0, 4.0]
const TRAIL_SECONDS := 8.0
const TOP_HEIGHT := 30.0
## A television shot ends after this many seconds or metres.
const SHOT_SECONDS := 7.0
const SHOT_LENGTH := 55.0
const SHOT_MINIMUM := 1.6

var recording: FlightRecording
var drone: ReplayDrone
var state := FlightRecording.State.new()
var time := 0.0
var length := 0.0
var speed := 1.0
var playing := false
var view := View.TV
var show_trail := true

var _camera: CameraManager          # films FPV, chase and orbit
var _visual: DroneVisual
var _environment: SimEnvironment
var _film := Camera3D.new()         # films TV and top view
var _trail := MeshInstance3D.new()
var _trail_material := ShaderMaterial.new()
var _gates := Node3D.new()
var _shots: Array[Dictionary] = []  # {from, to, at}: sample range, camera position or null
var _next_impact := 0
var _top_height := TOP_HEIGHT


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = -10   # before the model, the cameras and the sound read the drone
	_film.near = 0.05
	_film.far = 3000.0
	add_child(_film)
	add_child(_gates)
	_trail_material.shader = preload("res://shaders/trail.gdshader")
	_trail.material_override = _trail_material
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)
	set_process(false)


func open(new_recording: FlightRecording, environment: SimEnvironment, visual: DroneVisual, camera: CameraManager) -> void:
	recording = new_recording
	_environment = environment
	_visual = visual
	_camera = camera
	length = recording.get_length()
	_build_drone()
	_environment.set_default_gates_enabled(recording.info.get("default_gates", true) == true)
	_build_gates()
	_trail.mesh = _build_trail()
	_shots = _plan_shots()
	speed = 1.0
	show_trail = true
	_camera.auto_orbit = false
	AudioManager.drone = drone
	set_process(true)
	seek(0.0)
	set_view(View.TV)
	set_playing(true)


## Leaves the world as it was; the caller gives model and camera their drone back.
func close() -> void:
	if drone == null:
		return
	set_process(false)
	set_playing(false)
	drone.queue_free()
	drone = null
	recording = null
	for gate in _gates.get_children():
		_gates.remove_child(gate)
		gate.queue_free()
	_trail.mesh = null
	_shots.clear()
	_visual.magnify = 1.0
	_visual.pace = 1.0
	_camera.pace = 1.0
	AudioManager.pace = 1.0
	_environment.set_default_gates_enabled(true)


func set_playing(value: bool) -> void:
	if value and time >= length:
		seek(0.0)
	playing = value
	playing_changed.emit(playing)
	_apply_pace()


func set_speed(value: float) -> void:
	speed = value
	_apply_pace()


## direction: 1 = faster, -1 = slower.
func change_speed(direction: int) -> void:
	set_speed(SPEEDS[clampi(SPEEDS.find(speed) + direction, 0, SPEEDS.size() - 1)])


func seek(to: float) -> void:
	time = clampf(to, 0.0, length)
	_next_impact = 0
	while _next_impact < recording.impacts.size() and recording.impacts[_next_impact][0] < time:
		_next_impact += 1
	_show_moment()
	_camera.snap()


func set_view(new_view: View) -> void:
	view = new_view
	match view:
		View.FPV: _camera.set_view(CameraManager.View.FPV)
		View.ORBIT: _camera.set_view(CameraManager.View.INSPECT)
		_: _camera.set_view(CameraManager.View.CHASE)   # also what the sound goes by
	if view in [View.TV, View.TOP]:
		_film.make_current()
	else:
		_camera.make_current()
	# From high above, a real-sized drone would be a dot.
	_visual.magnify = 4.0 / _get_scale() if view == View.TOP else 1.0
	_top_height = 0.0
	view_changed.emit(view)


func next_view() -> void:
	set_view((view + 1) % View.size() as View)


## Metres above the place the flight was measured from.
func get_altitude() -> float:
	return state.position.y - float(recording.info.get("ground", 0.0))


func _process(delta: float) -> void:
	if playing:
		time += delta * speed
		while _next_impact < recording.impacts.size() and recording.impacts[_next_impact][0] <= time:
			AudioManager.play("impact", recording.impacts[_next_impact][1], lerpf(0.6, 1.0, minf(speed, 1.0)))
			_next_impact += 1
		if time >= length:
			time = length
			set_playing(false)
	_show_moment()
	match view:
		View.TV: _film_beside(delta)
		View.TOP: _film_above(delta)


func _show_moment() -> void:
	state = recording.at(time)
	drone.show_state(state)
	_trail.visible = show_trail and view != View.FPV
	_trail_material.set_shader_parameter("now", time)
	_trail_material.set_shader_parameter("span", length * 3.0 + 1.0 if view == View.TOP else TRAIL_SECONDS)


func _apply_pace() -> void:
	var pace := speed if playing else 0.0
	_visual.pace = pace
	_camera.pace = pace
	AudioManager.pace = pace


func _get_scale() -> float:
	return clampf(drone.config.arm_length / DroneVisual.REFERENCE_ARM, 0.3, 4.0)


# --- building ---------------------------------------------------------------------

func _build_drone() -> void:
	var id: String = recording.info["drone"]
	if not DroneLibrary.has(id):
		id = "freestyle"         # a design that was deleted since
	var tuning := clean_tuning(id, recording.info.get("tuning", {}))
	drone = ReplayDrone.new()
	drone.apply_config(DroneLibrary.build(id, tuning))
	add_child(drone)
	_visual.drone = drone
	var look := DroneLibrary.get_look(id).duplicate()
	if not DroneDesign.is_design(id):
		look = {"prop": tuning["prop_front"], "prop_rear": tuning["prop_rear"]}
	var frame := DroneLibrary.get_drone_frame(id, tuning)
	_visual.rebuild(frame, DroneLibrary.get_preset(id)["accent"], int(tuning["prop_blades"]), look)
	_camera.drone = drone
	_camera.set_drone_size(drone.config.arm_length, float(tuning["camera_tilt"]), float(frame["bulk"]))


## Tuning from a file, reduced to what this drone can really have.
static func clean_tuning(id: String, stored: Variant) -> Dictionary:
	var preset := DroneLibrary.get_preset(id)
	var usual: Dictionary = preset["tuning"]
	var tuning := usual.duplicate()
	if not stored is Dictionary:
		return tuning
	for key: String in usual:
		var value: Variant = stored.get(key)
		if usual[key] is String:
			if value is String and (value in preset.get("frames", []) if key == "frame" else (value == "" or value in DroneDesign.COLORS)):
				tuning[key] = value
		elif (value is float or value is int) and is_finite(float(value)):
			tuning[key] = value
	if not int(tuning["prop_blades"]) in DroneLibrary.BLADES:
		tuning["prop_blades"] = usual["prop_blades"]
	for key: String in ["battery_cells", "battery_mah", "dry_mass_g", "motor_rpm", "motor_thrust_g", "prop_pitch_in", "motor_response_ms"]:
		if float(tuning[key]) <= 0.0:
			tuning[key] = usual[key]
	tuning["camera_tilt"] = clampf(tuning["camera_tilt"], 0.0, 90.0)
	return tuning


## The gates of the race or lesson that was flown.
func _build_gates() -> void:
	var stored: Variant = recording.info.get("gates", [])
	if not stored is Array:
		return
	for g: Variant in stored.slice(0, 200):
		if g is Array and g.size() == 2 and g[0] is String and GateZone.OPENINGS.has(g[0]) and g[1] is Transform3D:
			var node := GateBuilder.create(g[0])
			node.transform = g[1]
			_gates.add_child(node)


## A line through every place, blue where the drone was slow and red where fast.
func _build_trail() -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var moments := PackedVector2Array()
	var indices := PackedInt32Array()
	var count := recording.get_count()
	var fastest := 4.0
	for i in count:
		fastest = maxf(fastest, recording.get_speed(i))
	var last := Vector3.INF
	for i in count:
		var p := recording.get_position(i)
		var joined := i > 0 and not recording.is_cut(i)
		if joined and p.distance_to(last) < 0.2:
			continue
		var way := (p - last).normalized() if joined else Vector3.FORWARD
		var side := way.cross(Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT).normalized()
		var rise := side.cross(way)
		var share := recording.get_speed(i) / fastest
		var color := Color(0.15, 0.55, 1.0).lerp(Color(1.0, 0.85, 0.2), smoothstep(0.1, 0.55, share)).lerp(Color(1.0, 0.16, 0.10), smoothstep(0.55, 0.95, share))
		var first := points.size()
		for k in 3:
			points.append(p)
			normals.append(side * cos(TAU * k / 3.0) + rise * sin(TAU * k / 3.0))
			colors.append(color)
			moments.append(Vector2(i * FlightRecording.STEP, 0.0))
		if joined:
			for k in 3:
				var n := (k + 1) % 3
				indices.append_array([first - 3 + k, first + k, first + n, first - 3 + k, first + n, first - 3 + n])
		last = p
	if indices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = moments
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# --- television cameras -------------------------------------------------------------

## Cuts the flight into shots. Where a camera stands is decided when it is needed.
func _plan_shots() -> Array[Dictionary]:
	var shots: Array[Dictionary] = []
	var from := 0
	var flown := 0.0
	var count := recording.get_count()
	for i in range(1, count):
		var cut := recording.is_cut(i)
		if not cut:
			flown += recording.get_position(i).distance_to(recording.get_position(i - 1))
		var seconds := (i - from) * FlightRecording.STEP
		var left := (count - i) * FlightRecording.STEP
		if cut or ((seconds > SHOT_SECONDS or (flown > SHOT_LENGTH and seconds > SHOT_MINIMUM)) and left > SHOT_MINIMUM):
			shots.append({"from": from, "to": i - 1, "at": null})
			from = i
			flown = 0.0
	shots.append({"from": from, "to": maxi(count - 1, from), "at": null})
	return shots


func get_shot(moment: float) -> int:
	var sample := int(moment * FlightRecording.RATE)
	var low := 0
	var high := _shots.size() - 1
	while low < high:
		var middle := (low + high + 1) / 2
		if _shots[middle]["from"] <= sample:
			low = middle
		else:
			high = middle - 1
	return low


## Always the same place for the same shot, whichever way one jumps to it.
func get_camera_place(index: int) -> Vector3:
	var shot := _shots[index]
	if shot["at"] == null:
		shot["at"] = _find_place(shot, index)
	return shot["at"]


func _find_place(shot: Dictionary, index: int) -> Vector3:
	var path := PackedVector3Array()
	for k in 9:
		path.append(recording.get_position(roundi(lerpf(shot["from"], shot["to"], k / 8.0))))
	var middle := Vector3.ZERO
	for p in path:
		middle += p / path.size()
	var extent := 0.0
	for p in path:
		extent = maxf(extent, p.distance_to(middle))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (index + 1) + recording.get_count()
	var space := get_world_3d().direct_space_state
	var best := middle + Vector3(3.0, 1.5, 3.0)
	var best_score := -INF
	for attempt in 28:
		# Close first; a wide path needs a camera further back.
		var reach := rng.randf_range(3.5, 9.0) + extent * rng.randf_range(0.15, 0.7)
		var foot := path[rng.randi_range(2, 7)] + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * reach
		var ground := _environment.get_ground_height(foot.x, foot.z)
		var eye := Vector3(foot.x, maxf(ground + 1.4, foot.y + rng.randf_range(-3.0, 5.0)), foot.z)
		if not _environment.is_inside_bounds(eye):
			continue
		var score := rng.randf() * 1.5
		var nearest := INF
		for p in path:
			nearest = minf(nearest, eye.distance_to(p))
			if space.intersect_ray(PhysicsRayQueryParameters3D.create(p, eye, 1)).is_empty():
				score += 1.0
		if nearest < 2.0:
			score -= 4.0           # it would fly into the lens
		score -= absf(nearest - 6.0) * 0.12
		# Seen from below there is only sky behind the drone, and no sense of speed.
		score -= clampf(foot.y + 0.8 - eye.y, 0.0, 8.0) * 0.5
		if score > best_score:
			best_score = score
			best = eye
	return best


func _film_beside(_delta: float) -> void:
	var eye := get_camera_place(get_shot(time))
	# The recording knows what comes next, so the camera can move calmly without
	# ever losing the drone.
	var focus := state.position * 0.5
	for offset: float in [-0.15, 0.15]:
		focus += _nearby(time + offset) * 0.25
	var away := eye.distance_to(focus)
	_film.fov = clampf(rad_to_deg(2.0 * atan(1.5 * lerpf(0.5, 1.0, minf(_get_scale(), 1.0)) / maxf(away, 0.1))), 13.0, 68.0)
	_look(eye, focus)


## A place shortly before or after, unless the drone was moved in between.
func _nearby(moment: float) -> Vector3:
	var other := recording.at(clampf(moment, 0.0, length)).position
	return other if other.distance_to(state.position) < 14.0 else state.position


func _film_above(delta: float) -> void:
	var wanted := TOP_HEIGHT
	if _environment.is_indoor():
		var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(
			state.position, state.position + Vector3.UP * TOP_HEIGHT, 1))
		if not hit.is_empty():
			wanted = maxf(hit["position"].y - state.position.y - 0.25, 0.8)
	_top_height = wanted if _top_height == 0.0 else lerpf(_top_height, wanted, 1.0 - exp(-delta * 3.0))
	_film.fov = 55.0
	_film.global_transform = Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), state.position + Vector3.UP * _top_height)


func _look(eye: Vector3, focus: Vector3) -> void:
	var way := focus - eye
	if way.length() < 0.05:
		return
	_film.look_at_from_position(eye, focus, Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.FORWARD)
