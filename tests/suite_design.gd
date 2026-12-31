extends TestSuite
## The user's own drones and maps: parts to physics, files, editor commands.


func run() -> void:
	if _wants("parts"):
		_parts()
		_drone_files()
	for part in 3:
		if _wants("%d/3" % (part + 1)):
			await _designs_fly(part)
	if _wants("maps"):
		_catalog()
		_map_files()
		await _templates()
		await _editor()
		await _flying_on_a_design()


## "part=maps" limits the run to one part.
func _wants(part: String) -> bool:
	return "part=" + part in arguments or not Array(arguments).any(func(a: String) -> bool: return a.begins_with("part="))


# --- drones ------------------------------------------------------------------------

func _parts() -> void:
	for frame: String in DroneDesign.get_frames():
		var base := DroneDesign.get_base(frame)
		if DroneLibrary.get_preset(base)["tuning"]["frame"] != frame:
			continue
		# The suggested parts must give back the built-in drone.
		var usual := DroneLibrary.build(base, DroneLibrary.get_preset(base)["tuning"])
		var design := DroneDesign.create("T", frame)
		var own := _build(design)
		_check("%s: suggested parts match the %s (%s, %d KV)" % [frame, base, design["motor"], design["kv"]],
			absf(own.motor_max_thrust / usual.motor_max_thrust - 1.0) < 0.03 and absf(own.mass / usual.mass - 1.0) < 0.03
			and absf(own.pid_roll.p / usual.pid_roll.p - 1.0) < 0.06,
			"thrust %.2f/%.2f N, mass %.0f/%.0f g" % [own.motor_max_thrust, usual.motor_max_thrust, own.mass * 1000, usual.mass * 1000])
	var d := DroneDesign.create("T", "freestyle_x")
	var c := _build(d)
	var with := func(key: String, value: Variant) -> DroneConfig:
		var changed := d.duplicate(true)
		changed[key] = value
		return _build(DroneDesign.sanitize(changed))
	_check("higher KV: more thrust and speed", with.call("kv", 1500).motor_max_thrust < c.motor_max_thrust and with.call("kv", 1500).motor_max_rps < c.motor_max_rps)
	_check("bigger frame: bigger propeller, more thrust and weight", with.call("size", 1.2).motor_max_thrust > c.motor_max_thrust
		and with.call("size", 1.2).mass > c.mass and with.call("size", 1.2).arm_length > c.arm_length)
	_check("equipment adds weight and drag", with.call("equipment", ["action_cam", "gps"]).mass > c.mass + 0.07
		and with.call("equipment", ["parcel"]).drag_area.z > c.drag_area.z)
	var small := d.duplicate(true)
	small["motor"] = "1103"
	small["kv"] = 6000
	small = DroneDesign.sanitize(small)
	_check("a motor that is too small is reported and gives less thrust", DroneDesign.get_powertrain(small)["load"] > 1.0
		and _build(small).motor_max_thrust < c.motor_max_thrust * 0.5
		and "DESIGN_WARN_MOTOR" in DroneDesign.get_warnings(small, DroneLibrary.estimate(_build(small))))
	var heavy := DroneDesign.create("T", "micro_ducted")
	heavy["equipment"] = ["parcel"]
	_check("a drone that cannot lift itself is reported", "DESIGN_WARN_NO_LIFT" in DroneDesign.get_warnings(heavy, DroneLibrary.estimate(_build(heavy))))


## Config of a design that is not stored.
func _build(design: Dictionary) -> DroneConfig:
	DroneLibrary._presets["own_test"] = DroneDesign.make_preset(design)
	var config := DroneLibrary.build("own_test")
	DroneLibrary.forget("own_test")
	return config


func _drone_files() -> void:
	var d := DroneDesign.create("  Şimşek ğüİ ", "race_x")
	_check("design saves", DroneDesign.save_design(d) and DroneLibrary.has(d["id"]) and d["id"] in DroneLibrary.get_all())
	_check("design loads unchanged", JSON.stringify(DroneDesign.load_design(d["id"])) == JSON.stringify(d), JSON.stringify(DroneDesign.load_design(d["id"])))
	_check("its own name is shown", DroneLibrary.get_preset(d["id"])["name_key"] == "Şimşek ğüİ")
	DroneLibrary.get_tuning(d["id"])["rate_roll"] = 910.0
	DroneLibrary.save_tuning(d["id"])
	DroneLibrary.forget(d["id"])
	_near("workshop changes of a design are kept", DroneLibrary.get_tuning(d["id"])["rate_roll"], 910.0, 0.01)
	_check("  ...and noticed", DroneLibrary.is_changed(d["id"]))
	DroneLibrary.reset_tuning(d["id"])
	_check("  ...until they are undone", not DroneLibrary.is_changed(d["id"]))
	_near("  ...and can be reset", DroneLibrary.get_tuning(d["id"])["rate_roll"], 850.0, 0.01)
	d["colors"]["prop"] = "yellow"
	d["colors"]["prop_rear"] = "blue"
	DroneDesign.save_design(d)
	_check("front and rear propellers keep their own colours", DroneLibrary.get_look(d["id"])["prop"] == "yellow" and DroneLibrary.get_look(d["id"])["prop_rear"] == "blue")
	DroneLibrary.get_tuning("racing")["prop_front"] = "green"
	DroneLibrary.save_tuning("racing")
	DroneLibrary.forget("racing")
	_check("  ...on built-in drones as well", DroneLibrary.get_look("racing") == {"prop": "green", "prop_rear": ""})
	SaveManager.save_json(DroneLibrary.user_dir + "racing.json", {"prop_front": "../x", "prop_rear": 5})
	DroneLibrary.forget("racing")
	_check("  ...and an unknown colour is ignored", DroneLibrary.get_look("racing") == {"prop": "", "prop_rear": ""})
	DroneLibrary.reset_tuning("racing")
	SaveManager.save_json(DroneLibrary.user_dir + "own_bad.json", {"frame": "../x", "size": 1e9, "motor": 5, "kv": "a", "blades": -3,
		"cells": 900, "mah": null, "equipment": "x", "colors": [], "tuning": {"rate_roll": -5}})
	var bad := DroneLibrary.build("own_bad")
	_check("a damaged file still gives a drone that works", bad.mass > 0.1 and bad.battery_cells == 8 and bad.motor_max_thrust > 0.1)
	for id: String in [d["id"], "own_bad"]:
		DroneDesign.remove(id)
	_check("design can be deleted", not DroneLibrary.has(d["id"]) and DroneDesign.list().is_empty())
	_check("a missing design falls back to a built-in drone", DroneLibrary.build("own_missing").mass > 0.1)


func _designs_fly(part: int) -> void:
	var rng := RandomNumberGenerator.new()
	var frames := DroneDesign.get_frames()
	for index in range(part, frames.size(), 3):
		var frame: String = frames[index]
		rng.seed = 7 + index
		for variant in 3:
			var d := DroneDesign.create("T", frame)
			if variant > 0:
				d["size"] = rng.randf_range(0.75, 1.35)
				d["kv"] = d["kv"] * rng.randf_range(0.8, 1.15)
				d["blades"] = rng.randi_range(2, 4)
				d["mah"] = d["mah"] * rng.randf_range(0.6, 1.6)
				d["pitch_in"] = d["pitch_in"] * rng.randf_range(0.8, 1.2)
				if variant == 2 and DroneDesign.get_dry_mass(d) > 300.0:
					d["equipment"] = ["action_cam", "gps"]
				d = DroneDesign.sanitize(d)
			var config := _build(d)
			var e := DroneLibrary.estimate(config)
			var drone := await _spawn()
			drone.apply_config(config)
			drone.set_mode(FlightController.Mode.ACRO)
			drone.set_armed(true)
			var hover := config.hover_throttle()
			drone.set_sticks(0, 0, 0, hover)
			await _ticks(60)
			var steady := true
			var worst := 0.0
			for a: Array in [[Vector3(0.4, 0, 0), 2, config.rate_roll], [Vector3(0, 0.4, 0), 0, config.rate_pitch]]:
				var target := FlightController.stick_to_rate(0.4, a[2])
				drone.set_sticks(a[0].x, a[0].y, a[0].z, hover)
				await _ticks(130)
				for i in 40:
					await _ticks(1)
					worst = maxf(worst, absf(-_gyro(drone)[a[1]] - target) / target)
				drone.set_sticks(0, 0, 0, hover)
				await _ticks(60)
			steady = worst < 0.15
			drone.set_mode(FlightController.Mode.ANGLE)
			await _ticks(480)
			_check("%s %d: flies steadily and levels itself" % [frame, variant], steady and _tilt_deg(drone) < 1.5,
				"%.0f g, %.1f:1, %.0f km/h, %.1f min, off by %.0f%%, tilt %.1f" % [e["mass_g"], e["thrust_ratio"], e["top_speed_kmh"], e["flight_minutes"], worst * 100.0, _tilt_deg(drone)])


# --- maps --------------------------------------------------------------------------

func _catalog() -> void:
	var bad := PackedStringArray()
	for category in ObjectCatalog.CATEGORIES:
		for type: String in ObjectCatalog.get_types(category):
			var node := ObjectCatalog.create_node(ObjectCatalog.create(type))
			var solid := node.find_children("*", "CollisionShape3D", true, false).size() > 0 or type in ["sunflower", "hay_round"]
			if tr(ObjectCatalog.name_key(type)) == ObjectCatalog.name_key(type) or not solid or MapEditor._get_bounds(node).size.y < 0.1 \
					or not ResourceLoader.exists("res://assets/textures/objects/%s.png" % type):
				bad.append(type)
			for color in ObjectCatalog.get_colors(type):
				if tr("COLOR_" + color.to_upper()) == "COLOR_" + color.to_upper():
					bad.append(color)
			node.free()
	_check("every object has a name, a picture, a shape and collision", bad.is_empty(), ", ".join(bad))
	for type: String in ObjectCatalog.BLOCKS:
		var o := ObjectCatalog.create(type)
		o["size"] = [8.0, 6.0, 9.0]
		var node := ObjectCatalog.create_node(o)
		var box := MapEditor._get_bounds(node)
		var wide := Vector3(8, 6, 9) if not type in ["cylinder", "cone_block"] else Vector3(8, 6, 8)
		if type == "ring":
			wide.z = box.size.z
		_check("block %s has the size it was given and stands on the ground" % type, box.size.is_equal_approx(wide) or (box.size - wide).length() < 0.15 and absf(box.position.y) < 0.05,
			"%s from y %.2f" % [box.size, box.position.y])
		node.free()


func _map_files() -> void:
	var id := _save_sample_map()
	_check("map is listed, also for races", id in EnvironmentManager.get_all_maps() and id in EnvironmentManager.get_race_maps() and EnvironmentManager.has_map(id))
	_check("its own name is shown", EnvironmentManager.get_map_name(id) == "Deneme Haritası")
	var d := MapDesign.load_design(id)
	MapDesign.save_design(d)
	_check("map loads unchanged", JSON.stringify(MapDesign.load_design(id)) == JSON.stringify(d) and d["objects"].size() == 15 and d["strokes"].size() == 81)
	SaveManager.save_json(MapDesign.user_dir + "own_bad.json", {"script": "res://evil.gd", "theme": 7, "seed": "x", "relief": 1e30, "trees": -4, "water": "yes",
		"spawn": [1], "objects": [5, {"type": "../../x"}, {"type": "box", "size": [1e9, -4, "a"], "x": 9e9, "y": null, "color": "nope"}], "strokes": [["raise"], ["evil", 1, 2, 3, 4], ["raise", 0, 0, 1e9, 1e9]]})
	var bad := EnvironmentManager.get_map_info("own_bad")
	_check("a damaged file gives a harmless map", bad["script"].ends_with("custom_environment.gd") and bad["theme"] == "meadow" and bad["objects"].size() == 1
		and bad["objects"][0]["size"] == [60.0, 0.2, 4.0] and bad["objects"][0]["x"] == MapDesign.RADIUS and bad["strokes"].size() == 1, str(bad["objects"]))
	_check("a deleted map is still named in the statistics", EnvironmentManager.get_map_name("own_gone") == "MAP_DELETED")
	MapDesign.remove("own_bad")


func _templates() -> void:
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	for id in MapDesign.TEMPLATES:
		var source := SaveManager.load_json("res://data/map_templates/%s.json" % id)
		var design := MapDesign.create_from(id)
		_check("template %s is complete" % id, design["objects"].size() == source["objects"].size() and design["objects"].size() > 20
			and design["strokes"].size() == source["strokes"].size() and design["theme"] == source["theme"] and design["name"] == ""
			and ResourceLoader.exists("res://assets/textures/templates/%s.jpg" % id) and tr("TEMPLATE_" + id.to_upper()) != "TEMPLATE_" + id.to_upper())
		_check("  ...and every new map gets an id of its own", MapDesign.is_design(design["id"]) and design["id"] != source.get("id", ""))
		manager.load_data(design["id"], MapDesign.to_environment(design))
		await _ticks(3)
		var env := manager.current
		var spawn := env.get_spawn().origin
		var sphere := SphereShape3D.new()
		sphere.radius = 2.5
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = sphere
		query.transform.origin = spawn + Vector3.UP * 2.8
		_check("  ...the start is free and dry", env.is_inside_bounds(spawn) and env.get_world_3d().direct_space_state.intersect_shape(query).is_empty())
		_check("  ...and random tracks fit", TrackGenerator.new().generate(env, design["id"], 3) != null)
		var buried := PackedStringArray()
		for o: Dictionary in design["objects"]:
			if ObjectCatalog.get_category(o["type"]) in ["buildings", "gates"] and o["y"] == 0.0:
				var level := env.get_ground_height(o["x"], o["z"])
				var radius := minf(ObjectCatalog.get_radius(o) * 0.8, 9.0)
				for i in 8:
					var p := Vector2(o["x"], o["z"]) + Vector2.from_angle(TAU * i / 8.0) * radius
					if absf(env.get_ground_height(p.x, p.y) - level) > 1.3:
						buried.append("%s %.0f/%.0f" % [o["type"], o["x"], o["z"]])
						break
		_check("  ...and nothing is stuck in a hill", buried.is_empty(), ", ".join(buried))
	manager.queue_free()


func _editor() -> void:
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	var editor := MapEditor.new()
	add_child(editor)
	editor.set_active(true)
	var design := MapDesign.create("Editör")
	design["seed"] = 5
	editor.open(design, manager)
	await _ticks(3)
	var env := editor.environment as CustomEnvironment
	editor._camera.look_at_from_position(Vector3(0, 60, 40), Vector3(0, 0, -10))
	await _ticks(2)
	var spot := Vector3(10, env.get_ground_height(10, -20), -20)
	editor.choose_type("box")
	editor.click(editor._camera.unproject_position(spot))
	_check("clicking the ground places an object there", editor.design["objects"].size() == 1
		and Vector2(editor.design["objects"][0]["x"], editor.design["objects"][0]["z"]).distance_to(Vector2(10, -20)) < 0.3, str(editor.design["objects"]))
	await _ticks(2)
	editor.click(editor._camera.unproject_position(spot + Vector3(0, 4, 0)))
	_check("clicking the top of a block stacks another one", editor.design["objects"].size() == 2 and absf(editor.design["objects"][1]["y"] - 4.0) < 0.25,
		str(editor.design["objects"][-1]))
	editor.undo()
	_check("undo takes the last object back", editor.design["objects"].size() == 1 and editor._nodes.size() == 1)
	editor.redo()
	_check("redo brings it again", editor.design["objects"].size() == 2)
	editor.undo()
	await _ticks(2)
	editor.set_tool(MapEditor.Tool.SELECT)
	editor.click(editor._camera.unproject_position(spot + Vector3(0, 2, 2)))
	_check("clicking an object selects it", editor.selected == 0)
	var target := Vector3(-14, env.get_ground_height(-14, -8), -8)
	editor._drag_to(editor._camera.unproject_position(target))
	editor.release()
	_check("dragging moves it", Vector2(editor.design["objects"][0]["x"], editor.design["objects"][0]["z"]).distance_to(Vector2(-14, -8)) < 0.4)
	editor.undo()
	_check("a drag is undone in one step", absf(editor.design["objects"][0]["x"] - 10.0) < 0.3)
	editor.select(0)
	editor.rotate_by(30)
	editor.raise_by(2.0)
	editor.scale_by(2.0)
	editor.edit_selected({"color": "brick"})
	var o: Dictionary = editor.design["objects"][0]
	_check("rotate, raise, resize and paint reach the design", o["yaw"] == 30.0 and o["y"] == 2.0 and o["size"] == [8.0, 8.0, 8.0] and o["color"] == "brick", str(o))
	editor.duplicate_selected()
	_check("duplicate adds a second one beside it", editor.design["objects"].size() == 2 and editor.selected == 1 and editor.design["objects"][1]["x"] != o["x"])
	editor.delete_selected()
	_check("delete removes it", editor.design["objects"].size() == 1 and editor.selected == -1)

	# The ground.
	var before := env.get_ground_height(-60, -60)
	editor.choose_brush("raise")
	editor.brush_radius = 24.0
	editor.brush_strength = 1.0
	editor.begin_paint(Vector3(-60, before, -60))
	for i in 10:
		editor.paint(Vector3(-60, 0, -60))
	editor.end_paint()
	await _ticks(3)
	var raised := env.get_ground_height(-60, -60)
	var ray := PhysicsRayQueryParameters3D.create(Vector3(-60, 100, -60), Vector3(-60, -20, -60), 1)
	var hit := env.get_world_3d().direct_space_state.intersect_ray(ray)
	_check("the brush raises the ground, collision included", raised > before + 6.0 and not hit.is_empty() and absf(hit["position"].y - raised) < 0.05,
		"%.1f -> %.1f m, hit %s" % [before, raised, hit.get("position")])
	var sculpted := raised
	editor.undo()
	env = editor.environment
	_near("undo lowers it again", env.get_ground_height(-60, -60), before, 0.01)
	editor.redo()
	env = editor.environment
	_near("a rebuilt map has the same ground as the one on screen", env.get_ground_height(-60, -60), sculpted, 0.01)
	editor.place_type = "barn"
	editor.choose_type("barn")
	editor.place(Vector3(-80, env.get_ground_height(-80, -48), -48))
	var level := env.get_ground_height(-80, -48)
	var uneven := 0.0
	for i in 8:
		var p := Vector2(-80, -48) + Vector2.from_angle(TAU * i / 8.0) * 9.0
		uneven = maxf(uneven, absf(env.get_ground_height(p.x, p.y) - level))
	_check("a building gets level ground", uneven < 0.35, "%.2f m" % uneven)

	# One more object must not move the forest.
	env.rebuild_vegetation(editor.design, 2)
	var trees := _tree_places(env)
	var tree := Vector3.INF
	for t: Vector3 in trees:
		if Vector2(t.x, t.z).length() < 150.0:
			tree = t
	editor.choose_type("cone_block")
	editor.place(Vector3(tree.x, env.get_ground_height(tree.x, tree.z), tree.z))
	env.rebuild_vegetation(editor.design, 2)
	var left := _tree_places(env)
	_check("only the trees in the way disappear", trees.size() > 200 and not tree in left and left.size() >= trees.size() - 6
		and left.keys().all(func(t: Vector3) -> bool: return trees.has(t)), "%d -> %d" % [trees.size(), left.size()])
	editor.edit_land({"theme": "snow", "trees": 0, "water": true, "water_level": 1.0})
	editor.rebuild_land()
	env = editor.environment
	_check("ground, trees and water can be changed", env.data["theme"] == "snow" and _tree_places(env).is_empty() and env.data["water_level"] == 1.0)
	editor.set_spawn(Vector3(40, 0, 30))
	_check("the start can be moved", Vector2(editor.environment.get_spawn().origin.x, editor.environment.get_spawn().origin.z).distance_to(Vector2(40, 30)) < 0.05)
	for i in MapDesign.MAX_OBJECTS + 3:
		editor.design["objects"].append(ObjectCatalog.create("cone"))
	var full: int = editor.design["objects"].size()
	editor.place(Vector3.ZERO)
	_check("a full map takes no more objects", editor.design["objects"].size() == full)
	editor.close()
	editor.queue_free()
	manager.queue_free()


func _tree_places(env: CustomEnvironment) -> Dictionary:
	var places := {}
	for shape: CollisionShape3D in env.vegetation._body.get_children():
		if shape.shape is CylinderShape3D:
			places[shape.position.snapped(Vector3.ONE * 0.01) * Vector3(1, 0, 1)] = true
	return places


func _flying_on_a_design() -> void:
	var id := _save_sample_map()
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	var started := Time.get_ticks_msec()
	_check("a design loads as a map", manager.load_map(id) and manager.current is CustomEnvironment)
	print("  info: own map loads in %d ms" % (Time.get_ticks_msec() - started))
	var env := manager.current
	await _ticks(3)
	_check("start is dry and inside the flying area", env.is_inside_bounds(env.get_spawn().origin))
	_check("the lake is there", is_equal_approx(env.get_ground_height(90, 70), -3.0))
	_check("the user's gates are the map's gates", env.default_gates.get_child_count() == 6 and env.data["gates"].size() == 5)
	var d := await _spawn(50.0)
	var roof := env.get_ground_height(-14, 44) + 16.0
	d.reset_to(Transform3D(Basis.IDENTITY, Vector3(-14, roof + 1.5, 44)))
	await _ticks(500)
	_check("a drone lands on the roof of a block", absf(d.global_position.y - roof) < 0.1, "%.2f above" % (d.global_position.y - roof))
	var track := TrackEditor.blank_track(id, env)
	track.title = "T"
	track.save_custom()
	_check("a track on an own map is listed", TrackData.list_all().any(func(t: TrackData) -> bool: return t.id == track.id))
	MapDesign.remove(id)
	_check("  ...and leaves the list with its map", not TrackData.list_all().any(func(t: TrackData) -> bool: return t.id == track.id) and not EnvironmentManager.has_map(id))
	track.delete_custom()
	manager.queue_free()
