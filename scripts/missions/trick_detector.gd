class_name TrickDetector
extends RefCounted
## Recognises acrobatics from the drone's motion alone: attitude, turn rates,
## path and surroundings. Returns events as [name key, points].

const FULL_TURN := 340.0       # degrees that count as a complete turn

var _roll := 0.0
var _flip := 0.0
var _yaw := 0.0
var _still := 0.0
var _flip_path := 0.0
var _inverted := 0.0
var _low := 0.0
var _low_ready := true
var _dive_from := 0.0
var _diving := false
var _half := 0                 # split-S: 0 upright, 1 rolled onto its back
var _since_half := Vector3.ZERO
var _split_from := Vector3.ZERO
var _in_gap := false
var _gap_wait := 0.0


func reset() -> void:
	_roll = 0.0
	_flip = 0.0
	_yaw = 0.0
	_flip_path = 0.0
	_inverted = 0.0
	_low = 0.0
	_diving = false
	_half = 0
	_since_half = Vector3.ZERO
	_in_gap = false


## enclosure: how many of eight rays around the direction of travel hit something close.
func update(drone: Drone, delta: float, altitude: float, enclosure: int) -> Array:
	var events := []
	var body := drone.global_basis
	var spin := drone.angular_velocity
	var speed := drone.get_speed()
	var rates := Vector3(spin.dot(body.x), spin.dot(body.y), spin.dot(body.z)) * (180.0 / PI)

	# Turns add up while they continue and are forgotten after a calm moment.
	_still = _still + delta if rates.length() < 70.0 else 0.0
	if _still > 0.25:
		_roll = 0.0
		_flip = 0.0
		_yaw = 0.0
		_flip_path = 0.0
	_roll += rates.z * delta
	_flip += rates.x * delta
	_yaw += rates.y * delta
	_flip_path += speed * delta
	if absf(_roll) >= FULL_TURN:
		events.append(["TRICK_ROLL", 100])
		_roll -= signf(_roll) * 360.0
	if absf(_flip) >= FULL_TURN:
		# The same rotation along a wide path is a loop rather than a flip.
		events.append(["TRICK_LOOP", 250] if _flip_path > 14.0 else ["TRICK_FLIP", 120])
		_flip -= signf(_flip) * 360.0
		_flip_path = 0.0
	if absf(_yaw) >= FULL_TURN:
		events.append(["TRICK_SPIN", 60])
		_yaw -= signf(_yaw) * 360.0

	_watch_split_s(body, rates, delta, drone, events)
	_inverted = _inverted + delta if body.y.y < -0.6 and altitude > 1.0 else 0.0
	if _inverted > 0.7:
		events.append(["TRICK_INVERTED", 150])
		_inverted = -2.0

	if altitude < 1.4 and speed > 12.0:
		_low += delta
		if _low > 0.8 and _low_ready:
			events.append(["TRICK_LOW_PASS", 130])
			_low_ready = false
	else:
		_low = 0.0
		if altitude > 3.0:
			_low_ready = true

	if drone.linear_velocity.y < -9.0:
		if not _diving:
			_diving = true
			_dive_from = drone.global_position.y
	elif _diving and drone.linear_velocity.y > -2.0:
		_diving = false
		if _dive_from - drone.global_position.y > 10.0:
			events.append(["TRICK_DIVE", 180])

	_gap_wait -= delta
	if enclosure >= 6 and speed > 4.0:
		_in_gap = true
	elif _in_gap and enclosure <= 4:
		_in_gap = false
		if _gap_wait <= 0.0:
			_gap_wait = 1.5
			events.append(["TRICK_GAP", 220])
	return events


## Half a roll onto the back, then half a loop downwards: the drone leaves the
## other way round and lower.
func _watch_split_s(body: Basis, rates: Vector3, delta: float, drone: Drone, events: Array) -> void:
	_since_half += rates * delta
	if _half == 0:
		if body.y.y > 0.8:
			_since_half = Vector3.ZERO
			_split_from = Vector3(-body.z.x, drone.global_position.y, -body.z.z)
		elif body.y.y < -0.75:
			if absf(_since_half.z) > 80.0 and absf(_since_half.x) < 60.0:
				_half = 1
			_since_half = Vector3.ZERO
			if _half == 0:
				_half = -1      # came onto its back in another way
	elif body.y.y > 0.6:
		if _half == 1 and absf(_since_half.x) > 80.0 and absf(_since_half.z) < 80.0 and drone.global_position.y < _split_from.y - 1.0 \
				and Vector2(-body.z.x, -body.z.z).dot(Vector2(_split_from.x, _split_from.z)) < 0.0:
			events.append(["TRICK_SPLIT_S", 200])
		_half = 0
		_since_half = Vector3.ZERO
