extends TestSuite
## Tracks, gate detection, editor commands, student profiles, texts.


func run() -> void:
	_gates()
	_texts()
	await _tracks_and_editor()
	_students()


func _gates() -> void:
	var at := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(5, 1, 5))   # flown towards -X
	var c := GateZone.get_center("square", at)
	_check("pass in the right direction counts", GateZone.crossing("square", at, c + Vector3(0.1, 0, 0), c - Vector3(0.1, 0, 0)) == 1)
	_check("reverse pass is reported", GateZone.crossing("square", at, c - Vector3(3, 0, 0), c + Vector3(3, 0, 0)) == -1)
	_check("passing beside does not count", GateZone.crossing("square", at, c + Vector3(1, 0, 2), c + Vector3(-1, 0, 2)) == 0)
	_check("passing above does not count", GateZone.crossing("square", at, c + Vector3(1, 1.6, 0), c + Vector3(-1, 1.6, 0)) == 0)
	_check("a long tick at high speed still counts", GateZone.crossing("square", at, c + Vector3(40, 0, 0), c - Vector3(40, 0, 0)) == 1)
	_check("both openings of the double gate count", GateZone.crossing("tower", at, at.origin + Vector3(1, 4.9, 0), at.origin + Vector3(-1, 4.9, 0)) == 1)


func _texts() -> void:
	var file := FileAccess.open("res://localization/strings.csv", FileAccess.READ)
	if file == null:
		return   # exported builds contain only the compiled translations
	var bad := PackedStringArray()
	file.get_csv_line()
	while not file.eof_reached():
		var line := file.get_csv_line()
		if line.size() < 3:
			continue
		if line[1] == "" or line[2] == "" or line[1].count("%") != line[2].count("%"):
			bad.append(line[0])
	_check("every text exists in both languages with equal placeholders", bad.is_empty(), ", ".join(bad))


func _press(editor: TrackEditor, key: Key, shift := false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.shift_pressed = shift
	event.ctrl_pressed = OS.get_name() != "macOS"
	event.meta_pressed = OS.get_name() == "macOS"
	editor._unhandled_input(event)


func _undo_in_the_editor(editor: TrackEditor, env: SimEnvironment) -> void:
	var before := JSON.stringify(editor.track.to_dict())
	editor.open(editor.track, env)
	_check("a track that was just opened has nothing to undo", not editor.can_undo() and not editor.can_redo() and not editor.dirty)
	editor.select(0)
	editor.raise_selected(-1.0)
	_check("lowering a gate on the ground is no step", not editor.can_undo() and not editor.dirty)
	editor._camera.look_at_from_position(Vector3(0, 30, 10), Vector3(0, 0, -20))
	await _ticks(3)
	# One of everything, then all the way back and forth again.
	editor.rotate_selected(30)
	editor.raise_selected(2.0)
	editor.change_type("tower")
	editor.reorder_selected(1)
	editor.delete_selected()
	editor.add_gate(Vector3(5, 0, -30))
	editor.select(-1)
	editor.rotate_selected(45)
	editor.set_tool(TrackEditor.Tool.PLACE_START)
	editor.click(editor._camera.unproject_position(Vector3(6, env.get_ground_height(6, -8), -8)))
	editor.set_tool(TrackEditor.Tool.SELECT)
	var after := JSON.stringify(editor.track.to_dict())
	var steps := editor._undo.size()
	for i in steps:
		editor.undo()
	_check("every change of a track can be undone", steps == 8 and JSON.stringify(editor.track.to_dict()) == before and not editor.can_undo()
		and editor._nodes.size() == editor.track.gates.size(), "%d steps" % steps)
	for i in steps:
		_press(editor, KEY_Z, true) if i % 2 == 0 else _press(editor, KEY_Y)
	_check("  ...and done again with the keys", JSON.stringify(editor.track.to_dict()) == after and not editor.can_redo())
	_press(editor, KEY_Z)
	_check("  ...one step back with Ctrl+Z", editor.can_redo() and editor._undo.size() == steps - 1)
	# A drag takes many small moves, but is one step.
	for i in editor._undo.size():
		editor.undo()
	var from := editor._camera.unproject_position(GateZone.get_center(editor.track.gates[0].type, editor.track.gates[0].get_transform(env)))
	editor.click(from)
	for i in 10:
		editor._drag_to(from + Vector2(12, 6) * (i + 1))
	editor.undo()
	_check("nothing is undone during a drag", not editor.can_undo() and JSON.stringify(editor.track.to_dict()) != before)
	editor.release()
	_check("a drag is one step", editor._undo.size() == 1 and not editor.can_redo())
	var panel := EditorPanel.new()
	panel.bind_editor(editor)
	add_child(panel)
	panel.open()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("the panel offers to undo it", not panel._undo.disabled and panel._redo.disabled)
	panel._undo.pressed.emit()
	_check("  ...and the gate is back", JSON.stringify(editor.track.to_dict()) == before and panel._undo.disabled and not panel._redo.disabled)
	var screen := panel.get_viewport_rect().size
	var low := 0.0
	var right := 0.0
	var help_left := screen.x
	for c: Control in panel.find_children("*", "Control", true, false):
		if c.is_visible_in_tree():
			low = maxf(low, c.get_global_rect().end.y)
			right = maxf(right, c.get_global_rect().end.x)
			if c is Label and "Ctrl+Z" in tr(c.text):
				help_left = c.get_global_rect().position.x
	# The test window is higher than a real one; only the list gives way.
	var list_height := panel._list.size.y - (screen.y - 1080.0)
	_check("everything fits on the screen", low <= screen.y and right <= screen.x and help_left > 430.0 and list_height > 140.0,
		"help from %.0f, list %.0f high at 1080" % [help_left, list_height])
	editor.changed.disconnect(panel.refresh)
	panel.queue_free()
	# After a test flight the steps are still there.
	editor.open(TrackData.from_dict(editor.track.to_dict()), env, true)
	_check("the steps survive a test flight", editor.can_redo())
	for i in TrackEditor.UNDO_STEPS + 20:
		editor.rotate_selected(15)
	_check("the number of steps is limited", editor._undo.size() == TrackEditor.UNDO_STEPS)
	editor.open(TrackData.from_dict(JSON.parse_string(before)), env)


func _tracks_and_editor() -> void:
	var manager := EnvironmentManager.new()
	manager.use_conditions = false
	add_child(manager)
	for map in EnvironmentManager.MAPS:
		var started := Time.get_ticks_msec()
		manager.load_map(map)
		await _ticks(3)
		print("  info: %s loads in %d ms" % [map, Time.get_ticks_msec() - started])
		var env := manager.current
		_check(map + ": start is inside the flying area", env.is_inside_bounds(env.get_spawn().origin))
		for t in TrackData.list_all():
			if t.builtin and t.map == map:
				_check("%s: built-in track %s is valid" % [map, t.id], t.validate(env).is_empty(), ", ".join(t.validate(env)))

	var env := manager.current
	var editor := TrackEditor.new()
	add_child(editor)
	editor.set_active(true)
	editor.open(TrackEditor.blank_track("park", env), env)
	_check("empty track is invalid", "TRACK_ERR_GATES" in editor.track.validate(env))
	for p: Vector3 in [Vector3(0, 0, -20), Vector3(20, 0, -45), Vector3(-15, 0, -50)]:
		editor.add_gate(p)
	_check("placed gates make a valid track", editor.track.validate(env).is_empty(), ", ".join(editor.track.validate(env)))
	_near("new gate faces away from the previous one", editor.track.gates[0].heading, 0.0, 0.01)
	editor.select(1)
	editor.rotate_selected(30)
	editor.raise_selected(1.5)
	editor.change_type("arch")
	editor.reorder_selected(1)
	_check("edits reach the track", editor.track.gates[2].type == "arch" and editor.track.gates[2].position.y == 1.5 and editor.selected == 2)

	# Real mouse clicks through the camera.
	editor._camera.look_at_from_position(Vector3(0, 30, 10), Vector3(0, 0, -20))
	await _ticks(3)
	editor.set_tool(TrackEditor.Tool.SELECT)
	var gate_center := GateZone.get_center("square", editor.track.gates[0].get_transform(env))
	editor.click(editor._camera.unproject_position(gate_center))
	_check("clicking a gate selects it", editor.selected == 0, str(editor.selected))
	editor.set_tool(TrackEditor.Tool.PLACE_GATE)
	var spot := Vector3(12, env.get_ground_height(12, -12), -12)
	editor.click(editor._camera.unproject_position(spot))
	_check("clicking the ground places a gate there", editor.track.gates.size() == 4
		and Vector2(editor.track.gates[1].position.x, editor.track.gates[1].position.z).distance_to(Vector2(12, -12)) < 0.3)
	editor.delete_selected()
	_check("delete removes the gate", editor.track.gates.size() == 3)
	await _undo_in_the_editor(editor, env)

	editor.track.title = "Test parkuru ğüşİ"
	_check("custom track saves", editor.track.save_custom())
	var loaded: TrackData = null
	for t in TrackData.list_all():
		if t.id == editor.track.id:
			loaded = t
	_check("custom track loads unchanged", loaded != null and not loaded.builtin
		and JSON.stringify(loaded.to_dict()) == JSON.stringify(editor.track.to_dict()))
	editor.track.delete_custom()
	_check("custom track can be deleted", TrackData.list_all().all(func(t: TrackData) -> bool: return t.id != editor.track.id))
	editor.track.gates[1].position = editor.track.gates[0].position + Vector3(2, 0, 0)
	_check("gates that are too close are reported", "TRACK_ERR_SPACING" in editor.track.validate(env))
	editor.track.start_position = Vector2(0, -40)
	_check("start behind the first gate is reported", "TRACK_ERR_START_SIDE" in editor.track.validate(env))
	editor.close()
	_check("map gates return after editing", env.default_gates.visible)
	editor.queue_free()
	manager.queue_free()


func _students() -> void:
	var first := ProfileManager.active_id
	var id := ProfileManager.create("  Ayşe Yılmaz ")
	_check("student is created and selected", ProfileManager.active_id == id and ProfileManager.get_active()["name"] == "Ayşe Yılmaz")
	_check("empty name is refused", ProfileManager.create("   ") == "")
	ProfileManager.record_lesson("throttle", 82, true, 40.0)
	ProfileManager.record_lesson("throttle", 55, false, 70.0)
	var entry: Dictionary = ProfileManager.get_active()["lessons"]["throttle"]
	_check("best score and completion are kept", entry["best_score"] == 82 and entry["completed"] and entry["attempts"] == 2)
	var race := {"track": "t", "track_name": "T", "track_builtin": false, "laps": 3, "best_lap": 20.0, "total_time": 65.0}
	_check("first race is a record", ProfileManager.record_race(race)["lap"])
	race["best_lap"] = 22.0
	race["total_time"] = 60.0
	var news := ProfileManager.record_race(race)
	_check("records are judged separately", not news["lap"] and news["total"] and ProfileManager.get_best_lap("t") == 20.0)
	for i in ProfileManager.HISTORY_LIMIT + 5:
		ProfileManager.get_active()["flights"].append({})
	ProfileManager.record_flight({"date": "2026-01-01T10:00:00", "duration": 60.0, "distance": 500.0, "collisions": 2, "max_speed": 20.0, "max_altitude": 9.0})
	ProfileManager.reload()
	_check("student survives a restart", ProfileManager.active_id == id and int(ProfileManager.get_active()["totals"]["collisions"]) == 2)
	var o := ProfileManager.get_overview(ProfileManager.get_active())
	_check("overview adds up", o["completed"] == 1 and o["average_score"] == 82 and o["flights"] == 1)
	ProfileManager.create("=HYPERLINK(1)")
	var path := ProfileManager.export_overview()
	var text := FileAccess.get_file_as_string(path)
	_check("export contains students and defuses formulas", "Ayşe Yılmaz" in text and "'=HYPERLINK" in text)
	DirAccess.remove_absolute(path)
	ProfileManager.remove(ProfileManager.active_id)
	ProfileManager.remove(id)
	_check("deleting falls back to another student", ProfileManager.active_id == first and not ProfileManager.profiles.has(id))
	ProfileManager.remove(first)
	_check("the last student cannot be deleted", ProfileManager.profiles.size() == 1)
