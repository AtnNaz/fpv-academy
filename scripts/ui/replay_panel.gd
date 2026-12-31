class_name ReplayPanel
extends Control
## Controls of a replay: a bar at the bottom of the picture. Everything can also be
## done with keys or a gamepad, and the bar can be hidden to film the screen.

signal exit_requested

const VIEW_NAMES: Array[String] = ["REPLAY_TV", "VIEW_FPV", "VIEW_CHASE", "REPLAY_TOP", "REPLAY_ORBIT"]
const JUMP := 3.0         # s

var player: ReplayPlayer

var _bar := PanelContainer.new()
var _title := UIStyle.label("", 26, UIStyle.TEXT, UIStyle.bold())
var _numbers := UIStyle.label("", 26, UIStyle.TEXT, UIStyle.bold())
var _clock := UIStyle.label("", 22, UIStyle.MUTED)
var _line := HSlider.new()
var _play: Button
var _speed: Button
var _trail: Button
var _save: Button
var _views: Array[Button] = []
var _note := UIStyle.label("", 28, UIStyle.TEXT, UIStyle.bold())
var _note_time := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = UIStyle.theme()
	mouse_filter = MOUSE_FILTER_IGNORE   # dragging must reach the orbit camera
	var style := UIStyle.box(Color(UIStyle.BACKGROUND, 0.88), 6, 18)
	style.content_margin_left = 28
	style.content_margin_right = 28
	_bar.add_theme_stylebox_override("panel", style)
	_bar.set_anchors_preset(PRESET_BOTTOM_WIDE)
	_bar.offset_left = 60
	_bar.offset_right = -60
	_bar.offset_bottom = -36
	_bar.grow_vertical = GROW_DIRECTION_BEGIN
	add_child(_bar)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_bar.add_child(column)

	var top := HBoxContainer.new()
	column.add_child(top)
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.clip_text = true
	top.add_child(_title)
	top.add_child(_numbers)

	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 20)
	column.add_child(middle)
	_line.size_flags_horizontal = SIZE_EXPAND_FILL
	_line.size_flags_vertical = SIZE_SHRINK_CENTER
	_line.custom_minimum_size.y = 32
	_line.step = 0.01
	_line.focus_mode = FOCUS_NONE
	_line.value_changed.connect(func(value: float) -> void: player.seek(value))
	middle.add_child(_line)
	_clock.custom_minimum_size.x = 190
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	middle.add_child(_clock)

	var bottom := HFlowContainer.new()
	bottom.add_theme_constant_override("h_separation", 10)
	bottom.add_theme_constant_override("v_separation", 10)
	column.add_child(bottom)
	_play = _button(bottom, "", _toggle_play)
	_play.custom_minimum_size.x = 170
	_speed = _button(bottom, "", func() -> void:
		player.set_speed(ReplayPlayer.SPEEDS[(ReplayPlayer.SPEEDS.find(player.speed) + 1) % ReplayPlayer.SPEEDS.size()])
		_refresh())
	_speed.custom_minimum_size.x = 150
	_gap(bottom)
	for i in VIEW_NAMES.size():
		var b := _button(bottom, VIEW_NAMES[i], func() -> void: player.set_view(i as ReplayPlayer.View))
		b.toggle_mode = true
		_views.append(b)
	_gap(bottom)
	_trail = _button(bottom, "REPLAY_TRAIL", _toggle_trail)
	_trail.toggle_mode = true
	_save = _button(bottom, "REPLAY_SAVE", _save_replay)
	_button(bottom, "REPLAY_EXIT", exit_requested.emit)
	column.add_child(UIStyle.label("REPLAY_KEYS", 18, UIStyle.MUTED))

	_note.set_anchors_preset(PRESET_CENTER_TOP)
	_note.grow_horizontal = GROW_DIRECTION_BOTH
	_note.position.y = 60
	HUD.outline(_note)
	add_child(_note)


func bind_player(new_player: ReplayPlayer) -> void:
	player = new_player
	player.view_changed.connect(func(_view: ReplayPlayer.View) -> void: _refresh())
	player.playing_changed.connect(func(_playing: bool) -> void: _refresh())


func open() -> void:
	_line.max_value = maxf(player.length, 0.01)
	var info := player.recording.info
	_title.text = str(info.get("title", ""))
	if str(info.get("pilot", "")) != "":
		_title.text += "   ·   " + str(info["pilot"])
	_bar.show()
	_note.text = ""
	_note_time = 0.0
	show()
	UIStyle.appear(self)
	# No button may keep the focus, or the space bar would press it.
	if get_viewport().gui_get_focus_owner() != null:
		get_viewport().gui_get_focus_owner().release_focus()
	_refresh()


func _button(parent: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = FOCUS_NONE
	b.add_theme_font_size_override("font_size", 21)
	b.pressed.connect(action)
	parent.add_child(b)
	return b


func _gap(parent: Container) -> void:
	var space := Control.new()
	space.custom_minimum_size.x = 14
	space.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(space)


func _refresh() -> void:
	if player.recording == null:
		return
	_play.text = "REPLAY_PAUSE" if player.playing else "REPLAY_PLAY"
	_speed.text = tr("REPLAY_SPEED") % format_speed(player.speed)
	for i in _views.size():
		_views[i].set_pressed_no_signal(i == player.view)
	_trail.set_pressed_no_signal(player.show_trail)
	_save.disabled = player.recording.path != ""
	_save.text = "REPLAY_SAVED" if player.recording.path != "" else "REPLAY_SAVE"


static func format_speed(speed: float) -> String:
	return ("%d" % int(speed) if speed >= 1.0 else str(speed)) + "×"


func _process(delta: float) -> void:
	if not is_visible_in_tree() or player.recording == null:
		return
	_line.set_value_no_signal(player.time)
	_clock.text = "%s / %s" % [HUD.format_duration(player.time), HUD.format_duration(player.length)]
	_numbers.text = "%d km/h     %.1f m" % [roundi(player.state.velocity.length() * 3.6), player.get_altitude()]
	_note_time -= delta
	_note.modulate.a = clampf(_note_time * 3.0, 0.0, 1.0)


func _say(text: String) -> void:
	_note.text = text
	_note_time = 1.4


func _toggle_play() -> void:
	player.set_playing(not player.playing)


func _toggle_trail() -> void:
	player.show_trail = not player.show_trail
	_refresh()


func _change_speed(direction: int) -> void:
	player.change_speed(direction)
	_refresh()
	_say(tr("REPLAY_SPEED") % format_speed(player.speed))


func _next_view() -> void:
	player.next_view()
	_say(tr(VIEW_NAMES[player.view]))


func _toggle_bar() -> void:
	_bar.visible = not _bar.visible
	if not _bar.visible:
		_say(tr("REPLAY_HIDDEN"))


func _save_replay() -> void:
	if player.recording.path != "":
		return
	_say(tr("REPLAY_SAVED") if player.recording.save() else tr("EDITOR_SAVE_FAILED"))
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or player.recording == null:
		return
	var action := Callable()
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_LEFT: action = player.seek.bind(player.time - JUMP)
			KEY_RIGHT: action = player.seek.bind(player.time + JUMP)
		if not event.echo:
			match event.keycode:
				KEY_SPACE: action = _toggle_play
				KEY_UP: action = _change_speed.bind(1)
				KEY_DOWN: action = _change_speed.bind(-1)
				KEY_HOME: action = player.seek.bind(0.0)
				KEY_C: action = _next_view
				KEY_T: action = _toggle_trail
				KEY_H: action = _toggle_bar
				KEY_ESCAPE: action = exit_requested.emit
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_A: action = _toggle_play
			JOY_BUTTON_B: action = exit_requested.emit
			JOY_BUTTON_X: action = _toggle_bar
			JOY_BUTTON_Y: action = _next_view
			JOY_BUTTON_DPAD_LEFT: action = player.seek.bind(player.time - JUMP)
			JOY_BUTTON_DPAD_RIGHT: action = player.seek.bind(player.time + JUMP)
			JOY_BUTTON_DPAD_UP: action = _change_speed.bind(1)
			JOY_BUTTON_DPAD_DOWN: action = _change_speed.bind(-1)
	if action.is_valid():
		get_viewport().set_input_as_handled()
		action.call()
