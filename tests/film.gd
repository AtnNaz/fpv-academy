extends Node
## Renders the stunt film in-engine, 1080x1920 at 60 fps, as numbered JPEGs.
## Every flight is flown live by StuntPilot; each cut re-flies it from the start.
##   godot --path . --fixed-fps 480 --disable-vsync --audio-driver Dummy \
##         res://tests/film.tscn -- out=<folder> [part=1/3] [only=3,4] [preview]
## With --headless and "telemetry" it films nothing and writes telemetry.json,
## the flight data the sound track is made from.

const SIZE := Vector2i(1080, 1920)
const BEAT := 24               # frames: cuts sit on a 150 BPM grid
const SUB := 8                 # simulation steps per picture, at --fixed-fps 480
const OPEN := 5                # how many of them the shutter is open for (motion blur)

## s: stunt, at: flight time at the start, beats: length on screen,
## rate: [[share of the cut, playback speed], ...], cam: see _place_camera().
## curve: beats the rate is spread over, when a cut was shortened afterwards.
const CUTS: Array = [
	{"s": "loop", "at": 2.85, "beats": 16, "rate": [[0, 0.36]], "cam": {"type": "orbit", "radius": 1.3, "height": 0.35, "from": 2.3, "turn": 0.35, "fov": 66, "aim": -0.02}, "title": true},
	{"s": "shaft", "at": 2.86, "beats": 6, "rate": [[0, 0.7], [0.25, 0.45], [0.5, 0.75], [0.8, 1.0]], "cam": {"type": "fpv"}},
	{"s": "shaft", "at": 4.68, "beats": 3, "rate": [[0, 0.7], [0.5, 0.55], [1, 0.55]], "cam": {"type": "fixed", "pos": [-46.55, 1.25, 34.5], "fov": 56}},
	{"s": "loop", "at": 2.55, "beats": 6, "rate": [[0, 1.0]], "cam": {"type": "fpv"}},
	{"s": "loop", "at": 2.75, "beats": 6, "rate": [[0, 0.75]], "cam": {"type": "orbit", "radius": 1.25, "height": 0.25, "from": 1.75, "turn": -0.3, "fov": 74}},
	{"s": "silos", "at": 2.6, "beats": 6, "rate": [[0, 1.0]], "cam": {"type": "fpv"}},
	{"s": "container", "at": 1.0, "beats": 5, "rate": [[0, 1.0], [0.35, 1.0], [0.45, 0.32], [0.75, 0.32], [0.85, 1.0]], "cam": {"type": "fpv"}},
	{"s": "container", "at": 1.95, "beats": 3, "rate": [[0, 0.42], [1, 0.36]], "cam": {"type": "fixed", "pos": [34.35, 1.05, 50.2], "fov": 60}},
	{"s": "tower", "at": 2.4, "beats": 3, "rate": [[0, 1.0], [0.3, 0.7], [0.8, 0.6], [1, 1.0]], "cam": {"type": "fpv"}},
	{"s": "tower", "at": 2.6, "beats": 6, "rate": [[0, 0.6], [0.45, 0.35], [1, 0.8]], "cam": {"type": "chase", "back": 1.35, "up": 0.35, "fov": 82}},
	{"s": "chimney", "at": 1.9, "beats": 7, "rate": [[0, 1.0]], "cam": {"type": "radial", "center": [-82, -66], "out": 1.35, "up": 0.55, "fov": 88}},
	{"s": "chimney", "at": 6.9, "beats": 5, "rate": [[0, 1.0]], "cam": {"type": "fpv"}},
	{"s": "hoops", "at": 1.55, "beats": 4, "curve": 5, "rate": [[0, 1.0], [0.3, 0.55], [0.8, 0.55], [1, 0.9]], "cam": {"type": "fpv"}},
	{"s": "grass", "at": 0.75, "beats": 8, "rate": [[0, 1.0]], "cam": {"type": "fpv"}},
	{"s": "grass", "at": 1.78, "beats": 3, "rate": [[0, 0.4], [1, 0.3]], "cam": {"type": "fixed", "pos": [0.9, 0.5, -25.5], "fov": 66, "terrain": true}},
	{"s": "warehouse", "at": 1.25, "beats": 5, "rate": [[0, 1.0], [0.3, 0.75], [0.7, 0.75], [1, 1.0]], "cam": {"type": "chase", "back": 1.25, "up": 0.3, "fov": 86, "level": true}},
	{"s": "hangar", "at": 1.45, "beats": 5, "rate": [[0, 1.0]], "cam": {"type": "fpv"}},
	{"fade": 2.0, "s": "hangar", "at": 4.3, "beats": 7, "rate": [[0, 0.8]], "cam": {"type": "fpv"}},
]

var _folder := ""
var _preview := false
var _telemetry := false
var _track: Array = []
var _manager := EnvironmentManager.new()
var _view := SubViewport.new()
var _blend := SubViewport.new()
var _blend_rect := TextureRect.new()
var _camera := Camera3D.new()
var _hud := HUD.new()
var _hud_layer := CanvasLayer.new()
var _motion := MotionEffect.new()
var _view_fade := ColorRect.new()
var _view_state := CameraManager.new()     # only tells the HUD which view is on
var _title := CanvasLayer.new()
var _title_rows: Array = []    # [control, beat it arrives on]
var _flight: StuntFlight
var _session: FlightSession
var _heading := Vector3.FORWARD
var _jobs: Array[int] = []


func _ready() -> void:
	SettingsManager.path = "user://film_settings_%d.json" % OS.get_process_id()
	SettingsManager.load_settings()
	SettingsManager.set_value("graphics_auto", false)
	SettingsManager.set_value("graphics_checked", true)
	SettingsManager.set_value("graphics_quality", 3)
	SettingsManager.set_value("camera_vibration", 0.4)
	RCInput.set_physics_process(false)
	var part := [1, 1]
	var only: Array = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			_folder = a.trim_prefix("out=")
		elif a.begins_with("part="):
			part = [int(a.trim_prefix("part=").split("/")[0]), int(a.split("/")[-1])]
		elif a.begins_with("only="):
			only = Array(a.trim_prefix("only=").split(",")).map(func(v: String) -> int: return int(v))
		elif a == "preview":
			_preview = true
		elif a == "telemetry":
			_telemetry = true
	# macOS stops drawing covered windows, so a small one stays in front of others.
	get_window().size = Vector2i(270, 150)
	get_window().always_on_top = true
	var corner := DisplayServer.screen_get_usable_rect().position
	get_window().position = corner + Vector2i(20 + (int(part[0]) - 1) * 300, 40)   # side by side, never overlapping
	get_viewport().disable_3d = true
	_build_views()
	add_child(_manager)

	var first := 0
	for i in CUTS.size():
		var length: int = CUTS[i]["beats"] * BEAT
		if (only.is_empty() and i % part[1] == part[0] - 1) or i in only:
			await _render_cut(i, first)
		first += length
	for job in _jobs:
		WorkerThreadPool.wait_for_task_completion(job)
	if _telemetry:
		var file := FileAccess.open(_folder.path_join("telemetry.json"), FileAccess.WRITE)
		file.store_string(JSON.stringify({"rate": 120, "cuts": CUTS, "rows": _track}))
		file.close()
	print("film: %d frames, %.1f s" % [first, first / 60.0])
	SettingsManager._save_queued = false
	_view_state.free()
	get_tree().quit()


func _build_views() -> void:
	_view.size = SIZE
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	GraphicsQuality.apply(_view, 3)
	_view.add_child(_camera)
	_camera.near = 0.02
	_camera.far = 3000.0
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.make_current()
	_view.add_child(_hud_layer)
	var cover := CanvasLayer.new()
	cover.layer = 3
	_view_fade.color = Color(0, 0, 0, 0)
	_view_fade.size = SIZE
	cover.add_child(_view_fade)
	_view.add_child(cover)
	_title.layer = 2
	_view.add_child(_title)
	_build_title()

	_blend.size = SIZE
	_blend.disable_3d = true
	_blend.render_target_clear_mode = SubViewport.CLEAR_MODE_NEVER
	_blend.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_blend)
	_blend_rect.texture = _view.get_texture()
	_blend_rect.size = SIZE
	_blend.add_child(_blend_rect)


func _build_title() -> void:
	# Darker top and bottom, so the lettering reads over sky and ground alike.
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.36, 0.60, 1.0])
	gradient.colors = PackedColorArray([Color(0.05, 0.05, 0.07, 0.62), Color(0.05, 0.05, 0.07, 0.0),
		Color(0.05, 0.05, 0.07, 0.0), Color(0.05, 0.05, 0.07, 0.86)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_to = Vector2(0, 1)
	var shade := TextureRect.new()
	shade.texture = texture
	shade.size = SIZE
	_title.add_child(shade)
	# [text, font size, colour, centre y, beat it arrives on]
	for row: Array in [["FPV", 230, UIStyle.RED, 330, 0.0], ["AKADEMİ", 168, UIStyle.TEXT, 515, 0.0],
			["GELİŞTİRİCİLER", 38, UIStyle.TEXT, 1262, 4.0], ["Emrah Çilingir", 74, UIStyle.TEXT, 1350, 5.0],
			["Ali Toprak Naz", 74, UIStyle.TEXT, 1450, 6.0], ["Kerem Mızrak", 74, UIStyle.TEXT, 1550, 7.0]]:
		var l := UIStyle.label(row[0], row[1], row[2], UIStyle.wide() if row[1] < 50 else UIStyle.bold())
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size = Vector2(SIZE.x, 300)
		l.position = Vector2(0, float(row[3]) - 150.0)
		l.pivot_offset = Vector2(SIZE.x * 0.5, 150)
		l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.06, 0.9))
		l.add_theme_constant_override("outline_size", int(row[1] * 0.13))
		_title.add_child(l)
		_title_rows.append([l, row[4]])
	var line := ColorRect.new()
	line.color = UIStyle.RED
	line.size = Vector2(120, 6)
	line.position = Vector2(SIZE.x * 0.5 - 60, 1296)
	line.pivot_offset = Vector2(60, 3)
	_title.add_child(line)
	_title_rows.append([line, 4.0])
	_title.hide()


## Each line lands on its beat with a small overshoot.
func _animate_title(beat: float) -> void:
	for row: Array in _title_rows:
		var item: Control = row[0]
		var k := clampf((beat - float(row[1])) / 0.55, 0.0, 1.0)
		if float(row[1]) == 0.0:
			k = clampf(k + 0.35, 0.0, 1.0)   # already readable on the very first picture
		var pop := 1.0 + 2.4 * pow(k - 1.0, 3.0) + 1.4 * pow(k - 1.0, 2.0)
		item.visible = k > 0.0
		item.modulate.a = clampf(k * 3.0, 0.0, 1.0)
		item.scale = Vector2.ONE * maxf(pop, 0.01)


## One row of flight data: motor speeds, air speed, playback rate, how near and
## how closed-in the surroundings are, and distance and closing speed to the camera.
func _sample(rate: float, fpv: bool) -> Array:
	var d := _flight.drone
	var at := d.global_position
	var travel := d.linear_velocity.normalized()
	var side := travel.cross(Vector3.UP if absf(travel.y) < 0.9 else Vector3.RIGHT).normalized()
	var over := side.cross(travel)
	var space := d.get_world_3d().direct_space_state
	var nearest := 12.0
	var pan := 0.0
	var closed := 0
	for i in 8:
		var direction := side * cos(TAU * i / 8.0) + over * sin(TAU * i / 8.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + direction * 12.0, 1))
		if hit.is_empty():
			continue
		closed += 1
		var reach := at.distance_to(hit["position"])
		if reach < nearest:
			nearest = reach
			pan = (_camera.global_basis.inverse() * direction).x
	var to_camera := _camera.global_position - at
	var row := []
	for m in d.model.motors:
		row.append(snappedf(m.get_rps(), 0.1))
	var closing := 0.0 if fpv else d.linear_velocity.dot(to_camera.normalized())
	row.append_array([snappedf(d.linear_velocity.length(), 0.01), rate, snappedf(nearest, 0.01), snappedf(pan, 0.01),
		closed, 1 if fpv else 0, snappedf(to_camera.length(), 0.01), snappedf(closing, 0.01),
		snappedf((_camera.global_basis.inverse() * -to_camera).x, 0.01)])
	return row


func _render_cut(index: int, first_frame: int) -> void:
	var cut: Dictionary = CUTS[index]
	var stunt: Dictionary = Stunts.all()[cut["s"]]
	var fpv: bool = cut["cam"]["type"] == "fpv"
	Engine.time_scale = 1.0
	_manager.load_map(stunt["map"])
	SettingsManager.set_value("weather", stunt["weather"])
	_manager.refresh_conditions()
	_flight = StuntFlight.new()
	add_child(_flight)
	_flight.setup(stunt, _manager.current)
	_session = FlightSession.new()
	_flight.add_child(_session)
	_session.track(_flight.drone)
	_session.restart(_manager.current.get_spawn().origin.y)
	_view_state.view = CameraManager.View.FPV if fpv else CameraManager.View.CHASE
	_attach_overlays(fpv)
	_title.hide()
	_heading = _flight.pilot.velocity(0.0).normalized()

	var start: float = cut["at"]
	while _flight.clock < start - 0.12:
		await get_tree().process_frame
		_place_camera(cut["cam"], 0.0)
	# A few rendered pictures first: shaders, shadows and sky need to settle.
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_blend.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	while _flight.clock < start:
		await get_tree().process_frame
		_place_camera(cut["cam"], 0.0)

	var frames: int = cut["beats"] * BEAT
	for f in frames:
		var share := float(f) / (int(cut.get("curve", cut["beats"])) * BEAT)
		_title.visible = cut.get("title", false)
		if _title.visible:
			_animate_title(float(f) / BEAT)
		var rate := _rate(cut["rate"], share)
		for k in SUB:
			# Time stands still until the picture is really drawn, so a hidden
			# window only slows the render down and never skips part of a flight.
			Engine.time_scale = 0.0
			if cut.has("fade"):
				_view_fade.color.a = clampf((float(f) / BEAT - (float(cut["beats"]) - float(cut["fade"]))) / float(cut["fade"]), 0.0, 1.0)
			if k < OPEN:
				_view.render_target_update_mode = SubViewport.UPDATE_ONCE
				_blend.render_target_update_mode = SubViewport.UPDATE_ONCE
				_place_camera(cut["cam"], (f + float(k) / SUB) / 60.0)
				_show_sticks()
				_blend_rect.modulate.a = 1.0 / (k + 1)
				if _telemetry:
					if k % 4 == 0:
						_track.append(_sample(rate, fpv))
				else:
					await RenderingServer.frame_post_draw
				if not _telemetry and k == OPEN - 1 and (not _preview or f % 24 == 6):
					_store(_blend.get_texture().get_image(), first_frame + f)
			Engine.time_scale = rate
			await get_tree().process_frame
	Engine.time_scale = 1.0
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_blend.render_target_update_mode = SubViewport.UPDATE_DISABLED
	print("cut %d %s/%s ends at %.2f s, error %.2f m, hits %s" % [index, cut["s"], cut["cam"]["type"], _flight.clock, _flight.pilot.worst_error, _flight.hits])
	_detach_overlays()
	_flight.queue_free()
	await get_tree().process_frame


func _attach_overlays(fpv: bool) -> void:
	_hud = HUD.new()
	_hud.drone = _flight.drone
	_hud.session = _session
	_hud.camera = _view_state
	_hud.controller = DroneController.new()
	_flight.add_child(_hud.controller)
	_hud_layer.add_child(_hud)
	_hud.visible = fpv
	_motion = MotionEffect.new()
	_motion.drone = _flight.drone
	_motion.camera = _view_state
	_view.add_child(_motion)


func _detach_overlays() -> void:
	_hud.queue_free()
	_motion.queue_free()


func _store(image: Image, number: int) -> void:
	var path := _folder.path_join("f%05d.jpg" % number)
	_jobs.append(WorkerThreadPool.add_task(func() -> void:
		image.convert(Image.FORMAT_RGB8)
		image.save_jpg(path, 0.95)))


static func _rate(keys: Array, share: float) -> float:
	for i in keys.size() - 1:
		if share <= keys[i + 1][0]:
			var k := smoothstep(float(keys[i][0]), float(keys[i + 1][0]), share)
			return lerpf(keys[i][1], keys[i + 1][1], k)
	return keys[-1][1]


## The OSD shows real stick positions: those the pilot is giving right now.
func _show_sticks() -> void:
	var d := _flight.drone
	RCInput.sticks[0] = d._roll
	RCInput.sticks[1] = d._pitch
	RCInput.sticks[2] = d._yaw
	RCInput.sticks[3] = d._throttle * 2.0 - 1.0


func _place_camera(cam: Dictionary, seconds: float) -> void:
	var body := _flight.drone.get_global_transform_interpolated()
	var travel := _flight.drone.linear_velocity
	_camera.fov = cam.get("fov", 104.0)
	_camera.cull_mask = 0xFFFFF
	match cam["type"]:
		"fpv":
			_camera.cull_mask = 0xFFFFF & ~DroneVisual.LAYER
			var tilt := Basis(Vector3.RIGHT, deg_to_rad(cam.get("tilt", 28.0)))
			_camera.global_transform = Transform3D(body.basis.orthonormalized() * tilt, body * _flight.drone.config.camera_position)
		"chase":
			# Trails the direction of travel a little, so turns can be seen.
			if travel.length() > 1.0:
				_heading = _heading.slerp(travel.normalized(), 0.035 * Engine.time_scale).normalized()
			var up := Vector3.UP if cam.get("level", false) else body.basis.y.normalized().lerp(Vector3.UP, 0.62).normalized()
			_look(body.origin - _heading * float(cam["back"]) + up * float(cam["up"]), body.origin + _heading * 1.2, up)
		"fixed":
			var p := Vector3(cam["pos"][0], cam["pos"][1], cam["pos"][2])
			if cam.get("terrain", false):
				p.y += _manager.current.get_ground_height(p.x, p.z)
			_look(p, body.origin, Vector3.UP)
		"radial":
			# From outside the turn, across the drone, towards what it circles.
			var c := Vector3(cam["center"][0], body.origin.y, cam["center"][1])
			var out := (body.origin - c).normalized()
			_look(body.origin + out * float(cam["out"]) + Vector3.UP * float(cam["up"]), body.origin - out * 1.5 - Vector3.UP * 0.35, Vector3.UP)
		"orbit":
			var a := float(cam["from"]) + float(cam["turn"]) * seconds
			_look(body.origin + Vector3(sin(a), 0, cos(a)) * float(cam["radius"]) + Vector3.UP * float(cam["height"]), body.origin + Vector3.UP * float(cam.get("aim", 0.22)), Vector3.UP)


func _look(from: Vector3, to: Vector3, up: Vector3) -> void:
	if from.distance_to(to) > 0.01 and absf((to - from).normalized().dot(up)) < 0.995:
		_camera.look_at_from_position(from, to, up)
