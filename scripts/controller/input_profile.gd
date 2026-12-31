class_name InputProfile
extends RefCounted
## Everything that turns one device's raw axes and buttons into flight controls:
## channel mapping, calibration, shaping and switch bindings.

enum Channel { ROLL, PITCH, YAW, THROTTLE }
const CHANNEL_NAMES: Array[String] = ["roll", "pitch", "yaw", "throttle"]
const AXIS_COUNT := 10

var profile_name := ""
## True when the throttle stick springs back to the centre, as on a gamepad.
## Centre then means hover thrust. False for a radio's throttle, which stays put.
var self_centering_throttle := true

var axis := PackedInt32Array([2, 3, 0, 1])
var inverted: Array[bool] = [false, false, false, false]
var deadzone := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var expo := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var sensitivity := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])

## Calibrated raw range of each channel's axis.
var low := PackedFloat32Array([-1.0, -1.0, -1.0, -1.0])
var center := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var high := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])

## Action name -> {"button": n} or {"axis": n, "above": bool}, optionally with
## "switch": true when the action should follow the position of a switch instead
## of toggling on every press.
var actions := {}


static func load_file(path: String) -> InputProfile:
	return from_dict(SaveManager.load_json(path))


static func from_dict(d: Dictionary) -> InputProfile:
	var p := InputProfile.new()
	p.profile_name = str(d.get("name", ""))
	p.self_centering_throttle = d.get("throttle_mode", "self_centering") == "self_centering"
	var channels: Dictionary = d.get("channels", {})
	for i in 4:
		var c: Dictionary = channels.get(CHANNEL_NAMES[i], {})
		p.axis[i] = clampi(int(c.get("axis", p.axis[i])), 0, AXIS_COUNT - 1)
		p.inverted[i] = bool(c.get("invert", false))
		p.deadzone[i] = clampf(c.get("deadzone", 0.0), 0.0, 0.5)
		p.expo[i] = clampf(c.get("expo", 0.0), 0.0, 1.0)
		p.sensitivity[i] = clampf(c.get("sensitivity", 1.0), 0.1, 2.0)
		p.set_calibration(i, c.get("low", -1.0), c.get("center", 0.0), c.get("high", 1.0))
	for action: String in d.get("actions", {}):
		var source: Dictionary = d["actions"][action]
		var binding := {"switch": bool(source.get("switch", false))}
		if source.has("axis"):   # JSON turns whole numbers into floats
			binding["axis"] = clampi(int(source["axis"]), 0, AXIS_COUNT - 1)
			binding["above"] = bool(source.get("above", true))
		else:
			binding["button"] = int(source.get("button", -1))
		p.actions[StringName(action)] = binding
	return p


func to_dict() -> Dictionary:
	var channels := {}
	for i in 4:
		channels[CHANNEL_NAMES[i]] = {
			"axis": axis[i], "invert": inverted[i],
			"deadzone": snappedf(deadzone[i], 0.001), "expo": snappedf(expo[i], 0.001),
			"sensitivity": snappedf(sensitivity[i], 0.001),
			"low": low[i], "center": center[i], "high": high[i]}
	var named := {}
	for action: StringName in actions:
		named[String(action)] = actions[action]
	return {
		"name": profile_name,
		"throttle_mode": "self_centering" if self_centering_throttle else "full_range",
		"channels": channels,
		"actions": named}


## Ignores a range too small to be a real stick movement, which would otherwise
## turn noise into full deflection.
func set_calibration(channel: int, lowest: float, middle: float, highest: float) -> void:
	if middle - lowest < 0.2 or highest - middle < 0.2:
		lowest = -1.0
		middle = 0.0
		highest = 1.0
	low[channel] = lowest
	center[channel] = middle
	high[channel] = highest


## The first two channels that read the same axis, or an empty array.
func find_shared_axis() -> PackedInt32Array:
	for a in 4:
		for b in range(a + 1, 4):
			if axis[a] == axis[b]:
				return PackedInt32Array([a, b])
	return PackedInt32Array()


## Raw axis value to shaped stick value, both -1..1.
func shape(channel: int, raw: float) -> float:
	var value := (raw - center[channel]) / (high[channel] - center[channel]) if raw > center[channel] \
		else (raw - center[channel]) / (center[channel] - low[channel])
	value = clampf(value, -1.0, 1.0)
	if inverted[channel]:
		value = -value
	var zone := deadzone[channel]
	if channel == Channel.THROTTLE and not self_centering_throttle:
		# This stick rests at the bottom, not in the middle. A deadzone there makes
		# sure of zero, and less sensitivity lowers the top without raising zero.
		var middle_shaped := lerpf(value, value * value * value, expo[channel])
		var share := clampf(((middle_shaped + 1.0) * 0.5 - zone) / (1.0 - zone), 0.0, 1.0)
		return clampf(share * sensitivity[channel], 0.0, 1.0) * 2.0 - 1.0
	# Rescale after the deadzone so the output starts at 0 and still reaches 1.
	value = signf(value) * clampf((absf(value) - zone) / (1.0 - zone), 0.0, 1.0)
	value = lerpf(value, value * value * value, expo[channel])
	return clampf(value * sensitivity[channel], -1.0, 1.0)


## Stick value (-1..1) to throttle (0..1).
static func stick_to_throttle(stick: float, self_centering: bool, hover: float) -> float:
	if not self_centering:
		return (stick + 1.0) * 0.5
	return hover * (1.0 + stick) if stick < 0.0 else lerpf(hover, 1.0, stick)
