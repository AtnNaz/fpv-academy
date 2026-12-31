extends MissionMode
## Freestyle for points. Tricks chain into a combo; a crash loses what has not
## been banked yet.

const COMBO_TIME := 3.0
const MAX_MULTIPLIER := 6

var _detector := TrickDetector.new()
var _pot := 0
var _multiplier := 1
var _combo_left := 0.0
var _last := ""
var _best_combo := 0
var _tricks := 0


func _prepare() -> void:
	time_limit = by_level(150, 120, 90)


func _tick(delta: float) -> void:
	if not drone.armed:
		return
	for event: Array in _detector.update(drone, delta, get_altitude(), _enclosure()):
		var points: int = event[1]
		if event[0] == _last:
			points /= 2              # variety pays
		elif _combo_left > 0.0:
			_multiplier = mini(_multiplier + 1, MAX_MULTIPLIER)
		_last = event[0]
		_pot += points
		_tricks += 1
		_combo_left = COMBO_TIME
		message.emit("%s   +%d" % [tr(event[0]), points], 1.2)
		sound.emit("gate")
	if _combo_left > 0.0:
		_combo_left -= delta
		if _combo_left <= 0.0:
			_bank()


func _bank() -> void:
	if _pot > 0:
		var total := _pot * _multiplier
		_best_combo = maxi(_best_combo, total)
		add_score(total, tr("TRICK_BANKED") % _multiplier)
		sound.emit("lap")
	_pot = 0
	_multiplier = 1
	_combo_left = 0.0
	_last = ""


func _on_crash() -> void:
	super._on_crash()
	if _pot > 0:
		message.emit(tr("TRICK_LOST"), 2.0)
	_pot = 0
	_multiplier = 1
	_combo_left = 0.0
	_detector.reset()


func finish(success: bool) -> void:
	_bank()
	super.finish(success)


## How many of eight rays around the direction of travel meet something within 2.6 m.
func _enclosure() -> int:
	var travel := drone.linear_velocity
	if travel.length() < 3.0:
		return 0
	travel = travel.normalized()
	var side := travel.cross(Vector3.UP if absf(travel.y) < 0.9 else Vector3.RIGHT).normalized()
	var over := side.cross(travel)
	var hits := 0
	for i in 8:
		var direction := side * cos(TAU * i / 8.0) + over * sin(TAU * i / 8.0)
		if not _cast(drone.global_position, drone.global_position + direction * 2.6).is_empty():
			hits += 1
	return hits


func get_status() -> Array:
	var pending := tr("TRICK_COMBO") % [_pot, _multiplier] if _pot > 0 else tr("TRICK_HINT")
	return [tr("MISSION_SCORE_TIME") % [score, ceili(get_time_left())], pending, _combo_left / COMBO_TIME if _pot > 0 else -1.0]


func _result_rows() -> Array:
	return [["RESULT_TRICKS", str(_tricks)], ["RESULT_BEST_COMBO", str(_best_combo)]]
