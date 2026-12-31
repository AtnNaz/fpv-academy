class_name SettingsMenu
extends MenuScreen
## Settings screen. Every row takes effect immediately and is saved by itself.

signal controller_setup_requested
signal camera_tilt_changed
signal update_requested             # show the newer version

const SECTIONS: Array[String] = ["SET_GRAPHICS", "SET_AUDIO", "SET_CAMERA", "SET_FLIGHT", "SET_OSD", "SET_UPDATE"]

var _pages: Array[UIForm] = []
var _tabs: Array[Button] = []
var _updater: Updater
var _update_state := UIStyle.label("", 23, UIStyle.MUTED)
var _update_button := Button.new()


func bind_updater(updater: Updater) -> void:
	_updater = updater
	updater.changed.connect(_show_update)


func _ready() -> void:
	setup_frame("MENU_SETTINGS")
	var group := ButtonGroup.new()
	var holder := add_scroll()
	for i in SECTIONS.size():
		var tab := add_side_button(SECTIONS[i], _open_page.bind(i))
		tab.toggle_mode = true
		tab.button_group = group
		_tabs.append(tab)
		var page := UIForm.new()
		holder.add_child(page)
		_pages.append(page)
		call("_build_" + SECTIONS[i].trim_prefix("SET_").to_lower(), page)
	add_side_button("MENU_CONTROLLER", controller_setup_requested.emit)
	add_side_button("SET_DEFAULTS", func() -> void:
		SettingsManager.reset_to_defaults()
		PerformanceGuard.check_computer()
		_refresh())
	add_back_button()
	_open_page(0)


func _on_open() -> void:
	_refresh()
	_open_page(0)
	_tabs[0].grab_focus()


func _open_page(index: int) -> void:
	for i in _pages.size():
		_pages[i].visible = i == index
	UIStyle.select_tab(_tabs, _tabs[index])


func _refresh() -> void:
	for page in _pages:
		page.refresh()
	_show_update()


func _build_graphics(page: UIForm) -> void:
	page.choice("SET_QUALITY", {-1: "QUALITY_VERY_LOW", 0: "QUALITY_LOW", 1: "QUALITY_MEDIUM", 2: "QUALITY_HIGH", 3: "QUALITY_ULTRA"},
		SettingsManager.get_value.bind("graphics_quality"), func(level: int) -> void:
			SettingsManager.set_value("graphics_quality", level)
			# The user's own choice counts from now on.
			SettingsManager.set_value("graphics_auto", false)
			page.refresh())
	page.setting_toggle("SET_QUALITY_AUTO", "graphics_auto")
	page.setting_toggle("SET_SHOW_FPS", "show_fps")
	page.setting_toggle("SET_FULLSCREEN", "fullscreen")
	page.setting_choice("SET_RESOLUTION", "resolution", {"1280x720": "1280 × 720", "1440x810": "1440 × 810",
		"1600x900": "1600 × 900", "1920x1080": "1920 × 1080", "2560x1440": "2560 × 1440", "3840x2160": "3840 × 2160"})
	page.setting_toggle("SET_VSYNC", "vsync")
	page.setting_choice("SET_FPS_LIMIT", "fps_limit",
		{0: "FPS_UNLIMITED", 60: "60", 90: "90", 120: "120", 144: "144", 240: "240"})
	page.setting_slider("SET_MOTION_EFFECTS", "motion_effects", 0, 1, 0.05, "%d%%", 100)
	page.setting_choice("SET_LANGUAGE", "language", {"tr": "Türkçe", "en": "English"})


func _build_audio(page: UIForm) -> void:
	for id: String in ["master", "motor", "ambience", "effects", "ui"]:
		page.setting_slider("SET_VOLUME_" + id.to_upper(), "volume_" + id, 0, 1, 0.05, "%d%%", 100)


func _build_camera(page: UIForm) -> void:
	# The camera is part of the drone, so its angle is stored with the drone.
	page.slider("SET_CAMERA_TILT", 0, 80, 1, "%d°",
		func() -> float: return DroneLibrary.get_tuning(SettingsManager.get_value("drone"))["camera_tilt"],
		func(v: float) -> void:
			var id: String = SettingsManager.get_value("drone")
			DroneLibrary.get_tuning(id)["camera_tilt"] = v
			DroneLibrary.save_tuning(id)
			camera_tilt_changed.emit())
	page.setting_slider("SET_CAMERA_FOV", "camera_fov", 70, 140, 1, "%d°")
	page.setting_slider("SET_CAMERA_SMOOTHING", "camera_smoothing", 0, 1, 0.05, "%d%%", 100)
	page.setting_slider("SET_CAMERA_VIBRATION", "camera_vibration", 0, 1, 0.05, "%d%%", 100)


func _build_flight(page: UIForm) -> void:
	page.setting_choice("SET_FLIGHT_MODE", "flight_mode",
		{FlightController.Mode.ACRO: "ACRO", FlightController.Mode.ANGLE: "ANGLE"})
	page.setting_slider("SET_MAX_TILT", "max_tilt", 15, 70, 1, "%d°")
	page.setting_slider("SET_SENSITIVITY", "stick_sensitivity", 0.3, 1.5, 0.05, "%d%%", 100)
	page.setting_toggle("SET_INFINITE_BATTERY", "infinite_battery")
	page.setting_toggle("SET_VIDEO_LOSS", "video_loss")
	var note := UIStyle.label("SET_VIDEO_LOSS_NOTE", 19, UIStyle.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(note)


func _build_osd(page: UIForm) -> void:
	for item: String in ["enabled", "horizon", "timer", "speed", "altitude", "battery", "mode", "sticks"]:
		page.setting_toggle("SET_OSD_" + item.to_upper(), "osd_" + item)


func _build_update(page: UIForm) -> void:
	page.setting_choice("SET_UPDATES", "updates", {"ask": "UPDATES_ASK", "auto": "UPDATES_AUTO", "off": "UPDATES_OFF"})
	var current := UIStyle.label(Updater.get_current_version(), 23)
	current.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	page.row("SET_VERSION", current)
	_update_button.pressed.connect(func() -> void:
		if _updater.stage == Updater.Stage.AVAILABLE:
			update_requested.emit()
		else:
			_updater.check())
	page.row("SET_UPDATE_CHECK", _update_button)
	for text: Label in [_update_state, UIStyle.label("SET_UPDATE_NOTE", 19, UIStyle.MUTED)]:
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		page.add_child(text)


func _show_update() -> void:
	if not visible:
		return
	var stage := _updater.stage
	_update_button.text = "UPDATE_SHOW" if stage == Updater.Stage.AVAILABLE else "UPDATE_CHECK_NOW"
	# A flight that is only paused would be lost by the restart.
	_update_button.disabled = not Updater.can_update() or _updater.is_busy() \
		or (stage == Updater.Stage.AVAILABLE and get_tree().paused)
	if not Updater.can_update():
		_update_state.text = "UPDATE_NOT_HERE"
		return
	match stage:
		Updater.Stage.CHECKING: _update_state.text = "UPDATE_CHECKING"
		Updater.Stage.CURRENT: _update_state.text = "UPDATE_CURRENT"
		Updater.Stage.AVAILABLE: _update_state.text = tr("UPDATE_FOUND") % [_updater.version, Updater.get_current_version()]
		Updater.Stage.FAILED: _update_state.text = _updater.error
		_: _update_state.text = ""
