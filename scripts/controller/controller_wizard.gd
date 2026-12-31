class_name ControllerWizard
extends RefCounted
## Guided setup: learns the range of every axis, then which axis and direction
## belongs to each channel. Works on plain axis values, so it can be tested
## without a device and makes no assumption about any controller's layout.

enum Step { REST, RANGE, THROTTLE, YAW, PITCH, ROLL, DONE }

const HOLD_TIME := 0.35         # seconds a stick must be held to count
const ENTER := 0.6              # share of an axis' range that counts as "moved"
const LEAVE := 0.25             # and as "returned"

var step := Step.REST
var rest := PackedFloat32Array()
var low := PackedFloat32Array()
var high := PackedFloat32Array()
var waiting_for_return := false
var candidate := -1             # axis currently being held
var hold := 0.0                 # 0..1

var _assigned := {}             # Channel -> [axis, direction]


func _init() -> void:
	for a: PackedFloat32Array in [rest, low, high]:
		a.resize(InputProfile.AXIS_COUNT)


## Confirms the REST and RANGE steps, which only the user can judge.
func next(raw: PackedFloat32Array) -> void:
	if step == Step.REST:
		for i in InputProfile.AXIS_COUNT:
			rest[i] = raw[i]
			low[i] = raw[i]
			high[i] = raw[i]
		step = Step.RANGE
	elif step == Step.RANGE and can_continue():
		step = Step.THROTTLE
		waiting_for_return = true


## An axis that has never moved reads zero wherever it stands. Its first report
## tells where it was resting, which decides what kind of throttle this is.
func correct_rest(i: int, value: float) -> void:
	if step == Step.RANGE and rest[i] == 0.0:
		rest[i] = value
		low[i] = value
		high[i] = value


## At least four axes must have been moved through a useful range.
func can_continue() -> bool:
	if step != Step.RANGE:
		return step == Step.REST
	return moved_axis_count() >= 4


func moved_axis_count() -> int:
	var count := 0
	for i in InputProfile.AXIS_COUNT:
		if high[i] - low[i] > 0.8:
			count += 1
	return count


## Call every frame. Returns true when the step changed.
func update(raw: PackedFloat32Array, delta: float) -> bool:
	if step == Step.RANGE:
		for i in InputProfile.AXIS_COUNT:
			low[i] = minf(low[i], raw[i])
			high[i] = maxf(high[i], raw[i])
		return false
	if step < Step.THROTTLE or step >= Step.DONE:
		return false

	var strongest := -1
	var amount := 0.0
	for i in InputProfile.AXIS_COUNT:
		if high[i] - low[i] <= 0.8 or _is_assigned(i):
			continue
		var moved := absf(_travel(i, raw[i]))
		if moved > amount:
			amount = moved
			strongest = i
	if waiting_for_return:
		if amount < LEAVE:
			waiting_for_return = false
		return false
	if amount < ENTER:
		candidate = -1
		hold = 0.0
		return false
	if strongest != candidate:
		candidate = strongest
		hold = 0.0
	hold += delta / HOLD_TIME
	if hold < 1.0:
		return false
	_assigned[_channel_for(step)] = [candidate, signf(_travel(candidate, raw[candidate]))]
	candidate = -1
	hold = 0.0
	waiting_for_return = true
	step = (step + 1) as Step
	return true


## Applies the result to a profile, keeping its expo and switch settings.
func apply_to(profile: InputProfile) -> void:
	for channel: int in _assigned:
		var a: int = _assigned[channel][0]
		profile.axis[channel] = a
		profile.inverted[channel] = _assigned[channel][1] < 0.0
		var middle := rest[a]
		if channel == InputProfile.Channel.THROTTLE:
			# A throttle that rested near one end stays where it is put: a radio.
			var position := inverse_lerp(low[a], high[a], rest[a])
			profile.self_centering_throttle = position > 0.25 and position < 0.75
			if not profile.self_centering_throttle:
				middle = (low[a] + high[a]) * 0.5
		profile.set_calibration(channel, low[a], middle, high[a])


## Movement away from rest as a share of the travel available on that side.
func _travel(i: int, value: float) -> float:
	var offset := value - rest[i]
	var room := (high[i] - rest[i]) if offset > 0.0 else (rest[i] - low[i])
	return offset / room if room > 0.3 else 0.0


func _is_assigned(i: int) -> bool:
	for channel: int in _assigned:
		if _assigned[channel][0] == i:
			return true
	return false


static func _channel_for(s: Step) -> int:
	return {Step.THROTTLE: InputProfile.Channel.THROTTLE, Step.YAW: InputProfile.Channel.YAW,
		Step.PITCH: InputProfile.Channel.PITCH, Step.ROLL: InputProfile.Channel.ROLL}[s]
