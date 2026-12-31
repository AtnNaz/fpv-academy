extends TestSuite
## The two versions of the school: same course, gates, collision and trees; the detailed
## one loads its own files only when it opens and leaves nothing behind.

const FOLDERS: Array[String] = ["res://assets/models/cosb_ultra/", "res://assets/textures/cosb_ultra/", "res://shaders/ultra/"]


func run() -> void:
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)

	manager.load_map("cosb")
	await _ticks(6)
	_check("the usual school loads nothing of the detailed one", _cached().is_empty(), ", ".join(_cached()))
	var usual := _describe(manager.current)
	var usual_looks := _looks(manager.current)
	_check("the usual school keeps its own script and models", not manager.current is CosbUltraEnvironment and usual["shapes"].size() > 300, str(usual["shapes"].size()))

	manager.load_map("cosb_ultra")
	await _ticks(6)
	var ultra := _describe(manager.current)
	_check("the detailed school opens", manager.current is CosbUltraEnvironment and manager.current_id == "cosb_ultra")
	for file: String in ["light_sky.webp", "yard_sun.webp", "paver_c.webp", "granite_n.webp", "cladding.gdshader", "pane.gdshader", "yard.gdshader", "blades.gdshader"]:
		_check("loaded now: " + file, file in _cached())
	for key: String in usual:
		_check("both versions share: " + key, usual[key] == ultra[key], _difference(usual[key], ultra[key]))
	_check("no replacement material stays set", SurfaceLibrary.replacements.is_empty())
	_check("the shared stores hold no detailed material", _strangers().is_empty(), ", ".join(_strangers()))
	var env := manager.current as CosbUltraEnvironment
	_check("the baked light is there", env._lit.size() > 20 and env._lit.all(func(m: ShaderMaterial) -> bool: return m.shader != null))
	for id: String in ["clear", "overcast", "sunset", "mist", "night", "clear"]:
		env.apply_weather(id)
		var night: float = env._panes[0].get_shader_parameter("night")
		_check("light and windows follow the weather: " + id, env._lit[0].get_shader_parameter("sky_color") is Vector3 and night == (1.0 if id == "night" else 0.0))
	env = null

	manager.load_map("cosb")
	await _ticks(6)
	_check("back on the usual school the detailed files are gone", _cached().is_empty(), ", ".join(_cached()))
	_check("and it looks as before", _looks(manager.current) == usual_looks)
	_check("and is built as before", _describe(manager.current) == usual)

	_tracks()
	var times: Array[float] = []
	for map: String in ["cosb", "cosb_ultra"]:
		times.append(await _fly_lap(manager, map))
	_check("a lap takes the same time on both", absf(times[0] - times[1]) < 0.05, "%.3f s / %.3f s" % times)
	manager.queue_free()


## A whole race of the computer rival. Returns its time from the start to the finish.
func _fly_lap(manager: EnvironmentManager, map: String) -> float:
	var track: TrackData = TrackData.list_all().filter(func(t: TrackData) -> bool: return t.id == "cosb_lap")[0]
	manager.load_map(map)
	var drone := await _spawn(500.0)
	var controller := DroneController.new()
	controller.drone = drone
	add_child(controller)
	var race := RaceManager.new()
	add_child(race)
	race.setup(drone, controller)
	race.start(track, manager.current, 1, 1)
	var crashes := [0]
	race.opponent.drone.crashed.connect(func() -> void: crashes[0] += 1)
	var ticks := 0
	while not race.opponent.finished and ticks < 240 * 110:
		drone.set_sticks(0, 0, 0, 0)
		await _ticks(1)
		ticks += 1
	_check("a rival completes the race on " + map, race.opponent.finished and crashes[0] == 0, "%d gates, %d crashes" % [race.opponent.gates_passed, crashes[0]])
	race.stop()
	race.queue_free()
	controller.queue_free()
	return ticks * TICK - 3.0


func _tracks() -> void:
	SettingsManager.set_value("map", "cosb_ultra")
	_check("the chosen version is used for its tracks", EnvironmentManager.get_chosen_version("cosb") == "cosb_ultra")
	_check("other maps are not affected", EnvironmentManager.get_chosen_version("park") == "park")
	var menu := RaceMenu.new()
	add_child(menu)
	menu.open()
	var laps := menu._tracks.filter(func(t: TrackData) -> bool: return t.id == "cosb_lap")
	_check("a race from the menu stays on the chosen version", laps.size() == 1 and laps[0].map == "cosb_ultra")
	var saved: Dictionary = laps[0].to_dict()
	_check("tracks are stored for both versions", saved["map"] == "cosb")
	SettingsManager.set_value("map", "cosb")
	menu.open()
	_check("and on the usual one if that is chosen", menu._tracks.filter(func(t: TrackData) -> bool: return t.id == "cosb_lap")[0].map == "cosb")
	menu.queue_free()
	var names := [tr(EnvironmentManager.get_map_name("cosb")), tr(EnvironmentManager.get_map_name("cosb_ultra"))]
	_check("both have a name of their own", names[0] != names[1] and not names[1].begins_with("MAP_"), str(names))
	_check("and a picture", ResourceLoader.exists("res://assets/textures/maps/cosb_ultra.jpg"))


static func _cached() -> PackedStringArray:
	var found := PackedStringArray()
	for folder in FOLDERS:
		for file in ResourceLoader.list_directory(folder):
			if ResourceLoader.has_cached(folder + file):
				found.append(file)
	return found


## Everything that decides how a flight goes.
func _describe(env: SimEnvironment) -> Dictionary:
	var shapes: Array[String] = []
	for node: CollisionShape3D in env.find_children("*", "CollisionShape3D", true, false):
		if _moves(node):
			continue           # the traffic on the road is somewhere else every time
		var t := node.global_transform
		var text := "%s %v %v %v" % [node.shape.get_class(), t.origin.snappedf(0.001), t.basis.x.snappedf(0.001), t.basis.y.snappedf(0.001)]
		if node.shape is BoxShape3D: text += str(node.shape.size.snappedf(0.001))
		elif node.shape is CylinderShape3D: text += "%.3f %.3f" % [node.shape.radius, node.shape.height]
		elif node.shape is ConcavePolygonShape3D: text += str(hash(node.shape.get_faces()))
		elif node.shape is HeightMapShape3D: text += str(hash(node.shape.map_data))
		shapes.append(text)
	shapes.sort()
	var gates: Array = env.default_gates.get_children().map(func(g: Node3D) -> Transform3D: return g.transform)
	var heights: Array = []
	for i in 400:
		heights.append(env.get_ground_height((i % 20) * 18.0 - 171.0, (i / 20) * 18.0 - 171.0))
	return {"collision": shapes.size(), "shapes": shapes, "gates": gates, "start": env.get_spawn(), "ground": heights,
		"bounds": [env.data["bounds_radius_m"], env.data["ceiling_m"]], "trees": env.vegetation._taken.size()}


static func _moves(node: Node) -> bool:
	while node != null and not node is SimEnvironment:
		if node is Mover:
			return true
		node = node.get_parent()
	return false


## Mesh and material of everything drawn that comes from a shared store.
static func _looks(env: SimEnvironment) -> Array:
	var list: Array = []
	for node: MultiMeshInstance3D in env.find_children("*", "MultiMeshInstance3D", true, false):
		if node.multimesh.mesh == null:
			continue
		var text := "%d %d" % [node.multimesh.instance_count, node.multimesh.mesh.get_surface_count()]
		for i in node.multimesh.mesh.get_surface_count():
			var m := node.multimesh.mesh.surface_get_material(i)
			text += " " + (str(m.shader.resource_path, m.get_shader_parameter("color_a")) if m is ShaderMaterial else str(m != null))
		list.append(text)
	list.sort()
	return list


## Materials of the detailed school in the stores that all maps share.
static func _strangers() -> PackedStringArray:
	var found := PackedStringArray()
	for key: String in SurfaceLibrary._materials:
		var m: Material = SurfaceLibrary._materials[key]
		if m is ShaderMaterial and m.shader.resource_path.begins_with("res://shaders/ultra"):
			found.append(key)
	for key: Array in PropBatch._painted:
		var mesh: Mesh = PropBatch._painted[key]
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i)
			if m is ShaderMaterial and m.shader.resource_path.begins_with("res://shaders/ultra"):
				found.append(key[0])
	return found


static func _difference(a: Variant, b: Variant) -> String:
	if not a is Array:
		return "%s / %s" % [a, b]
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return "%d: %s / %s" % [i, a[i], b[i]]
	return "%d / %d" % [a.size(), b.size()]
