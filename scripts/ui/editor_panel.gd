class_name EditorPanel
extends Control
## Side panel of the track editor.

signal test_requested(track: TrackData)
signal exit_requested
signal track_opened(track: TrackData)

const TYPES := {"square": "GATE_SQUARE", "arch": "GATE_ARCH", "tower": "GATE_TOWER", "start": "GATE_WIDE"}

var editor: TrackEditor

var _name := LineEdit.new()
var _list := ItemList.new()
var _status := UIStyle.label("", 20, UIStyle.MUTED)
var _tools := {}
var _type := OptionButton.new()
var _tracks := OptionButton.new()
var _track_entries: Array[TrackData] = []
var _details := UIStyle.label("", 20, UIStyle.MUTED)
var _test: Button
var _undo: Button
var _redo: Button
var _confirm := ConfirmationDialog.new()
var _after_confirm := Callable()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UIStyle.theme()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.box(Color(UIStyle.BACKGROUND, 0.94), 0, 24))
	panel.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	panel.custom_minimum_size.x = 430
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(UIStyle.label("MENU_EDITOR", 34, UIStyle.TEXT, UIStyle.bold()))

	_tracks.clip_text = true
	_tracks.item_selected.connect(func(index: int) -> void:
		if index > 0:
			var chosen := _track_entries[index - 1]
			_tracks.select(0)
			_leave(func() -> void: track_opened.emit(chosen)))
	box.add_child(_tracks)
	_name.placeholder_text = "EDITOR_NAME"
	_name.max_length = 40
	_name.text_changed.connect(func(text: String) -> void:
		editor.track.title = text
		editor.dirty = true)
	box.add_child(_name)

	var group := ButtonGroup.new()
	var line := HBoxContainer.new()
	box.add_child(line)
	for t: Array in [[TrackEditor.Tool.SELECT, "EDITOR_SELECT"], [TrackEditor.Tool.PLACE_GATE, "EDITOR_PLACE"], [TrackEditor.Tool.PLACE_START, "EDITOR_START"]]:
		var b := _button(line, t[1], func() -> void: editor.set_tool(t[0]))
		b.toggle_mode = true
		b.button_group = group
		_tools[t[0]] = b
	for key: String in TYPES:
		_type.add_item(TYPES[key])
	_type.item_selected.connect(func(index: int) -> void: editor.change_type(TYPES.keys()[index]))
	box.add_child(_type)

	_list.size_flags_vertical = SIZE_EXPAND_FILL
	_list.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 4, 8))
	_list.add_theme_stylebox_override("selected", UIStyle.box(UIStyle.RED, 3))
	_list.add_theme_stylebox_override("selected_focus", UIStyle.box(UIStyle.RED, 3))
	_list.add_theme_color_override("font_color", UIStyle.TEXT)
	_list.item_selected.connect(func(index: int) -> void: editor.select(index))
	box.add_child(_list)
	box.add_child(_details)
	for row: Array in [
			[["EDITOR_EARLIER", func() -> void: editor.reorder_selected(-1)], ["EDITOR_LATER", func() -> void: editor.reorder_selected(1)]],
			[["EDITOR_ROTATE_LEFT", func() -> void: editor.rotate_selected(15)], ["EDITOR_ROTATE_RIGHT", func() -> void: editor.rotate_selected(-15)]],
			[["EDITOR_RAISE", func() -> void: editor.raise_selected(0.25)], ["EDITOR_LOWER", func() -> void: editor.raise_selected(-0.25)]]]:
		var h := HBoxContainer.new()
		box.add_child(h)
		for item: Array in row:
			_button(h, item[0], item[1])
	_button(box, "EDITOR_DELETE", func() -> void: editor.delete_selected())
	var steps := HBoxContainer.new()
	box.add_child(steps)
	_undo = _button(steps, "MAPEDIT_UNDO", func() -> void: editor.undo())
	_redo = _button(steps, "MAPEDIT_REDO", func() -> void: editor.redo())
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(380, 62)
	box.add_child(_status)
	var bottom := HBoxContainer.new()
	box.add_child(bottom)
	_button(bottom, "EDITOR_SAVE", save)
	_test = _button(bottom, "EDITOR_TEST", func() -> void: test_requested.emit(editor.track))
	_button(box, "MENU_BACK", func() -> void: _leave(exit_requested.emit))
	_confirm.title = "MENU_EDITOR"
	_confirm.dialog_text = "EDITOR_UNSAVED"
	_confirm.ok_button_text = "EDITOR_DISCARD"
	_confirm.cancel_button_text = "WIZARD_CANCEL"
	_confirm.confirmed.connect(func() -> void: _after_confirm.call())
	add_child(_confirm)

	var help := UIStyle.label("EDITOR_HELP", 20, UIStyle.TEXT)
	HUD.outline(help)
	help.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE, 32)
	help.grow_horizontal = GROW_DIRECTION_BEGIN
	help.grow_vertical = GROW_DIRECTION_BEGIN
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(help)


## Asks first when there are changes that were not saved.
func _leave(action: Callable) -> void:
	if editor.dirty:
		_after_confirm = action
		_confirm.popup_centered()
	else:
		action.call()


func open() -> void:
	show()
	_name.text = "" if editor.track.builtin else editor.track.title
	_refresh_tracks()
	refresh()


func bind_editor(target: TrackEditor) -> void:
	editor = target
	editor.changed.connect(refresh)


func save() -> void:
	if _name.text.strip_edges() == "":
		_name.text = tr("EDITOR_UNTITLED")
	editor.track.title = _name.text.strip_edges()
	var ok := editor.track.save_custom()
	editor.dirty = editor.dirty and not ok
	_refresh_tracks()
	_status.text = tr("EDITOR_SAVED") if ok else tr("EDITOR_SAVE_FAILED")


static func _button(parent: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


## Only tracks on the map being edited; opening another map is done from the menu.
func _refresh_tracks() -> void:
	_tracks.clear()
	_track_entries.clear()
	_tracks.add_item(tr("EDITOR_OPEN"))
	for t in TrackData.list_all():
		if t.map == EnvironmentManager.get_base(editor.track.map):
			t.map = editor.track.map
			_track_entries.append(t)
			_tracks.add_item(t.get_display_name())


func refresh() -> void:
	if not visible or editor.environment == null:
		return
	_tools[editor.tool].set_pressed_no_signal(true)
	_undo.disabled = not editor.can_undo()
	_redo.disabled = not editor.can_redo()
	_list.clear()
	for i in editor.track.gates.size():
		var g := editor.track.gates[i]
		_list.add_item("%d.  %s" % [i + 1, tr(TYPES[g.type])])
	var index := editor.selected
	if index >= 0 and index < _list.item_count:
		_list.select(index)
		_list.ensure_current_is_visible()
		var g := editor.track.gates[index]
		_type.select(TYPES.keys().find(g.type))
		_details.text = tr("EDITOR_DETAILS") % [roundi(g.heading), g.position.y]
	else:
		_details.text = ""
	var problems := editor.track.validate(editor.environment)
	_test.disabled = not problems.is_empty()
	_status.text = tr("TRACK_VALID") if problems.is_empty() else tr(problems[0])
	_status.add_theme_color_override("font_color", UIStyle.MUTED if problems.is_empty() else UIStyle.RED_BRIGHT)
