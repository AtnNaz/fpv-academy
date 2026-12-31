class_name MainMenu
extends Control
## Title screen, drawn over the live 3D scene.

signal chosen(entry: String)

const ENTRIES: Array[String] = ["FREE_FLIGHT", "ACADEMY", "MISSIONS", "RACE", "WORKSHOP", "DESIGN", "MAPS", "STATS", "SETTINGS", "QUIT"]

## In the order of the panel; the first name stands out.
const DEVELOPERS: Array[String] = ["Emrah Çilingir", "Ali Toprak Naz", "Kerem Mızrak"]

var _buttons := {}
var _last := "FREE_FLIGHT"
var _values := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = UIStyle.theme()

	# Dark on the left for legible text, clear on the right for the drone.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.38, 0.72])
	gradient.colors = PackedColorArray([Color(UIStyle.BACKGROUND, 0.97), Color(UIStyle.BACKGROUND, 0.82), Color(UIStyle.BACKGROUND, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	var shade := TextureRect.new()
	shade.texture = texture
	shade.set_anchors_preset(PRESET_FULL_RECT)
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 120)
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_bottom", 48)
	margin.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.size_flags_horizontal = SIZE_SHRINK_BEGIN
	margin.add_child(column)

	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 20)
	column.add_child(title)
	title.add_child(UIStyle.label("FPV", 80, UIStyle.RED, UIStyle.bold()))
	title.add_child(UIStyle.label("ACADEMY", 80, UIStyle.TEXT, UIStyle.bold()))
	column.add_child(UIStyle.label("APP_TAGLINE", 24, UIStyle.MUTED))
	var gap := Control.new()
	gap.custom_minimum_size.y = 26
	column.add_child(gap)
	for entry in ENTRIES:
		var b := UIStyle.menu_button("MENU_" + entry, func() -> void:
			_last = entry
			chosen.emit(entry), entry == "FREE_FLIGHT")
		b.custom_minimum_size = Vector2(430, 50)
		b.add_theme_font_size_override("font_size", 26)
		b.size_flags_horizontal = SIZE_SHRINK_BEGIN
		column.add_child(b)
		_buttons[entry] = b

	var spacer := Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(spacer)
	var info := GridContainer.new()
	info.columns = 2
	info.add_theme_constant_override("h_separation", 28)
	info.add_theme_constant_override("v_separation", 4)
	column.add_child(info)
	for row: String in ["MENU_PILOT", "MENU_MAP", "MENU_DRONE", "MENU_CONTROLLER"]:
		info.add_child(UIStyle.label(row, 20, UIStyle.MUTED))
		_values[row] = UIStyle.label("", 20)
		info.add_child(_values[row])

	_add_developers()
	RCInput.device_changed.connect(func(_n: String) -> void: _refresh())
	visibility_changed.connect(_on_visibility_changed)


## Panel in the lower right corner: who made the simulator, and its version.
func _add_developers() -> void:
	var panel := PanelContainer.new()
	var back := UIStyle.box(Color(UIStyle.BACKGROUND, 0.72), 6)
	back.border_color = UIStyle.RED
	back.border_width_left = 4
	back.content_margin_left = 24
	back.content_margin_right = 28
	back.content_margin_top = 16
	back.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", back)
	panel.mouse_filter = MOUSE_FILTER_IGNORE
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 4)
	list.mouse_filter = MOUSE_FILTER_IGNORE
	panel.add_child(list)
	list.add_child(UIStyle.label("MENU_DEVELOPERS", 17, UIStyle.MUTED, UIStyle.bold()))
	for person in DEVELOPERS:
		var first := person == DEVELOPERS[0]
		var line := UIStyle.label(person, 26 if first else 21, UIStyle.TEXT, UIStyle.bold() if first else null)
		line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		list.add_child(line)
	list.add_child(UIStyle.label("v" + str(ProjectSettings.get_setting("application/config/version")), 16, UIStyle.MUTED))
	add_child(panel)
	panel.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE, 40)
	panel.grow_horizontal = GROW_DIRECTION_BEGIN
	panel.grow_vertical = GROW_DIRECTION_BEGIN


func _refresh() -> void:
	_values["MENU_PILOT"].text = ProfileManager.get_active()["name"]
	_values["MENU_MAP"].text = EnvironmentManager.get_map_name(SettingsManager.get_value("map"))
	_values["MENU_DRONE"].text = DroneLibrary.get_preset(SettingsManager.get_value("drone"))["name_key"]
	_values["MENU_CONTROLLER"].text = RCInput.get_device_name()


func _on_visibility_changed() -> void:
	if visible:
		_refresh()
		UIStyle.appear(self)
		_buttons[_last].grab_focus.call_deferred()
