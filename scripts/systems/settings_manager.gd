extends Node
## Autoload "SettingsManager": user settings, persisted to user://settings.json.
## Other systems read values with get_value() and listen to `changed`.

signal changed(key: String, value: Variant)

const DEFAULT_PATH := "user://settings.json"

## Default value of every setting. A key that is not listed here is rejected,
## and a saved value of the wrong type is ignored.
const DEFAULTS := {
	"graphics_quality": 2,          # -1 very low, 0 low, 1 medium, 2 high, 3 ultra
	"graphics_auto": true,          # lower the quality when a flight stutters
	"graphics_checked": false,      # this computer has been judged once
	"show_fps": false,
	"fullscreen": false,
	"resolution": "1440x810",       # window size when not fullscreen
	"vsync": true,
	"fps_limit": 0,                 # 0 = unlimited
	"camera_fov": 105.0,            # degrees, horizontal at 16:9
	"camera_smoothing": 0.0,        # 0..1
	"camera_vibration": 0.5,        # 0..1
	"motion_effects": 0.5,          # 0..1, speed blur
	"volume_master": 0.8,
	"volume_motor": 0.7,
	"volume_ambience": 0.6,
	"volume_effects": 0.8,
	"volume_ui": 0.6,
	"flight_mode": 1,               # FlightController.Mode, 1 = ANGLE
	"max_tilt": 40.0,               # degrees, ANGLE mode
	"stick_sensitivity": 1.0,
	"drone": "freestyle",
	"map": "park",
	"weather": "clear",             # clear, overcast, sunset, mist
	"wind_speed": 0.0,              # m/s
	"wind_direction": 0.0,          # degrees the wind blows towards, 0 = away from the pilot
	"wind_gusts": 0.3,              # 0..1
	"active_profile": "",           # student profile id
	"race_laps": 3,
	"mission_level": 1,             # MissionMode.Level
	"mission_own_drone": false,     # fly the workshop drone instead of the suggested one
	"race_rivals": 1,               # computer pilots, 0 to 3
	"race_level": 1,                # 0 easy, 1 normal, 2 hard
	"race_ghost": true,             # show the own best lap
	"lan_same_drone": false,        # race in the class: everybody flies the same drone
	"lan_owner_flies": true,        # the owner of the room takes part
	"infinite_battery": false,
	"video_loss": false,            # the picture suffers behind walls, hills and trees
	"osd_enabled": true,
	"osd_horizon": true,
	"osd_timer": true,
	"osd_speed": true,
	"osd_altitude": true,
	"osd_battery": true,
	"osd_mode": true,
	"osd_sticks": true,
	"language": "tr",
	"updates": "ask",               # ask, auto = install without a question, off
	"update_tried": "",             # last version that was put in place
}

var path := DEFAULT_PATH
var _values := DEFAULTS.duplicate()
var _save_queued := false
var _applied_resolution := "1440x810"   # the size in project.godot


func _ready() -> void:
	load_settings()
	_apply_window()
	TranslationServer.set_locale(get_value("language"))


func load_settings() -> void:
	_values = DEFAULTS.duplicate()
	var stored := SaveManager.load_json(path)
	for key: String in stored:
		if DEFAULTS.has(key):
			var converted: Variant = _coerce(key, stored[key])
			if converted != null:
				_values[key] = converted


func get_value(key: String) -> Variant:
	assert(DEFAULTS.has(key), "Unknown setting: " + key)
	return _values[key]


func set_value(key: String, value: Variant) -> void:
	var converted: Variant = _coerce(key, value) if DEFAULTS.has(key) else null
	if converted == null:
		push_error("SettingsManager: rejected %s = %s" % [key, value])
		return
	if _values[key] == converted:
		return
	_values[key] = converted
	match key:
		"fullscreen", "vsync", "fps_limit", "resolution":
			_apply_window()
		"language":
			TranslationServer.set_locale(converted)
	changed.emit(key, converted)
	_queue_save()


func reset_to_defaults() -> void:
	for key: String in DEFAULTS:
		set_value(key, DEFAULTS[key])


func save_now() -> void:
	_save_queued = false
	SaveManager.save_json(path, _values)


## Dragging a slider changes a value many times a second; write once afterwards.
func _queue_save() -> void:
	if _save_queued:
		return
	_save_queued = true
	await get_tree().create_timer(0.5, true, false, true).timeout
	if _save_queued:
		save_now()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if _save_queued:
			save_now()


## JSON has only one number type, so values are converted back to the default's type.
func _coerce(key: String, value: Variant) -> Variant:
	var number := value is float or value is int
	match typeof(DEFAULTS[key]):
		TYPE_BOOL:
			return value if value is bool else null
		TYPE_INT:
			return int(value) if number else null
		TYPE_FLOAT:
			return float(value) if number else null
		TYPE_STRING:
			return value if value is String else null
	return null


func _apply_window() -> void:
	Engine.max_fps = get_value("fps_limit")
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if get_value("vsync") else DisplayServer.VSYNC_DISABLED)
	var wanted := DisplayServer.WINDOW_MODE_FULLSCREEN if get_value("fullscreen") \
		else DisplayServer.WINDOW_MODE_WINDOWED
	var current := DisplayServer.window_get_mode()
	# Leave a maximised window alone when fullscreen is simply off.
	if wanted == DisplayServer.WINDOW_MODE_FULLSCREEN or current == DisplayServer.WINDOW_MODE_FULLSCREEN:
		if current != wanted:
			DisplayServer.window_set_mode(wanted)
	if wanted == DisplayServer.WINDOW_MODE_WINDOWED:
		_apply_resolution()


## Only when the user picked another size, so a hand-resized window is respected.
func _apply_resolution() -> void:
	var text: String = get_value("resolution")
	if text == _applied_resolution:
		return
	_applied_resolution = text
	var parts := text.split("x")
	if parts.size() != 2:
		return
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var wanted := Vector2i(int(parts[0]), int(parts[1])).clamp(Vector2i(960, 540), usable.size)
	DisplayServer.window_set_size(wanted)
	DisplayServer.window_set_position(usable.position + (usable.size - wanted) / 2)
