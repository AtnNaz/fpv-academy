class_name Intro
extends Control
## Opening animation over the finished menu: the propellers of the logo spin up, it takes off,
## the name appears, and the drone flies out through the screen. Any key or button skips it.

signal leaving        # the menu begins to show through
signal finished

const NAME := "FPV ACADEMY"
const LIFT := 0.75    # s, when the drone leaves the ground
const LETTERS := 0.95
const EXIT := 2.65
const LENGTH := 3.35

var _time := 0.0
var _turn := 0.0
var _waited := 0
var _left := false
var _glow := GradientTexture2D.new()
var _sound := AudioStreamPlayer.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	gradient.colors = PackedColorArray([Color(UIStyle.RED, 0.34), Color(UIStyle.RED, 0.1), Color(UIStyle.RED, 0.0)])
	_glow.gradient = gradient
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(0.5, 0.5)
	_glow.fill_to = Vector2(1.0, 0.5)
	_glow.width = 256
	_glow.height = 256
	_sound.stream = SoundBank.take_off(LIFT, LETTERS, EXIT)
	_sound.bus = "UI"
	add_child(_sound)


func _input(event: InputEvent) -> void:
	if _left:
		return
	if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
		if event.is_pressed() and _time < EXIT:
			_time = EXIT
			_sound.stop()
		# Nothing below may start a flight with the key that skips the animation.
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	# The first pictures of the map behind take long; the animation starts after them.
	_waited += 1
	if _waited < 6:
		return
	if _waited == 6:
		_sound.play()
	_time += minf(delta, 1.0 / 25.0)
	_turn += _spin() * delta * 34.0
	if _time >= EXIT and not _left:
		_left = true
		leaving.emit()
	if _time >= LENGTH:
		set_process(false)
		finished.emit()
	queue_redraw()


func _spin() -> float:
	return pow(clampf(_time / 0.9, 0.0, 1.0), 2.0)


static func _part(time: float, from: float, length: float) -> float:
	return clampf((time - from) / length, 0.0, 1.0)


static func _soft(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


func _draw() -> void:
	var unit := size.y / 1080.0
	var middle := size / 2.0
	var out := _part(_time, EXIT, LENGTH - EXIT)
	draw_rect(Rect2(Vector2.ZERO, size), Color(UIStyle.BACKGROUND, 1.0 - smoothstep(0.3, 1.0, out)))
	var lift := _soft(_part(_time, LIFT, 0.8))
	var at := middle + Vector2(0, -120.0 * lift * (1.0 - out) + sin(_time * 3.1) * 5.0 * lift) * unit
	var shown := 1.0 - smoothstep(0.0, 0.45, out)

	var halo := 900.0 * unit * (0.7 + 0.3 * lift)
	draw_texture_rect(_glow, Rect2(at - Vector2.ONE * halo / 2.0, Vector2.ONE * halo), false, Color(1, 1, 1, _spin() * shown))
	# Air pressed away from the ground at take-off.
	var gust := _part(_time, LIFT, 0.9)
	if gust > 0.0 and gust < 1.0:
		for i in 2:
			var radius := lerpf(120.0, 620.0 + i * 160.0, _soft(gust)) * unit
			draw_arc(middle, radius, 0.0, TAU, 128, Color(UIStyle.TEXT, 0.22 * pow(1.0 - gust, 1.5)), 3.0 * unit, true)

	_draw_name(middle + Vector2(0, 170.0 - 40.0 * out) * unit, unit, shown)
	if out > 0.0:
		_draw_streaks(middle, unit, out)
	var side := LogoMark.RESTING * unit * (1.0 + 0.1 * sin(lift * PI)) * (1.0 + 13.0 * pow(out, 2.6))
	var lean := sin(_time * 2.3) * 0.045 * lift * (1.0 - out)
	LogoMark.paint(self, at, side, _turn, _spin(), lean, 1.0 - smoothstep(0.35, 0.95, out))


func _draw_name(at: Vector2, unit: float, alpha: float) -> void:
	var font := UIStyle.bold()
	var letters := roundi(104.0 * unit)
	var x := at.x - font.get_string_size(NAME, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x / 2.0
	for i in NAME.length():
		var come := _soft(_part(_time, LETTERS + i * 0.045, 0.5))
		var letter := NAME[i]
		if come > 0.0:
			draw_string(font, Vector2(x, at.y + (1.0 - come) * 46.0 * unit), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, letters,
				Color(UIStyle.RED if i < 3 else UIStyle.TEXT, come * alpha))
		x += font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x
	var width := 640.0 * unit * _soft(_part(_time, LETTERS + 0.4, 0.6))
	draw_rect(Rect2(at + Vector2(-width / 2.0, 30.0 * unit), Vector2(width, 4.0 * unit)), Color(UIStyle.RED, alpha))
	var plain := ThemeDB.fallback_font
	var line := tr("APP_TAGLINE")
	var small := roundi(28.0 * unit)
	var wide := plain.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
	draw_string(plain, at + Vector2(-wide / 2.0, 82.0 * unit), line, HORIZONTAL_ALIGNMENT_LEFT, -1, small,
		Color(UIStyle.MUTED, alpha * _part(_time, LETTERS + 0.7, 0.4)))


func _draw_streaks(at: Vector2, unit: float, out: float) -> void:
	for i in 44:
		var ray := Vector2.from_angle(TAU * i / 44.0 + 0.05 * sin(i * 12.9))
		var from := lerpf(130.0, 1500.0, pow(out, 1.6) * (0.75 + 0.25 * sin(i * 7.1))) * unit
		draw_line(at + ray * from, at + ray * (from + 330.0 * out * unit), Color(UIStyle.TEXT, 0.4 * sin(out * PI)), 3.0 * unit, true)
