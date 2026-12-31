class_name RaceOpponent
extends Node3D
## A second real drone flown by AutoPilot. It obeys the same physics as the
## player but does not collide with them.

var drone: Drone
var gates_passed := 0          # over the whole race
var finished := false

var _pilot := AutoPilot.new()
var _track: TrackData
var _gates: Array[Transform3D] = []
var _total := 0
var _last_position := Vector3.ZERO
var _stuck_time := 0.0


func setup(track: TrackData, gates: Array[Transform3D], start: Transform3D, laps: int, speed: float,
		acceleration := 11.0, color := "white", place := Vector3(1.3, 0, 0.6)) -> void:
	_track = track
	_gates = gates.duplicate()   # the race clears its own list when it stops
	_total = laps * gates.size() + 1
	drone = preload("res://scenes/drone/drone.tscn").instantiate()
	add_child(drone)
	var visual := DroneVisual.new()
	add_child(visual)
	visual.setup(drone)
	visual.rebuild(DroneLibrary.get_frame("race_x"), color)
	drone.model.battery.infinite = true
	drone.model.flight.max_tilt = deg_to_rad(50.0)
	_pilot.setup(drone)
	_pilot.top_speed = speed
	_pilot.acceleration = acceleration
	drone.reset_to(start.translated_local(place))
	_last_position = start.origin


func go() -> void:
	drone.set_armed(true)


func _physics_process(delta: float) -> void:
	if drone == null or finished or drone.is_teleporting() or not (drone.armed or drone.is_crashed):
		return
	var index := gates_passed % _gates.size()
	var gate := _gates[index]
	var type := _track.gates[index].type
	var forward := -gate.basis.z
	if GateZone.crossing(type, gate, _last_position, drone.global_position) == 1:
		gates_passed += 1
		_stuck_time = 0.0
		if gates_passed >= _total:
			finished = true
			drone.set_armed(false)
			return
	_last_position = drone.global_position
	_stuck_time += delta
	if drone.is_crashed or _stuck_time > 14.0:
		_put_back()
		return
	# Slow down when the next gate needs a sharp turn.
	var next := _gates[(index + 1) % _gates.size()]
	var turn := forward.angle_to(next.origin - gate.origin)
	_pilot.fly_through(GateZone.get_center(type, gate), forward, lerpf(_pilot.top_speed * 0.85, 3.5, clampf(turn / 2.2, 0, 1)))


func _put_back() -> void:
	_stuck_time = 0.0
	var index := gates_passed % _gates.size()
	var gate := _gates[index]
	var center := GateZone.get_center(_track.gates[index].type, gate)
	drone.reset_to(Transform3D(gate.basis, center + gate.basis.z * 5.0))
	drone.is_crashed = false
	_last_position = center + gate.basis.z * 5.0
	(func() -> void: drone.set_armed(true)).call_deferred()
