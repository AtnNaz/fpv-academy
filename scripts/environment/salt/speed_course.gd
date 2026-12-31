class_name SpeedCourse
extends Node3D
## Measures passes through the timed stretch of a straight course along Z, in both
## directions. The average between the two portals counts, as in real record runs.

signal entered
signal passed(speed: float, record: bool, valid: bool)   # m/s

const HALF_WIDTH := 13.0
const HEIGHT := 12.0
const MOST_TILT := deg_to_rad(97.0)   # the strongest drones climb even at 88 degrees

var trap := 100.0              # half length of the timed stretch, m
var drone: Drone               # null = nothing is measured

var last := 0.0                # m/s, average of the last pass
var peak := 0.0                # highest speed inside the stretch since the start
var passes := 0
var _by_direction := {}        # -1 / +1 -> average of the last pass that way
var _direction := 0            # way of the running pass, 0 = none
var _entered_at := 0.0
var _windy := false
var _clock := 0.0
var _last_position := Vector3.INF
var _hold_height := INF        # INF = no height is held
var _trim := 0.0


## Sets the tilt limit of ANGLE mode; call it every physics tick. The limit goes as
## far as the present thrust still carries the drone. Full throttle with the stick fully forward then means level flight at top
## speed. Real flight controllers protect their height in the same way.
func update_tilt_limit(target: Drone, usual: float, delta: float) -> void:
	var thrust := 0.01
	for m in target.model.motors:
		thrust += m.thrust
	var here := target.global_position.y
	# With the stick at its stop the height of that moment is kept.
	var full := target.get_stick_lean() > 0.95
	if not full or target.is_teleporting():
		_hold_height = INF
		_trim = 0.0
	elif _hold_height == INF:
		_hold_height = here
	var climb := target.linear_velocity.y
	if full:
		climb -= clampf((_hold_height - here) * 1.0, -15.0, 5.0)
	# At speed the air pushes on frame and rotors too, up or down.
	var weight := target.mass * 9.81
	var air := clampf(target.model.force.y - thrust * target.global_basis.y.y, -0.5 * weight, 1.5 * weight)
	var lift := target.mass * (9.81 - clampf(climb * 2.5, -20.0, 20.0)) - air
	var wanted := acos(clampf(lift / thrust, -0.12, 1.0)) + _trim
	# Heavy, weak drones turn slowly and would tip over from more than this.
	var most := minf(deg_to_rad(80.0 + 3.0 * thrust / weight), MOST_TILT)
	var least := minf(usual, MOST_TILT)
	if full and thrust > weight * 1.3:
		# The weakest drones cannot even carry the usual tilt at speed.
		least = minf(least, deg_to_rad(25.0))
	# The attitude always trails the command a little; the trim makes up for it.
	var settled := absf(target.global_basis.y.angle_to(Vector3.UP) - target.model.flight.max_tilt) < 0.10
	if full and settled:
		_trim = clampf(_trim + climb * 0.07 * delta, -0.12, 0.12)
	target.model.flight.max_tilt = clampf(wanted, least, maxf(most, least))


func start(target: Drone) -> void:
	drone = target
	last = 0.0
	peak = 0.0
	passes = 0
	_by_direction.clear()
	_direction = 0
	_last_position = Vector3.INF


func stop() -> void:
	drone = null


func is_measuring() -> bool:
	return drone != null and _direction != 0


## Mean of one pass each way, which cancels the wind. 0 until both are flown.
func get_two_way() -> float:
	return (_by_direction[-1] + _by_direction[1]) * 0.5 if _by_direction.size() == 2 else 0.0


func _physics_process(delta: float) -> void:
	if drone == null:
		return
	_clock += delta
	var here := drone.global_position
	var before := _last_position
	_last_position = here
	if before == Vector3.INF or drone.is_teleporting() or before.distance_to(here) > 5.0 or drone.is_crashed:
		_direction = 0
		return
	if _direction != 0:
		peak = maxf(peak, drone.get_speed())
		_windy = _windy or drone.model.wind.length() > 0.1
	for end: float in [-trap, trap]:
		if (before.z > end) == (here.z > end):
			continue
		# Exact moment between two physics steps.
		var part := (end - before.z) / (here.z - before.z)
		var at := before.lerp(here, part)
		var moment := _clock - delta * (1.0 - part)
		var way := 1 if here.z > before.z else -1
		if absf(at.x) > HALF_WIDTH or at.y > HEIGHT:
			_direction = 0
		elif signf(end) != way:
			_direction = way
			_entered_at = moment
			_windy = drone.model.wind.length() > 0.1
			entered.emit()
		elif _direction == way:
			_direction = 0
			_finish(trap * 2.0 / maxf(moment - _entered_at, 0.01), way)


func _finish(speed: float, way: int) -> void:
	last = speed
	passes += 1
	_by_direction[way] = speed
	# With wind a single pass says little, so it never becomes a record.
	var record := not _windy and ProfileManager.record_speed(drone.config.id, speed)
	passed.emit(speed, record, not _windy)
