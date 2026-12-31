class_name FaultSimulator
extends RefCounted
## Things that go wrong in the emergency lessons. Every fault changes what the
## physics works with (motor, battery, wind); only the picture fault is visual.
##
## A fault comes from a lesson step: {"type": "motor", "health": 0.3, "delay_s": 2}.
## "surprise" picks one the student has to recognise.

signal struck(type: String)

const SURPRISES: Array[String] = ["battery", "motor", "wind"]
const RAMP := 1.2              # s until wind and motor loss are complete

## Set by the tests to try every surprise.
static var forced := ""

var type := ""                 # empty while everything works
var wind := Vector3.ZERO       # m/s, to be added to the wind of the map
var noise := 0.0               # 0 clear picture .. 1 snow
var time := 0.0                # since the fault struck

var _drone: Drone
var _home := Transform3D.IDENTITY
var _fault := {}
var _wait := 0.0
var _motor := 0
var _gusts := FastNoiseLite.new()


func setup(drone: Drone, home: Transform3D) -> void:
	clear()
	_drone = drone
	_home = home
	_gusts.frequency = 1.0


func clear() -> void:
	if _drone != null and type == "motor":
		for m in _drone.model.motors:
			m.health = 1.0
	type = ""
	_fault = {}
	wind = Vector3.ZERO
	noise = 0.0
	time = 0.0


func is_active() -> bool:
	return type != ""


func start(fault: Dictionary) -> void:
	clear()
	_fault = fault
	_wait = float(fault.get("delay_s", 0.0)) * randf_range(0.7, 1.3)


func update(delta: float) -> void:
	if _fault.is_empty():
		return
	if type == "":
		_wait -= delta
		if _wait <= 0.0:
			_strike()
		return
	time += delta
	var share := smoothstep(0.0, RAMP, time)
	match type:
		"motor":
			_drone.model.motors[_motor].health = lerpf(1.0, _fault.get("health", 0.42), share) if _fault.get("health", 0.42) > 0.0 else 0.0
		"wind":
			var gusts := 1.0 + 0.45 * _gusts.get_noise_1d(time * 0.7) * 1.6
			var turn := 0.6 * _gusts.get_noise_1d(time * 0.25 + 300.0)
			wind = (_home.basis.x * float(_fault.get("speed", 9.0)) * gusts * share).rotated(Vector3.UP, turn)
		"video":
			# The radio link weakens with distance; height helps.
			var off := _drone.global_position - _home.origin
			var reach := Vector2(off.x, off.z).length() - maxf(off.y - 6.0, 0.0) * 2.0
			var weak := smoothstep(float(_fault.get("from_m", 25.0)), float(_fault.get("to_m", 75.0)), reach)
			noise = clampf(weak * 0.9 + weak * 0.35 * _gusts.get_noise_1d(time * 5.0), 0.0, 0.96)


func _strike() -> void:
	time = 0.0
	type = _fault["type"]
	var shown := type
	if type == "surprise":
		type = forced if forced != "" else SURPRISES[randi() % SURPRISES.size()]
	_motor = randi() % 4
	if type == "battery":
		_drone.model.battery.charge = minf(_drone.model.battery.charge, float(_fault.get("charge", 0.07)))
	struck.emit(shown)
