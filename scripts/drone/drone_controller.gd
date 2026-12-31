class_name DroneController
extends Node
## Connects the pilot to a drone: feeds RCInput channels to it each physics tick
## and handles the arming rules.

signal arm_refused(reason_key: String)

var drone: Drone
var enabled := false:
	set(value):
		enabled = value
		if not value and drone != null:
			drone.set_sticks(0, 0, 0, 0)

## A self-centring stick rests at hover thrust, so arming would make the drone
## jump. Throttle therefore stays at zero after arming until the stick is raised.
var waiting_for_throttle := false
## Holds the drone during a race countdown: no arming, no stick input.
var locked := false


func _physics_process(_delta: float) -> void:
	if not enabled or drone == null:
		return
	if locked:
		drone.set_sticks(0, 0, 0, 0)
		return
	var throttle := RCInput.get_throttle(drone.get_hover_throttle())
	if waiting_for_throttle:
		if RCInput.sticks[InputProfile.Channel.THROTTLE] > 0.08:
			waiting_for_throttle = false
		else:
			throttle = 0.0
	drone.set_sticks(
		RCInput.sticks[InputProfile.Channel.ROLL],
		RCInput.sticks[InputProfile.Channel.PITCH],
		RCInput.sticks[InputProfile.Channel.YAW],
		throttle)


func toggle_arm() -> void:
	request_arm(not drone.armed)


## Also used by a radio's arm switch, which asks for a definite state.
func request_arm(wanted: bool) -> void:
	if not wanted:
		drone.set_armed(false)
		return
	if drone.armed or locked:
		return
	if RCInput.is_self_centering():
		waiting_for_throttle = true
	elif RCInput.get_throttle(0.0) > 0.05:
		# Same safety rule as a real flight controller.
		arm_refused.emit("MSG_THROTTLE_HIGH")
		return
	if (drone.is_crashed or drone.is_on_back()) and drone.global_basis.y.y < 0.3:
		arm_refused.emit("MSG_FLIPPED")
		return
	drone.set_armed(true)


func toggle_mode() -> void:
	var acro := drone.model.flight.mode == FlightController.Mode.ACRO
	drone.set_mode(FlightController.Mode.ANGLE if acro else FlightController.Mode.ACRO)
