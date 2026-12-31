class_name RaceManager
extends Node3D
## Runs a race on a TrackData: countdown, ordered checkpoints, laps, penalties.

signal countdown_changed(number: int)      # 3, 2, 1, then 0 for "go"
signal gate_passed(index: int)
signal lap_completed(time: float, is_best: bool)
signal penalty_added(seconds: float)
signal wrong_way
signal ghost_beaten
signal finished(result: Dictionary)

enum State { IDLE, COUNTDOWN, RUNNING, FINISHED, WAITING }

const COLLISION_PENALTY := 2.0
const RESPAWN_PENALTY := 3.0
const PENALTY_COOLDOWN := 1.0
## Top speed and acceleration of the rivals by level.
const RIVALS := [[6.0, 9.0], [8.5, 11.0], [11.5, 14.0]]
const RIVAL_COLORS: Array[String] = ["white", "yellow", "blue"]

var state := State.IDLE
var track: TrackData
var laps := 3
var gates: Array[Transform3D] = []
var opponent: RaceOpponent           # the first and fastest rival, or null
var opponents: Array[RaceOpponent] = []
var ghost: RaceGhost
var level := 1
## A race against other computers: the room says when it starts, and it can not be restarted.
var shared := false
## Who has arrived so far, 0 = player, 1.. = rivals.
var arrivals: Array[int] = []

var clock := 0.0               # since "go", without penalties
var penalty := 0.0
var passed := 0                # gates passed in total
var lap_times := PackedFloat32Array()
var collisions := 0

var _drone: Drone
var _controller: DroneController
var _environment: SimEnvironment
var _marker := GuideMarker.new()
var _gate_nodes := Node3D.new()
var _start := Transform3D.IDENTITY
var _countdown := 0.0
var _last_position := Vector3.ZERO
var _lap_start := 0.0
var _penalty_wait := 0.0


func _ready() -> void:
	add_child(_gate_nodes)
	add_child(_marker)


func setup(drone: Drone, controller: DroneController) -> void:
	_drone = drone
	_controller = controller
	_drone.impact.connect(_on_impact)


func start(new_track: TrackData, environment: SimEnvironment, lap_count: int, rivals: int, new_level := 1, with_ghost := false) -> void:
	_set_up(new_track, environment, lap_count)
	level = new_level
	for i in rivals:
		var rival := RaceOpponent.new()
		add_child(rival)
		# Each one a little slower than the one before, side by side on the grid.
		rival.setup(track, gates, _start, laps, RIVALS[level][0] * (1.0 - i * 0.09), RIVALS[level][1], RIVAL_COLORS[i % 3], Vector3([1.3, -1.3, 2.5][i % 3], 0, 0.6 + (i / 2) * 0.8))
		opponents.append(rival)
	opponent = opponents[0] if rivals > 0 else null
	if with_ghost:
		ghost = RaceGhost.new()
		add_child(ghost)
		ghost.setup(track, _drone)
	_begin_countdown()


func _set_up(new_track: TrackData, environment: SimEnvironment, lap_count: int) -> void:
	stop()
	track = new_track
	_environment = environment
	laps = lap_count
	_environment.set_default_gates_enabled(false)
	for g in track.gates:
		var node := GateBuilder.create(g.type)
		node.transform = g.get_transform(environment)
		_gate_nodes.add_child(node)
		gates.append(node.transform)
	_start = track.get_start(environment)


## Everybody else is flown on another computer. Waits for begin().
func start_shared(new_track: TrackData, environment: SimEnvironment, lap_count: int, room: LanRoom, same_drone: bool) -> void:
	_set_up(new_track, environment, lap_count)
	shared = true
	var line := _start
	var own := room.get_own().slot
	_start = _get_place(line, own)
	for p: LanRoom.Pilot in room.pilots.values():
		if p.slot < 0 or p.id == room.own_id:
			continue
		var rival := RemotePilot.new()
		add_child(rival)
		rival.setup_remote(p, _get_place(line, p.slot), same_drone)
		opponents.append(rival)
	opponent = opponents[0] if not opponents.is_empty() else null
	state = State.WAITING
	_reset_counts()
	_controller.locked = true
	_show_next_gate()


## The countdown of a shared race.
func begin() -> void:
	if state == State.WAITING:
		_start_counting()


## Places on the grid: rows of five from the middle outwards. A place that is taken by a
## wall or a kerb moves back to the start itself; the drones can not touch each other.
func _get_place(line: Transform3D, slot: int) -> Transform3D:
	var side: float = [0.0, 1.3, -1.3, 2.6, -2.6][slot % 5]
	var place := line.translated_local(Vector3(side, 0, (slot / 5) * 1.6))
	place.origin.y = _environment.get_ground_height(place.origin.x, place.origin.z) + 0.08
	if absf(place.origin.y - line.origin.y) > 0.6:
		return line
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = SphereShape3D.new()
	query.shape.radius = 0.35
	query.transform = place.translated(Vector3.UP * 0.5)
	query.collision_mask = 1
	return place if get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty() else line


func restart() -> void:
	if track != null and not shared:
		start(track, _environment, laps, opponents.size(), level, ghost != null)


func stop() -> void:
	state = State.IDLE
	shared = false
	for child in _gate_nodes.get_children():
		_gate_nodes.remove_child(child)
		child.queue_free()
	gates.clear()
	for rival in opponents:
		remove_child(rival)
		rival.queue_free()
	opponents.clear()
	opponent = null
	if ghost != null:
		ghost.queue_free()
		ghost = null
	_marker.clear()
	if _environment != null:
		_environment.set_default_gates_enabled(true)


## Back to the last gate after a crash, for a time penalty.
func respawn() -> void:
	if state != State.RUNNING:
		return
	var at := _start
	if passed > 0:
		var index := (passed - 1) % gates.size()
		var center := GateZone.get_center(track.gates[index].type, gates[index])
		at = Transform3D(gates[index].basis, center - gates[index].basis.z * 1.5)
	_add_penalty(RESPAWN_PENALTY)
	var charge := _drone.model.battery.charge
	_drone.reset_to(at)
	_drone.model.battery.charge = charge
	_last_position = at.origin
	# In the air there is no time to wait for the throttle stick.
	_arm_player.call_deferred(passed == 0)


func get_next_gate() -> int:
	return passed % gates.size() if not gates.is_empty() else 0


func get_lap() -> int:
	return clampi((passed - 1) / maxi(gates.size(), 1) + 1, 1, laps)


func get_lap_clock() -> float:
	return clock + penalty - _lap_start if passed > 0 else 0.0


## 1 = leading. Compares gates passed, then distance to the next gate.
func get_rank() -> int:
	var rank := 1
	var next := gates[get_next_gate()].origin
	for rival in opponents:
		if rival.gates_passed > passed or (rival.gates_passed == passed \
				and rival.drone.global_position.distance_to(next) < _drone.global_position.distance_to(next)):
			rank += 1
	return rank


## Names in the order of a shared race, the leader first: [name, colour, is the own one].
func get_running_order(own: LanRoom.Pilot) -> Array:
	var next := gates[get_next_gate()].origin
	var list := [[own.place == LanRoom.Place.FINISHED, own.total, passed, _drone.global_position.distance_to(next), own.name, own.color(), true]]
	for rival in opponents:
		var p := (rival as RemotePilot).pilot
		if p.place != LanRoom.Place.GONE:
			var ahead := gates[p.passed % gates.size()].origin
			list.append([rival.finished, p.total, p.passed, rival.drone.global_position.distance_to(ahead), p.name, p.color(), false])
	list.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0]
		if a[0]:
			return a[1] < b[1]
		return a[2] > b[2] if a[2] != b[2] else a[3] < b[3])
	return list.map(func(e: Array) -> Array: return e.slice(4))


func get_target() -> Variant:
	return _marker.target if _marker.active else null


func _begin_countdown() -> void:
	_reset_counts()
	_start_counting()


func _reset_counts() -> void:
	clock = 0.0
	penalty = 0.0
	passed = 0
	collisions = 0
	arrivals.clear()
	_lap_start = 0.0
	lap_times.clear()
	_drone.reset_to(_start)
	_controller.locked = true
	_last_position = _start.origin


func _start_counting() -> void:
	_countdown = 3.999
	state = State.COUNTDOWN
	_show_next_gate()
	countdown_changed.emit(3)


func _physics_process(delta: float) -> void:
	match state:
		State.COUNTDOWN:
			var before := int(_countdown)
			_countdown -= delta
			var now := int(_countdown)
			if _countdown <= 1.0:
				state = State.RUNNING
				_controller.locked = false
				_arm_player(true)
				for rival in opponents:
					rival.go()
				countdown_changed.emit(0)
			elif now != before:
				countdown_changed.emit(now)
		State.RUNNING:
			clock += delta
			_penalty_wait -= delta
			for i in opponents.size():
				if opponents[i].finished and not i + 1 in arrivals:
					arrivals.append(i + 1)
			_check_gate()
			if ghost != null and passed > 0 and state == State.RUNNING:
				ghost.advance(delta)


func _check_gate() -> void:
	if _drone.is_teleporting():
		return
	var position_now := _drone.global_position
	var index := get_next_gate()
	var direction := GateZone.crossing(track.gates[index].type, gates[index], _last_position, position_now)
	_last_position = position_now
	if direction == -1:
		wrong_way.emit()
	if direction != 1:
		return
	passed += 1
	gate_passed.emit(index)
	if index == 0:
		if passed > 1:
			var time := clock + penalty - _lap_start
			var best: bool = lap_times.is_empty() or time < Array(lap_times).min()
			lap_times.append(time)
			lap_completed.emit(time, best)
			if ghost != null and ghost.finish_lap(time):
				ghost_beaten.emit()
		_lap_start = clock + penalty
		if ghost != null:
			ghost.start_lap()
		if lap_times.size() >= laps:
			_finish()
			return
	_show_next_gate()


func _finish() -> void:
	state = State.FINISHED
	_marker.clear()
	if ghost != null:
		ghost.hide_ghost()
	arrivals.append(0)
	finished.emit({
		"track": track.id, "track_name": track.title, "track_builtin": track.builtin, "map": track.map,
		"laps": laps, "total_time": clock + penalty, "penalty": penalty,
		"lap_times": Array(lap_times), "best_lap": Array(lap_times).min(),
		"collisions": collisions, "checkpoints": passed, "order": _get_order(),
		"position": 1 + opponents.filter(func(r: RaceOpponent) -> bool: return r.finished).size() if opponent != null else 0,
		"won": opponent != null and not opponents.any(func(r: RaceOpponent) -> bool: return r.finished)})


## Everyone in order of arrival; those still flying follow by gates passed.
func _get_order() -> Array[int]:
	var order := arrivals.duplicate()
	var flying := range(1, opponents.size() + 1).filter(func(i: int) -> bool: return not i in order)
	flying.sort_custom(func(a: int, b: int) -> bool: return opponents[a - 1].gates_passed > opponents[b - 1].gates_passed)
	order.append_array(flying)
	return order


func _show_next_gate() -> void:
	var index := get_next_gate()
	_marker.show_gate(track.gates[index].type, gates[index], GuideMarker.WHITE if index == 0 else GuideMarker.RED)


func _arm_player(wait_for_throttle: bool) -> void:
	_controller.waiting_for_throttle = wait_for_throttle and RCInput.is_self_centering()
	_drone.set_armed(true)


func _on_impact(_speed: float) -> void:
	if state != State.RUNNING or _penalty_wait > 0.0:
		return
	collisions += 1
	_add_penalty(COLLISION_PENALTY)


func _add_penalty(seconds: float) -> void:
	_penalty_wait = PENALTY_COOLDOWN
	penalty += seconds
	penalty_added.emit(seconds)
