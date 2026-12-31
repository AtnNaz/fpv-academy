class_name InputMonitor
extends Control
## Live view of the controller: four channels, every raw axis, pressed buttons.

const KEYS: Array[String] = ["CTRL_ROLL", "CTRL_PITCH", "CTRL_YAW", "CTRL_THROTTLE"]
const ROW := 38.0


func _ready() -> void:
	custom_minimum_size = Vector2(0, ROW * 7 + 10)


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var left := 280.0
	var width := size.x - left - 90.0
	var pad := RCInput.device != RCInput.KEYBOARD
	for i in 4:
		var y := ROW * i + ROW * 0.5
		var value := RCInput.sticks[i]
		draw_string(font, Vector2(4, y + 7), tr(KEYS[i]), HORIZONTAL_ALIGNMENT_LEFT, left - 10, 21, UIStyle.TEXT)
		_bar(left, y, width, value, 10.0)
		if pad:
			# White tick: the raw axis before calibration, deadzone and expo.
			var raw := left + width * (0.5 + 0.5 * RCInput.raw_axes[RCInput.profile.axis[i]])
			draw_line(Vector2(raw, y - 9), Vector2(raw, y + 9), UIStyle.TEXT, 2)
		draw_string(font, Vector2(left + width + 14, y + 7), "%+.2f" % value, HORIZONTAL_ALIGNMENT_LEFT, 80, 20, UIStyle.TEXT)
	var y := ROW * 4 + 26.0
	draw_string(font, Vector2(4, y + 7), tr("INPUT_ALL_AXES"), HORIZONTAL_ALIGNMENT_LEFT, left - 10, 21, UIStyle.TEXT)
	var cell := (width + 70.0) / InputProfile.AXIS_COUNT
	for i in InputProfile.AXIS_COUNT:
		var x := left + cell * i
		_bar(x, y, cell - 12.0, RCInput.raw_axes[i] if pad else 0.0, 8.0)
		draw_string(font, Vector2(x, y + 25), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, cell - 12.0, 16, UIStyle.MUTED)
	y += ROW + 24.0
	draw_string(font, Vector2(4, y + 7), tr("INPUT_BUTTONS"), HORIZONTAL_ALIGNMENT_LEFT, left - 10, 21, UIStyle.TEXT)
	cell = (width + 70.0) / 20.0
	for i in 20:
		var rect := Rect2(left + cell * i, y - 13, cell - 6.0, 26)
		var down := pad and Input.is_joy_button_pressed(RCInput.device, i as JoyButton)
		draw_rect(rect, UIStyle.RED if down else UIStyle.RAISED)
		draw_string(font, Vector2(rect.position.x, y + 6), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 15,
			UIStyle.TEXT if down else UIStyle.MUTED)


func _bar(x: float, y: float, width: float, value: float, height: float) -> void:
	draw_rect(Rect2(x, y - height * 0.5, width, height), UIStyle.LINE)
	var middle := x + width * 0.5
	var tip := middle + value * width * 0.5
	draw_rect(Rect2(minf(middle, tip), y - height * 0.5, absf(tip - middle), height), UIStyle.RED)
	draw_line(Vector2(middle, y - height * 0.9), Vector2(middle, y + height * 0.9), UIStyle.MUTED, 2)
