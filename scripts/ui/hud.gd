class_name HUD
extends Control
## In-flight OSD. Reads the drone; never changes it.

const WARNING_CELL_VOLTAGE := 3.5

var drone: Drone
var controller: DroneController
var session: FlightSession
var camera: CameraManager
var training: TrainingManager
var race: RaceManager
var mission: MissionMode
var link: VideoLink
var room: LanRoom
var course: SpeedCourse       # null unless the map has a timed straight
var activity := "free"        # free, lesson, race, mission

var _values := {}          # element name -> Label
var _groups := {}          # element name -> Control
var _message := UIStyle.label("", 34, UIStyle.TEXT, UIStyle.bold())
var _hint := UIStyle.label("", 24, UIStyle.TEXT)
var _message_time := 0.0
var _show := {}            # cached OSD settings
var _noise := ColorRect.new()  # bad radio link, below everything else
var _panel := PanelContainer.new()
var _panel_title := UIStyle.label("", 20, UIStyle.MUTED, UIStyle.bold())
var _panel_text := UIStyle.label("", 27, UIStyle.TEXT, UIStyle.bold())
var _panel_bar := ProgressBar.new()
var _order := VBoxContainer.new()      # names in a race against other computers
var _order_wait := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = UIStyle.theme()
	_noise.material = ShaderMaterial.new()
	_noise.material.shader = preload("res://shaders/video_noise.gdshader")
	_noise.set_anchors_preset(PRESET_FULL_RECT)
	_noise.mouse_filter = MOUSE_FILTER_IGNORE
	_noise.hide()
	add_child(_noise)
	_add_group("mode", PRESET_TOP_LEFT, Vector2(56, 44), HORIZONTAL_ALIGNMENT_LEFT, 38, "")
	_add_group("timer", PRESET_TOP_RIGHT, Vector2(-56, 44), HORIZONTAL_ALIGNMENT_RIGHT, 38, "")
	_add_group("battery", PRESET_BOTTOM_LEFT, Vector2(56, -44), HORIZONTAL_ALIGNMENT_LEFT, 38, "")
	_add_group("speed", PRESET_CENTER, Vector2(-430, -24), HORIZONTAL_ALIGNMENT_RIGHT, 46, "HUD_SPEED")
	_add_group("altitude", PRESET_CENTER, Vector2(430, -24), HORIZONTAL_ALIGNMENT_LEFT, 46, "HUD_ALTITUDE")

	var center := VBoxContainer.new()
	center.set_anchors_preset(PRESET_CENTER)
	center.grow_horizontal = GROW_DIRECTION_BOTH
	center.position.y = 170
	center.mouse_filter = MOUSE_FILTER_IGNORE
	for l: Label in [_message, _hint]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		outline(l)
		center.add_child(l)
	add_child(center)
	_build_panel()
	_order.set_anchors_preset(PRESET_CENTER_LEFT)
	_order.position = Vector2(56, -190)
	_order.mouse_filter = MOUSE_FILTER_IGNORE
	_order.add_theme_constant_override("separation", -2)
	add_child(_order)
	SettingsManager.changed.connect(func(_k: String, _v: Variant) -> void: _read_settings())
	_read_settings()


## Task box at the top: lesson instructions or race status.
func _build_panel() -> void:
	_panel.add_theme_stylebox_override("panel", UIStyle.box(Color(UIStyle.BACKGROUND, 0.82), 6, 20))
	_panel.set_anchors_preset(PRESET_CENTER_TOP)
	_panel.grow_horizontal = GROW_DIRECTION_BOTH
	_panel.offset_top = 36
	_panel.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_panel)
	var box := VBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	for l: Label in [_panel_title, _panel_text]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(l)
	_panel_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel_text.custom_minimum_size.x = 760
	_panel_bar.max_value = 1.0
	_panel_bar.show_percentage = false
	_panel_bar.custom_minimum_size.y = 8
	_panel_bar.add_theme_stylebox_override("background", UIStyle.box(UIStyle.LINE, 3))
	_panel_bar.add_theme_stylebox_override("fill", UIStyle.box(UIStyle.RED, 3))
	box.add_child(_panel_bar)


func _update_panel() -> void:
	_panel.visible = activity != "free" or course != null
	if activity == "lesson" and training.running:
		_panel_title.text = "%s   %d / %d" % [TrainingManager.localized(training.lesson["title"]), training.step_index + 1, training.get_step_count()]
		_panel_text.text = TrainingManager.localized(training.get_step()["text"])
		_panel_bar.show()
		_panel_bar.value = training.progress
	elif activity == "mission" and is_instance_valid(mission) and mission.running:
		_show_mission()
	elif activity == "free" and course != null:
		_show_course()
	elif activity == "race" and race.track != null:
		_panel_bar.hide()
		_panel_title.text = tr("RACE_STATUS") % [race.get_lap(), race.laps, race.get_next_gate() + 1, race.gates.size()]
		if race.opponent != null:
			_panel_title.text += "   ·   " + tr("RACE_POSITION") % race.get_rank()
		_panel_text.text = format_time(race.get_lap_clock()) if race.state != RaceManager.State.WAITING else tr("LAN_WAITING_OTHERS")
		if race.penalty > 0.0:
			_panel_text.text += "    +%d s" % roundi(race.penalty)


## Timed straight: live speed while measuring, else the results so far.
func _show_course() -> void:
	_panel_bar.hide()
	var best := ProfileManager.get_best_speed(drone.config.id)
	_panel_title.text = tr("COURSE_TITLE") % [tr(DroneLibrary.get_preset(drone.config.id)["name_key"]), "%d km/h" % roundi(best * 3.6) if best > 0.0 else "---"]
	if course.is_measuring():
		_panel_text.text = tr("COURSE_LIVE") % roundi(drone.get_speed() * 3.6)
	elif course.passes == 0:
		_panel_text.text = tr("COURSE_HINT") % roundi(course.trap * 2.0)
	else:
		_panel_text.text = tr("COURSE_LAST") % [roundi(course.last * 3.6), roundi(course.peak * 3.6)]
		if course.get_two_way() > 0.0:
			_panel_text.text += "   ·   " + tr("COURSE_TWO_WAY") % roundi(course.get_two_way() * 3.6)


## Who leads, in a race against other computers. Eight names at most.
func _update_order(delta: float) -> void:
	_order.visible = activity == "race" and race.shared and room.get_own() != null
	_order_wait -= delta
	if not _order.visible or _order_wait > 0.0:
		return
	_order_wait = 0.2
	var order := race.get_running_order(room.get_own()).slice(0, 8)
	while _order.get_child_count() < order.size():
		var l := UIStyle.label("", 22, UIStyle.TEXT, UIStyle.bold())
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		outline(l)
		_order.add_child(l)
	for i in _order.get_child_count():
		var l := _order.get_child(i) as Label
		l.visible = i < order.size()
		if l.visible:
			l.text = "%d  %s%s" % [i + 1, order[i][0], "  ◂" if order[i][2] else ""]
			l.add_theme_color_override("font_color", SurfaceLibrary.DEFINITIONS["plastic_" + order[i][1]][1])


## Filled in by the running mission itself.
func _show_mission() -> void:
	var status := mission.get_status()
	_panel_title.text = status[0]
	_panel_text.text = status[1]
	_panel_bar.visible = float(status[2]) >= 0.0
	_panel_bar.value = maxf(status[2], 0.0)


static func format_time(seconds: float) -> String:
	return "%d:%05.2f" % [int(seconds) / 60, fmod(seconds, 60.0)]


static func format_duration(seconds: float) -> String:
	var s := int(seconds)
	return "%d:%02d:%02d" % [s / 3600, s / 60 % 60, s % 60] if s >= 3600 else "%d:%02d" % [s / 60, s % 60]


func show_message(text: String, seconds := 2.0) -> void:
	_message.text = text
	_message_time = seconds


func _add_group(id: String, preset: LayoutPreset, offset: Vector2, alignment: HorizontalAlignment,
		size_px: int, caption: String) -> void:
	var box := VBoxContainer.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", -4)
	add_child(box)
	box.set_anchors_preset(preset)
	box.grow_horizontal = GROW_DIRECTION_BEGIN if alignment == HORIZONTAL_ALIGNMENT_RIGHT else GROW_DIRECTION_END
	box.grow_vertical = GROW_DIRECTION_BEGIN if preset == PRESET_BOTTOM_LEFT else GROW_DIRECTION_END
	box.offset_left = offset.x
	box.offset_right = offset.x
	box.offset_top = offset.y
	box.offset_bottom = offset.y
	if caption != "":
		var small := UIStyle.label(caption, 18, UIStyle.TEXT, UIStyle.wide())
		small.horizontal_alignment = alignment
		outline(small)
		box.add_child(small)
	var value := UIStyle.label("", size_px, UIStyle.TEXT, UIStyle.bold())
	value.horizontal_alignment = alignment
	outline(value)
	box.add_child(value)
	var detail := UIStyle.label("", 20, UIStyle.TEXT)
	detail.horizontal_alignment = alignment
	outline(detail)
	box.add_child(detail)
	_groups[id] = box
	_values[id] = value
	_values[id + "_detail"] = detail


## Dark outline keeps the OSD readable over sky and grass alike.
static func outline(l: Label) -> void:
	l.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.06, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	l.mouse_filter = MOUSE_FILTER_IGNORE


func _read_settings() -> void:
	var enabled: bool = SettingsManager.get_value("osd_enabled")
	for id: String in ["horizon", "timer", "speed", "altitude", "battery", "mode", "sticks"]:
		_show[id] = enabled and SettingsManager.get_value("osd_" + id)
		if _groups.has(id):
			_groups[id].visible = _show[id]
	queue_redraw()


func _process(delta: float) -> void:
	if drone == null or not is_visible_in_tree():
		return
	var battery := drone.model.battery
	_values["mode"].text = "ACRO" if drone.model.flight.mode == FlightController.Mode.ACRO else "ANGLE"
	_values["mode_detail"].text = tr("HUD_ARMED") if drone.armed else tr("HUD_DISARMED")
	_values["mode_detail"].add_theme_color_override("font_color", UIStyle.RED_BRIGHT if drone.armed else UIStyle.TEXT)
	_values["timer"].text = "%02d:%02d" % [int(session.flight_time) / 60, int(session.flight_time) % 60]
	_values["speed"].text = "%d" % roundi(drone.get_speed() * 3.6)
	_values["speed_detail"].text = "km/h"
	_values["altitude"].text = "%.1f" % session.altitude
	_values["altitude_detail"].text = "m"
	_values["battery"].text = "%d%%" % roundi(battery.charge * 100.0)
	_values["battery_detail"].text = "%.2f V   %d A" % [battery.get_cell_voltage(), roundi(battery.current)]
	var low := battery.charge < 0.2 or battery.get_cell_voltage() < WARNING_CELL_VOLTAGE
	_values["battery"].add_theme_color_override("font_color", UIStyle.RED_BRIGHT if low else UIStyle.TEXT)
	_update_messages(delta)
	_update_panel()
	_update_order(delta)
	var noise := 0.0
	if camera.view == CameraManager.View.FPV:
		noise = training.faults.noise if activity == "lesson" else link.noise
	_values["timer_detail"].text = tr("HUD_PICTURE") % roundi(link.quality * 100.0) if link.active else ""
	_noise.visible = noise > 0.02
	_noise.material.set_shader_parameter("strength", noise)
	var demo := is_demo()
	for id: String in _groups:
		_groups[id].visible = _show[id] and not demo
	queue_redraw()


func is_demo() -> bool:
	return activity == "lesson" and training.is_demo()


func _update_messages(delta: float) -> void:
	_message_time -= delta
	if is_demo():
		_message.text = tr(training.demo.pilot.caption)
		_hint.text = tr("DEMO_SKIP") % RCInput.get_action_label(&"flight_arm")
		return
	if _message_time <= 0.0:
		_message.text = ""
		if drone.is_crashed:
			_message.text = tr("MSG_CRASHED")
		elif drone.model.battery.charge <= 0.0:
			_message.text = tr("MSG_BATTERY_EMPTY")
		elif drone.armed and drone.model.battery.charge < 0.2:
			_message.text = tr("MSG_BATTERY_LOW")
	if drone.is_on_back():
		_hint.text = tr("MSG_ON_BACK") % [RCInput.get_action_label(&"flight_recover"), RCInput.get_action_label(&"flight_reset")]
	elif drone.is_crashed and activity != "race" and drone.grounded and drone.global_basis.y.y > 0.6:
		_hint.text = tr("MSG_PRESS_ARM") % RCInput.get_action_label(&"flight_arm")
	elif drone.is_crashed and activity == "race" and race.shared:
		_hint.text = tr("MSG_CRASHED_SHARED") % RCInput.get_action_label(&"flight_recover")
	elif drone.is_crashed:
		_hint.text = tr("MSG_CRASHED_RACE" if activity == "race" else "MSG_CRASHED_HELP") % [
			RCInput.get_action_label(&"flight_recover"), RCInput.get_action_label(&"flight_reset")]
	elif controller.locked:
		_hint.text = ""
	elif RCInput.has_silent_sticks():
		_hint.text = tr("MSG_NO_AXES")
	elif not drone.armed:
		_hint.text = tr("MSG_PRESS_ARM") % RCInput.get_action_label(&"flight_arm")
	elif controller.waiting_for_throttle:
		_hint.text = tr("MSG_RAISE_THROTTLE")
	else:
		_hint.text = ""


func _draw() -> void:
	if drone == null:
		return
	# From outside, a horizon line would only cover the drone.
	if is_demo():
		var s := training.demo.pilot.sticks
		_draw_stick(Vector2(size.x * 0.5 - 74, size.y - 92), Vector2(s.z, s.w * 2.0 - 1.0))
		_draw_stick(Vector2(size.x * 0.5 + 74, size.y - 92), Vector2(s.x, s.y))
		return
	if _show["horizon"] and camera.view == CameraManager.View.FPV:
		_draw_horizon()
	var target: Variant = null
	match activity:
		"lesson": target = training.get_target()
		"race": target = race.get_target()
		"mission": target = mission.get_target() if is_instance_valid(mission) and mission.running else null
	if target != null:
		_draw_target(target)
	# The controller lesson is about the sticks, so they always show there.
	if _show["sticks"] or activity == "lesson":
		_draw_stick(Vector2(size.x * 0.5 - 74, size.y - 92),
			Vector2(RCInput.sticks[InputProfile.Channel.YAW], RCInput.sticks[InputProfile.Channel.THROTTLE]))
		_draw_stick(Vector2(size.x * 0.5 + 74, size.y - 92),
			Vector2(RCInput.sticks[InputProfile.Channel.ROLL], RCInput.sticks[InputProfile.Channel.PITCH]))


## Brackets around the target with its distance, or an arrow at the screen edge
## when it is out of view.
func _draw_target(target: Vector3) -> void:
	var view := get_viewport().get_camera_3d()
	if view == null:
		return
	var distance := drone.global_position.distance_to(target)
	var local := view.global_transform.affine_inverse() * target
	var margin := 90.0
	var p := view.unproject_position(target) * (size / get_viewport_rect().size) if local.z < 0.0 else Vector2.INF
	if p != Vector2.INF and Rect2(Vector2.ZERO, size).grow(-margin).has_point(p):
		if distance > 5.0:
			for s: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var c := p + s * 22.0
				_shadowed_line(c, c - Vector2(s.x * 10.0, 0), 2.5, UIStyle.RED_BRIGHT)
				_shadowed_line(c, c - Vector2(0, s.y * 10.0), 2.5, UIStyle.RED_BRIGHT)
			draw_string_outline(ThemeDB.fallback_font, p + Vector2(-60, 52), "%d m" % roundi(distance), HORIZONTAL_ALIGNMENT_CENTER, 120, 20, 7, Color(0.04, 0.05, 0.06, 0.85))
			draw_string(ThemeDB.fallback_font, p + Vector2(-60, 52), "%d m" % roundi(distance), HORIZONTAL_ALIGNMENT_CENTER, 120, 20, UIStyle.TEXT)
		return
	var direction := Vector2(local.x, -local.y)
	if direction.length() < 0.001:
		direction = Vector2.DOWN
	direction = direction.normalized()
	var half := size * 0.5 - Vector2.ONE * margin
	var reach := minf(half.x / maxf(absf(direction.x), 0.001), half.y / maxf(absf(direction.y), 0.001))
	var tip := size * 0.5 + direction * reach
	var side := direction.orthogonal() * 17.0
	draw_colored_polygon(PackedVector2Array([tip + direction * 26.0, tip + side, tip - side]), UIStyle.RED_BRIGHT)


func _shadowed_line(a: Vector2, b: Vector2, width: float, color := UIStyle.TEXT) -> void:
	draw_line(a, b, Color(0.04, 0.05, 0.06, 0.7), width + 3.0, true)
	draw_line(a, b, color, width, true)


func _draw_horizon() -> void:
	var middle := size * 0.5
	var attitude := drone.get_global_transform_interpolated().basis
	var pitch := asin(clampf(-attitude.z.y, -1.0, 1.0))
	var roll := atan2(-attitude.x.y, attitude.y.y)
	# The horizon moves against the drone: nose up pushes it down, a roll to the
	# right turns it left. 5 px per degree, limited to stay near the centre.
	var shift := clampf(rad_to_deg(pitch) * 5.0, -210.0, 210.0)
	var along := Vector2.RIGHT.rotated(-roll)
	var down := Vector2.DOWN.rotated(-roll)
	var c := middle + down * shift
	_shadowed_line(c - along * 270.0, c - along * 70.0, 2.5)
	_shadowed_line(c + along * 70.0, c + along * 270.0, 2.5)
	_shadowed_line(c - along * 270.0, c - along * 270.0 + down * 14.0, 2.5)
	_shadowed_line(c + along * 270.0, c + along * 270.0 + down * 14.0, 2.5)
	# Fixed aircraft symbol.
	_shadowed_line(middle + Vector2(-34, 0), middle + Vector2(-12, 0), 3.0, UIStyle.RED_BRIGHT)
	_shadowed_line(middle + Vector2(12, 0), middle + Vector2(34, 0), 3.0, UIStyle.RED_BRIGHT)
	draw_circle(middle, 3.5, UIStyle.RED_BRIGHT)


func _draw_stick(center: Vector2, stick: Vector2) -> void:
	const HALF := 48.0
	draw_rect(Rect2(center - Vector2.ONE * HALF, Vector2.ONE * HALF * 2.0), Color(0.05, 0.06, 0.07, 0.45))
	draw_line(center - Vector2(HALF, 0), center + Vector2(HALF, 0), Color(1, 1, 1, 0.25), 1.0)
	draw_line(center - Vector2(0, HALF), center + Vector2(0, HALF), Color(1, 1, 1, 0.25), 1.0)
	draw_circle(center + Vector2(stick.x, -stick.y) * (HALF - 9.0), 8.0, UIStyle.RED_BRIGHT, true, -1.0, true)
