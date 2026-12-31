class_name MissionMenu
extends MenuScreen
## Choice of mission, map and difficulty.

signal mission_requested(id: String, map: String)

var _index := 0
var _map := ""
var _tabs: Array[Button] = []
var _title := UIStyle.label("", 38, UIStyle.TEXT, UIStyle.bold())
var _info := UIStyle.label("", 25)
var _drone := UIStyle.label("", 22, UIStyle.MUTED)
var _best := UIStyle.label("", 24, UIStyle.MUTED)
var _form := UIForm.new()
var _start: Button


func _ready() -> void:
	setup_frame("MENU_MISSIONS")
	side_bar.custom_minimum_size.x = 420
	var group := ButtonGroup.new()
	var list := add_scroll(side_bar)
	for i in Missions.LIST.size():
		var tab := Button.new()
		tab.text = Missions.name_key(Missions.LIST[i]["id"])
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.pressed.connect(_select.bind(i))
		list.add_child(tab)
		tab.toggle_mode = true
		tab.button_group = group
		tab.focus_entered.connect(_select.bind(i))
		_tabs.append(tab)
	back_button = add_side_button("MENU_BACK", close)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_title)
	content.add_child(_info)
	content.add_child(_drone)
	content.add_child(_best)
	var maps := func() -> Dictionary:
		var names := {}
		for id in EnvironmentManager.get_all_maps():
			names[id] = EnvironmentManager.get_map_name(id)
		return names
	_form.choice("MENU_MAP", maps, func() -> String: return _map, func(v: String) -> void:
		_map = v
		_show())
	_form.choice("MISSION_LEVEL", {0: "LEVEL_0", 1: "LEVEL_1", 2: "LEVEL_2"}, SettingsManager.get_value.bind("mission_level"), func(v: int) -> void:
		SettingsManager.set_value("mission_level", v)
		_show())
	_form.setting_toggle("MISSION_OWN_DRONE", "mission_own_drone")
	content.add_child(_form)
	var spacer := Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_child(spacer)
	_start = UIStyle.menu_button("MISSION_START", func() -> void: mission_requested.emit(Missions.LIST[_index]["id"], _map), true)
	_start.size_flags_horizontal = SIZE_SHRINK_BEGIN
	content.add_child(_start)


func _on_open() -> void:
	if not EnvironmentManager.has_map(_map):
		_map = SettingsManager.get_value("map")
	_form.refresh()
	_select(_index)
	_tabs[_index].grab_focus()


func _select(index: int) -> void:
	_index = index
	UIStyle.select_tab(_tabs, _tabs[index])
	_show()


func _show() -> void:
	var m := Missions.LIST[_index]
	_title.text = Missions.name_key(m["id"])
	_info.text = Missions.name_key(m["id"]) + "_INFO"
	_drone.text = tr("MISSION_DRONE") % tr(DroneLibrary.get_preset(m["drone"])["name_key"])
	var allowed := Missions.is_allowed(m["id"], _map)
	var best := ProfileManager.get_mission_best(m["id"], SettingsManager.get_value("mission_level"))
	_best.text = tr("MISSION_NOT_HERE" if EnvironmentManager.get_map_info(_map).get("speed_only", false) else "MISSION_OUTDOOR") if not allowed else (tr("MISSION_BEST") % best if best > 0 else tr("MISSION_NO_BEST"))
	_start.disabled = not allowed
