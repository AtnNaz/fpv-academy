class_name PauseMenu
extends Control
## Pause overlay with the full list of controls.

signal resume_requested
signal reset_requested
signal settings_requested
signal end_requested

var _end: Button
var _reset: Button

const CONTROLS: Array = [
	["CTRL_THROTTLE", "W / S", "STICK_LEFT_V"],
	["CTRL_YAW", "A / D", "STICK_LEFT_H"],
	["CTRL_PITCH", "↑ / ↓", "STICK_RIGHT_V"],
	["CTRL_ROLL", "← / →", "STICK_RIGHT_H"],
	["CTRL_ARM", "KEY_SPACE_NAME", "A / ✕"],
	["CTRL_MODE", "M", "B / ○"],
	["CTRL_CAMERA", "C", "Y / △"],
	["CTRL_RECOVER", "F", "X / □"],
	["CTRL_RESET", "R", "Back / Share"],
	["CTRL_OSD", "H", "D-pad ↓"],
	["CTRL_PAUSE", "Esc", "Start / Options"],
]

var _first: Button
var _note := UIStyle.label("LAN_PAUSE_NOTE", 22, UIStyle.MUTED)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = UIStyle.theme()
	var background := ColorRect.new()
	background.color = Color(UIStyle.BACKGROUND, 0.86)
	background.set_anchors_preset(PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 120)
	margin.add_theme_constant_override("margin_right", 120)
	margin.add_theme_constant_override("margin_top", 110)
	add_child(margin)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 140)
	margin.add_child(columns)

	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 14)
	columns.add_child(actions)
	actions.add_child(UIStyle.label("PAUSE_TITLE", 52, UIStyle.TEXT, UIStyle.bold()))
	var gap := Control.new()
	gap.custom_minimum_size.y = 28
	actions.add_child(gap)
	_first = UIStyle.menu_button("PAUSE_RESUME", resume_requested.emit, true)
	actions.add_child(_first)
	_reset = UIStyle.menu_button("PAUSE_RESET", reset_requested.emit)
	actions.add_child(_reset)
	actions.add_child(UIStyle.menu_button("MENU_SETTINGS", settings_requested.emit))
	_end = UIStyle.menu_button("PAUSE_END", end_requested.emit)
	actions.add_child(_end)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.custom_minimum_size.x = 400
	actions.add_child(_note)

	var help := VBoxContainer.new()
	help.add_theme_constant_override("separation", 26)
	columns.add_child(help)
	help.add_child(UIStyle.label("PAUSE_CONTROLS", 34, UIStyle.TEXT, UIStyle.bold()))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 56)
	grid.add_theme_constant_override("v_separation", 15)
	help.add_child(grid)
	for heading: String in ["", "CTRL_KEYBOARD", "CTRL_GAMEPAD"]:
		grid.add_child(UIStyle.label(heading, 20, UIStyle.MUTED))
	for row: Array in CONTROLS:
		grid.add_child(UIStyle.label(row[0], 24))
		for i in [1, 2]:
			grid.add_child(UIStyle.label(row[i], 24, UIStyle.TEXT, UIStyle.bold()))


## The restart entry means something different in each activity.
func configure(activity: String) -> void:
	# A race against other computers goes on meanwhile and has only one start.
	_reset.visible = activity != "room"
	_end.text = "LAN_GIVE_UP" if activity == "room" else "PAUSE_END"
	_note.visible = activity == "room"
	_reset.text = {"race": "PAUSE_RESTART_RACE", "lesson": "PAUSE_RESTART_LESSON", "mission": "PAUSE_RESTART_MISSION"}.get(activity, "PAUSE_RESET")


func open() -> void:
	show()
	UIStyle.appear(self)
	focus_first()


func focus_first() -> void:
	_first.grab_focus()
