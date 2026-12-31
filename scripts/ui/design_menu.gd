class_name DesignMenu
extends MenuScreen
## The user's own maps and drones: make, change, copy, fly and delete them.

signal map_edit_requested(id: String)
signal map_create_requested(template: String)
signal drone_edit_requested(id: String)
signal fly_requested(map: String, drone: String)

var _lists := {}               # "map" / "drone" -> ItemList
var _ids := {"map": [], "drone": []}
var _buttons := {}             # kind -> buttons that need a choice
var _confirm := ConfirmationDialog.new()
var _doomed := []
var _templates := PanelContainer.new()
var _first_template: Button


func _ready() -> void:
	setup_frame("MENU_DESIGN", 0.06, false)
	var note := UIStyle.label("DESIGN_INTRO", 23, UIStyle.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(note)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 40)
	content.add_child(columns)
	for kind: String in ["map", "drone"]:
		var side := VBoxContainer.new()
		side.size_flags_horizontal = SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation", 12)
		columns.add_child(side)
		side.add_child(UIStyle.label("DESIGN_MAPS" if kind == "map" else "DESIGN_DRONES", 32, UIStyle.TEXT, UIStyle.bold()))
		var create := UIStyle.menu_button("DESIGN_NEW_MAP" if kind == "map" else "DESIGN_NEW_DRONE", _create.bind(kind), true)
		create.size_flags_horizontal = SIZE_SHRINK_BEGIN
		side.add_child(create)
		if kind == "map":
			back_button = create
		var list := ItemList.new()
		list.size_flags_vertical = SIZE_EXPAND_FILL
		list.fixed_icon_size = Vector2i(128, 80)
		list.add_theme_constant_override("icon_margin", 18)
		list.add_theme_constant_override("v_separation", 14)
		list.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED   # names stay as typed
		list.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 4, 10))
		for s: String in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
			list.add_theme_stylebox_override(s, UIStyle.box(UIStyle.RED, 3))
		list.add_theme_stylebox_override("hovered", UIStyle.box(UIStyle.LINE, 3))
		list.add_theme_color_override("font_color", UIStyle.TEXT)
		list.item_selected.connect(func(_i: int) -> void: _refresh_buttons())
		list.item_activated.connect(func(_i: int) -> void: _edit(kind))
		side.add_child(list)
		_lists[kind] = list
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		side.add_child(line)
		_buttons[kind] = []
		for item: Array in [["EDITOR_EDIT", _edit], ["DESIGN_FLY", _fly], ["DESIGN_COPY", _copy], ["DELETE", _ask_delete]]:
			var b := Button.new()
			b.text = item[0]
			b.size_flags_horizontal = SIZE_EXPAND_FILL
			b.pressed.connect((item[1] as Callable).bind(kind))
			line.add_child(b)
			_buttons[kind].append(b)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 14)
	content.add_child(bottom)
	for item: Array in [["MENU_BACK", close], ["DESIGN_FOLDER", _open_folder]]:
		var b := Button.new()
		b.text = item[0]
		b.custom_minimum_size.x = 260
		b.pressed.connect(item[1])
		bottom.add_child(b)
	_confirm.title = "DELETE"
	_confirm.ok_button_text = "DELETE"
	_confirm.cancel_button_text = "WIZARD_CANCEL"
	_confirm.confirmed.connect(_delete)
	add_child(_confirm)
	_build_templates()


## What a new map starts from: empty land or a finished example.
func _build_templates() -> void:
	_templates.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.BACKGROUND, 0, 0))
	_templates.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_templates.hide()
	add_child(_templates)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 100 if side in ["left", "right"] else 56)
	_templates.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)
	column.add_child(UIStyle.label("TEMPLATE_TITLE", 48, UIStyle.TEXT, UIStyle.bold()))
	var note := UIStyle.label("TEMPLATE_INFO", 23, UIStyle.MUTED)
	column.add_child(note)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	for gap: String in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(gap, 18)
	column.add_child(grid)
	for id: String in ["empty"] + MapDesign.TEMPLATES:
		var card := UIStyle.picture_card("TEMPLATE_" + id.to_upper(), load("res://assets/textures/templates/%s.jpg" % id), func() -> void:
			_templates.hide()
			map_create_requested.emit(id))
		card.size_flags_vertical = SIZE_EXPAND_FILL
		grid.add_child(card)
		if _first_template == null:
			_first_template = card
	var cancel := Button.new()
	cancel.text = "WIZARD_CANCEL"
	cancel.custom_minimum_size.x = 260
	cancel.size_flags_horizontal = SIZE_SHRINK_BEGIN
	cancel.pressed.connect(_on_cancel)
	column.add_child(cancel)


func _on_cancel() -> bool:
	if not _templates.visible:
		return false
	_templates.hide()
	back_button.grab_focus()
	return true


func _on_open() -> void:
	_templates.hide()
	MapDesign.forget_all()
	for id in DroneDesign.list():
		DroneLibrary.forget(id)
	_refresh()
	back_button.grab_focus()


func _refresh() -> void:
	for kind: String in _lists:
		var list: ItemList = _lists[kind]
		var chosen := _get_chosen(kind)
		var ids: Array[String] = MapDesign.list() if kind == "map" else DroneDesign.list()
		var names := {}
		for id in ids:
			names[id] = tr(EnvironmentManager.get_map_name(id) if kind == "map" else DroneLibrary.get_preset(id)["name_key"])
		ids.sort_custom(func(a: String, b: String) -> bool: return names[a].naturalnocasecmp_to(names[b]) < 0)
		_ids[kind] = ids
		list.clear()
		for id in ids:
			list.add_item(names[id], MapDesign.get_picture(id) if kind == "map" else null)
		var index := ids.find(chosen if chosen != "" else str(SettingsManager.get_value(kind)))
		if index >= 0:
			list.select(index)
		if ids.is_empty():
			list.add_item(tr("DESIGN_EMPTY"), null, false)
	_refresh_buttons()


func _refresh_buttons() -> void:
	for kind: String in _buttons:
		for b: Button in _buttons[kind]:
			b.disabled = _get_chosen(kind) == ""


func _get_chosen(kind: String) -> String:
	var marked: PackedInt32Array = _lists[kind].get_selected_items()
	return _ids[kind][marked[0]] if not marked.is_empty() and marked[0] < _ids[kind].size() else ""


func _create(kind: String) -> void:
	if kind == "map":
		_templates.show()
		_first_template.grab_focus()
		return
	var design := DroneDesign.create(_free_name("DESIGN_UNNAMED_DRONE", "drone"))
	DroneDesign.save_design(design)
	drone_edit_requested.emit(design["id"])


## "My Drone", "My Drone 2" ...
func _free_name(key: String, kind: String) -> String:
	var taken := []
	for id: String in _ids[kind]:
		taken.append(EnvironmentManager.get_map_name(id) if kind == "map" else DroneLibrary.get_preset(id)["name_key"])
	var title := tr(key)
	var n := 2
	while title in taken:
		title = "%s %d" % [tr(key), n]
		n += 1
	return title


func _edit(kind: String) -> void:
	var id := _get_chosen(kind)
	if id == "":
		return
	if kind == "map":
		map_edit_requested.emit(id)
	else:
		drone_edit_requested.emit(id)


func _fly(kind: String) -> void:
	var id := _get_chosen(kind)
	fly_requested.emit(id if kind == "map" else "", id if kind == "drone" else "")


func _copy(kind: String) -> void:
	var id := _get_chosen(kind)
	var design := MapDesign.load_design(id) if kind == "map" else DroneDesign.load_design(id)
	var fresh := MapDesign.create("") if kind == "map" else DroneDesign.create("")
	design["id"] = fresh["id"]
	design["name"] = (tr("DESIGN_COPY_NAME") % design["name"]).left(MapDesign.NAME_LENGTH if kind == "map" else DroneDesign.NAME_LENGTH)
	if kind == "map":
		MapDesign.save_design(design)
		if FileAccess.file_exists(MapDesign.user_dir + id + ".jpg"):
			DirAccess.copy_absolute(MapDesign.user_dir + id + ".jpg", MapDesign.user_dir + str(design["id"]) + ".jpg")
	else:
		DroneDesign.save_design(design)
	_refresh()


func _ask_delete(kind: String) -> void:
	_doomed = [kind, _get_chosen(kind)]
	_confirm.dialog_text = tr("EDITOR_DELETE_CONFIRM") % _lists[kind].get_item_text(_lists[kind].get_selected_items()[0])
	_confirm.popup_centered()


func _delete() -> void:
	var kind: String = _doomed[0]
	if kind == "map":
		MapDesign.remove(_doomed[1])
	else:
		DroneDesign.remove(_doomed[1])
	# Whatever was chosen for flying must still exist.
	if SettingsManager.get_value(kind) == _doomed[1]:
		SettingsManager.set_value(kind, "park" if kind == "map" else "freestyle")
	_refresh()


## Designs are plain files, so they can be handed on by copying them.
func _open_folder() -> void:
	for folder: String in [MapDesign.user_dir, DroneLibrary.user_dir]:
		DirAccess.make_dir_recursive_absolute(folder)
	OS.shell_show_in_file_manager(ProjectSettings.globalize_path(MapDesign.user_dir), true)
