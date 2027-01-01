class_name StandingsScreen
extends MenuScreen
## The final order of a class race. It opens on every computer of the room when the race is
## over, also for those who gave up, only watched or came later. It shows a copy of the
## result, so nothing changes when somebody leaves the room afterwards.

signal leave_requested

const COLUMNS: Array[String] = ["", "COL_PILOT", "COL_TIME", "COL_GAP", "COL_BEST_LAP"]

var _track := UIStyle.label("", 30, UIStyle.MUTED, UIStyle.bold())
var _headline := UIStyle.label("", 72, UIStyle.TEXT, UIStyle.bold())
var _table := GridContainer.new()
var _leave: Button


func _ready() -> void:
	setup_frame("LAN_RESULT", 0.1)
	_leave = UIStyle.menu_button("LAN_TO_ROOM", leave_requested.emit, true)
	side_bar.add_child(_leave)
	for l: Label in [_track, _headline]:
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # names of pilots and tracks
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		content.add_child(l)
	_table.columns = COLUMNS.size()
	_table.size_flags_horizontal = SIZE_EXPAND_FILL
	_table.add_theme_constant_override("h_separation", 50)
	_table.add_theme_constant_override("v_separation", 6)
	add_scroll().add_child(_table)


## result: see LanRoom.get_result()
func present(track_name: String, result: Array[Dictionary]) -> void:
	_track.text = track_name
	_headline.text = _describe(result)
	for child in _table.get_children():
		_table.remove_child(child)
		child.queue_free()
	for column in COLUMNS:
		_table.add_child(UIStyle.label(column, 19, UIStyle.MUTED, UIStyle.bold()))
	for i in result.size():
		var r := result[i]
		var finished: bool = r["finished"]
		_cell("%d." % (i + 1) if finished else "–", UIStyle.MUTED)
		_cell(r["name"] + ("  ·  " + tr("LAN_YOU") if r["own"] else ""), SurfaceLibrary.DEFINITIONS["plastic_" + r["color"]][1], true)
		var pilot: Label = _table.get_child(-1)           # takes the room that is left
		pilot.size_flags_horizontal = SIZE_EXPAND_FILL
		pilot.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_cell(HUD.format_time(r["total"]) if finished else tr("LAN_NOT_FINISHED") % r["passed"], UIStyle.TEXT if finished else UIStyle.MUTED, finished)
		_cell("+%.2f" % (r["total"] - result[0]["total"]) if finished and i > 0 else "", UIStyle.MUTED)
		_cell(HUD.format_time(r["best"]) if finished else "", UIStyle.MUTED)
	open()


func _cell(text: String, color: Color, strong := false) -> void:
	var l := UIStyle.label(text, 26, color, UIStyle.bold() if strong else null)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_table.add_child(l)


## The own place, or the winner for those who did not arrive.
func _describe(result: Array[Dictionary]) -> String:
	for i in result.size():
		if result[i]["own"] and result[i]["finished"]:
			return tr("RESULT_WON") if i == 0 else tr("LAN_OWN_PLACE") % (i + 1)
	if not result.is_empty() and result[0]["finished"]:
		return tr("LAN_WINNER") % result[0]["name"]
	return tr("LAN_ENDED")


func _on_open() -> void:
	_leave.grab_focus()


func _on_cancel() -> bool:
	leave_requested.emit()
	return true
