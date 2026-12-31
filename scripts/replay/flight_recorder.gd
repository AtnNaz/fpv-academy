class_name FlightRecorder
extends Node
## Writes down every flight while it happens. Starts by itself with the first
## take-off and keeps a second and a half from before it.

const LEAD_IN := 60       # samples kept while the motors are still off
const SPARE := 1200       # samples beyond the limit before the start is cut away

var drone: Drone
var recording: FlightRecording

var _tick := 0
var _every := 6
var _started := false
var _cut := false


func track(target: Drone) -> void:
	drone = target
	_every = maxi(roundi(Engine.physics_ticks_per_second / FlightRecording.RATE), 1)
	drone.impact.connect(func(speed: float) -> void:
		if recording != null and recording.get_count() > 0:
			recording.impacts.append([recording.get_length(), clampf(speed / 9.0, 0.15, 1.0)]))


func begin() -> void:
	recording = FlightRecording.new()
	_tick = 0
	_started = false
	_cut = false


func discard() -> void:
	recording = null


## Ends the recording and returns it, or null if there was no flight.
func finish(info: Dictionary) -> FlightRecording:
	var done := recording if _started else null
	recording = null
	if done != null:
		done.info = info
	return done


func _physics_process(_delta: float) -> void:
	if recording == null or drone == null:
		return
	if drone.is_teleporting():
		_cut = true
		return
	_tick += 1
	if _tick % _every != 0:
		return
	var motors := drone.model.motors
	recording.add(drone.global_position, drone.global_basis.get_rotation_quaternion(),
		[motors[0].speed, motors[1].speed, motors[2].speed, motors[3].speed], drone.get_sticks(), drone.armed, _cut)
	_cut = false
	_started = _started or drone.armed
	var count := recording.get_count()
	if not _started and count > LEAD_IN:
		recording.drop_first(count - LEAD_IN)
	elif count > int(FlightRecording.LIMIT * FlightRecording.RATE) + SPARE:
		recording.drop_first(SPARE)
