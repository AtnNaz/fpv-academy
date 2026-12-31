class_name MenuScreen
extends Control
## Base for full-screen menus: title, optional side bar, content area, Back.

signal closed

var side_bar := VBoxContainer.new()
var content := VBoxContainer.new()     # right of the side bar
var back_button: Button


## transparency: how much of the 3D scene stays visible behind the screen.
func setup_frame(title: String, transparency := 0.06, with_side_bar := true) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = UIStyle.theme()
	var background := ColorRect.new()
	background.color = Color(UIStyle.BACKGROUND, 1.0 - transparency)
	background.set_anchors_preset(PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 100)
	margin.add_theme_constant_override("margin_top", 60)
	margin.add_theme_constant_override("margin_bottom", 52)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 30)
	margin.add_child(layout)
	layout.add_child(UIStyle.label(title, 48, UIStyle.TEXT, UIStyle.bold()))
	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 44)
	layout.add_child(body)
	side_bar.custom_minimum_size.x = 320
	side_bar.add_theme_constant_override("separation", 10)
	side_bar.visible = with_side_bar
	body.add_child(side_bar)
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	content.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 14)
	body.add_child(content)


## Adds a spacer and the Back button; call after filling the side bar.
func add_back_button() -> void:
	var spacer := Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	side_bar.add_child(spacer)
	back_button = add_side_button("MENU_BACK", close)


func add_side_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(action)
	side_bar.add_child(b)
	return b


func add_scroll(parent: Container = content) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	parent.add_child(scroll)
	var inset := MarginContainer.new()
	inset.size_flags_horizontal = SIZE_EXPAND_FILL
	for edge: String in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + edge, 20 if edge == "right" else 4)
	scroll.add_child(inset)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	inset.add_child(box)
	return box


func open() -> void:
	show()
	UIStyle.appear(self)
	_on_open()


func close() -> void:
	hide()
	closed.emit()


## Refresh contents and give focus to the first control here.
func _on_open() -> void:
	pass


## Return true to handle Esc / B inside the screen instead of closing it.
func _on_cancel() -> bool:
	return false


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if not _on_cancel():
			close()
