extends Node
## Autoload "RCInput": reads the active device and publishes four channels plus
## flight actions (arm, mode, camera ...).
##
## Every device has an InputProfile. The user's own profile for a device lives in
## user://controller_profiles/<GUID>.json and wins over the bundled defaults.

signal device_changed(device_name: String)
signal device_lost(device_name: String)
signal devices_updated
## The first position an axis of the active device has ever reported.
signal axis_first_heard(axis: int, value: float)
## is_switch: the action follows a switch position, so both edges are reported.
## Otherwise only presses are, and the receiver toggles.
signal flight_action(action: StringName, pressed: bool, is_switch: bool)

const KEYBOARD := -1
const PROFILE_DIR := "user://controller_profiles/"
const LIBRARY_DIR := "user://controller_profiles/library/"
const SWITCH_THRESHOLD := 0.35
## An ExpressLRS module over Bluetooth sends the radio's channels as 1 2 5 6 3 4
## 7 8 (ELRS 4), while the same radio sends 1 to 8 over USB. Reading them back in
## channel order lets one profile fit both connections. Index: channel, value: axis.
const ELRS_NAME := "ELRS Joystick"
const ELRS_AXES: Array[int] = [0, 1, 4, 5, 2, 3, 6, 7, 8, 9]

const Channel := InputProfile.Channel

const FLIGHT_KEYS := {
	&"flight_arm": KEY_SPACE,
	&"flight_mode": KEY_M,
	&"flight_recover": KEY_F,
	&"flight_camera": KEY_C,
	&"flight_reset": KEY_R,
	&"flight_pause": KEY_ESCAPE,
	&"flight_osd": KEY_H,
}
const STICK_KEYS := {
	&"key_throttle_up": KEY_W,
	&"key_throttle_down": KEY_S,
	&"key_yaw_left": KEY_A,
	&"key_yaw_right": KEY_D,
	&"key_pitch_forward": KEY_UP,
	&"key_pitch_back": KEY_DOWN,
	&"key_roll_left": KEY_LEFT,
	&"key_roll_right": KEY_RIGHT,
}

## Shaped sticks, -1..1, indexed by InputProfile.Channel.
var sticks := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
## Unprocessed axes of the active device.
var raw_axes := PackedFloat32Array()
var device := KEYBOARD
var profile: InputProfile
## Set while a setup screen is learning a button, so it does not also arm.
var actions_blocked := false

var _keyboard := KeyboardChannels.new()
var _sensitivity := 1.0
var _axis_switch_state := {}   # action -> last position of an axis switch
## Axes that have sent a position since the device was chosen. The system only
## reports an axis once it moves; until then it reads zero, wherever it stands.
var _axes_heard: Array[bool] = []
var _reported := {}            # device -> {axis: true}, since it was connected
var _elrs := false             # the active device uses ELRS_AXES


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -100  # read the sticks before anything uses them
	raw_axes.resize(InputProfile.AXIS_COUNT)
	_axes_heard.resize(InputProfile.AXIS_COUNT)
	_register_actions()
	_sensitivity = SettingsManager.get_value("stick_sensitivity")
	SettingsManager.changed.connect(func(key: String, value: Variant) -> void:
		if key == "stick_sensitivity": _sensitivity = value)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	profile = InputProfile.load_file("res://data/input/gamepad_default.json")
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		select_device(pads[0])


func _physics_process(delta: float) -> void:
	_keyboard.update(delta)
	if device == KEYBOARD:
		for i in 4:
			sticks[i] = _keyboard.sticks[i]
	else:
		for i in InputProfile.AXIS_COUNT:
			raw_axes[i] = Input.get_joy_axis(device, (ELRS_AXES[i] if _elrs else i) as JoyAxis)
			_axes_heard[i] = _axes_heard[i] or raw_axes[i] != 0.0
		for i in 4:
			sticks[i] = profile.shape(i, raw_axes[profile.axis[i]])
		# A radio's throttle normally waits at the bottom, not at half power.
		if not profile.self_centering_throttle and not _axes_heard[profile.axis[Channel.THROTTLE]]:
			sticks[Channel.THROTTLE] = -1.0
		_poll_axis_switches()
	for i in 3:  # overall sensitivity never limits the throttle
		sticks[i] = clampf(sticks[i] * _sensitivity, -1.0, 1.0)


## Uses whichever device was touched last.
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadMotion:
		if event.device != device and absf(event.axis_value) > SWITCH_THRESHOLD:
			select_device(event.device)
		_note_first_report(event)
	elif event is InputEventJoypadButton:
		if event.device != device and event.pressed:
			select_device(event.device)
	elif event is InputEventKey and device != KEYBOARD and event.pressed:
		for action: StringName in STICK_KEYS:
			if event.is_action(action):
				select_device(KEYBOARD)
				return


func _note_first_report(event: InputEventJoypadMotion) -> void:
	var known: Dictionary = _reported.get_or_add(event.device, {})
	if known.has(event.axis):
		return
	known[event.axis] = true
	if event.device == device and event.axis < InputProfile.AXIS_COUNT:
		axis_first_heard.emit(ELRS_AXES.find(event.axis) if _elrs else int(event.axis), event.axis_value)


## Runs after the interface had its turn, so a menu press never arms the drone.
func _unhandled_input(event: InputEvent) -> void:
	if actions_blocked or event.is_echo():
		return
	if event is InputEventKey:
		for action: StringName in FLIGHT_KEYS:
			if event.is_action_pressed(action):
				flight_action.emit(action, true, false)
	elif event is InputEventJoypadButton and event.device == device:
		for action: StringName in profile.actions:
			var binding: Dictionary = profile.actions[action]
			if int(binding.get("button", -1)) != event.button_index:
				continue
			var is_switch: bool = binding.get("switch", false)
			if is_switch or event.pressed:
				flight_action.emit(action, event.pressed, is_switch)


func _poll_axis_switches() -> void:
	for action: StringName in profile.actions:
		var binding: Dictionary = profile.actions[action]
		if not binding.has("axis"):
			continue
		var value := raw_axes[int(binding["axis"])]
		var on: bool = value > 0.4 if binding.get("above", true) else value < -0.4
		var known := _axis_switch_state.has(action)
		if known and _axis_switch_state[action] == on:
			continue
		_axis_switch_state[action] = on
		# The first reading only records where the switch is.
		if known and not actions_blocked:
			var is_switch: bool = binding.get("switch", false)
			if is_switch or on:
				flight_action.emit(action, on, is_switch)


func get_throttle(hover: float) -> float:
	return InputProfile.stick_to_throttle(sticks[Channel.THROTTLE], is_self_centering(), hover)


func is_self_centering() -> bool:
	return device == KEYBOARD or profile.self_centering_throttle


func get_device_name(id := device) -> String:
	if id == KEYBOARD:
		return tr("INPUT_KEYBOARD")
	var joy_name := Input.get_joy_name(id) if is_connected_pad(id) else ""
	return joy_name if joy_name != "" else "Joystick %d" % (id + 1)


## True while a radio is connected but none of its sticks has ever been heard.
## EdgeTX in "Advanced" joystick mode sends no axes until channels are set to
## Axis; the device then shows up normally and simply stays silent. A real
## gamepad at rest also reads zero, so known gamepads are left out.
func has_silent_sticks() -> bool:
	return device != KEYBOARD and not true in _axes_heard and not Input.is_joy_known(device)


func is_elrs(id: int) -> bool:
	return id != KEYBOARD and is_connected_pad(id) and Input.get_joy_name(id) == ELRS_NAME


func is_connected_pad(id: int) -> bool:
	return id in Input.get_connected_joypads()


## Name of the key or button for an action on the active device, for hints.
func get_action_label(action: StringName) -> String:
	if device != KEYBOARD and profile.actions.has(action):
		return describe_binding(profile.actions[action])
	return tr("KEY_SPACE_NAME") if FLIGHT_KEYS[action] == KEY_SPACE \
		else OS.get_keycode_string(FLIGHT_KEYS[action])


func describe_binding(binding: Dictionary) -> String:
	if binding.has("axis"):
		return "%s %d %s" % [tr("INPUT_AXIS"), int(binding["axis"]) + 1, "+" if binding.get("above", true) else "−"]
	var index := int(binding.get("button", -1))
	const PAD_NAMES := {0: "A / ✕", 1: "B / ○", 2: "X / □", 3: "Y / △", 4: "Back", 6: "Start", 9: "LB", 10: "RB",
		11: "D-pad ↑", 12: "D-pad ↓", 13: "D-pad ←", 14: "D-pad →"}
	if is_connected_pad(device) and Input.is_joy_known(device) and PAD_NAMES.has(index):
		return PAD_NAMES[index]
	return "%s %d" % [tr("INPUT_BUTTON"), index + 1]


func select_device(new_device: int) -> void:
	device = new_device
	_keyboard.reset()
	_axis_switch_state.clear()
	_axes_heard.fill(false)
	sticks.fill(0.0)
	raw_axes.fill(0.0)
	_elrs = is_elrs(device)
	if device != KEYBOARD:
		profile = _load_profile(device)
	device_changed.emit(get_device_name())


# --- profiles --------------------------------------------------------------

func use_profile(new_profile: InputProfile) -> void:
	profile = new_profile
	_axis_switch_state.clear()
	save_profile()


## Stores the current profile for the active device.
func save_profile() -> void:
	if device != KEYBOARD:
		SaveManager.save_json(_profile_path(device), profile.to_dict())


func restore_default_profile() -> void:
	if device == KEYBOARD:
		return
	if FileAccess.file_exists(_profile_path(device)):
		DirAccess.remove_absolute(_profile_path(device))
	profile = _load_profile(device)
	_axis_switch_state.clear()


## Named copies that can be loaded on any device.
func list_library() -> PackedStringArray:
	var names := PackedStringArray()
	if DirAccess.dir_exists_absolute(LIBRARY_DIR):
		for file in DirAccess.get_files_at(LIBRARY_DIR):
			if file.ends_with(".json"):
				names.append(file.get_basename())
	return names


func save_to_library(profile_name: String) -> bool:
	var clean := profile_name.strip_edges().validate_filename()
	if clean == "":
		return false
	profile.profile_name = clean
	save_profile()
	return SaveManager.save_json(LIBRARY_DIR + clean + ".json", profile.to_dict())


func load_from_library(profile_name: String) -> void:
	use_profile(InputProfile.load_file(LIBRARY_DIR + profile_name + ".json"))


func _profile_path(id: int) -> String:
	var guid := Input.get_joy_guid(id) if is_connected_pad(id) else "unknown"
	return PROFILE_DIR + guid.validate_filename() + ".json"


func _load_profile(id: int) -> InputProfile:
	if FileAccess.file_exists(_profile_path(id)):
		return InputProfile.load_file(_profile_path(id))
	# Godot knows the layout of real gamepads. An RC transmitter shows up as a
	# generic joystick instead, so it gets the usual radio channel order.
	if is_connected_pad(id) and Input.is_joy_known(id):
		return InputProfile.load_file("res://data/input/gamepad_default.json")
	return InputProfile.load_file("res://data/input/joystick_default.json")


func _on_joy_connection_changed(id: int, connected: bool) -> void:
	_reported.erase(id)
	if connected:
		if device == KEYBOARD:
			select_device(id)
	elif id == device:
		var others := Input.get_connected_joypads()
		others.erase(id)
		select_device(KEYBOARD if others.is_empty() else others[0])
		device_lost.emit(get_device_name())
	devices_updated.emit()


func _register_actions() -> void:
	for table: Dictionary in [FLIGHT_KEYS, STICK_KEYS]:
		for action: StringName in table:
			InputMap.add_action(action, 0.5)
			# Physical keys keep WASD in place on Turkish Q and other layouts.
			var key := InputEventKey.new()
			key.physical_keycode = table[action]
			InputMap.action_add_event(action, key)
	# Godot binds no gamepad button to "accept" and "cancel" in menus by default.
	for binding: Array in [[&"ui_accept", JOY_BUTTON_A], [&"ui_cancel", JOY_BUTTON_B]]:
		var button := InputEventJoypadButton.new()
		button.button_index = binding[1]
		button.device = -1
		if not InputMap.action_has_event(binding[0], button):
			InputMap.action_add_event(binding[0], button)
