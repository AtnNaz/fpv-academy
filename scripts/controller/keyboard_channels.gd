class_name KeyboardChannels
extends RefCounted
## Turns on/off keys into smoothly moving virtual sticks.

const ATTACK := 3.5         # stick travel per second while a key is held
const RELEASE := 6.0        # travel per second back to centre
const REACH := 0.7          # full deflection is too coarse for a key press
const THROTTLE_REACH := 0.3   # above hover; a key gives no fine control over 8 g of thrust

var sticks := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])


func reset() -> void:
	sticks.fill(0.0)


func update(dt: float) -> void:
	_move(InputProfile.Channel.ROLL, Input.get_axis(&"key_roll_left", &"key_roll_right") * REACH, dt)
	_move(InputProfile.Channel.PITCH, Input.get_axis(&"key_pitch_back", &"key_pitch_forward") * REACH, dt)
	_move(InputProfile.Channel.YAW, Input.get_axis(&"key_yaw_left", &"key_yaw_right") * REACH, dt)
	# Throttle down may go all the way, so the drone can always be landed.
	var throttle := Input.get_axis(&"key_throttle_down", &"key_throttle_up")
	_move(InputProfile.Channel.THROTTLE,
		throttle * THROTTLE_REACH if throttle > 0.0 else throttle, dt)


func _move(channel: InputProfile.Channel, target: float, dt: float) -> void:
	var current := sticks[channel]
	var speed := ATTACK if absf(target) > absf(current) else RELEASE
	sticks[channel] = move_toward(current, target, speed * dt)
