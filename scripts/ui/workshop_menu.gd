class_name WorkshopMenu
extends MenuScreen
## Drone selection and tuning. Edits go through DroneLibrary into the physics;
## the figures on the right are measured on the same model.

signal drone_changed
signal design_requested(id: String)

## [key, label, format, step]. Limits are 50..160 % of the preset's own value.
const PARTS: Array = [
	["dry_mass_g", "TUNE_MASS", "%d g", 1.0],
	["motor_thrust_g", "TUNE_THRUST", "%d g", 1.0],
	["motor_rpm", "TUNE_RPM", "%d", 100.0],
	["motor_response_ms", "TUNE_RESPONSE", "%d ms", 1.0],
	["prop_pitch_in", "TUNE_PITCH", "%.1f″", 0.1],
	["battery_mah", "TUNE_CAPACITY", "%d mAh", 10.0]]

var _forms := {}              # drone id -> UIForm (limits differ per preset)
var _holder: VBoxContainer
var _list: VBoxContainer
var _group := ButtonGroup.new()
var _tabs := {}
var _stats := {}
var _info := UIStyle.label("", 22, UIStyle.MUTED)
var _estimate_due := 0.0
var _reset := Button.new()
var _confirm := ConfirmationDialog.new()


func _ready() -> void:
	setup_frame("MENU_WORKSHOP", 0.0)
	# The left part stays clear: the 3D drone is visible there.
	(get_child(0) as ColorRect).color = Color.TRANSPARENT
	var shade := ColorRect.new()
	shade.color = Color(UIStyle.BACKGROUND, 0.93)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	shade.anchor_left = 0.5
	add_child(shade)
	move_child(shade, 1)

	_list = add_scroll(side_bar)
	back_button = add_side_button("MENU_BACK", close)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_child(columns)
	var clear := Control.new()
	clear.size_flags_horizontal = SIZE_EXPAND_FILL
	clear.size_flags_stretch_ratio = 0.62
	clear.mouse_filter = MOUSE_FILTER_IGNORE
	columns.add_child(clear)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 14)
	columns.add_child(right)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_info)
	var figures := HBoxContainer.new()
	figures.add_theme_constant_override("separation", 8)
	right.add_child(figures)
	for key: String in ["mass_g", "thrust_ratio", "hover_percent", "flight_minutes", "top_speed_kmh"]:
		_stats[key] = add_figure(figures, "STAT_" + key.to_upper())
	_reset.pressed.connect(func() -> void:
		_confirm.dialog_text = tr("TUNE_RESET_CONFIRM") % tr(DroneLibrary.get_preset(_current())["name_key"])
		_confirm.popup_centered())
	right.add_child(_reset)
	_confirm.title = "TUNE_RESET"
	_confirm.ok_button_text = "TUNE_RESET_OK"
	_confirm.cancel_button_text = "WIZARD_CANCEL"
	_confirm.confirmed.connect(_reset_drone)
	add_child(_confirm)
	_holder = add_scroll(right)


static func add_figure(parent: Container, caption_key: String) -> Label:
	var card := PanelContainer.new()
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.RAISED, 4, 12))
	parent.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	card.add_child(box)
	var value := UIStyle.label("", 27, UIStyle.TEXT, UIStyle.bold())
	box.add_child(value)
	var caption := UIStyle.label(caption_key, 16, UIStyle.MUTED)
	caption.clip_text = true
	box.add_child(caption)
	return value


## Built-in drones and the user's own, whose list changes.
func _fill_list() -> void:
	var ids := DroneLibrary.get_all()
	for id: String in _tabs.keys():
		if not id in ids or DroneDesign.is_design(id):
			_tabs[id].free()
			_forms[id].free()
			_tabs.erase(id)
			_forms.erase(id)
	for id in ids:
		if _tabs.has(id):
			continue
		var tab := Button.new()
		tab.text = DroneLibrary.get_preset(id)["name_key"]
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.clip_text = true
		tab.pressed.connect(_select.bind(id))
		_list.add_child(tab)
		tab.toggle_mode = true
		tab.button_group = _group
		_tabs[id] = tab
		_forms[id] = _build_form(id)
		_holder.add_child(_forms[id])


func _on_open() -> void:
	_fill_list()
	_show_current()
	_tabs[_current()].grab_focus()


func _process(delta: float) -> void:
	# Measuring takes a few milliseconds, so wait until the slider rests.
	if _estimate_due > 0.0:
		_estimate_due -= delta
		if _estimate_due <= 0.0:
			_show_estimate()


static func _current() -> String:
	return SettingsManager.get_value("drone")


func _select(id: String) -> void:
	SettingsManager.set_value("drone", id)
	_show_current()
	drone_changed.emit()


func _show_current() -> void:
	for id: String in _forms:
		_forms[id].visible = id == _current()
	UIStyle.select_tab(_tabs.values(), _tabs[_current()])
	_forms[_current()].refresh()
	_info.text = DroneLibrary.get_preset(_current())["info_key"]
	_show_reset()
	_show_estimate()


func _reset_drone() -> void:
	DroneLibrary.reset_tuning(_current())
	_show_current()
	drone_changed.emit()
	_tabs[_current()].grab_focus()   # the button is off now


## The button can only be pressed when there is something to undo.
func _show_reset() -> void:
	var changed := DroneLibrary.is_changed(_current())
	_reset.disabled = not changed
	_reset.text = "TUNE_RESET" if changed else "TUNE_ORIGINAL"


func _show_estimate() -> void:
	show_figures(_stats, DroneLibrary.estimate(DroneLibrary.build(_current())))


static func show_figures(labels: Dictionary, e: Dictionary) -> void:
	labels["mass_g"].text = "%d g" % roundi(e["mass_g"])
	labels["thrust_ratio"].text = "%.1f : 1" % e["thrust_ratio"]
	labels["hover_percent"].text = "%d%%" % roundi(e["hover_percent"])
	labels["flight_minutes"].text = "%.1f dk" % e["flight_minutes"] if TranslationServer.get_locale().begins_with("tr") \
		else "%.1f min" % e["flight_minutes"]
	labels["top_speed_kmh"].text = "%d km/h" % roundi(e["top_speed_kmh"])


func _changed() -> void:
	DroneLibrary.save_tuning(_current())
	drone_changed.emit()
	_show_reset()
	_estimate_due = 0.25


func _build_form(id: String) -> UIForm:
	var form := UIForm.new()
	var defaults: Dictionary = DroneLibrary.get_preset(id)["tuning"]
	var read := func(key: String) -> Variant: return DroneLibrary.get_tuning(id)[key]
	var write := func(value: Variant, key: String) -> void:
		DroneLibrary.get_tuning(id)[key] = value
		_changed()
	if DroneDesign.is_design(id):
		# Its parts are chosen in the designer; only the handling is tuned here.
		var edit := Button.new()
		edit.text = "DESIGN_EDIT_PARTS"
		edit.pressed.connect(func() -> void: design_requested.emit(id))
		form.add_child(edit)
	else:
		_add_parts(form, id, defaults, read, write)
	form.slider("SET_CAMERA_TILT", 0, 80, 1, "%d°", read.bind("camera_tilt"), write.bind("camera_tilt"))
	form.heading("TUNE_RATES")
	for axis: String in ["roll", "pitch", "yaw"]:
		form.slider("TUNE_RATE_" + axis.to_upper(), 100, 1200, 10, "%d°/s", read.bind("rate_" + axis), write.bind("rate_" + axis))
	form.heading("TUNE_PID")
	for axis: String in ["roll", "pitch", "yaw"]:
		for term: String in ["p", "i", "d"]:
			if axis == "yaw" and term == "d":
				continue   # yaw runs without D, as on most real quads
			form.slider("%s %s" % [axis.capitalize(), term.to_upper()], 30, 200, 5, "%d%%",
				read.bind("pid_%s_%s" % [axis, term]), write.bind("pid_%s_%s" % [axis, term]))
	return form


func _add_parts(form: UIForm, id: String, defaults: Dictionary, read: Callable, write: Callable) -> void:
	form.heading("DESIGN_LOOK")
	for key in DroneLibrary.PROP_COLORS:
		var colors := {"": "HUE_SAME" if key == "prop_front" else "HUE_FRONT"}
		for c in DroneDesign.COLORS:
			colors[c] = "HUE_" + c.to_upper()
		form.choice("COLOR_" + key.to_upper(), colors, read.bind(key), write.bind(key))
	form.heading("TUNE_PARTS")
	var frames := {}
	for f: String in DroneLibrary.get_preset(id)["frames"]:
		frames[f] = DroneLibrary.get_frame(f)["name_key"]
	form.choice("TUNE_FRAME", frames, read.bind("frame"), write.bind("frame"))
	form.choice("TUNE_BLADES", {2: "2", 3: "3", 4: "4"},
		func() -> int: return int(read.call("prop_blades")), write.bind("prop_blades"))
	# One or two cells more or less than the preset, never none.
	var cells := {}
	for n in range(maxi(int(defaults["battery_cells"]) - 2, 1), int(defaults["battery_cells"]) + 2):
		cells[n] = "%dS" % n
	form.choice("TUNE_CELLS", cells,
		func() -> int: return int(read.call("battery_cells")), write.bind("battery_cells"))
	for part: Array in PARTS:
		var base := float(defaults[part[0]])
		form.slider(part[1], snappedf(base * 0.5, part[3]), snappedf(base * 1.6, part[3]), part[3], part[2],
			read.bind(part[0]), write.bind(part[0]))
