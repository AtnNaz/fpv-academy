class_name UIForm
extends VBoxContainer
## Column of labelled rows. Each row reads and writes through two callables, so
## the same rows serve settings, controller profiles and drone tuning.

var _refreshers: Array[Callable] = []


func _init() -> void:
	size_flags_horizontal = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 5)


func refresh() -> void:
	for r in _refreshers:
		r.call()


func row(text: String, control: Control) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := UIStyle.box(Color(UIStyle.PANEL, 0.9), 4)
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var line := HBoxContainer.new()
	line.custom_minimum_size.y = 46
	line.add_theme_constant_override("separation", 20)
	panel.add_child(line)
	var title := UIStyle.label(text, 23)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.clip_text = true
	line.add_child(title)
	control.size_flags_vertical = SIZE_SHRINK_CENTER
	line.add_child(control)
	return panel


func heading(text: String) -> void:
	var l := UIStyle.label(text, 21, UIStyle.MUTED, UIStyle.bold())
	l.custom_minimum_size.y = 44
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	add_child(l)


func toggle(text: String, read: Callable, write: Callable) -> CheckButton:
	var button := CheckButton.new()
	button.toggled.connect(func(on: bool) -> void: write.call(on))
	_refreshers.append(func() -> void: button.set_pressed_no_signal(read.call()))
	row(text, button)
	return button


## options: value -> label, or a callable that returns them when they can change.
func choice(text: String, options: Variant, read: Callable, write: Callable) -> OptionButton:
	var button := OptionButton.new()
	button.custom_minimum_size.x = 280
	var values := []
	var fill := func() -> void:
		var now: Dictionary = options.call() if options is Callable else options
		if now.keys() == values and options is Dictionary:
			return
		button.clear()
		values.assign(now.keys())
		for v: Variant in values:
			button.add_item(now[v])
	fill.call()
	button.item_selected.connect(func(index: int) -> void: write.call(values[index]))
	_refreshers.append(func() -> void:
		if options is Callable:
			fill.call()
		button.select(values.find(read.call())))
	row(text, button)
	return button


## format is applied to the value times display_scale.
func slider(text: String, low: float, high: float, step: float, format: String, read: Callable,
		write: Callable, display_scale := 1.0) -> HSlider:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 18)
	var bar := HSlider.new()
	bar.min_value = low
	bar.max_value = high
	bar.step = step
	bar.custom_minimum_size = Vector2(320, 32)
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	var value := UIStyle.label("", 23)
	value.custom_minimum_size.x = 116
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(bar)
	line.add_child(value)
	var show_value := func(v: float) -> void:
		var shown := v * display_scale
		value.text = format % (shown if "f" in format else float(roundi(shown)))
	bar.value_changed.connect(func(v: float) -> void:
		show_value.call(v)
		write.call(v))
	_refreshers.append(func() -> void:
		bar.set_value_no_signal(read.call())
		show_value.call(bar.value))
	row(text, line)
	return bar


# --- shortcuts bound to SettingsManager --------------------------------------

func setting_toggle(text: String, key: String) -> void:
	toggle(text, SettingsManager.get_value.bind(key), func(v: bool) -> void: SettingsManager.set_value(key, v))


func setting_choice(text: String, key: String, options: Dictionary) -> void:
	choice(text, options, SettingsManager.get_value.bind(key), func(v: Variant) -> void: SettingsManager.set_value(key, v))


func setting_slider(text: String, key: String, low: float, high: float, step: float, format: String,
		display_scale := 1.0) -> void:
	slider(text, low, high, step, format, SettingsManager.get_value.bind(key),
		func(v: float) -> void: SettingsManager.set_value(key, v), display_scale)
