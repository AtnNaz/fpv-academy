class_name TrackEditor
extends Node3D
## Track editing in the 3D world. The panel (editor_panel.gd) sends commands here
## and listens to `changed`.
##
## Mouse: left = place, select or drag; right (hold) = look around.
## Keys: WASD move, Q/E rotate, R/F raise or lower, Delete remove, Shift faster,
## Ctrl+Z undo, Ctrl+Y redo.

signal changed

enum Tool { SELECT, PLACE_GATE, PLACE_START }

const PICK_LAYER := 8
const GROUND_LAYER := 1
const ROTATION_STEP := 15.0
const HEIGHT_STEP := 0.25
const MAX_HEIGHT := 25.0
const UNDO_STEPS := 60

var track := TrackData.new()
var selected := -1
var tool := Tool.SELECT
var gate_type := "square"
var environment: SimEnvironment
var dirty := false

var _camera := Camera3D.new()
var _nodes: Array[Node3D] = []
var _holder := Node3D.new()
var _start_node := Node3D.new()
var _marker := GuideMarker.new()
var _path := MeshInstance3D.new()
var _look := Vector2.ZERO        # yaw, pitch
var _dragging := false
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _kept := {}                  # the track after the last change, see _keep_change()


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for node: Node in [_camera, _holder, _start_node, _marker, _path]:
		add_child(node)
	_camera.fov = 65
	_camera.far = 3000
	ParkStructures.add_launch_pad(_start_node, false)
	var label := Label3D.new()
	label.text = "EDITOR_START"
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.no_depth_test = true
	label.pixel_size = 0.0009
	label.font_size = 40
	label.position.y = 1.2
	_start_node.add_child(label)
	for body in _start_node.find_children("*", "StaticBody3D", true, false):
		body.collision_layer = 0
	set_active(false)


func set_active(active: bool) -> void:
	visible = active
	set_process(active)
	set_process_unhandled_input(active)
	if active:
		_camera.make_current()
	else:
		_dragging = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## keep_steps: the same track again, after a test flight.
func open(new_track: TrackData, new_environment: SimEnvironment, keep_steps := false) -> void:
	track = new_track
	environment = new_environment
	environment.set_default_gates_enabled(false)
	selected = -1
	tool = Tool.SELECT
	dirty = false
	_dragging = false
	if not keep_steps:
		_undo.clear()
		_redo.clear()
	_kept = _get_state()
	_rebuild()
	var start := track.get_start(environment)
	_look = Vector2(deg_to_rad(track.start_heading), -0.5)
	_camera.position = start.origin + start.basis.z * 11.0 + Vector3.UP * (7.0 if environment.is_indoor() else 14.0)
	_apply_look()


func close() -> void:
	set_active(false)
	for n in _nodes:
		n.queue_free()
	_nodes.clear()
	_marker.clear()
	if environment != null:
		environment.set_default_gates_enabled(true)


## A new track for the current map, with the start on the launch pad.
static func blank_track(map: String, env: SimEnvironment) -> TrackData:
	var t := TrackData.new()
	t.map = map
	var spawn := env.get_spawn()
	t.start_position = Vector2(spawn.origin.x, spawn.origin.z)
	t.start_heading = rad_to_deg(spawn.basis.get_euler().y)
	return t


# --- undo ----------------------------------------------------------------------

func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> void:
	_step(_undo, _redo)


func redo() -> void:
	_step(_redo, _undo)


## Gates and start; typing a name is not undone.
func _get_state() -> Dictionary:
	return {"start": track.start_position, "heading": track.start_heading,
		"gates": track.gates.map(func(g: TrackData.Gate) -> Array: return [g.type, g.position, g.heading])}


## Call after a change: what was there before becomes a step, unless nothing is different.
func _keep_change() -> void:
	var state := _get_state()
	if state == _kept:
		return
	_undo.append(_kept)
	if _undo.size() > UNDO_STEPS:
		_undo.pop_front()
	_redo.clear()
	_kept = state
	dirty = true


func _step(from: Array[Dictionary], to: Array[Dictionary]) -> void:
	if from.is_empty() or _dragging:
		return
	to.append(_kept)
	_kept = from.pop_back()
	track.start_position = _kept["start"]
	track.start_heading = _kept["heading"]
	track.gates.clear()
	for values: Array in _kept["gates"]:
		var gate := TrackData.Gate.new()
		gate.type = values[0]
		gate.position = values[1]
		gate.heading = values[2]
		track.gates.append(gate)
	selected = mini(selected, track.gates.size() - 1)
	dirty = true
	_rebuild()


# --- commands ----------------------------------------------------------------

func add_gate(ground: Vector3) -> void:
	var gate := TrackData.Gate.new()
	gate.type = gate_type
	gate.position = Vector3(ground.x, 0, ground.z)
	# Face away from the previous gate, which is nearly always what is wanted.
	var index := selected + 1 if selected >= 0 else track.gates.size()
	var before := Vector3(track.start_position.x, 0, track.start_position.y)
	if index > 0:
		before = track.gates[index - 1].position
	var travel := gate.position - before
	if Vector2(travel.x, travel.z).length() > 0.5:
		gate.heading = snappedf(rad_to_deg(atan2(-travel.x, -travel.z)), ROTATION_STEP)
	track.gates.insert(index, gate)
	selected = index
	_changed_track()


func delete_selected() -> void:
	if selected >= 0:
		track.gates.remove_at(selected)
		selected = mini(selected, track.gates.size() - 1)
		_changed_track()


func rotate_selected(degrees: float) -> void:
	if selected >= 0:
		track.gates[selected].heading = wrapf(track.gates[selected].heading + degrees, -180.0, 180.0)
	else:
		track.start_heading = wrapf(track.start_heading + degrees, -180.0, 180.0)
	_changed_track()


func raise_selected(amount: float) -> void:
	if selected >= 0:
		track.gates[selected].position.y = clampf(track.gates[selected].position.y + amount, 0.0, MAX_HEIGHT)
		_changed_track()


func change_type(type: String) -> void:
	gate_type = type
	if selected >= 0 and tool == Tool.SELECT:
		track.gates[selected].type = type
		_changed_track()


## Moves the selected gate earlier (-1) or later (+1) in the flying order.
func reorder_selected(step: int) -> void:
	var target := selected + step
	if selected < 0 or target < 0 or target >= track.gates.size():
		return
	var gate := track.gates[selected]
	track.gates.remove_at(selected)
	track.gates.insert(target, gate)
	selected = target
	_changed_track()


func select(index: int) -> void:
	selected = index
	_refresh_selection()
	changed.emit()


func set_tool(new_tool: Tool) -> void:
	tool = new_tool
	changed.emit()


func _changed_track() -> void:
	_keep_change()
	_rebuild()


# --- view ----------------------------------------------------------------------

func _rebuild() -> void:
	for n in _nodes:
		n.queue_free()
	_nodes.clear()
	for i in track.gates.size():
		var g := track.gates[i]
		var node := GateBuilder.create(g.type)
		for body in node.find_children("*", "StaticBody3D", true, false):
			body.collision_layer = 0
		# One big box is far easier to click than the thin frame.
		var pick := StaticBody3D.new()
		pick.collision_layer = PICK_LAYER
		pick.collision_mask = 0
		pick.set_meta("gate", i)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		var tall := 7.0 if g.type == "tower" else 4.0
		box.size = Vector3(6.2 if g.type == "start" else 3.8, tall, 0.7)
		shape.shape = box
		shape.position.y = tall * 0.5
		pick.add_child(shape)
		node.add_child(pick)
		var number := Label3D.new()
		number.text = str(i + 1)
		number.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		number.fixed_size = true
		number.no_depth_test = true
		number.pixel_size = 0.0012
		number.font_size = 48
		number.position.y = tall + 0.6
		node.add_child(number)
		node.transform = g.get_transform(environment)
		_holder.add_child(node)
		_nodes.append(node)
	_start_node.transform = track.get_start(environment).translated(Vector3.DOWN * 0.05)
	_draw_path()
	_refresh_selection()
	changed.emit()


func _refresh_selection() -> void:
	if selected >= 0 and selected < track.gates.size():
		_marker.show_gate(track.gates[selected].type, _nodes[selected].transform)
	else:
		_marker.clear()


func _draw_path() -> void:
	var points := PackedVector3Array([track.get_start(environment).origin + Vector3.UP * 0.5])
	for i in track.gates.size():
		points.append(GateZone.get_center(track.gates[i].type, _nodes[i].transform))
	if track.gates.size() > 1:
		points.append(points[1])
	if points.size() < 2:
		_path.mesh = null
		return
	var kit := MeshKit.new()
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var steps := maxi(int(a.distance_to(b) / 1.4), 1)
		for k in steps:   # dashes
			kit.rod(SurfaceLibrary.get_material("paint_white" if i > 0 else "paint_red"),
				a.lerp(b, (k + 0.2) / steps), a.lerp(b, (k + 0.7) / steps), 0.035, 5)
	_path.mesh = kit.build_mesh()
	_path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- mouse and keyboard ------------------------------------------------------------

func _apply_look() -> void:
	_camera.basis = Basis.from_euler(Vector3(_look.y, _look.x, 0))


func _process(delta: float) -> void:
	# While a name is being typed, letters must not move the camera.
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var move := Vector3(
		Input.get_axis(&"key_yaw_left", &"key_yaw_right"), 0,
		Input.get_axis(&"key_throttle_up", &"key_throttle_down"))
	if move == Vector3.ZERO:
		return
	var speed := 30.0 if Input.is_key_pressed(KEY_SHIFT) else 12.0
	_camera.position += _camera.basis * move.normalized() * speed * delta
	var limit: float = environment.data.get("ceiling_m", 100.0) - 4.0
	_camera.position.y = clampf(_camera.position.y,
		environment.get_ground_height(_camera.position.x, _camera.position.z) + 0.6, minf(limit, 90.0))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				click(event.position)
			else:
				release()
	elif event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_look.x -= event.relative.x * 0.003
			_look.y = clampf(_look.y - event.relative.y * 0.003, -1.5, 1.5)
			_apply_look()
		elif _dragging and selected >= 0:
			_drag_to(event.position)
	elif event is InputEventKey and event.pressed:
		if event.is_command_or_control_pressed():
			match event.physical_keycode:
				KEY_Z: redo() if event.shift_pressed else undo()
				KEY_Y: redo()
				_: return
		else:
			match event.physical_keycode:
				KEY_Q: rotate_selected(ROTATION_STEP)
				KEY_E: rotate_selected(-ROTATION_STEP)
				KEY_R: raise_selected(HEIGHT_STEP)
				KEY_F: raise_selected(-HEIGHT_STEP)
				KEY_DELETE, KEY_BACKSPACE: delete_selected()
				_: return
		get_viewport().set_input_as_handled()


func click(screen: Vector2) -> void:
	if tool == Tool.SELECT:
		var hit := _raycast(screen, PICK_LAYER)
		select(hit["collider"].get_meta("gate") if not hit.is_empty() else -1)
		_dragging = selected >= 0
		return
	var ground := _raycast(screen, GROUND_LAYER)
	if ground.is_empty() or not environment.is_inside_bounds(ground["position"]):
		return
	var p: Vector3 = ground["position"]
	if tool == Tool.PLACE_GATE:
		add_gate(p)
	else:
		track.start_position = Vector2(p.x, p.z)
		_changed_track()


## The whole drag is one step.
func release() -> void:
	if _dragging:
		_dragging = false
		_keep_change()
		changed.emit()


func _drag_to(screen: Vector2) -> void:
	var ground := _raycast(screen, GROUND_LAYER)
	if ground.is_empty() or not environment.is_inside_bounds(ground["position"]):
		return
	var gate := track.gates[selected]
	gate.position = Vector3(ground["position"].x, gate.position.y, ground["position"].z)
	_nodes[selected].transform = gate.get_transform(environment)
	dirty = true
	_draw_path()
	_refresh_selection()


func _raycast(screen: Vector2, mask: int) -> Dictionary:
	var from := _camera.project_ray_origin(screen)
	var query := PhysicsRayQueryParameters3D.create(from, from + _camera.project_ray_normal(screen) * 600.0, mask)
	return get_world_3d().direct_space_state.intersect_ray(query)
