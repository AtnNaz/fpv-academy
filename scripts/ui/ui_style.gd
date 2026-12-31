class_name UIStyle
extends RefCounted
## Colours, theme and small widget helpers shared by every screen.

const BACKGROUND := Color("131518")
const PANEL := Color("1b1e22")
const RAISED := Color("272b31")
const LINE := Color("363b43")
const TEXT := Color("f1f0ed")
const MUTED := Color("9aa0a8")
const RED := Color("e22b23")
const RED_BRIGHT := Color("ff4a40")

static var _theme: Theme
static var _bold: FontVariation
static var _wide: FontVariation


static func clear() -> void:
	_theme = null
	_bold = null
	_wide = null


static func bold() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.65
	return _bold


## Bold with open letter spacing, for the product name and OSD labels.
static func wide() -> Font:
	if _wide == null:
		_wide = FontVariation.new()
		_wide.base_font = ThemeDB.fallback_font
		_wide.variation_embolden = 0.5
		_wide.spacing_glyph = 2
	return _wide


static func box(color: Color, radius := 4, margin := 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(margin)
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = 24
	t.set_color("font_color", "Label", TEXT)

	var normal := box(Color(RAISED, 0.92), 4)
	normal.content_margin_left = 22
	normal.content_margin_right = 22
	normal.content_margin_top = 12
	normal.content_margin_bottom = 12
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = LINE
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = RED
	var focus := box(Color.TRANSPARENT, 4)
	focus.draw_center = false
	focus.set_border_width_all(2)
	focus.border_color = RED_BRIGHT
	for type: String in ["Button", "OptionButton"]:
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, hover)
		t.set_stylebox("pressed", type, pressed)
		t.set_stylebox("hover_pressed", type, pressed)
		t.set_stylebox("focus", type, focus)
		for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, type, TEXT)

	var field := box(BACKGROUND, 4, 12)
	field.set_border_width_all(1)
	field.border_color = LINE
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", MUTED)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(RAISED, 0.4)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_color("font_disabled_color", "Button", MUTED)

	var popup := box(PANEL, 4, 8)
	popup.set_border_width_all(1)
	popup.border_color = LINE
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("hover", "PopupMenu", box(RED, 3))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_constant("v_separation", "PopupMenu", 12)

	var track := box(LINE, 3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", track)
	t.set_stylebox("grabber_area", "HSlider", box(RED, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(RED_BRIGHT, 3))
	t.set_icon("grabber", "HSlider", _dot(22, TEXT))
	t.set_icon("grabber_highlight", "HSlider", _dot(26, Color.WHITE))
	t.set_stylebox("focus", "HSlider", focus)

	var none := StyleBoxEmpty.new()
	for s: String in ["normal", "hover", "pressed", "hover_pressed"]:
		t.set_stylebox(s, "CheckButton", none)
	t.set_stylebox("focus", "CheckButton", focus)
	t.set_icon("checked", "CheckButton", _toggle(true))
	t.set_icon("unchecked", "CheckButton", _toggle(false))

	t.set_stylebox("grabber", "VScrollBar", box(LINE, 4))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(MUTED, 4))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(MUTED, 4))
	var bar := box(Color.TRANSPARENT, 4)
	bar.content_margin_left = 4
	bar.content_margin_right = 4
	t.set_stylebox("scroll", "VScrollBar", bar)
	_theme = t
	return t


static func label(text: String, size := 24, color := TEXT, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font != null:
		l.add_theme_font_override("font", font)
	return l


## Large left-aligned menu button with a red bar while focused or hovered.
static func menu_button(text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(400, 66)
	b.add_theme_font_size_override("font_size", 28)
	b.add_theme_font_override("font", bold())
	var normal := box(Color(RED, 0.95) if primary else Color(RAISED, 0.88), 4)
	normal.content_margin_left = 24
	var active := box(RED_BRIGHT if primary else LINE, 4)
	active.content_margin_left = 34
	active.border_width_left = 6
	active.border_color = TEXT if primary else RED
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", active)
	b.add_theme_stylebox_override("pressed", active)
	b.add_theme_stylebox_override("focus", active)
	b.mouse_entered.connect(b.grab_focus)
	b.pressed.connect(action)
	return b


## Button with a picture above its name.
static func picture_card(text: String, picture: Texture2D, action: Callable, height := 196.0) -> Button:
	var card := Button.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = height
	card.clip_contents = true
	var normal := box(PANEL, 4)
	var chosen := box(PANEL, 4)
	chosen.set_border_width_all(4)
	chosen.border_color = RED
	for s: String in ["normal", "hover"]:
		card.add_theme_stylebox_override(s, normal)
	for s: String in ["pressed", "hover_pressed"]:
		card.add_theme_stylebox_override(s, chosen)
	card.pressed.connect(action)
	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 6)
	card.add_child(column)
	var view := TextureRect.new()
	view.texture = picture
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(view)
	var inset := MarginContainer.new()
	inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["left", "right"]:
		inset.add_theme_constant_override("margin_" + side, 14)
	# A long name gets smaller letters, or it would leave no room for the picture.
	var long := String(TranslationServer.translate(text)).length() > 28
	var title := label(text, 14 if long else 19, TEXT, bold())
	if long:
		title.add_theme_constant_override("line_spacing", -3)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inset.add_child(title)
	column.add_child(inset)
	var end := Control.new()
	end.custom_minimum_size.y = 8
	column.add_child(end)
	return card


## Marks one tab of a list. set_pressed_no_signal alone would leave the others lit.
static func select_tab(tabs: Array, chosen: Button) -> void:
	for tab: Button in tabs:
		tab.set_pressed_no_signal(tab == chosen)


## Fades a screen in.
static func appear(control: Control) -> void:
	control.modulate.a = 0.0
	var tween := control.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tween.tween_property(control, "modulate:a", 1.0, 0.18)


static func _dot(size: int, color: Color) -> ImageTexture:
	return _draw(Vector2i(size, size), func(p: Vector2) -> Color:
		var d := p.distance_to(Vector2(size, size) * 0.5)
		return Color(color, clampf(size * 0.5 - d, 0, 1)))


static func _toggle(on: bool) -> ImageTexture:
	const W := 56.0
	const H := 30.0
	return _draw(Vector2i(int(W), int(H)), func(p: Vector2) -> Color:
		var r := H * 0.5
		var nearest := Vector2(clampf(p.x, r, W - r), r)
		var body := clampf(r - p.distance_to(nearest), 0, 1)
		var knob := clampf(r - 4.0 - p.distance_to(Vector2(W - r if on else r, r)), 0, 1)
		var c := (RED if on else LINE).lerp(TEXT if on else MUTED, knob)
		return Color(c, body))


static func _draw(size: Vector2i, pixel: Callable) -> ImageTexture:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in size.y:
		for x in size.x:
			image.set_pixel(x, y, pixel.call(Vector2(x + 0.5, y + 0.5)))
	return ImageTexture.create_from_image(image)
