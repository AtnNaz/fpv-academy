class_name UpdateScreen
extends MenuScreen
## "A new version is out, shall I install it?", then the progress of the download.

signal restart_requested

const MEGABYTE := 1000000.0

var _updater: Updater
var _headline := UIStyle.label("", 34, UIStyle.TEXT, UIStyle.bold())
var _notes := UIStyle.label("", 23, UIStyle.MUTED)
var _status := UIStyle.label("", 23)
var _bar := ProgressBar.new()
var _install: Button
var _later: Button
var _page: Button


func bind_updater(updater: Updater) -> void:
	_updater = updater
	updater.changed.connect(_refresh)


func _ready() -> void:
	setup_frame("UPDATE_TITLE", 0.06, false)
	for text: Label in [_headline, _notes, _status]:
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	content.add_child(_headline)
	var scroll := add_scroll()
	_notes.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(_notes)
	content.add_child(_status)
	_bar.custom_minimum_size.y = 20
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.add_theme_stylebox_override("background", UIStyle.box(UIStyle.RAISED, 4))
	_bar.add_theme_stylebox_override("fill", UIStyle.box(UIStyle.RED, 4))
	content.add_child(_bar)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 16)
	content.add_child(line)
	_install = UIStyle.menu_button("UPDATE_INSTALL", func() -> void: _updater.install(), true)
	_later = UIStyle.menu_button("UPDATE_LATER", _on_later)
	_page = UIStyle.menu_button("UPDATE_PAGE", func() -> void: OS.shell_open(Updater.get_page()))
	for button: Button in [_install, _later, _page]:
		line.add_child(button)


## The screen can appear while somebody is about to press a key in the menu, so the buttons
## wait a moment.
func _on_open() -> void:
	_refresh()
	for button: Button in [_install, _later]:
		button.disabled = true
	await get_tree().create_timer(0.6, true, false, true).timeout
	for button: Button in [_install, _later]:
		button.disabled = false
	if is_visible_in_tree():
		(_install if _install.visible else _later).grab_focus()


func _refresh() -> void:
	if not visible:
		return
	var stage := _updater.stage
	_headline.text = tr("UPDATE_FOUND") % [_updater.version, Updater.get_current_version()]
	_notes.text = _updater.get_notes()
	_bar.visible = stage in [Updater.Stage.LOADING, Updater.Stage.UNPACKING, Updater.Stage.READY]
	_bar.value = _updater.progress
	match stage:
		Updater.Stage.LOADING:
			_status.text = tr("UPDATE_LOADING") % [_updater.size * _updater.progress / MEGABYTE, _updater.size / MEGABYTE]
		Updater.Stage.UNPACKING, Updater.Stage.READY:
			_status.text = tr("UPDATE_UNPACKING")
		Updater.Stage.FAILED:
			_status.text = tr(_updater.error)
		_:
			_status.text = tr("UPDATE_ASK") % (_updater.size / MEGABYTE)
	var could_focus := _install.has_focus() or _later.has_focus()
	_install.visible = stage in [Updater.Stage.AVAILABLE, Updater.Stage.FAILED]
	_install.text = "UPDATE_RETRY" if stage == Updater.Stage.FAILED else "UPDATE_INSTALL"
	_later.visible = _can_leave()
	_later.text = "UPDATE_CANCEL" if stage == Updater.Stage.LOADING else "UPDATE_LATER"
	_page.visible = stage == Updater.Stage.FAILED
	if could_focus and _later.visible and not _install.visible:
		_later.grab_focus()
	if stage == Updater.Stage.READY:
		restart_requested.emit()


func _can_leave() -> bool:
	return _updater.stage not in [Updater.Stage.UNPACKING, Updater.Stage.READY]


func _on_later() -> void:
	_updater.cancel()
	close()


func _on_cancel() -> bool:
	if _can_leave():
		_on_later()
	return true
