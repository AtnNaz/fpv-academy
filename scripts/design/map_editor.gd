class_name MapEditor
extends Node3D
## Designing a map in the 3D world: placing and changing objects, sculpting and
## painting the ground. The panel (map_editor_panel.gd) sends commands here and
## listens to `changed`.
##
## Mouse: left = place, select, drag or paint; right (hold) = look around;
## wheel = size of the object or the brush.
## Keys: WASD move, Shift faster, Q/E rotate, R/F raise or lower, Delete remove,
## Ctrl+Z undo, Ctrl+Y redo, Ctrl+D duplicate.

signal changed                 # selection, tool or design
signal status(text: String)

enum Tool { SELECT, PLACE, BRUSH, SPAWN }

const GROUND_LAYER := 1
const SHAPE_LAYER := 8         # real shapes of the placed objects
const BOX_LAYER := 64          # a box around each, for thin ones
const ROTATION_STEP := 15.0
const UNDO_STEPS := 60
const STROKES_PER_SECOND := 12.0

var design := {}
var environment: SimEnvironment
var manager: EnvironmentManager
var dirty := false

var tool := Tool.SELECT
var selected := -1
var place_type := "gate_square"
var place_color := ""
var snap := false
var brush := "raise"
var brush_radius := 14.0
var brush_strength := 0.5

var _camera := Camera3D.new()
var _look := Vector2.ZERO            # yaw, pitch
var _holder := Node3D.new()
var _nodes: Array[Node3D] = []
var _ghost: Node3D
var _ghost_object := {}
var _marker := MeshInstance3D.new()
var _brush_ring := MeshInstance3D.new()
var _dragging := false
var _painting := false
var _paint_wait := 0.0
var _paint_level := 0.0
var _new_strokes := []
var _before := {}                    # state before the change in progress
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _plants_due := 0.0
var _land_due := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for node: Node in [_camera, _holder, _marker, _brush_ring]:
		add_child(node)
	_camera.fov = 65
	_camera.far = 3000
	var line := StandardMaterial3D.new()
	line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line.albedo_color = Color(1.0, 0.22, 0.16)
	line.no_depth_test = true
	line.vertex_color_use_as_albedo = false
	for m: MeshInstance3D in [_marker, _brush_ring]:
		m.material_override = line
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_active(false)


func set_active(active: bool) -> void:
	visible = active
	set_process(active)
	set_process_unhandled_input(active)
	if active:
		_camera.make_current()
	else:
		_dragging = false
		_painting = false
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open(new_design: Dictionary, new_manager: EnvironmentManager) -> void:
	design = new_design
	manager = new_manager
	selected = -1
	tool = Tool.SELECT
	dirty = false
	_undo.clear()
	_redo.clear()
	_clear_ghost()
	rebuild_land()
	var spawn := environment.get_spawn()
	_look = Vector2(spawn.basis.get_euler().y, -0.42)
	_camera.position = spawn.origin + spawn.basis.z * 26.0 + Vector3.UP * 20.0
	_apply_look()


func close() -> void:
	set_active(false)
	_clear_ghost()
	_clear_nodes()
	_marker.hide()
	_brush_ring.hide()
	# The next flight has to load the finished map.
	if manager != null:
		manager.current_id = ""


## The whole map from the design. Takes about half a second.
func rebuild_land() -> void:
	_land_due = 0.0
	_plants_due = 0.0
	manager.load_data(design["id"], MapDesign.to_environment(design, true))
	environment = manager.current
	_show_objects()


func _clear_nodes() -> void:
	for n in _nodes:
		n.queue_free()
	_nodes.clear()


func _show_objects() -> void:
	_clear_nodes()
	for o: Dictionary in design["objects"]:
		_nodes.append(_create_node(o))
	selected = mini(selected, _nodes.size() - 1)
	_show_selection()
	changed.emit()


func _create_node(o: Dictionary) -> Node3D:
	var node := ObjectCatalog.create_node(o, SHAPE_LAYER)
	for body: StaticBody3D in node.find_children("*", "StaticBody3D", true, false):
		body.collision_mask = 0
	var box := _get_bounds(node)
	var pick := StaticBody3D.new()
	pick.collision_layer = BOX_LAYER
	pick.collision_mask = 0
	var shape := CollisionShape3D.new()
	var form := BoxShape3D.new()
	form.size = box.size.max(Vector3.ONE * 0.6)
	shape.shape = form
	shape.position = box.get_center()
	pick.add_child(shape)
	node.add_child(pick)
	_holder.add_child(node)
	node.transform = ObjectCatalog.get_transform(o, environment)
	return node


static func _get_bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var part := m.transform * m.mesh.get_aabb()
		box = part if first else box.merge(part)
		first = false
	return box


# --- undo ---------------------------------------------------------------------------

func _get_state() -> Dictionary:
	return design.duplicate(true)


## Call before a change; the state is kept for undo.
func _begin_change() -> void:
	_undo.append(_get_state())
	if _undo.size() > UNDO_STEPS:
		_undo.pop_front()
	_redo.clear()
	dirty = true


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> void:
	_step(_undo, _redo)


func redo() -> void:
	_step(_redo, _undo)


func _step(from: Array[Dictionary], to: Array[Dictionary]) -> void:
	if from.is_empty() or _painting or _dragging:
		return
	to.append(_get_state())
	var state: Dictionary = from.pop_back()
	var same_land := true
	for key: String in state:
		if not key in ["objects", "name"] and state[key] != design[key]:
			same_land = false
	var title: String = design["name"]   # typing a name is not undone
	design = state
	design["name"] = title
	dirty = true
	selected = -1
	if same_land:
		_show_objects()
		_plants_due = 0.25
	else:
		rebuild_land()


# --- commands -------------------------------------------------------------------------

func set_tool(new_tool: Tool) -> void:
	tool = new_tool
	if tool != Tool.SELECT:
		selected = -1
	_clear_ghost()
	_show_selection()
	changed.emit()


func choose_type(type: String) -> void:
	place_type = type
	var colors := ObjectCatalog.get_colors(type)
	place_color = "" if colors.is_empty() else (place_color if place_color in colors else colors[0])
	set_tool(Tool.PLACE)


func choose_brush(id: String) -> void:
	brush = id
	set_tool(Tool.BRUSH)


func select(index: int) -> void:
	if index >= 0 and tool != Tool.SELECT:
		tool = Tool.SELECT
		_clear_ghost()
	selected = index if index >= 0 and index < _nodes.size() else -1
	_show_selection()
	changed.emit()


func get_selected() -> Dictionary:
	return design["objects"][selected] if selected >= 0 else {}


## at: point on the ground or on top of another object.
func place(at: Vector3) -> void:
	if design["objects"].size() >= MapDesign.MAX_OBJECTS:
		status.emit(tr("MAPEDIT_FULL_OBJECTS") % MapDesign.MAX_OBJECTS)
		return
	_begin_change()
	var o := _ghost_object.duplicate(true) if _ghost_object.get("type", "") == place_type else _new_object()
	_put(o, at)
	if ObjectCatalog.wants_level_ground(place_type) and o["y"] < 0.05:
		_level_ground(o)
	design["objects"].append(o)
	_nodes.append(_create_node(o))
	_plants_due = 0.35
	changed.emit()


func _new_object() -> Dictionary:
	var o := ObjectCatalog.create(place_type)
	if place_color != "":
		o["color"] = place_color
	return o


func _put(o: Dictionary, at: Vector3) -> void:
	var step := 1.0 if snap else 0.01
	o["x"] = clampf(snappedf(at.x, step), -MapDesign.RADIUS, MapDesign.RADIUS)
	o["z"] = clampf(snappedf(at.z, step), -MapDesign.RADIUS, MapDesign.RADIUS)
	var above := at.y - environment.get_ground_height(at.x, at.z)
	o["y"] = snappedf(above, 0.01) if above > 0.08 else 0.0


## Flat ground under a building, unless it is flat already.
func _level_ground(o: Dictionary) -> void:
	var radius := ObjectCatalog.get_radius(o)
	var level := environment.get_ground_height(o["x"], o["z"])
	var uneven := 0.0
	for i in 8:
		var p := Vector2(o["x"], o["z"]) + Vector2.from_angle(TAU * i / 8.0) * radius
		uneven = maxf(uneven, absf(environment.get_ground_height(p.x, p.y) - level))
	if uneven < 0.15 or design["strokes"].size() >= MapDesign.MAX_STROKES or environment.data.has("water_level") and level <= environment.data["water_level"]:
		return
	# The brush is flat over the inner two thirds.
	var stroke := ["flat", o["x"], o["z"], snappedf(clampf(radius * 1.7, 4.0, 60.0), 0.01), snappedf(level, 0.01)]
	design["strokes"].append(stroke)
	_terrain().apply_stroke(stroke)
	_terrain().finish_strokes([stroke])
	_settle_objects()


func delete_selected() -> void:
	if selected < 0:
		return
	_begin_change()
	design["objects"].remove_at(selected)
	_nodes[selected].queue_free()
	_nodes.remove_at(selected)
	_plants_due = 0.35
	select(-1)


func duplicate_selected() -> void:
	if selected < 0 or design["objects"].size() >= MapDesign.MAX_OBJECTS:
		return
	_begin_change()
	var o: Dictionary = get_selected().duplicate(true)
	var aside := Vector2.from_angle(-deg_to_rad(o["yaw"])) * (ObjectCatalog.get_radius(o) * 1.5 + 0.5)
	o["x"] = clampf(snappedf(o["x"] + aside.x, 0.01), -MapDesign.RADIUS, MapDesign.RADIUS)
	o["z"] = clampf(snappedf(o["z"] + aside.y, 0.01), -MapDesign.RADIUS, MapDesign.RADIUS)
	design["objects"].append(o)
	_nodes.append(_create_node(o))
	_plants_due = 0.35
	select(_nodes.size() - 1)


## Works on the selected object, or on the one about to be placed.
func rotate_by(degrees: float) -> void:
	if tool == Tool.PLACE and not _ghost_object.is_empty():
		_ghost_object["yaw"] = wrapf(_ghost_object["yaw"] + degrees, -180, 180)
	elif tool == Tool.SPAWN:
		_begin_change()
		design["spawn"]["yaw"] = wrapf(design["spawn"]["yaw"] + degrees, -180, 180)
		_land_due = 0.4
		changed.emit()
	elif selected >= 0:
		edit_selected({"yaw": wrapf(get_selected()["yaw"] + degrees, -180, 180)})


func raise_by(metres: float) -> void:
	if selected >= 0:
		edit_selected({"y": clampf(get_selected()["y"] + metres, MapDesign.HEIGHT[0], MapDesign.HEIGHT[1])})


func scale_by(factor: float) -> void:
	var o := _ghost_object if tool == Tool.PLACE else get_selected()
	if o.is_empty():
		return
	var values := {}
	if o.has("size"):
		values["size"] = (o["size"] as Array).map(func(v: float) -> float:
			return clampf(snappedf(v * factor, 0.01), MapDesign.BLOCK_SIZE[0], MapDesign.BLOCK_SIZE[1]))
	elif not ObjectCatalog.GATES.has(o["type"]):
		values["scale"] = clampf(snappedf(o["scale"] * factor, 0.01), MapDesign.SCALE[0], MapDesign.SCALE[1])
	else:
		return
	if tool == Tool.PLACE:
		_ghost_object.merge(values, true)
		_show_ghost()
	else:
		edit_selected(values)


## merged: part of one longer change, for example of a slider being moved.
func edit_selected(values: Dictionary, merged := false) -> void:
	if selected < 0:
		return
	if not merged:
		_begin_change()
	get_selected().merge(values, true)
	if values.has("size") or values.has("color"):
		_nodes[selected].queue_free()
		_nodes[selected] = _create_node(get_selected())
	else:
		_nodes[selected].transform = ObjectCatalog.get_transform(get_selected(), environment)
	_plants_due = 0.5
	_show_selection()
	changed.emit()


## Theme, relief, water and the like. The land is rebuilt a moment later, so a
## slider can be moved without waiting.
func edit_land(values: Dictionary) -> void:
	if _land_due <= 0.0:
		_begin_change()
	design.merge(values, true)
	_land_due = 0.45


# --- ground ------------------------------------------------------------------------------

func _terrain() -> OutdoorTerrain:
	return (environment as CustomEnvironment).terrain


## One dab of the current brush. strength follows the brush: metres, a level or a share.
func paint(at: Vector3) -> void:
	if design["strokes"].size() >= MapDesign.MAX_STROKES:
		status.emit(tr("MAPEDIT_FULL_STROKES"))
		return
	var strength := 0.0
	match brush:
		"raise", "lower": strength = lerpf(0.06, 0.9, brush_strength) * clampf(brush_radius / 14.0, 0.5, 2.0)
		"flat": strength = _paint_level
		"smooth": strength = lerpf(0.3, 1.0, brush_strength)
	var stroke := [brush, snappedf(at.x, 0.01), snappedf(at.z, 0.01), snappedf(brush_radius, 0.01), snappedf(strength, 0.01)]
	design["strokes"].append(stroke)
	_new_strokes.append(stroke)
	_terrain().apply_stroke(stroke)


func begin_paint(at: Vector3) -> void:
	_begin_change()
	_painting = true
	_paint_wait = 0.0
	_new_strokes = []
	_paint_level = environment.get_ground_height(at.x, at.z)


func end_paint() -> void:
	if not _painting:
		return
	_painting = false
	_terrain().finish_strokes(_new_strokes)
	_settle_objects()
	_plants_due = 0.25
	changed.emit()


## Objects follow the ground they stand on.
func _settle_objects() -> void:
	for i in _nodes.size():
		_nodes[i].transform = ObjectCatalog.get_transform(design["objects"][i], environment)
	_show_selection()


func set_spawn(at: Vector3) -> void:
	_begin_change()
	design["spawn"]["x"] = snappedf(clampf(at.x, -200, 200), 0.01)
	design["spawn"]["z"] = snappedf(clampf(at.z, -200, 200), 0.01)
	rebuild_land()


# --- view -----------------------------------------------------------------------------------

func _apply_look() -> void:
	_camera.basis = Basis.from_euler(Vector3(_look.y, _look.x, 0))


func _show_selection() -> void:
	_marker.visible = selected >= 0
	if selected < 0:
		return
	var box := _get_bounds(_nodes[selected]).grow(0.12)
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in 8:
		for axis in 3:
			var j := i ^ (1 << axis)
			if j > i:
				mesh.surface_add_vertex(box.get_endpoint(i))
				mesh.surface_add_vertex(box.get_endpoint(j))
	mesh.surface_end()
	# get_endpoint counts z first, but the edges are the same whatever the order.
	_marker.mesh = mesh
	_marker.global_transform = _nodes[selected].global_transform


func _show_ghost() -> void:
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	if _ghost_object.get("type", "") != place_type:
		_ghost_object = _new_object()
	elif place_color != "":
		_ghost_object["color"] = place_color
	_ghost = ObjectCatalog.create_node(_ghost_object, 0)
	for m: GeometryInstance3D in _ghost.find_children("*", "GeometryInstance3D", true, false):
		m.transparency = 0.45
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)


func _clear_ghost() -> void:
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	_ghost_object = {}


func refresh_ghost() -> void:
	if tool == Tool.PLACE:
		_show_ghost()


func _show_brush(at: Vector3) -> void:
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in 65:
		var p := Vector2(at.x, at.z) + Vector2.from_angle(TAU * i / 64.0) * (brush_radius if tool == Tool.BRUSH else 1.6)
		mesh.surface_add_vertex(Vector3(p.x, environment.get_ground_height(p.x, p.y) + 0.12, p.y))
	mesh.surface_end()
	_brush_ring.mesh = mesh


func _process(delta: float) -> void:
	if _land_due > 0.0:
		_land_due -= delta
		if _land_due <= 0.0:
			rebuild_land()
	if _plants_due > 0.0 and not _painting and not _dragging:
		_plants_due -= delta
		if _plants_due <= 0.0:
			(environment as CustomEnvironment).rebuild_vegetation(design, SettingsManager.get_value("graphics_quality"))
	_move_camera(delta)
	var over_panel := get_viewport().gui_get_hovered_control() != null
	var looking := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var hit := {} if over_panel or looking else _find_place(get_viewport().get_mouse_position())
	_brush_ring.visible = tool in [Tool.BRUSH, Tool.SPAWN] and not hit.is_empty()
	if _brush_ring.visible:
		_show_brush(hit["position"])
	if tool == Tool.PLACE:
		if _ghost == null:
			_show_ghost()
		_ghost.visible = not hit.is_empty()
		if _ghost.visible:
			_put(_ghost_object, hit["position"])
			_ghost.transform = ObjectCatalog.get_transform(_ghost_object, environment)
	if _painting:
		_paint_wait -= delta
		if not hit.is_empty() and _paint_wait <= 0.0 and _is_far_enough(hit["position"]):
			_paint_wait = 1.0 / STROKES_PER_SECOND
			paint(hit["position"])


## Raising goes on while the button is held; paint needs only one dab per place.
func _is_far_enough(at: Vector3) -> bool:
	if _new_strokes.is_empty() or brush in ["raise", "lower", "smooth"]:
		return true
	var last: Array = _new_strokes[-1]
	return Vector2(last[1], last[2]).distance_to(Vector2(at.x, at.z)) > brush_radius * 0.3


func _move_camera(delta: float) -> void:
	# While a name is being typed, letters must not move the camera.
	if get_viewport().gui_get_focus_owner() is LineEdit or Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META):
		return
	var move := Vector3(
		Input.get_axis(&"key_yaw_left", &"key_yaw_right"), 0,
		Input.get_axis(&"key_throttle_up", &"key_throttle_down"))
	if move == Vector3.ZERO:
		return
	_camera.position += _camera.basis * move.normalized() * (60.0 if Input.is_key_pressed(KEY_SHIFT) else 20.0) * delta
	_camera.position.x = clampf(_camera.position.x, -250, 250)
	_camera.position.z = clampf(_camera.position.z, -250, 250)
	_camera.position.y = clampf(_camera.position.y,
		environment.get_ground_height(_camera.position.x, _camera.position.z) + 0.8, 160.0)


# --- mouse and keyboard ------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_RIGHT:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					click(event.position)
				else:
					release()
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					_wheel(1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)
	elif event is InputEventMouseMotion:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_look.x -= event.relative.x * 0.003
			_look.y = clampf(_look.y - event.relative.y * 0.003, -1.5, 1.5)
			_apply_look()
		elif _dragging:
			_drag_to(event.position)
	elif event is InputEventKey and event.pressed:
		if event.is_command_or_control_pressed():
			match event.physical_keycode:
				KEY_Z: redo() if event.shift_pressed else undo()
				KEY_Y: redo()
				KEY_D: duplicate_selected()
				_: return
		else:
			match event.physical_keycode:
				KEY_Q: rotate_by(ROTATION_STEP)
				KEY_E: rotate_by(-ROTATION_STEP)
				KEY_R: raise_by(1.0 if event.shift_pressed else 0.25)
				KEY_F: raise_by(-1.0 if event.shift_pressed else -0.25)
				KEY_DELETE, KEY_BACKSPACE: delete_selected()
				KEY_ESCAPE:
					if tool == Tool.SELECT and selected < 0:
						return
					set_tool(Tool.SELECT)
				_: return
		get_viewport().set_input_as_handled()


func _wheel(direction: float) -> void:
	if tool == Tool.BRUSH:
		brush_radius = clampf(brush_radius * (1.0 + 0.12 * direction), 1.0, 50.0)
		changed.emit()
	elif tool == Tool.PLACE or selected >= 0:
		scale_by(1.0 + 0.08 * direction)
	else:
		_camera.position -= _camera.basis.z * direction * 4.0


func click(screen: Vector2) -> void:
	if tool == Tool.SELECT:
		select(_pick(screen))
		if selected >= 0:
			_dragging = true
			_before = _get_state()
		return
	var hit := _find_place(screen)
	if hit.is_empty():
		return
	match tool:
		Tool.PLACE: place(hit["position"])
		Tool.SPAWN: set_spawn(hit["position"])
		Tool.BRUSH: begin_paint(hit["position"])


func release() -> void:
	end_paint()
	if _dragging:
		_dragging = false
		if _before["objects"] != design["objects"]:
			_undo.append(_before)
			_redo.clear()
			dirty = true
			_plants_due = 0.35
		changed.emit()


func _pick(screen: Vector2) -> int:
	for layer: int in [SHAPE_LAYER, BOX_LAYER]:
		var hit := _raycast(screen, layer | GROUND_LAYER if layer == SHAPE_LAYER else layer)
		if not hit.is_empty():
			for i in _nodes.size():
				if _nodes[i].is_ancestor_of(hit["collider"]):
					return i
	return -1


## Ground under the mouse, or the top of another object, so things can be stacked.
func _find_place(screen: Vector2) -> Dictionary:
	var hit := _raycast(screen, GROUND_LAYER | SHAPE_LAYER if tool in [Tool.PLACE, Tool.SELECT] else GROUND_LAYER)
	if not hit.is_empty() and hit["normal"].y < 0.6 and hit["collider"].collision_layer == SHAPE_LAYER:
		hit = _raycast(screen, GROUND_LAYER)
	if hit.is_empty() or Vector2(hit["position"].x, hit["position"].z).length() > MapDesign.RADIUS:
		return {}
	if environment.data.has("water_level"):
		hit["position"].y = maxf(hit["position"].y, environment.data["water_level"])
	return hit


func _drag_to(screen: Vector2) -> void:
	var hit := _find_place(screen)
	if selected < 0 or hit.is_empty():
		return
	var o := get_selected()
	var height: float = o["y"]
	_put(o, hit["position"])
	# A raised object keeps its height while it is moved over the ground.
	if o["y"] == 0.0:
		o["y"] = height
	_nodes[selected].transform = ObjectCatalog.get_transform(o, environment)
	_show_selection()


func _raycast(screen: Vector2, mask: int) -> Dictionary:
	var from := _camera.project_ray_origin(screen)
	var query := PhysicsRayQueryParameters3D.create(from, from + _camera.project_ray_normal(screen) * 700.0, mask)
	if _dragging and selected >= 0:
		var own: Array[RID] = []
		for body: StaticBody3D in _nodes[selected].find_children("*", "StaticBody3D", true, false):
			own.append(body.get_rid())
		query.exclude = own
	return get_world_3d().direct_space_state.intersect_ray(query)


## A picture for the map lists, taken from above the start.
func save_picture(path: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var view := SubViewport.new()
	view.size = Vector2i(1440, 900)   # drawn larger and reduced, for clean edges
	view.world_3d = get_viewport().world_3d
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.fov = 58
	camera.far = 3000
	var spawn := environment.get_spawn()
	camera.look_at_from_position(spawn.origin + spawn.basis * Vector3(16, 26, 44), spawn.origin + spawn.basis * Vector3(0, 0, -26))
	camera.make_current()
	var hidden: Array[Node3D] = [_marker, _brush_ring]
	if _ghost != null:
		hidden.append(_ghost)
	for n in hidden:
		n.hide()
	for i in 3:
		await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	image.resize(576, 360, Image.INTERPOLATE_LANCZOS)
	image.save_jpg(path, 0.88)
	view.queue_free()
	_show_selection()
