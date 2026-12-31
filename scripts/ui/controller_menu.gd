class_name ControllerMenu
extends MenuScreen
## Controller setup: device, guided mapping and calibration, per-channel shaping,
## switch assignment, live test and saved profiles.

const ACTION_KEYS := {
	&"flight_arm": "CTRL_ARM", &"flight_mode": "CTRL_MODE", &"flight_camera": "CTRL_CAMERA",
	&"flight_recover": "CTRL_RECOVER", &"flight_reset": "CTRL_RESET", &"flight_osd": "CTRL_OSD",
	&"flight_pause": "CTRL_PAUSE"}
## Actions that make sense as a two-position switch on a radio.
const SWITCHABLE: Array[StringName] = [&"flight_arm", &"flight_mode", &"flight_osd"]

var _device_list := OptionButton.new()
var _pad_only := VBoxContainer.new()
var _keyboard_note := UIStyle.label("INPUT_KEYBOARD_NOTE", 24, UIStyle.MUTED)
var _notice := UIStyle.label("", 24, UIStyle.RED_BRIGHT)
var _form := UIForm.new()
var _binding_buttons := {}     # action -> Button
var _library := OptionButton.new()
var _name_edit := LineEdit.new()
var _wizard_button: Button

var _learning := &""           # action waiting for a button press
var _learn_baseline := PackedFloat32Array()

var _wizard: ControllerWizard
var _wizard_panel := PanelContainer.new()
var _wizard_text := UIStyle.label("", 32, UIStyle.TEXT, UIStyle.bold())
var _wizard_detail := UIStyle.label("", 24, UIStyle.MUTED)
var _wizard_bar := ProgressBar.new()
var _wizard_next := Button.new()


func _ready() -> void:
	setup_frame("MENU_CONTROLLER")
	side_bar.add_child(UIStyle.label("INPUT_DEVICE", 20, UIStyle.MUTED))
	_device_list.clip_text = true
	_device_list.item_selected.connect(func(index: int) -> void:
		RCInput.select_device(_device_list.get_item_id(index) - 1)
		_refresh())
	side_bar.add_child(_device_list)
	_wizard_button = add_side_button("WIZARD_START", _start_wizard)
	add_side_button("PROFILE_DEFAULT", func() -> void:
		RCInput.restore_default_profile()
		_refresh())
	side_bar.add_child(UIStyle.label("PROFILE_SAVED", 20, UIStyle.MUTED))
	_library.item_selected.connect(func(index: int) -> void:
		if index > 0 and RCInput.device != RCInput.KEYBOARD:
			RCInput.load_from_library(_library.get_item_text(index))
			_refresh())
	side_bar.add_child(_library)
	_name_edit.placeholder_text = "PROFILE_NAME"
	_name_edit.max_length = 32
	side_bar.add_child(_name_edit)
	add_side_button("PROFILE_SAVE", func() -> void:
		if RCInput.save_to_library(_name_edit.text):
			_refresh())
	add_back_button()

	var page := add_scroll()
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_notice)
	page.add_child(InputMonitor.new())
	_keyboard_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_keyboard_note)
	page.add_child(_pad_only)
	_pad_only.add_child(_form)
	_build_form()
	_build_wizard_panel()
	RCInput.devices_updated.connect(_on_devices_changed)
	RCInput.axis_first_heard.connect(func(axis: int, value: float) -> void:
		if _wizard != null:
			_wizard.correct_rest(axis, value))
	RCInput.device_changed.connect(func(_n: String) -> void: _on_devices_changed())


func _on_open() -> void:
	_refresh()
	_device_list.grab_focus()


func close() -> void:
	_stop_learning()
	_end_wizard()
	super.close()


func _on_cancel() -> bool:
	if _wizard != null:
		_end_wizard()
		return true
	if _learning != &"":
		_stop_learning()
		return true
	return false


func _on_devices_changed() -> void:
	if visible:
		_stop_learning()
		_end_wizard()
		_refresh()


func _refresh() -> void:
	_device_list.clear()
	_device_list.add_item(tr("INPUT_KEYBOARD"), 0)
	var ids := Array(Input.get_connected_joypads())
	if RCInput.device != RCInput.KEYBOARD and not RCInput.device in ids:
		ids.append(RCInput.device)
	for id: int in ids:
		_device_list.add_item(RCInput.get_device_name(id), id + 1)
	_device_list.select(_device_list.get_item_index(RCInput.device + 1))
	var pad := RCInput.device != RCInput.KEYBOARD
	_pad_only.visible = pad
	_keyboard_note.visible = not pad
	_wizard_button.disabled = not pad
	_library.clear()
	_library.add_item(tr("PROFILE_CHOOSE"))
	for n in RCInput.list_library():
		_library.add_item(n)
		if pad and n == RCInput.profile.profile_name:
			_library.select(_library.item_count - 1)
	if pad:
		_name_edit.text = RCInput.profile.profile_name
		_form.refresh()
	_refresh_bindings()


## What stops the active device from flying, or an empty string.
func _get_problem() -> String:
	if RCInput.has_silent_sticks():
		return tr("INPUT_NO_AXES")
	if RCInput.device != RCInput.KEYBOARD:
		var shared := RCInput.profile.find_shared_axis()
		if not shared.is_empty():
			return tr("INPUT_SHARED_AXIS") % [tr(InputMonitor.KEYS[shared[0]]), tr(InputMonitor.KEYS[shared[1]])]
	return ""


# --- channel settings --------------------------------------------------------

func _build_form() -> void:
	_form.choice("INPUT_THROTTLE_MODE", {true: "THROTTLE_CENTERING", false: "THROTTLE_FULL"},
		func() -> bool: return RCInput.profile.self_centering_throttle,
		func(v: bool) -> void:
			RCInput.profile.self_centering_throttle = v
			RCInput.save_profile())
	var axes := {}
	for i in InputProfile.AXIS_COUNT:
		axes[i] = str(i + 1)
	for channel: int in [InputProfile.Channel.THROTTLE, InputProfile.Channel.YAW, InputProfile.Channel.PITCH, InputProfile.Channel.ROLL]:
		_form.heading(InputMonitor.KEYS[channel])
		_form.choice("INPUT_AXIS", axes,
			func() -> int: return RCInput.profile.axis[channel],
			func(v: int) -> void:
				RCInput.profile.axis[channel] = v
				# Calibration belongs to the axis, so it does not carry over.
				RCInput.profile.set_calibration(channel, -1, 0, 1)
				RCInput.save_profile())
		_form.toggle("INPUT_INVERT", func() -> bool: return RCInput.profile.inverted[channel],
			func(v: bool) -> void:
				RCInput.profile.inverted[channel] = v
				RCInput.save_profile())
		for item: Array in [["INPUT_DEADZONE", "deadzone", 0.0, 0.3], ["INPUT_EXPO", "expo", 0.0, 1.0], ["INPUT_SENSITIVITY", "sensitivity", 0.3, 1.5]]:
			_form.slider(item[0], item[2], item[3], 0.01, "%d%%",
				func() -> float: return RCInput.profile.get(item[1])[channel],
				func(v: float) -> void:
					# Packed arrays come back from get() as a copy.
					var values: PackedFloat32Array = RCInput.profile.get(item[1])
					values[channel] = v
					RCInput.profile.set(item[1], values)
					RCInput.save_profile(), 100)
	_form.heading("INPUT_ACTIONS")
	for action: StringName in ACTION_KEYS:
		var button := Button.new()
		button.custom_minimum_size.x = 280
		button.pressed.connect(_start_learning.bind(action))
		_form.row(ACTION_KEYS[action], button)
		_binding_buttons[action] = button
		if action in SWITCHABLE:
			_form.toggle("INPUT_AS_SWITCH",
				func() -> bool: return RCInput.profile.actions.get(action, {}).get("switch", false),
				func(v: bool) -> void:
					if RCInput.profile.actions.has(action):
						RCInput.profile.actions[action]["switch"] = v
						RCInput.save_profile()
					_form.refresh())


func _refresh_bindings() -> void:
	for action: StringName in _binding_buttons:
		var binding: Dictionary = RCInput.profile.actions.get(action, {})
		_binding_buttons[action].text = tr("INPUT_PRESS_NOW") if action == _learning \
			else (RCInput.describe_binding(binding) if not binding.is_empty() else tr("INPUT_UNASSIGNED"))


func _start_learning(action: StringName) -> void:
	_learning = action
	_learn_baseline = RCInput.raw_axes.duplicate()
	RCInput.actions_blocked = true
	_refresh_bindings()


func _stop_learning() -> void:
	_learning = &""
	_refresh_bindings()
	# Released a moment later, so the learned button does not trigger its action.
	await get_tree().create_timer(0.3).timeout
	if _learning == &"" and _wizard == null:
		RCInput.actions_blocked = false


func _learn(binding: Dictionary) -> void:
	binding["switch"] = RCInput.profile.actions.get(_learning, {}).get("switch", false)
	RCInput.profile.actions[_learning] = binding
	RCInput.save_profile()
	_stop_learning()


func _input(event: InputEvent) -> void:
	if _learning != &"" and event is InputEventJoypadButton and event.pressed:
		get_viewport().set_input_as_handled()
		_learn({"button": event.button_index})


func _process(delta: float) -> void:
	if not visible:
		return
	_notice.text = _get_problem()
	_notice.visible = _notice.text != ""
	if _learning != &"":
		# Radio switches often arrive as an axis. Stick axes are left out.
		for i in InputProfile.AXIS_COUNT:
			if not i in RCInput.profile.axis and absf(RCInput.raw_axes[i] - _learn_baseline[i]) > 0.8:
				_learn({"axis": i, "above": RCInput.raw_axes[i] > _learn_baseline[i]})
				return
	if _wizard != null:
		_wizard.update(RCInput.raw_axes, delta)
		if _wizard.step == ControllerWizard.Step.DONE:
			_wizard.apply_to(RCInput.profile)
			RCInput.save_profile()
			_end_wizard()
			_refresh()
		else:
			_show_wizard_step()


# --- guided setup --------------------------------------------------------------

func _build_wizard_panel() -> void:
	var shade := ColorRect.new()
	shade.color = Color(UIStyle.BACKGROUND, 0.8)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	_wizard_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_wizard_panel.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_wizard_panel.add_child(shade)
	var middle := CenterContainer.new()
	_wizard_panel.add_child(middle)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(980, 380)
	card.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 6, 48))
	middle.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 22)
	card.add_child(box)
	for l: Label in [_wizard_text, _wizard_detail]:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)
	_wizard_bar.max_value = 1.0
	_wizard_bar.show_percentage = false
	_wizard_bar.custom_minimum_size.y = 10
	_wizard_bar.add_theme_stylebox_override("background", UIStyle.box(UIStyle.LINE, 3))
	_wizard_bar.add_theme_stylebox_override("fill", UIStyle.box(UIStyle.RED, 3))
	box.add_child(_wizard_bar)
	var spacer := Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	box.add_child(spacer)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	box.add_child(buttons)
	_wizard_next.text = "WIZARD_NEXT"
	_wizard_next.pressed.connect(func() -> void: _wizard.next(RCInput.raw_axes))
	buttons.add_child(_wizard_next)
	var cancel := Button.new()
	cancel.text = "WIZARD_CANCEL"
	cancel.pressed.connect(_end_wizard)
	buttons.add_child(cancel)
	_wizard_panel.hide()
	add_child(_wizard_panel)


func _start_wizard() -> void:
	_wizard = ControllerWizard.new()
	RCInput.actions_blocked = true
	_wizard_panel.show()
	_show_wizard_step()
	_wizard_next.grab_focus()


func _end_wizard() -> void:
	if _wizard == null:
		return
	_wizard = null
	_wizard_panel.hide()
	RCInput.actions_blocked = false
	_wizard_button.grab_focus()


func _show_wizard_step() -> void:
	var key: String = ControllerWizard.Step.keys()[_wizard.step]
	_wizard_text.text = "WIZARD_" + key
	var manual := _wizard.step <= ControllerWizard.Step.RANGE
	_wizard_next.visible = manual
	_wizard_next.disabled = not _wizard.can_continue()
	match _wizard.step:
		ControllerWizard.Step.REST:
			_wizard_detail.text = "WIZARD_REST_HELP"
			_wizard_bar.value = 0.0
		ControllerWizard.Step.RANGE:
			_wizard_detail.text = tr("INPUT_NO_AXES") if RCInput.has_silent_sticks() \
				else tr("WIZARD_RANGE_HELP") % mini(_wizard.moved_axis_count(), 4)
			_wizard_bar.value = _wizard.moved_axis_count() / 4.0
		_:
			_wizard_detail.text = "WIZARD_RELEASE" if _wizard.waiting_for_return else "WIZARD_HOLD"
			_wizard_bar.value = _wizard.hold
