class_name AcademyMenu
extends MenuScreen
## Lesson list with progress, and the details of the chosen lesson.

signal lesson_requested(lesson: Dictionary)

var _course := "basic"
var _index := 0
var _courses := {}              # id -> Button
var _list: VBoxContainer
var _group := ButtonGroup.new()
var _tabs: Array[Button] = []
var _stars: Array[StarRow] = []
var _title := UIStyle.label("", 38, UIStyle.TEXT, UIStyle.bold())
var _place := UIStyle.label("", 21, UIStyle.MUTED)
var _intro := UIStyle.label("", 25)
var _goals := VBoxContainer.new()
var _best := UIStyle.label("", 24, UIStyle.MUTED)
var _progress := UIStyle.label("", 22, UIStyle.MUTED)
var _start: Button


func _ready() -> void:
	setup_frame("MENU_ACADEMY")
	side_bar.custom_minimum_size.x = 520
	var choice := HBoxContainer.new()
	side_bar.add_child(choice)
	var courses := ButtonGroup.new()
	for id in TrainingManager.COURSES:
		var b := Button.new()
		b.text = "COURSE_" + id.to_upper()
		b.toggle_mode = true
		b.button_group = courses
		b.size_flags_horizontal = SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(func() -> void:
			_show_course(id)
			_courses[id].grab_focus())
		choice.add_child(b)
		_courses[id] = b
	side_bar.add_child(_progress)
	_list = add_scroll(side_bar)
	back_button = add_side_button("MENU_BACK", close)

	content.add_child(_title)
	content.add_child(_place)
	_intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_intro)
	content.add_child(UIStyle.label("LESSON_GOALS", 21, UIStyle.MUTED, UIStyle.bold()))
	content.add_child(_goals)
	content.add_child(_best)
	var spacer := Control.new()
	spacer.size_flags_vertical = SIZE_EXPAND_FILL
	content.add_child(spacer)
	_start = UIStyle.menu_button("LESSON_START", func() -> void:
		lesson_requested.emit(TrainingManager.get_lessons(_course)[_index]), true)
	_start.size_flags_horizontal = SIZE_SHRINK_BEGIN
	content.add_child(_start)


func _on_open() -> void:
	_show_course(_course)
	_tabs[_index].grab_focus()


func _show_course(course: String) -> void:
	_course = course
	UIStyle.select_tab(_courses.values(), _courses[course])
	var lessons := TrainingManager.get_lessons(course)
	for tab in _tabs:
		_list.remove_child(tab)
		tab.queue_free()
	_tabs.clear()
	_stars.clear()
	for i in lessons.size():
		var tab := Button.new()
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.toggle_mode = true
		tab.button_group = _group
		tab.pressed.connect(_select.bind(i))
		tab.focus_entered.connect(_select.bind(i))
		_list.add_child(tab)
		var row := StarRow.new(0, 11.0)
		row.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT, PRESET_MODE_MINSIZE, 14)
		tab.add_child(row)
		_tabs.append(tab)
		_stars.append(row)
	var done: Dictionary = ProfileManager.get_active()["lessons"]
	var completed := 0
	var first_open := -1
	for i in lessons.size():
		var entry: Dictionary = done.get(lessons[i]["id"], {})
		_tabs[i].text = "%d.  %s" % [i + 1, TrainingManager.localized(lessons[i]["title"])]
		_stars[i].stars = TrainingManager.get_stars(int(entry.get("best_score", 0)))
		if entry.get("completed", false):
			completed += 1
		elif first_open < 0:
			first_open = i
	_progress.text = tr("LESSON_PROGRESS") % [ProfileManager.get_active()["name"], completed, lessons.size()]
	# Suggest the next lesson, but keep every lesson open.
	_select(maxi(first_open, 0))


func _select(index: int) -> void:
	_index = index
	var lesson := TrainingManager.get_lessons(_course)[index]
	UIStyle.select_tab(_tabs, _tabs[index])
	for i in _stars.size():
		_stars[i].on_accent = i == index
	_title.text = TrainingManager.localized(lesson["title"])
	_place.text = "%s   ·   %s   ·   %s" % [tr(EnvironmentManager.get_map_info(lesson["map"])["name_key"]),
		tr(DroneLibrary.get_preset(lesson["drone"])["name_key"]), tr("LESSON_PAR") % int(lesson["par_time_s"])]
	_intro.text = TrainingManager.localized(lesson["intro"])
	for child in _goals.get_children():
		child.queue_free()
	for goal in TrainingManager.localized(lesson["goals"]).split("\n"):
		_goals.add_child(UIStyle.label("–  " + goal, 24))
	var entry: Dictionary = ProfileManager.get_active()["lessons"].get(lesson["id"], {})
	_best.text = tr("LESSON_NOT_TRIED") if entry.is_empty() \
		else tr("LESSON_BEST") % [int(entry["best_score"]), int(entry["attempts"])]
