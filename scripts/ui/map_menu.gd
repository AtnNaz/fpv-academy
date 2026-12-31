class_name MapMenu
extends MenuScreen
## Map choice plus weather and wind for free flight.

signal fly_requested

var _cards := {}
var _grid := GridContainer.new()
var _scroll: ScrollContainer
var _form := UIForm.new()
var _info := UIStyle.label("", 24)
var _wind_note := UIStyle.label("MAP_INDOOR_NOTE", 21, UIStyle.MUTED)


func _ready() -> void:
	setup_frame("MENU_MAPS", 0.04, false)
	_grid.columns = 8
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	var holder := add_scroll()
	_scroll = holder.get_parent().get_parent()
	_scroll.size_flags_vertical = SIZE_FILL
	holder.add_child(_grid)
	for id in EnvironmentManager.MAPS:
		_add_card(id)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_info)
	_form.setting_choice("MAP_WEATHER", "weather", {"clear": "WEATHER_CLEAR", "overcast": "WEATHER_OVERCAST",
		"sunset": "WEATHER_SUNSET", "mist": "WEATHER_MIST", "night": "WEATHER_NIGHT"})
	_form.setting_slider("MAP_WIND", "wind_speed", 0, 12, 0.5, "%.1f m/s")
	_form.setting_choice("MAP_WIND_DIRECTION", "wind_direction", {0.0: "WIND_AWAY", 90.0: "WIND_RIGHT", 180.0: "WIND_TOWARDS", 270.0: "WIND_LEFT"})
	_form.setting_slider("MAP_GUSTS", "wind_gusts", 0, 1, 0.05, "%d%%", 100)
	content.add_child(_form)
	content.add_child(_wind_note)
	var spacer := Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_child(spacer)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	content.add_child(buttons)
	for item: Array in [["MAP_FLY", fly_requested.emit], ["MENU_BACK", close]]:
		var b := Button.new()
		b.text = item[0]
		b.custom_minimum_size.x = 260
		b.pressed.connect(item[1])
		buttons.add_child(b)


func _add_card(id: String) -> void:
	var picture: Texture2D = null
	if MapDesign.is_design(id):
		picture = MapDesign.get_picture(id)
	elif ResourceLoader.exists("res://assets/textures/maps/%s.jpg" % id):
		picture = load("res://assets/textures/maps/%s.jpg" % id)
	_cards[id] = UIStyle.picture_card(EnvironmentManager.get_map_name(id), picture, _choose.bind(id))
	_cards[id].toggle_mode = true
	_grid.add_child(_cards[id])


func _on_open() -> void:
	# Own maps may have been added, changed or deleted.
	for id: String in _cards.keys():
		if MapDesign.is_design(id):
			_cards[id].free()
			_cards.erase(id)
	for id in MapDesign.list():
		_add_card(id)
	# Two rows, and the start of a third to show that there is more.
	_scroll.custom_minimum_size.y = 420 if _cards.size() <= 16 else 470
	_form.refresh()
	_show_choice()
	_cards[SettingsManager.get_value("map")].grab_focus()


func _choose(id: String) -> void:
	SettingsManager.set_value("map", id)
	_show_choice()


func _show_choice() -> void:
	var current: String = SettingsManager.get_value("map")
	for id: String in _cards:
		_cards[id].set_pressed_no_signal(id == current)
	_info.text = EnvironmentManager.get_map_info(current)["info_key"]
	var indoor: bool = EnvironmentManager.get_map_info(current).get("indoor", false)
	_form.visible = not indoor
	_wind_note.visible = indoor
