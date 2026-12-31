class_name DroneDesigner
extends MenuScreen
## Building a drone from parts. The drone on the left is the real one: every
## change reaches its model and its physics at once and is saved.

signal drone_changed

var id := ""

var _design := {}
var _name := LineEdit.new()
var _form := UIForm.new()
var _stats := {}
var _facts := UIStyle.label("", 20, UIStyle.MUTED)
var _warning := UIStyle.label("", 22, UIStyle.RED_BRIGHT)
var _kv: HSlider
var _pitch: HSlider
var _mah: HSlider
var _due := 0.0
var _first: Control


func _ready() -> void:
	setup_frame("DESIGN_DRONE", 0.0, false)
	(get_child(0) as ColorRect).color = Color.TRANSPARENT
	var shade := ColorRect.new()
	shade.color = Color(UIStyle.BACKGROUND, 0.93)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	shade.anchor_left = 0.4
	add_child(shade)
	move_child(shade, 1)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_child(columns)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 0.72
	left.mouse_filter = MOUSE_FILTER_IGNORE
	columns.add_child(left)
	var space := Control.new()
	space.size_flags_vertical = SIZE_EXPAND_FILL
	space.mouse_filter = MOUSE_FILTER_IGNORE
	left.add_child(space)
	back_button = Button.new()
	back_button.text = "DESIGN_DONE"
	back_button.custom_minimum_size.x = 300
	back_button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	back_button.pressed.connect(close)
	left.add_child(back_button)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 12)
	columns.add_child(right)
	_name.placeholder_text = "DESIGN_NAME"
	_name.max_length = DroneDesign.NAME_LENGTH
	_name.text_changed.connect(func(text: String) -> void:
		_design["name"] = text.strip_edges()
		_due = 0.3)
	right.add_child(_name)
	var figures := HBoxContainer.new()
	figures.add_theme_constant_override("separation", 8)
	right.add_child(figures)
	for key: String in ["mass_g", "thrust_ratio", "hover_percent", "flight_minutes", "top_speed_kmh"]:
		_stats[key] = WorkshopMenu.add_figure(figures, "STAT_" + key.to_upper())
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_facts)
	_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(_warning)
	add_scroll(right).add_child(_form)
	_build_form()


func edit(drone_id: String) -> void:
	id = drone_id
	_design = DroneDesign.load_design(id)
	SettingsManager.set_value("drone", id)
	_name.text = _design["name"]
	open()


func _on_open() -> void:
	_refresh()
	_apply()
	_first.grab_focus()


func close() -> void:
	_apply()
	super.close()


func _process(delta: float) -> void:
	# Measuring takes a few milliseconds, so wait until the slider rests.
	if _due > 0.0:
		_due -= delta
		if _due <= 0.0:
			_apply()


## Saves the design and hands it to the drone in the scene.
func _apply() -> void:
	_due = 0.0
	DroneDesign.save_design(DroneDesign.sanitize(_design))
	drone_changed.emit()
	var e := DroneLibrary.estimate(DroneLibrary.build(id))
	WorkshopMenu.show_figures(_stats, e)
	var power := DroneDesign.get_powertrain(_design)
	_facts.text = tr("DESIGN_FACTS") % [DroneDesign.get_propeller_inches(_design), roundi(power["rpm"]), roundi(power["thrust_g"]),
		minf(power["load"], 9.99) * 100.0, DroneLibrary.get_battery_mass({"battery_cells": _design["cells"], "battery_mah": _design["mah"]}) * 1000.0]
	var warnings := DroneDesign.get_warnings(_design, e)
	_warning.text = "" if warnings.is_empty() else tr(warnings[0])
	_warning.visible = _warning.text != ""


func _set_part(key: String, value: Variant) -> void:
	_design[key] = value
	_due = 0.12


func _refresh() -> void:
	var kv: Array = DroneDesign.get_motors()[_design["motor"]]["kv"]
	_limit(_kv, kv, 10)
	_limit(_pitch, DroneDesign.pitch_limits(_design["frame"], _design["size"]), 0.1)
	_limit(_mah, DroneDesign.capacity_limits(_design["frame"]), 10)
	_design = DroneDesign.sanitize(_design)
	_form.refresh()


static func _limit(bar: HSlider, limits: Array, step: float) -> void:
	bar.set_block_signals(true)
	bar.step = step
	bar.min_value = limits[0]
	bar.max_value = limits[1]
	bar.set_block_signals(false)


func _build_form() -> void:
	var read := func(key: String) -> Variant: return _design[key]
	_form.heading("DESIGN_BODY")
	var frames := {}
	for f: String in DroneDesign.get_frames():
		frames[f] = DroneLibrary.get_frame(f)["name_key"]
	# Another frame brings the parts that suit it, so the drone always flies.
	_first = _form.choice("TUNE_FRAME", frames, read.bind("frame"), func(v: String) -> void:
		var look := {"equipment": _design["equipment"], "colors": _design["colors"], "name": _design["name"], "id": id}
		_design = DroneDesign.create(_design["name"], v)
		_design.merge(look, true)
		_refresh()
		_due = 0.01)
	_form.slider("DESIGN_SIZE", DroneDesign.SIZE[0], DroneDesign.SIZE[1], 0.01, "%d%%", read.bind("size"), _set_part_float.bind("size"), 100)
	_form.heading("DESIGN_POWER")
	var motors := {}
	for m: String in DroneDesign.get_motors():
		motors[m] = "%s  ·  %.1f g" % [m, DroneDesign.get_motors()[m]["mass_g"]]
	_form.choice("DESIGN_MOTOR", motors, read.bind("motor"), func(v: String) -> void:
		# Keep the voltage constant sensible for the new motor.
		_design["motor"] = v
		_refresh()
		_due = 0.05)
	_kv = _form.slider("DESIGN_KV", 300, 28000, 10, "%d KV", read.bind("kv"), _set_part_float.bind("kv"))
	_form.choice("TUNE_BLADES", {2: "2", 3: "3", 4: "4"}, func() -> int: return int(_design["blades"]), func(v: int) -> void: _set_part("blades", v))
	_pitch = _form.slider("TUNE_PITCH", 0.5, 12, 0.1, "%.1f″", read.bind("pitch_in"), _set_part_float.bind("pitch_in"))
	var cells := {}
	for n in range(DroneDesign.CELLS[0], DroneDesign.CELLS[1] + 1):
		cells[n] = "%dS  ·  %.1f V" % [n, n * DroneLibrary.CELL_NOMINAL_V]
	_form.choice("TUNE_CELLS", cells, func() -> int: return int(_design["cells"]), func(v: int) -> void: _set_part("cells", v))
	_mah = _form.slider("TUNE_CAPACITY", 100, 40000, 10, "%d mAh", read.bind("mah"), _set_part_float.bind("mah"))
	_form.heading("DESIGN_LOOK")
	_color_choice("DESIGN_COLOR_ACCENT", "accent", DroneDesign.COLORS)
	_color_choice("DESIGN_COLOR_BODY", "body", DroneDesign.BODY_COLORS)
	_color_choice("COLOR_PROP_FRONT", "prop", [""] as Array[String] + DroneDesign.COLORS)
	_color_choice("COLOR_PROP_REAR", "prop_rear", [""] as Array[String] + DroneDesign.COLORS, "HUE_FRONT")
	_color_choice("DESIGN_COLOR_LED", "led", DroneDesign.LED_COLORS)
	_form.heading("DESIGN_EQUIPMENT")
	for part: String in DroneDesign.get_equipment():
		_form.toggle("PART_" + part.to_upper(), func() -> bool: return part in _design["equipment"], func(on: bool) -> void:
			_design["equipment"].erase(part)
			if on:
				_design["equipment"].append(part)
			_due = 0.02)
	_form.heading("DESIGN_HANDLING")
	var read_tuning := func(key: String) -> float: return _design["tuning"][key]
	var write_tuning := func(v: float, key: String) -> void:
		_design["tuning"][key] = v
		_due = 0.2
	_form.slider("SET_CAMERA_TILT", 0, 80, 1, "%d°", read_tuning.bind("camera_tilt"), write_tuning.bind("camera_tilt"))
	for axis: String in ["roll", "pitch", "yaw"]:
		_form.slider("TUNE_RATE_" + axis.to_upper(), 100, 1200, 10, "%d°/s", read_tuning.bind("rate_" + axis), write_tuning.bind("rate_" + axis))


func _set_part_float(value: float, key: String) -> void:
	_set_part(key, value)


## none: text for "no colour of its own".
func _color_choice(text: String, key: String, colors: Array[String], none := "HUE_SAME") -> void:
	var options := {}
	for c in colors:
		options[c] = "HUE_" + c.to_upper() if c != "" else none
	_form.choice(text, options, func() -> String: return _design["colors"][key], func(v: String) -> void:
		_design["colors"][key] = v
		_due = 0.02)
