class_name StatsMenu
extends MenuScreen
## Flight statistics of the active student, and the class overview for teachers.

signal replay_requested(recording: FlightRecording)

const SECTIONS: Array[String] = ["STATS_SUMMARY", "STATS_HISTORY", "STATS_REPLAYS", "STATS_MISSIONS", "STATS_RACES", "STATS_CLASS"]

var _tabs: Array[Button] = []
var _page: VBoxContainer
var _section := 0
var _new_name := LineEdit.new()
var _confirm := ConfirmationDialog.new()
var _pending_delete := ""     # student id or path of a replay
var _message := ""


func _ready() -> void:
	setup_frame("MENU_STATS")
	var group := ButtonGroup.new()
	for i in SECTIONS.size():
		var tab := add_side_button(SECTIONS[i], _show_section.bind(i))
		tab.toggle_mode = true
		tab.button_group = group
		_tabs.append(tab)
	add_back_button()
	_page = add_scroll()
	_page.add_theme_constant_override("separation", 12)
	_confirm.title = "DELETE"
	_confirm.ok_button_text = "DELETE"
	_confirm.cancel_button_text = "WIZARD_CANCEL"
	_confirm.confirmed.connect(func() -> void:
		if _pending_delete.begins_with(FlightRecording.user_dir):
			FlightRecording.delete(_pending_delete)
		else:
			ProfileManager.remove(_pending_delete)
		_show_section(_section))
	add_child(_confirm)


func _on_open() -> void:
	_message = ""
	_show_section(0)
	_tabs[0].grab_focus()


func show_replays() -> void:
	_show_section(2)
	_tabs[2].grab_focus()


func _show_section(index: int) -> void:
	_section = index
	UIStyle.select_tab(_tabs, _tabs[index])
	# The name field is reused, so it must not be freed with its row.
	if _new_name.get_parent() != null:
		_new_name.get_parent().remove_child(_new_name)
	for child in _page.get_children():
		_page.remove_child(child)
		child.queue_free()
	call(["_build_summary", "_build_history", "_build_replays", "_build_missions", "_build_races", "_build_class"][index])


func _heading(text: String) -> void:
	_page.add_child(UIStyle.label(text, 32, UIStyle.TEXT, UIStyle.bold()))


func _table(columns: Array, rows: Array) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns.size()
	grid.add_theme_constant_override("h_separation", 34)
	grid.add_theme_constant_override("v_separation", 12)
	for c: String in columns:
		grid.add_child(UIStyle.label(c, 19, UIStyle.MUTED, UIStyle.bold()))
	for row: Array in rows:
		for cell: Variant in row:
			grid.add_child(cell if cell is Control else UIStyle.label(str(cell), 22))
	_page.add_child(grid)
	return grid


func _build_summary() -> void:
	var p := ProfileManager.get_active()
	var o := ProfileManager.get_overview(p)
	var t: Dictionary = p["totals"]
	_heading(p["name"])
	_table(["", ""], [
		[tr("STATS_FLIGHTS"), o["flights"]],
		[tr("STATS_TIME"), HUD.format_duration(o["time"])],
		[tr("STATS_DISTANCE"), "%.1f km" % (float(t["distance"]) / 1000.0)],
		[tr("STATS_MAX_SPEED"), "%d km/h" % roundi(float(t["max_speed"]) * 3.6)],
		[tr("STATS_MAX_ALTITUDE"), "%.1f m" % float(t["max_altitude"])],
		[tr("STATS_COLLISIONS"), o["collisions"]],
		[tr("STATS_LESSONS"), "%d / %d" % [o["completed"], TrainingManager.get_lessons().size()]],
		[tr("STATS_AVG_SCORE"), o["average_score"]]])
	_heading(tr("STATS_LESSON_SCORES"))
	var rows := []
	for lesson in TrainingManager.get_lessons():
		var e: Dictionary = p["lessons"].get(lesson["id"], {})
		rows.append([TrainingManager.localized(lesson["title"]), StarRow.new(TrainingManager.get_stars(int(e.get("best_score", 0))), 10.0),
			int(e["best_score"]) if not e.is_empty() else "–", int(e.get("attempts", 0))])
	_table([tr("COL_LESSON"), "", tr("COL_SCORE"), tr("COL_ATTEMPTS")], rows)


func _build_history() -> void:
	_heading(tr("STATS_HISTORY"))
	var flights: Array = ProfileManager.get_active()["flights"].duplicate()
	flights.reverse()
	if flights.is_empty():
		_page.add_child(UIStyle.label("STATS_EMPTY", 24, UIStyle.MUTED))
		return
	var rows := []
	for f: Dictionary in flights.slice(0, 40):
		rows.append([str(f["date"]).replace("T", "  ").left(17), tr("ACTIVITY_" + str(f["activity"]).to_upper()),
			tr(EnvironmentManager.get_map_name(f["map"])), HUD.format_duration(f["duration"]),
			"%d" % roundi(float(f["max_speed"]) * 3.6), "%d" % roundi(float(f["average_speed"]) * 3.6),
			"%.1f" % float(f["max_altitude"]), int(f["collisions"])])
	_table([tr("COL_DATE"), tr("COL_ACTIVITY"), tr("MENU_MAP"), tr("COL_TIME"), tr("COL_MAX"), tr("COL_AVG"), tr("COL_ALTITUDE"), tr("COL_COLLISIONS")], rows)


func _build_replays() -> void:
	_heading(tr("STATS_REPLAYS"))
	var replays := FlightRecording.list()
	if replays.is_empty():
		_page.add_child(UIStyle.label("REPLAY_EMPTY", 24, UIStyle.MUTED))
	if _message != "":
		_page.add_child(UIStyle.label(_message, 22, UIStyle.RED_BRIGHT))
		_message = ""
	var rows := []
	for r: Dictionary in replays:
		var info: Dictionary = r["info"]
		var watch := Button.new()
		watch.text = tr("REPLAY_WATCH")
		# An own map may have been deleted since.
		watch.disabled = not EnvironmentManager.has_map(info["map"])
		watch.pressed.connect(func() -> void:
			var recording := FlightRecording.load_file(r["path"])
			if recording == null:
				_message = tr("REPLAY_DAMAGED")
				_show_section(_section)
				return
			replay_requested.emit(recording))
		var remove := Button.new()
		remove.text = tr("DELETE")
		remove.pressed.connect(func() -> void:
			_pending_delete = r["path"]
			_confirm.dialog_text = tr("REPLAY_DELETE_CONFIRM")
			_confirm.popup_centered())
		rows.append([str(info.get("date", "")).replace("T", "  ").left(17), str(info.get("title", "")).left(40),
			tr(EnvironmentManager.get_map_name(info["map"])), str(info.get("pilot", "")).left(24), HUD.format_duration(r["length"]), watch, remove])
	if not rows.is_empty():
		_table([tr("COL_DATE"), tr("COL_FLIGHT"), tr("MENU_MAP"), tr("COL_STUDENT"), tr("COL_TIME"), "", ""], rows)


func _build_missions() -> void:
	_heading(tr("STATS_MISSIONS"))
	var rows := []
	for m in Missions.LIST:
		var entry: Dictionary = ProfileManager.get_active()["missions"].get(m["id"], {})
		var row := [tr(Missions.name_key(m["id"])), int(entry.get("plays", 0))]
		for level in 3:
			var best := ProfileManager.get_mission_best(m["id"], level)
			row.append(best if best > 0 else "–")
		rows.append(row)
	_table([tr("COL_MISSION"), tr("COL_PLAYS"), tr("LEVEL_0"), tr("LEVEL_1"), tr("LEVEL_2")], rows)


func _build_races() -> void:
	_heading(tr("STATS_RACES"))
	var races: Dictionary = ProfileManager.get_active()["races"]
	if races.is_empty():
		_page.add_child(UIStyle.label("STATS_EMPTY", 24, UIStyle.MUTED))
		return
	var rows := []
	for id: String in races:
		var r: Dictionary = races[id]
		var totals := PackedStringArray()
		for key: String in r:
			if key.begins_with("best_total_"):
				totals.append(tr("RACE_TOTAL_FOR") % [int(key.trim_prefix("best_total_")), HUD.format_time(r[key])])
		rows.append([tr(r["track_name"]) if r.get("track_builtin", true) else r["track_name"],
			HUD.format_time(r["best_lap"]), ",  ".join(totals), int(r["races"])])
	_table([tr("COL_TRACK"), tr("COL_BEST_LAP"), tr("COL_BEST_TOTAL"), tr("COL_RACES")], rows)


func _build_class() -> void:
	_heading(tr("STATS_CLASS"))
	var note := UIStyle.label("STATS_CLASS_NOTE", 21, UIStyle.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_page.add_child(note)
	var rows := []
	for p: Dictionary in ProfileManager.get_sorted():
		var o := ProfileManager.get_overview(p)
		var choose := Button.new()
		choose.text = tr("STUDENT_ACTIVE") if o["id"] == ProfileManager.active_id else tr("STUDENT_SELECT")
		choose.disabled = o["id"] == ProfileManager.active_id
		choose.pressed.connect(func() -> void:
			ProfileManager.select(o["id"])
			_show_section(_section))
		var remove := Button.new()
		remove.text = tr("DELETE")
		remove.disabled = ProfileManager.profiles.size() <= 1
		remove.pressed.connect(func() -> void:
			_pending_delete = o["id"]
			_confirm.dialog_text = tr("STUDENT_DELETE_CONFIRM") % o["name"]
			_confirm.popup_centered())
		rows.append([o["name"], "%d / %d" % [o["completed"], TrainingManager.get_lessons().size()], o["average_score"], o["flights"],
			HUD.format_duration(o["time"]), o["collisions"], str(o["last"]).left(10) if o["last"] != "" else "–", choose, remove])
	_table([tr("COL_STUDENT"), tr("COL_LESSONS"), tr("COL_AVG_SCORE"), tr("COL_FLIGHTS"), tr("COL_TIME"),
		tr("COL_COLLISIONS"), tr("COL_LAST_FLIGHT"), "", ""], rows)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 12)
	_page.add_child(line)
	_new_name.placeholder_text = "STUDENT_NAME"
	_new_name.max_length = 40
	_new_name.custom_minimum_size.x = 380
	line.add_child(_new_name)
	var add := Button.new()
	add.text = "STUDENT_ADD"
	add.pressed.connect(func() -> void:
		if ProfileManager.create(_new_name.text) != "":
			_new_name.text = ""
			_show_section(_section))
	line.add_child(add)
	var export_button := Button.new()
	export_button.text = "STUDENT_EXPORT"
	export_button.pressed.connect(func() -> void:
		var file := ProfileManager.export_overview()
		_message = tr("STUDENT_EXPORTED") % file if file != "" else tr("EDITOR_SAVE_FAILED")
		_show_section(_section))
	line.add_child(export_button)
	if _message != "":
		var l := UIStyle.label(_message, 19, UIStyle.MUTED)
		l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		_page.add_child(l)


## The name field is outside the tree while another section is open.
func _exit_tree() -> void:
	if _new_name.get_parent() == null:
		_new_name.queue_free()
