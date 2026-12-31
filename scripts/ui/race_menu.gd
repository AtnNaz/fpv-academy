class_name RaceMenu
extends MenuScreen
## Track choice, race options and the way into the track editor.

signal race_requested(track: TrackData)
signal cup_requested(cup: String)
signal random_requested(map: String, daily: bool)
signal lan_requested
signal editor_requested(track: TrackData, map: String)

var _tracks: Array[TrackData] = []
var _list: VBoxContainer
var _group := ButtonGroup.new()
var _index := 0
var _title := UIStyle.label("", 38, UIStyle.TEXT, UIStyle.bold())
var _info := UIStyle.label("", 24, UIStyle.MUTED)
var _records := UIStyle.label("", 25)
var _form := UIForm.new()
var _start: Button
var _delete: Button
var _confirm := ConfirmationDialog.new()
var _cups := OptionButton.new()
var _maps: Array[String] = []
var _map_choices := {}          # OptionButton -> title


func _ready() -> void:
	setup_frame("MENU_RACE")
	side_bar.custom_minimum_size.x = 480
	var class_race := UIStyle.menu_button("LAN_TITLE", lan_requested.emit)
	class_race.custom_minimum_size = Vector2(0, 56)
	class_race.add_theme_font_size_override("font_size", 25)
	side_bar.add_child(class_race)
	_list = add_scroll(side_bar)
	_cups.item_selected.connect(func(index: int) -> void:
		_cups.select(0)
		if index > 0:
			cup_requested.emit(Championship.CUPS.keys()[index - 1]))
	side_bar.add_child(_cups)
	for daily: bool in [true, false]:
		_add_map_choice("TRACK_DAILY" if daily else "TRACK_RANDOM", func(map: String) -> void: random_requested.emit(map, daily))
	_add_map_choice("EDITOR_NEW", func(map: String) -> void: editor_requested.emit(null, map))
	back_button = add_side_button("MENU_BACK", close)

	content.add_child(_title)
	content.add_child(_info)
	content.add_child(_records)
	_form.setting_choice("RACE_LAPS", "race_laps", {1: "1", 2: "2", 3: "3", 5: "5", 10: "10"})
	_form.setting_choice("RACE_OPPONENT", "race_rivals", {0: "RACE_RIVALS_0", 1: "1", 2: "2", 3: "3"})
	_form.setting_choice("RACE_LEVEL", "race_level", {0: "LEVEL_0", 1: "LEVEL_1", 2: "LEVEL_2"})
	_form.setting_toggle("RACE_GHOST", "race_ghost")
	content.add_child(_form)
	var rules := UIStyle.label("RACE_RULES", 21, UIStyle.MUTED)
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(rules)
	var spacer := Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_child(spacer)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	content.add_child(buttons)
	_start = UIStyle.menu_button("RACE_START", func() -> void: race_requested.emit(_tracks[_index]), true)
	buttons.add_child(_start)
	for item: Array in [["EDITOR_EDIT", func() -> void: editor_requested.emit(_tracks[_index], _tracks[_index].map)], ["EDITOR_DELETE_TRACK", func() -> void:
			_confirm.dialog_text = tr("EDITOR_DELETE_CONFIRM") % _tracks[_index].title
			_confirm.popup_centered()]]:
		var b := Button.new()
		b.text = item[0]
		b.pressed.connect(item[1])
		buttons.add_child(b)
		_delete = b
	_confirm.title = "EDITOR_DELETE_TRACK"
	_confirm.ok_button_text = "DELETE"
	_confirm.cancel_button_text = "WIZARD_CANCEL"
	_confirm.confirmed.connect(func() -> void:
		_tracks[_index].delete_custom()
		_index = 0
		_on_open())
	add_child(_confirm)


## A button that opens the list of maps and hands on the one that is chosen.
func _add_map_choice(title: String, action: Callable) -> void:
	var button := OptionButton.new()
	button.item_selected.connect(func(index: int) -> void:
		button.select(0)
		if index > 0:
			action.call(_maps[index - 1]))
	side_bar.add_child(button)
	_map_choices[button] = title


func _on_open() -> void:
	_form.refresh()
	_maps = EnvironmentManager.get_race_maps()
	for button: OptionButton in _map_choices:
		button.clear()
		button.add_item(_map_choices[button])
		for id in _maps:
			button.add_item(EnvironmentManager.get_map_name(id))
		button.select(0)
	_cups.clear()
	_cups.add_item("CUP_START")
	for cup: String in Championship.CUPS:
		var place := ProfileManager.get_cup_place(cup)
		_cups.add_item(tr("CUP_ITEM") % [tr(Championship.name_key(cup)), Championship.CUPS[cup].size()] + (tr("CUP_BEST") % place if place > 0 else ""))
	_tracks = TrackData.list_all()
	for t in _tracks:
		t.map = EnvironmentManager.get_chosen_version(t.map)
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for i in _tracks.size():
		var b := Button.new()
		b.text = _tracks[i].get_display_name()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.toggle_mode = true
		b.button_group = _group
		b.pressed.connect(_select.bind(i))
		b.focus_entered.connect(_select.bind(i))
		_list.add_child(b)
	_select(clampi(_index, 0, _tracks.size() - 1))
	_list.get_child(_index).grab_focus()


func _select(index: int) -> void:
	_index = index
	var t := _tracks[index]
	UIStyle.select_tab(_list.get_children(), _list.get_child(index))
	_title.text = t.get_display_name()
	var length := 0.0
	for i in t.gates.size():
		length += t.gates[i].position.distance_to(t.gates[(i + 1) % t.gates.size()].position)
	_info.text = tr("RACE_INFO") % [tr(EnvironmentManager.get_map_name(t.map)), t.gates.size(), roundi(length)]
	var best := ProfileManager.get_best_lap(t.id)
	_records.text = tr("RACE_BEST") % HUD.format_time(best) if best > 0.0 else tr("RACE_NO_BEST")
	_delete.visible = not t.builtin
	_start.disabled = t.gates.size() < TrackData.MIN_GATES
