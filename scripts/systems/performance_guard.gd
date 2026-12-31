class_name PerformanceGuard
extends CanvasLayer
## Keeps the game fluid on weak computers: picks a fitting quality at the first
## start and lowers it by one level when a flight stutters. Never raises it, and
## stays out of the way once the user has chosen a level. Also shows the frame rate.

signal lowered(level: int)

const LEVEL_NAMES: Array[String] = ["QUALITY_VERY_LOW", "QUALITY_LOW", "QUALITY_MEDIUM", "QUALITY_HIGH", "QUALITY_ULTRA"]
const ENOUGH := 45.0           # frames per second
const WINDOW := 4.0            # s, how long it must stutter
const SETTLE := 3.0            # s without judging after a start or a change
const HICCUP := 0.5            # s; one longer frame is loading, not a slow computer

## True only during a flight.
var watching := false:
	set(value):
		if value and not watching:
			_restart()
		watching = value

var _label := UIStyle.label("", 20, UIStyle.TEXT, UIStyle.bold())
var _settle := SETTLE
var _frames := 0
var _seconds := 0.0
var _shown_frames := 0
var _shown_since := 0


func _ready() -> void:
	layer = 9
	process_mode = PROCESS_MODE_ALWAYS
	HUD.outline(_label)
	_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_label.offset_bottom = -4
	add_child(_label)


## Level for a computer that has never been judged before.
static func suggest(adapter: RenderingDevice.DeviceType, vendor: String, current: int) -> int:
	# Graphics built into the processor, except Apple's, which are far stronger.
	var weak := adapter in [RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_CPU] and not "apple" in vendor.to_lower()
	return mini(current, 0) if weak else current


## Once per computer. A level other than the usual one was chosen by somebody.
static func check_computer() -> void:
	if SettingsManager.get_value("graphics_checked") or DisplayServer.get_name() == "headless":
		return
	var level: int = SettingsManager.get_value("graphics_quality")
	if level == SettingsManager.DEFAULTS["graphics_quality"]:
		SettingsManager.set_value("graphics_quality", suggest(RenderingServer.get_video_adapter_type(), RenderingServer.get_video_adapter_vendor(), level))
	SettingsManager.set_value("graphics_checked", true)


func _process(_delta: float) -> void:
	_show_rate()
	if not watching or get_tree().paused or not get_window().has_focus():
		_restart()
		return
	# Real time: slow motion must not count as a slow computer.
	judge(_delta / maxf(Engine.time_scale, 0.01))


func judge(seconds: float) -> void:
	if not SettingsManager.get_value("graphics_auto"):
		return
	if seconds > HICCUP:
		_restart()
		return
	if _settle > 0.0:
		_settle -= seconds
		return
	_frames += 1
	_seconds += seconds
	if _seconds < WINDOW:
		return
	var rate := _frames / _seconds
	_frames = 0
	_seconds = 0.0
	var level: int = SettingsManager.get_value("graphics_quality")
	if rate < ENOUGH and level > GraphicsQuality.VERY_LOW:
		SettingsManager.set_value("graphics_quality", level - 1)
		_restart()
		lowered.emit(level - 1)


func _restart() -> void:
	_settle = SETTLE
	_frames = 0
	_seconds = 0.0


func _show_rate() -> void:
	_label.visible = SettingsManager.get_value("show_fps")
	_shown_frames += 1
	var now := Time.get_ticks_msec()
	if now - _shown_since < 500:
		return
	if _label.visible:
		var window := get_window().size
		_label.text = "%d FPS   ·   %s   ·   %d×%d   ·   %s   ·   %s" % [roundi(_shown_frames * 1000.0 / (now - _shown_since)),
			tr(GraphicsQuality.pick(LEVEL_NAMES, SettingsManager.get_value("graphics_quality"))), window.x, window.y,
			RenderingServer.get_video_adapter_name(), RenderingServer.get_current_rendering_driver_name()]
	_shown_frames = 0
	_shown_since = now
