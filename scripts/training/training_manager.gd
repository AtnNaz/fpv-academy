class_name TrainingManager
extends Node3D
## Runs a lesson: a list of steps from data/lessons/, each judged from the drone's
## real state. Positions in lesson files are relative to the start position.

signal step_changed(index: int)
signal step_completed(index: int)
signal finished(result: Dictionary)
## Short news for the pilot, already translated.
signal message(text: String, seconds: float)
signal fault_struck
signal demo_changed(running: bool)

const LESSON_DIR := "res://data/lessons/"
const COURSES: Array[String] = ["basic", "tricks", "emergency"]
const PASS_SCORE := 60
const COLLISION_COST := 6
const TIME_COST_PER_SECOND := 0.5
const TIME_COST_LIMIT := 25.0
const ACCURACY_COST := 15.0

static var _lessons: Array[Dictionary] = []

var lesson: Dictionary = {}
var step_index := 0
var progress := 0.0            # 0..1 of the current step
var running := false

var clock := 0.0
var collisions := 0
var faults := FaultSimulator.new()
var demo := TrickDemo.new()

var _drone: Drone
var _environment: SimEnvironment
var _start := Transform3D.IDENTITY
var _marker := GuideMarker.new()
var _gate_nodes := Node3D.new()
var _gates := {}               # step index -> Transform3D
var _hold := 0.0
var _rotation := 0.0
var _last_position := Vector3.ZERO
var _error_sum := 0.0          # deviation while holding, 0 centre .. 1 edge
var _error_time := 0.0
var _impact_wait := 0.0
var _detector := TrickDetector.new()
var _tricks := 0
var _was_reset := false


## All lessons in order, or those of one course.
static func get_lessons(course := "") -> Array[Dictionary]:
	if _lessons.is_empty():
		var files := Array(DirAccess.get_files_at(LESSON_DIR))
		files.sort()
		for file: String in files:
			if file.ends_with(".json"):
				_lessons.append(SaveManager.load_json(LESSON_DIR + file))
	if course != "":
		return _lessons.filter(func(l: Dictionary) -> bool: return get_course(l) == course)
	return _lessons


static func get_course(of: Dictionary) -> String:
	return of.get("course", "basic")


## The lesson after this one in its course; empty after the last.
static func get_next(of: Dictionary) -> Dictionary:
	var course := get_lessons(get_course(of))
	for i in course.size() - 1:
		if course[i]["id"] == of.get("id", ""):
			return course[i + 1]
	return {}


## Lesson texts carry their translations with them: {"tr": ..., "en": ...}.
static func localized(text: Dictionary) -> String:
	var language := TranslationServer.get_locale().left(2)
	return text.get(language, text.get("tr", ""))


static func get_stars(score: int) -> int:
	return 3 if score >= 90 else (2 if score >= 75 else (1 if score >= PASS_SCORE else 0))


func _ready() -> void:
	add_child(_gate_nodes)
	add_child(_marker)
	add_child(demo)
	demo.ended.connect(func() -> void: demo_changed.emit(false))
	faults.struck.connect(func(type: String) -> void:
		fault_struck.emit()
		message.emit(tr("FAULT_" + type.to_upper()), 3.0))


func setup(drone: Drone) -> void:
	_drone = drone
	_drone.impact.connect(func(_speed: float) -> void:
		if running and _impact_wait <= 0.0:
			collisions += 1
			_impact_wait = 1.0)


func start(new_lesson: Dictionary, environment: SimEnvironment) -> void:
	stop()
	lesson = new_lesson
	_environment = environment
	_environment.set_default_gates_enabled(false)
	_start = environment.get_spawn()
	clock = 0.0
	collisions = 0
	_error_sum = 0.0
	_error_time = 0.0
	_was_reset = false
	faults.setup(_drone, _start)
	var steps: Array = lesson["steps"]
	for i in steps.size():
		if steps[i]["type"] == "gate":
			var at := _to_world(steps[i]["at"])
			at.y = environment.get_ground_height(at.x, at.z)
			_gates[i] = Transform3D(_start.basis * Basis(Vector3.UP, deg_to_rad(steps[i]["heading_deg"])), at)
			var node := GateBuilder.create(steps[i]["gate"])
			node.transform = _gates[i]
			_gate_nodes.add_child(node)
	running = true
	_begin_step(0)


func stop() -> void:
	running = false
	demo.stop()
	faults.clear()
	_marker.clear()
	_gates.clear()
	for child in _gate_nodes.get_children():
		_gate_nodes.remove_child(child)
		child.queue_free()
	if _environment != null:
		_environment.set_default_gates_enabled(true)


func get_step() -> Dictionary:
	return lesson["steps"][step_index]


func get_step_count() -> int:
	return lesson["steps"].size()


func get_target() -> Variant:
	return _marker.target if _marker.active else null


## World position and gate transform of the current step, for the test pilot.
func get_step_position() -> Vector3:
	return _to_world(get_step().get("at", [0, 0, 0]))


## [[type, transform], ...] of every gate in this lesson.
func get_gates() -> Array:
	return _gates.keys().map(func(i: int) -> Array: return [lesson["steps"][i]["gate"], _gates[i]])


func get_step_gate() -> Transform3D:
	return _gates.get(step_index, Transform3D.IDENTITY)


func _to_world(at: Array) -> Vector3:
	var p := _start * Vector3(at[0], 0, at[2])
	return Vector3(p.x, _environment.get_ground_height(p.x, p.z) + float(at[1]), p.z)


func _begin_step(index: int) -> void:
	step_index = index
	progress = 0.0
	_hold = 0.0
	_rotation = 0.0
	_last_position = _drone.global_position
	_tricks = 0
	_detector.reset()
	var step := get_step()
	if step.has("fault"):
		faults.start(step["fault"])
	match step["type"]:
		"reach", "hold":
			var p := get_step_position()
			_marker.show_sphere(p, step["radius"], _environment.get_ground_height(p.x, p.z))
		"gate":
			_marker.show_gate(step["gate"], _gates[index])
		"land":
			_marker.show_zone(get_step_position(), step["radius"])
		"demo":
			_marker.clear()
			demo.start(step["trick"], lesson["drone"], get_trick_home())
			demo_changed.emit(true)
		_:
			_marker.clear()
	step_changed.emit(index)


func _physics_process(delta: float) -> void:
	if not running:
		return
	if _drone.is_teleporting():
		_was_reset = true
		return
	if _was_reset:
		_was_reset = false
		if _start_over():
			return
	if get_step()["type"] == "demo":
		progress = demo.get_progress()
		if not demo.running:
			step_completed.emit(step_index)
			_begin_step(step_index + 1)
		return
	faults.update(delta)
	clock += delta
	_impact_wait -= delta
	if _evaluate(get_step(), delta):
		step_completed.emit(step_index)
		if step_index + 1 >= get_step_count():
			_finish()
		else:
			_begin_step(step_index + 1)


## In the advanced courses a reset means a new attempt from take-off: a fault or a
## trick cannot be continued from the launch pad.
func _start_over() -> bool:
	if get_course(lesson) == "basic":
		return false
	var steps: Array = lesson["steps"]
	for i in range(step_index - 1, -1, -1):
		if steps[i]["type"] == "arm":
			faults.clear()
			_begin_step(i)
			return true
	return false


## Where tricks are shown and flown: over the open field in front of the start.
func get_trick_home() -> Transform3D:
	var p := _to_world([0, 0, -22])
	return Transform3D(_start.basis, p)


func is_demo() -> bool:
	return demo.running


func skip_demo() -> void:
	demo.stop()


## True when the step is fulfilled. Also keeps `progress` up to date.
func _evaluate(step: Dictionary, delta: float) -> bool:
	var altitude := _drone.global_position.y - _environment.get_ground_height(
		_drone.global_position.x, _drone.global_position.z)
	match step["type"]:
		"stick":
			var channel := InputProfile.CHANNEL_NAMES.find(step["channel"])
			# Keys move the throttle less far than a stick can go.
			var needed := 0.25 if channel == InputProfile.Channel.THROTTLE else 0.55
			var value: float = RCInput.sticks[channel] * float(step["direction"])
			return _hold_while(value >= needed, 0.25, delta)
		"arm":
			return _drone.armed
		"disarm":
			return not _drone.armed
		"mode":
			var wanted := FlightController.Mode.ACRO if step["mode"] == "acro" else FlightController.Mode.ANGLE
			return _drone.model.flight.mode == wanted
		"altitude":
			var middle := (float(step["min"]) + float(step["max"])) * 0.5
			var inside: bool = altitude >= step["min"] and altitude <= step["max"]
			if inside:
				_count_error(absf(altitude - middle) / (float(step["max"]) - middle), delta)
			return _hold_while(inside, step["hold_s"], delta)
		"reach":
			progress = 0.0
			return _drone.global_position.distance_to(get_step_position()) <= step["radius"]
		"hold":
			var distance := _drone.global_position.distance_to(get_step_position())
			if distance <= step["radius"]:
				_count_error(distance / float(step["radius"]), delta)
			return _hold_while(distance <= step["radius"], step["hold_s"], delta)
		"heading":
			var nose := _start.basis.inverse() * -_drone.global_basis.z
			var heading := rad_to_deg(atan2(nose.x, -nose.z))
			var error := absf(wrapf(heading - float(step["degrees"]), -180.0, 180.0))
			return _hold_while(error <= step["tolerance"] and altitude > 0.4, step["hold_s"], delta)
		"level":
			var tilt := rad_to_deg(_drone.global_basis.y.angle_to(Vector3.UP))
			return _hold_while(tilt <= step["max_tilt_deg"] and altitude >= step["min"]
				and altitude <= step["max"], step["hold_s"], delta)
		"rotation":
			# Signed roll angle, so rocking back and forth does not add up.
			_rotation += rad_to_deg(_drone.angular_velocity.dot(_drone.global_basis.z)) * delta
			progress = clampf(absf(_rotation) / float(step["degrees"]), 0.0, 1.0)
			return progress >= 1.0
		"gate":
			var from := _last_position
			_last_position = _drone.global_position
			return GateZone.crossing(step["gate"], _gates[step_index], from, _last_position) == 1
		"land":
			var p := get_step_position()
			var off := Vector2(_drone.global_position.x - p.x, _drone.global_position.z - p.z).length()
			return off <= step["radius"] and _drone.grounded and not _drone.armed \
				and not _drone.is_crashed and _drone.global_basis.y.y > 0.8
		"trick":
			for event: Array in _detector.update(_drone, delta, altitude, 0):
				if event[0] == step["trick"]:
					_tricks += 1
					message.emit(tr("TRICK_COUNT") % [tr(event[0]), _tricks, int(step["count"])], 1.6)
				elif event[0] in TrickPilot.TRICKS:
					message.emit(tr("TRICK_OTHER") % [tr(event[0]), tr(step["trick"])], 2.2)
			progress = clampf(float(_tricks) / float(step["count"]), 0.0, 1.0)
			return _tricks >= int(step["count"])
		"cut":
			# Only cutting the motors in time counts, not falling to the ground.
			if not faults.is_active() or _drone.armed or _drone.is_crashed:
				return false
			_count_error(clampf(faults.time / float(step["within_s"]), 0.0, 1.0), 1.0)
			message.emit(tr("REACTION_TIME") % faults.time, 3.0)
			return true
	push_error("TrainingManager: unknown step type " + str(step["type"]))
	return true


## Leaving the target loses the time already held gradually rather than at once.
func _hold_while(condition: bool, seconds: float, delta: float) -> bool:
	_hold = _hold + delta if condition else maxf(_hold - delta * 2.0, 0.0)
	progress = clampf(_hold / seconds, 0.0, 1.0)
	return _hold >= seconds


func _count_error(error: float, delta: float) -> void:
	_error_sum += error * delta
	_error_time += delta


func _finish() -> void:
	running = false
	_marker.clear()
	faults.clear()
	var overtime := maxf(clock - float(lesson["par_time_s"]), 0.0)
	var time_cost := minf(overtime * TIME_COST_PER_SECOND, TIME_COST_LIMIT)
	var error := _error_sum / _error_time if _error_time > 0.0 else 0.0
	# The outer edge of a target is still inside, so only the outer half costs points.
	var accuracy_cost := clampf((error - 0.5) * 2.0, 0.0, 1.0) * ACCURACY_COST
	var score := clampi(roundi(100.0 - collisions * COLLISION_COST - time_cost - accuracy_cost), 0, 100)
	finished.emit({"lesson": lesson["id"], "score": score, "stars": get_stars(score), "passed": score >= PASS_SCORE,
		"time": clock, "collisions": collisions, "accuracy": roundi((1.0 - error) * 100.0) if _error_time > 0.0 else -1})
