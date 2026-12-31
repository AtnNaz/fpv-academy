class_name MapEditorPanel
extends Control
## Side panel of the map designer: palette, ground brushes and map settings.

signal test_requested
signal exit_requested

const WIDTH := 460.0
const BRUSH_GROUPS := {"MAPEDIT_SHAPE": ["raise", "lower", "flat", "smooth"], "MAPEDIT_PAINT": ["path", "paved", "lawn", "clean", "clear"]}

var editor: MapEditor

var _name := LineEdit.new()
var _pages := {}
var _tabs := {}
var _palette := ItemList.new()
var _palette_types: Array = []
var _category := OptionButton.new()
var _hint := UIStyle.label("", 19, UIStyle.MUTED)
var _object := UIForm.new()
var _object_title := UIStyle.label("", 23, UIStyle.TEXT, UIStyle.bold())
var _colors := OptionButton.new()
var _color_ids: Array[String] = []
var _size_rows: Array[Control] = []
var _scale_row: Control
var _object_buttons := VBoxContainer.new()
var _sliding := 0.0                  # a slider moved a moment ago: same change
var _brushes := {}
var _brush_form := UIForm.new()
var _land := UIForm.new()
var _level_row: Control
var _spawn_button: Button
var _status := UIStyle.label("", 19, UIStyle.MUTED)
var _undo: Button
var _redo: Button
var _confirm := ConfirmationDialog.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UIStyle.theme()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.box(Color(UIStyle.BACKGROUND, 0.95), 0, 20))
	panel.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
	panel.custom_minimum_size.x = WIDTH
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(UIStyle.label("DESIGN_MAP", 32, UIStyle.TEXT, UIStyle.bold()))
	_name.placeholder_text = "DESIGN_NAME"
	_name.max_length = MapDesign.NAME_LENGTH
	_name.text_changed.connect(func(text: String) -> void:
		editor.design["name"] = text
		editor.dirty = true)
	_name.text_submitted.connect(func(_t: String) -> void: _name.release_focus())
	box.add_child(_name)

	var group := ButtonGroup.new()
	var line := HBoxContainer.new()
	box.add_child(line)
	for id: String in ["OBJECTS", "GROUND", "LAND"]:
		var tab := _button(line, "MAPEDIT_TAB_" + id, _show_page.bind(id))
		tab.toggle_mode = true
		tab.button_group = group
		_tabs[id] = tab
	for id: String in _tabs:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		box.add_child(scroll)
		var page := VBoxContainer.new()
		page.size_flags_horizontal = SIZE_EXPAND_FILL
		page.size_flags_vertical = SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 8)
		scroll.add_child(page)
		_pages[id] = [scroll, page]
	_build_objects(_pages["OBJECTS"][1])
	_build_ground(_pages["GROUND"][1])
	_build_land(_pages["LAND"][1])

	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(WIDTH - 40, 50)
	box.add_child(_status)
	var steps := HBoxContainer.new()
	box.add_child(steps)
	_undo = _button(steps, "MAPEDIT_UNDO", func() -> void: editor.undo())
	_redo = _button(steps, "MAPEDIT_REDO", func() -> void: editor.redo())
	var bottom := HBoxContainer.new()
	box.add_child(bottom)
	_button(bottom, "EDITOR_SAVE", save)
	_button(bottom, "MAPEDIT_TEST", func() -> void:
		if await save():
			test_requested.emit())
	_button(box, "MENU_BACK", _leave)

	_confirm.title = "DESIGN_MAP"
	_confirm.dialog_text = "EDITOR_UNSAVED"
	_confirm.ok_button_text = "EDITOR_DISCARD"
	_confirm.cancel_button_text = "WIZARD_CANCEL"
	_confirm.confirmed.connect(exit_requested.emit)
	add_child(_confirm)

	var help := UIStyle.label("MAPEDIT_HELP", 19, UIStyle.TEXT)
	HUD.outline(help)
	help.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE, 28)
	help.grow_horizontal = GROW_DIRECTION_BEGIN
	help.grow_vertical = GROW_DIRECTION_BEGIN
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(help)


func bind_editor(target: MapEditor) -> void:
	editor = target
	editor.changed.connect(refresh)
	editor.status.connect(func(text: String) -> void: _status.text = text)


func open() -> void:
	show()
	_name.text = editor.design["name"]
	_status.text = ""
	_show_page("OBJECTS")
	_land.refresh()
	refresh()


func save() -> bool:
	if _name.text.strip_edges() == "":
		_name.text = tr("DESIGN_UNNAMED_MAP")
	editor.design["name"] = _name.text.strip_edges()
	var ok := MapDesign.save_design(editor.design)
	editor.dirty = editor.dirty and not ok
	_status.text = tr("EDITOR_SAVED") if ok else tr("EDITOR_SAVE_FAILED")
	if ok:
		await editor.save_picture(MapDesign.user_dir + str(editor.design["id"]) + ".jpg")
	return ok


func _leave() -> void:
	if editor.dirty:
		_confirm.popup_centered()
	else:
		exit_requested.emit()


static func _button(parent: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.clip_text = true
	b.focus_mode = Control.FOCUS_NONE   # keys belong to the 3D view
	b.add_theme_font_size_override("font_size", 19)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _show_page(id: String) -> void:
	UIStyle.select_tab(_tabs.values(), _tabs[id])
	for p: String in _pages:
		_pages[p][0].visible = p == id
	if editor.tool != MapEditor.Tool.SELECT and (id != "GROUND" or editor.tool != MapEditor.Tool.BRUSH):
		editor.set_tool(MapEditor.Tool.SELECT)
	if id == "GROUND":
		editor.choose_brush(editor.brush)


# --- objects --------------------------------------------------------------------------

func _build_objects(page: VBoxContainer) -> void:
	for c in ObjectCatalog.CATEGORIES:
		_category.add_item("OBJCAT_" + c.to_upper())
	_category.focus_mode = Control.FOCUS_NONE
	_category.item_selected.connect(func(_i: int) -> void: _fill_palette())
	page.add_child(_category)
	_palette.max_columns = 0
	_palette.icon_mode = ItemList.ICON_MODE_TOP
	_palette.fixed_icon_size = Vector2i(72, 72)
	_palette.fixed_column_width = 94
	_palette.same_column_width = true
	_palette.max_text_lines = 2
	_palette.custom_minimum_size.y = 330
	_palette.size_flags_vertical = SIZE_EXPAND_FILL
	_palette.focus_mode = Control.FOCUS_NONE
	_palette.add_theme_font_size_override("font_size", 13)
	_palette.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 4, 6))
	for s: String in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		_palette.add_theme_stylebox_override(s, UIStyle.box(UIStyle.RED, 3))
	_palette.add_theme_stylebox_override("hovered", UIStyle.box(UIStyle.LINE, 3))
	_palette.add_theme_color_override("font_color", UIStyle.TEXT)
	_palette.item_selected.connect(func(index: int) -> void: editor.choose_type(_palette_types[index]))
	page.add_child(_palette)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(_hint)
	page.add_child(_object_title)
	_colors.focus_mode = Control.FOCUS_NONE
	_colors.item_selected.connect(func(index: int) -> void:
		editor.place_color = _color_ids[index]
		if editor.tool == MapEditor.Tool.PLACE:
			editor.refresh_ghost()
		else:
			editor.edit_selected({"color": _color_ids[index]}))
	page.add_child(_colors)
	page.add_child(_object)
	for i in 3:
		_size_rows.append(_narrow(_object.slider(["OBJ_WIDTH", "OBJ_HEIGHT", "OBJ_DEPTH"][i], 0.2, 60, 0.1, "%.1f m",
			func() -> float: return _current().get("size", [1.0, 1.0, 1.0])[i],
			func(v: float) -> void:
				var size: Array = _current()["size"].duplicate()
				size[i] = v
				_edit({"size": size}))))
	_scale_row = _narrow(_object.slider("OBJ_SCALE", 0.3, 4.0, 0.05, "%d%%", func() -> float: return _current().get("scale", 1.0),
		func(v: float) -> void: _edit({"scale": v}), 100))
	_narrow(_object.slider("OBJ_ABOVE", -5, 40, 0.05, "%.2f m", func() -> float: return _current().get("y", 0.0),
		func(v: float) -> void: _edit({"y": v})))
	_narrow(_object.slider("OBJ_TURN", -180, 180, 1, "%d°", func() -> float: return _current().get("yaw", 0.0),
		func(v: float) -> void: _edit({"yaw": v})))
	var line := HBoxContainer.new()
	_object_buttons.add_child(line)
	_button(line, "MAPEDIT_DUPLICATE", func() -> void: editor.duplicate_selected())
	_button(line, "EDITOR_DELETE", func() -> void: editor.delete_selected())
	page.add_child(_object_buttons)
	var grid := CheckButton.new()
	grid.text = "MAPEDIT_SNAP"
	grid.focus_mode = Control.FOCUS_NONE
	grid.toggled.connect(func(on: bool) -> void: editor.snap = on)
	page.add_child(grid)
	_fill_palette()


## The panel is narrower than the screens these rows were made for.
static func _narrow(bar: HSlider) -> Control:
	bar.custom_minimum_size.x = 130
	bar.focus_mode = Control.FOCUS_NONE
	var line := bar.get_parent() as Control
	(line.get_child(1) as Label).custom_minimum_size.x = 84
	for l: Label in [line.get_child(1), line.get_parent().get_child(0)]:
		l.add_theme_font_size_override("font_size", 19)
	line.get_parent().custom_minimum_size.y = 34
	return line.get_parent().get_parent() as Control


func _fill_palette() -> void:
	_palette.clear()
	_palette_types = ObjectCatalog.get_types(ObjectCatalog.CATEGORIES[maxi(_category.selected, 0)])
	for type: String in _palette_types:
		var i := _palette.add_item(ObjectCatalog.name_key(type), load("res://assets/textures/objects/%s.png" % type))
		_palette.set_item_tooltip(i, ObjectCatalog.name_key(type))


## The object the sliders belong to.
func _current() -> Dictionary:
	return editor.get_selected()


func _edit(values: Dictionary) -> void:
	editor.edit_selected(values, _sliding > 0.0)
	_sliding = 0.8


func _process(delta: float) -> void:
	_sliding -= delta


# --- ground ---------------------------------------------------------------------------------

func _build_ground(page: VBoxContainer) -> void:
	var group := ButtonGroup.new()
	for heading: String in BRUSH_GROUPS:
		page.add_child(UIStyle.label(heading, 20, UIStyle.MUTED, UIStyle.bold()))
		var grid := GridContainer.new()
		grid.columns = 2
		page.add_child(grid)
		for id: String in BRUSH_GROUPS[heading]:
			var b := _button(grid, "BRUSH_" + id.to_upper(), func() -> void: editor.choose_brush(id))
			b.toggle_mode = true
			b.button_group = group
			_brushes[id] = b
	page.add_child(_brush_form)
	_narrow(_brush_form.slider("BRUSH_RADIUS", 1, 50, 0.5, "%.1f m", func() -> float: return editor.brush_radius,
		func(v: float) -> void: editor.brush_radius = v))
	_narrow(_brush_form.slider("BRUSH_STRENGTH", 0.05, 1, 0.05, "%d%%", func() -> float: return editor.brush_strength,
		func(v: float) -> void: editor.brush_strength = v, 100))
	var note := UIStyle.label("BRUSH_HELP", 19, UIStyle.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(note)


# --- map settings ------------------------------------------------------------------------------

func _build_land(page: VBoxContainer) -> void:
	page.add_child(_land)
	var themes := {}
	for t in MapDesign.THEMES:
		themes[t] = "THEME_" + t.to_upper()
	var choices: Array[OptionButton] = [
		_land.choice("LAND_THEME", themes, _read.bind("theme"), func(v: String) -> void: editor.edit_land({"theme": v})),
		_land.choice("LAND_TIME", {"clear": "WEATHER_CLEAR", "overcast": "WEATHER_OVERCAST", "sunset": "WEATHER_SUNSET", "mist": "WEATHER_MIST",
			"night": "WEATHER_NIGHT"}, _read.bind("time"), func(v: String) -> void: editor.edit_land({"time": v}))]
	for c in choices:
		c.custom_minimum_size.x = 200
		c.focus_mode = Control.FOCUS_NONE
	_narrow(_land.slider("LAND_RELIEF", 0, 2.5, 0.05, "%d%%", _read.bind("relief"), func(v: float) -> void: editor.edit_land({"relief": v}), 100))
	_narrow(_land.slider("LAND_TREES", 0, 800, 10, "%d", _read.bind("trees"), func(v: float) -> void: editor.edit_land({"trees": int(v)})))
	_land.toggle("LAND_WATER", _read.bind("water"), func(v: bool) -> void:
		editor.edit_land({"water": v})
		_level_row.visible = v).focus_mode = Control.FOCUS_NONE
	_level_row = _narrow(_land.slider("LAND_LEVEL", -8, 6, 0.1, "%.1f m", _read.bind("water_level"), func(v: float) -> void: editor.edit_land({"water_level": v})))
	_button(page, "LAND_SHUFFLE", func() -> void: editor.edit_land({"seed": randi() % 100000}))
	_spawn_button = _button(page, "LAND_SPAWN", func() -> void: editor.set_tool(MapEditor.Tool.SPAWN))
	var note := UIStyle.label("LAND_HELP", 19, UIStyle.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(note)


func _read(key: String) -> Variant:
	return editor.design[key]


# --- state -----------------------------------------------------------------------------------------

func refresh() -> void:
	if not visible or editor.design.is_empty():
		return
	_undo.disabled = not editor.can_undo()
	_redo.disabled = not editor.can_redo()
	_land.refresh()
	_level_row.visible = editor.design["water"]
	_brush_form.refresh()
	UIStyle.select_tab(_brushes.values(), _brushes[editor.brush])
	_spawn_button.modulate = UIStyle.RED_BRIGHT if editor.tool == MapEditor.Tool.SPAWN else Color.WHITE
	var o := editor.get_selected()
	var placing := editor.tool == MapEditor.Tool.PLACE
	if placing:
		var index := _palette_types.find(editor.place_type)
		if index >= 0:
			_palette.select(index)
	else:
		_palette.deselect_all()
	_hint.text = "MAPEDIT_HINT_PLACE" if placing else ("MAPEDIT_HINT_SELECT" if o.is_empty() else "")
	_hint.visible = _hint.text != ""
	# Room for the sliders of the chosen object.
	_palette.custom_minimum_size.y = 330.0 if o.is_empty() else 118.0
	_object_title.visible = not o.is_empty()
	_object.visible = not o.is_empty()
	_object_buttons.visible = not o.is_empty()
	var type: String = editor.place_type if placing else o.get("type", "")
	var colors := ObjectCatalog.get_colors(type)
	_colors.visible = not colors.is_empty()
	if not colors.is_empty():
		if colors != _color_ids:
			_color_ids = colors.duplicate()
			_colors.clear()
			for c in colors:
				_colors.add_item("COLOR_" + c.to_upper())
		_colors.select(maxi(colors.find(editor.place_color if placing else o["color"]), 0))
	if not o.is_empty():
		_object_title.text = ObjectCatalog.name_key(type)
		for row in _size_rows:
			row.visible = o.has("size")
		_scale_row.visible = not o.has("size") and not ObjectCatalog.GATES.has(type)
		_object.refresh()
