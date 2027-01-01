extends TestSuite
## Races between computers. "rooms" talks between several rooms in one process, "app" puts
## the real application into a room, "race" starts three copies that race each other.

var _rooms: Array[LanRoom] = []


func run() -> void:
	# A port of its own, so that tests never meet a real room or each other.
	LanRoom.port = 20000 + OS.get_process_id() % 20000
	LanFinder.port = LanRoom.port + 20001
	for a in arguments:
		if a.begins_with("port="):
			LanRoom.port = int(a.trim_prefix("port="))
			LanFinder.port = LanRoom.port + 20001
	if "part=pilot" in arguments:
		await _fly_as_copy()
		return
	if not "part=app" in arguments and not "part=race" in arguments:
		await _find_and_join()
		await _hostile_messages()
		_checks_of_data()
		await _whole_race()
	if not "part=rooms" in arguments and not "part=race" in arguments:
		await _in_the_app()
	if not "part=rooms" in arguments and not "part=app" in arguments:
		await _three_copies()


func _room() -> LanRoom:
	var room := LanRoom.new()
	add_child(room)
	_rooms.append(room)
	return room


func _clear() -> void:
	for room in _rooms:
		room.leave()
		room.queue_free()
	_rooms.clear()
	await _real(0.1)


## Real seconds: the network does not run faster because the test does.
func _real(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		OS.delay_usec(500)


func _until(condition: Callable, seconds := 5.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await get_tree().process_frame
		OS.delay_usec(500)
	return condition.call()


func _track(id := "park_beginner") -> TrackData:
	for t in TrackData.list_all():
		if t.id == id:
			return t
	return null


func _find_and_join() -> void:
	var owner := _room()
	_check("a room opens", owner.open("Emrah", {}) == "" and owner.is_owner() and owner.is_open())
	var second := _room()
	_check("a second room on the same computer is refused with a reason", second.open("X", {}) == "LAN_ERR_PORT" and not second.is_open())
	var finder := LanFinder.new()
	add_child(finder)
	finder.search()
	_check("the room is found by itself", await _until(func() -> bool: return not finder.rooms.is_empty()))
	await _real(0.3)
	_check("  ...once, with its name", finder.rooms.size() == 1 and finder.rooms.values()[0]["name"] == "Emrah", str(finder.rooms.keys()))
	finder.queue_free()
	var names: Array[String] = ["Ali", "Kerem", "  Çok uzun bir isim ama gerçekten çok uzun  "]
	for n in names:
		var guest := _room()
		guest.join("127.0.0.1", n, RemotePilot.describe_look("racing"))
		_check("%s gets in" % n.strip_edges().left(8), await _until(func() -> bool: return guest.is_open()))
	await _until(func() -> bool: return _rooms.back().pilots.size() == 4)
	_check("everybody sees the same four pilots", _rooms.filter(func(r: LanRoom) -> bool: return r.is_open()).all(func(r: LanRoom) -> bool:
		return r.pilots.size() == 4 and r.pilots[1].name == "Ali" and r.pilots[0].name == "Emrah"))
	_check("long names are cut", owner.pilots[3].name.length() <= LanRoom.NAME_LENGTH and owner.pilots[3].name.begins_with("Çok"))
	_check("a guest can not start a race", not _rooms[2].is_owner())
	_rooms[2].prepare(_track(), 1, false)
	_check("  ...even when it tries", owner.stage == LanRoom.Stage.LOBBY and _rooms[2].stage == LanRoom.Stage.LOBBY)
	_rooms[2].leave()
	_check("whoever leaves disappears for the others", await _until(func() -> bool: return owner.pilots.size() == 3 and _rooms[3].pilots.size() == 3))
	var reasons := []
	_rooms[3].closed.connect(func(reason: String) -> void: reasons.append(reason))
	owner.leave()
	_check("when the owner closes the room everybody hears it", await _until(func() -> bool: return reasons == ["LAN_CLOSED"]), str(reasons))
	var lonely := _room()
	reasons.clear()
	lonely.closed.connect(func(reason: String) -> void: reasons.append(reason))
	_check("nonsense is not an address", lonely.join("okul bilgisayarı", "A", {}) == "LAN_ERR_ADDRESS")
	lonely.join("127.0.0.1", "A", {})
	_check("no room, no answer: that is said", await _until(func() -> bool: return reasons == ["LAN_ERR_NO_ANSWER"], 8.0), str(reasons))
	await _clear()


## Other versions, a full room, and messages nobody should send.
func _hostile_messages() -> void:
	var owner := _room()
	owner.open("Emrah", {})
	var other := _room()
	var reasons := []
	other.closed.connect(func(reason: String) -> void: reasons.append(reason))
	other.join("127.0.0.1", "Eski", {})
	other._hello["version"] = "0.1"
	_check("another version is refused with a reason", await _until(func() -> bool: return reasons == ["LAN_ERR_VERSION"]), str(reasons))
	var guest := _room()
	guest.join("127.0.0.1", "Ali", {"model": "../../secret", "arm": INF, "accent": 5, "blades": 900, "led": []})
	await _until(func() -> bool: return owner.pilots.size() == 2 and guest.is_open())
	var look: Dictionary = owner.pilots[1].look
	_check("a made-up drone becomes a usual one", look["model"] == "race_x" or ResourceLoader.exists(DroneVisual.MODELS + look["model"] + ".glb"), str(look))
	_check("  ...with sound values", look["arm"] <= 0.8 and look["accent"] == "red" and look["blades"] == 3 and not look.has("led"))
	for message: Array in [[LanRoom.PREPARE, {}], [LanRoom.GO, 0.0], [LanRoom.END], [LanRoom.ROSTER, 2, []], [LanRoom.FINISH, 5, 1.0, 1.0], [LanRoom.FINISH],
			[LanRoom.FINISH, "a", [], {}], [LanRoom.PROGRESS, 99], [LanRoom.STATE, PackedByteArray([1, 2])], [LanRoom.HELLO, 7], [999], ["x"], [LanRoom.HELLO, {"name": 5}]]:
		guest._send(1, message)
	guest._peer.set_target_peer(1)
	guest._peer.put_packet(PackedByteArray([255, 255, 255, 255, 1, 2, 3, 4, 5, 6, 7, 8]))
	await _real(0.3)
	_check("the owner shrugs off what it did not ask for", owner.stage == LanRoom.Stage.LOBBY and owner.pilots.size() == 2 and owner.pilots[1].passed == 0
		and owner.pilots[1].place == LanRoom.Place.LOBBY and owner.pilots[1].total == 0.0)
	owner._send(0, [LanRoom.PREPARE, {"track": {"map": "../x"}, "laps": 1}])
	owner._send(0, [LanRoom.ROSTER, 0, [[1], "x", [2, "B", 0, 0, 0.0, 0.0, -1, {}], [1, "Ali", 0, 0, 0.0, 0.0, -1, {}], [0, "Emrah", 0, 0, 0.0, 0.0, -1, {}]]])
	owner._send(0, [LanRoom.STATES, PackedByteArray([1, 2, 3])])
	await _real(0.3)
	_check("a guest checks what the owner sends", guest.is_open() and guest.plan.is_empty() and guest.pilots.size() == 3)
	for i in LanRoom.MAX_PILOTS:
		if not owner.pilots.has(i):
			owner._add_pilot(i, "P%d" % i, {})
	reasons.clear()
	other.join("127.0.0.1", "Geç", {})
	var refused := await _until(func() -> bool: return not reasons.is_empty())
	_check("a full room says so", refused and reasons == ["LAN_ERR_FULL"], str(reasons))
	await _clear()


func _checks_of_data() -> void:
	var good := {"track": _track().to_dict(), "title": "T", "builtin": true, "laps": 3, "same_drone": false, "slots": {0: 0, 1: 1}}
	_check("a proper plan is accepted", not LanRoom.check_plan(good).is_empty())
	_check("  ...after the journey too", not LanRoom.check_plan(bytes_to_var(var_to_bytes(good))).is_empty())
	var wrong := 0
	for change: Callable in [func(d: Dictionary) -> void: d["track"]["map"] = "own_secret", func(d: Dictionary) -> void: d["track"]["gates"] = [],
			func(d: Dictionary) -> void: d["track"]["gates"][0]["position"] = [0, NAN, 0], func(d: Dictionary) -> void: d["track"]["gates"][1]["position"] = "x",
			func(d: Dictionary) -> void: d["track"]["start"] = 4, func(d: Dictionary) -> void: d["laps"] = "3", func(d: Dictionary) -> void: d["slots"] = {"a": 1},
			func(d: Dictionary) -> void: d["slots"] = {1: 99}, func(d: Dictionary) -> void: d["track"]["start"]["heading_deg"] = INF, func(d: Dictionary) -> void: d.erase("title")]:
		var bad := good.duplicate(true)
		change.call(bad)
		if LanRoom.check_plan(bad).is_empty():
			wrong += 1
	_check("ten kinds of broken plans are not", wrong == 10, str(wrong))
	var drone := ReplayDrone.new()
	add_child(drone)
	drone.global_transform = Transform3D(Basis.from_euler(Vector3(0.4, 2.0, -0.7)), Vector3(-123.4, 56.7, 210.9))
	drone.linear_velocity = Vector3(3, -4, 25)
	var p := LanRoom.Pilot.new()
	var bytes := LanRoom.pack_state(drone, 1000)
	LanRoom.add_state(p, bytes)
	_check("position and attitude survive the journey", bytes.size() == LanRoom.STATE_SIZE and p.samples[0][1].distance_to(drone.global_position) < 0.001
		and p.samples[0][2].angle_to(drone.global_basis.get_rotation_quaternion()) < 0.01 and p.samples[0][3].distance_to(drone.linear_velocity) < 0.05)
	LanRoom.add_state(p, LanRoom.pack_state(drone, 900))
	_check("an overtaken message is dropped", p.samples.size() == 1)
	drone.global_position = Vector3(NAN, 0, 0)
	var broken := bytes.duplicate()
	broken.encode_float(4, NAN)
	broken.encode_u32(0, 1100)
	LanRoom.add_state(p, broken)
	_check("  ...and so is a position that is none", p.samples.size() == 1)
	drone.free()


## Owner and three guests without the application: loading, start, finish, giving up.
func _whole_race() -> void:
	var owner := _room()
	owner.open("Emrah", {})
	for n: String in ["Ali", "Kerem", "Ayşe"]:
		var guest := _room()
		guest.join("127.0.0.1", n, {})
		await _until(func() -> bool: return guest.is_open())
	await _until(func() -> bool: return _rooms.all(func(r: LanRoom) -> bool: return r.pilots.size() == 4))
	var plans := []
	var starts := {}
	var ends := []
	for room in _rooms:
		room.race_prepared.connect(func(plan: Dictionary) -> void: plans.append(plan))
		room.race_started.connect(func() -> void: starts[room] = Time.get_ticks_usec())
		room.race_ended.connect(func() -> void: ends.append(room))
	owner.prepare(_track(), 2, true)
	await _until(func() -> bool: return plans.size() == 4)
	_check("all four get the plan", plans.size() == 4 and plans.all(func(p: Dictionary) -> bool: return p["laps"] == 2 and p["same_drone"]))
	_check("  ...and a place of their own on the grid", _rooms.map(func(r: LanRoom) -> int: return r.get_own().slot if r.get_own().slot >= 0 else r.plan["slots"][r.own_id]) == [0, 1, 2, 3])
	for i in 3:
		_rooms[i].report_loaded()
	await _real(0.4)
	_check("nobody starts before the last map is loaded", starts.is_empty() and owner.stage == LanRoom.Stage.LOADING)
	_rooms[3].report_loaded()
	await _until(func() -> bool: return starts.size() == 4)
	var times := starts.values()
	_check("then all start together", starts.size() == 4 and (times.max() - times.min()) / 1000.0 < 60.0, "within %.1f ms" % ((times.max() - times.min()) / 1000.0 if times.size() > 0 else -1.0))
	await _until(func() -> bool: return _rooms.all(func(r: LanRoom) -> bool: return r.stage == LanRoom.Stage.RACING))
	_rooms[1].report_progress(3)
	_rooms[2].report_progress(5)
	await _until(func() -> bool: return _rooms[3].pilots[2].passed == 5)
	_check("the order follows the gates", _names(_rooms[3]).slice(0, 2) == ["Kerem", "Ali"], str(_names(_rooms[3])))
	_rooms[2].report_finish(9, 60.0, 28.0)
	_rooms[1].report_finish(9, 55.5, 27.0)
	owner.report_finish(9, 70.0, 30.0)
	await _until(func() -> bool: return _rooms[3].pilots[0].place == LanRoom.Place.FINISHED)
	_check("the time decides, not who arrived first", _names(_rooms[3]) == ["Ali", "Kerem", "Emrah", "Ayşe"], str(_names(_rooms[3])))
	_check("the race runs until the last one", owner.stage == LanRoom.Stage.RACING and ends.is_empty())
	_rooms[2].report_finish(9, 1.0, 1.0)
	await _real(0.2)
	_check("a second finish does not count", owner.pilots[2].total == 60.0)
	_rooms[3].report_gone()
	await _until(func() -> bool: return ends.size() == 4)
	_check("giving up ends it for all", ends.size() == 4 and owner.stage == LanRoom.Stage.LOBBY)
	await _until(func() -> bool: return _rooms[1].stage == LanRoom.Stage.LOBBY)
	_check("the order stays to be read", _names(_rooms[1]) == ["Ali", "Kerem", "Emrah", "Ayşe"])
	# A second race: one is cut off while loading, one is too slow, the owner only watches.
	plans.clear()
	starts.clear()
	ends.clear()
	owner.owner_flies = false
	owner.prepare(_track(), 1, false)
	await _until(func() -> bool: return plans.size() == 4)
	_check("an owner who only watches is not in the race", owner.get_own().slot == -1 and _names(owner).size() == 3)
	_rooms[1].report_loaded()
	_rooms[3].leave()
	await _until(func() -> bool: return owner.pilots.size() == 3)
	_check("a computer that drops out while loading does not start it", starts.is_empty())
	owner._deadline = 0
	await _until(func() -> bool: return starts.size() == 1)
	_check("after a minute the slowest is not waited for", starts.has(_rooms[1]) and not starts.has(_rooms[2]))
	_rooms[2].report_loaded()
	_check("  ...and follows when it is ready", await _until(func() -> bool: return starts.has(_rooms[2])))
	owner.end_race()
	_check("the owner can end the race for all", await _until(func() -> bool: return _rooms[1].stage == LanRoom.Stage.LOBBY and _rooms[2] in ends))
	await _clear()


func _names(room: LanRoom) -> Array:
	return room.get_standings().map(func(p: LanRoom.Pilot) -> String: return p.name)


# --- the application ------------------------------------------------------------------------

func _start_app() -> Node:
	get_tree().root.size = Vector2i(1920, 1080)      # without a window it would be a square
	SettingsManager.set_value("map", "park")
	var app: Node = load("res://scenes/main/main.tscn").instantiate()
	add_child(app)
	while app.state == app.State.LOADING:
		await get_tree().process_frame
	return app


## A cell of the final order.
func _standing(app: Node, row: int, column: int) -> String:
	return app.standings_screen._table.get_child((row + 1) * StandingsScreen.COLUMNS.size() + column).text


func _in_the_app() -> void:
	var app := await _start_app()
	app.main_menu.hide()
	app.race_menu.open()
	app.race_menu.lan_requested.emit()
	var menu: LanMenu = app.lan_menu
	app.race_menu.show()
	app.settings_menu.open()
	app.settings_menu._open_page(3)
	app.pause_menu.configure("room")
	app.pause_menu.show()
	await get_tree().process_frame
	await get_tree().process_frame
	var bottom: float = app.race_menu.get_viewport_rect().end.y
	_check("the race menu, the flight settings and the pause menu still fit", app.race_menu.back_button.get_global_rect().end.y <= bottom - 20.0
		and app.settings_menu.back_button.get_global_rect().end.y <= bottom - 20.0 and app.pause_menu._note.get_global_rect().end.y <= bottom - 20.0,
		"%.0f %.0f %.0f of %.0f" % [app.race_menu.back_button.get_global_rect().end.y, app.settings_menu.back_button.get_global_rect().end.y, app.pause_menu._note.get_global_rect().end.y, bottom])
	for screen: Control in [app.race_menu, app.settings_menu, app.pause_menu]:
		screen.hide()
	_check("the race menu leads to the class race", menu.visible and not app.race_menu.visible and menu._create.visible and not menu._lobby.visible)
	menu._create.pressed.emit()
	_check("a room is opened with one button", app.room.is_owner() and menu._lobby.visible and menu._start.visible and menu._notice.text == "", menu._notice.text)
	var guest := _room()
	guest.join("127.0.0.1", "Ali", RemotePilot.describe_look("micro"))
	await _until(func() -> bool: return app.room.pilots.size() == 2 and guest.is_open())
	_check("the guest is in the list", menu._table.get_child_count() == 6 and menu._table.get_child(4).text == "Ali")
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := menu.get_viewport_rect()
	_check("everything fits on the screen", menu.find_children("*", "Control", true, false).all(func(c: Control) -> bool:
		return not c.is_visible_in_tree() or c is ScrollContainer or c.get_global_rect().end.x <= screen.end.x + 1.0) and menu.back_button.get_global_rect().end.y <= screen.end.y)
	SettingsManager.set_value("race_laps", 1)
	for i in menu._tracks.size():
		if menu._tracks[i].id == "stadium_night":
			menu._track = i
	menu._start.pressed.emit()
	await _until(func() -> bool: return app.race.state == RaceManager.State.WAITING, 30.0)
	_check("the race loads its map and waits for the guest", app.race.shared and app.environment.current_id == "stadium" and app.controller.locked and not menu.visible)
	_check("the guest has a drone in it", app.race.opponents.size() == 1 and app.race.opponents[0].drone.config.arm_length < 0.06)
	_check("the grid keeps them apart", app.race.opponents[0].drone.global_position.distance_to(app.race._start.origin) > 1.0)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("the pilot is told what is waited for", app.hud._panel_text.text == app.tr("LAN_WAITING_OTHERS"), app.hud._panel_text.text)
	guest.report_loaded()
	await _until(func() -> bool: return app.race.state == RaceManager.State.RUNNING, 20.0)
	_check("then the race runs", app.race.state == RaceManager.State.RUNNING and app.drone.armed)
	# The guest circles; its drone has to do the same here.
	var far := ReplayDrone.new()
	add_child(far)
	var middle: Vector3 = app.drone.global_position + Vector3(0, 12, 0)
	var worst := 0.0
	for i in 120:
		var a := Time.get_ticks_msec() / 1000.0
		far.global_position = middle + Vector3(cos(a), 0, sin(a)) * 10.0
		far.linear_velocity = Vector3(-sin(a), 0, cos(a)) * 10.0
		far.armed = true
		guest.report_state(far)
		await _real(0.016)
		if i > 40:
			var shown: Vector3 = app.race.opponents[0].drone.global_position
			worst = maxf(worst, shown.distance_to(far.global_position))
	_check("the drone of the guest follows closely", worst < 3.0 and worst > 0.2, "at most %.2f m behind at 36 km/h" % worst)
	guest.report_progress(2)
	await _until(func() -> bool: return app.race.opponents[0].gates_passed == 2)
	await get_tree().process_frame
	_check("the guest leads", app.race.get_rank() == 2)
	await _real(0.1)
	await _ticks(60)
	await get_tree().process_frame
	_check("  ...and the list on the screen says so", app.hud._order.visible and "Ali" in app.hud._order.get_child(0).text and "◂" in app.hud._order.get_child(1).text, app.hud._order.get_child(0).text)
	app.pause()
	var clock: float = app.race.clock
	await _ticks(30)
	_check("the pause menu does not stop a shared race", not get_tree().paused and app.race.clock > clock and not app.pause_menu._reset.visible and not app.controller.enabled)
	app.resume()
	_check("  ...and gives the sticks back", app.controller.enabled)
	var penalty: float = app.race.penalty
	app.reset_flight()
	_check("the reset key can not start it again", app.race.state == RaceManager.State.RUNNING and app.race.penalty > penalty)
	guest.report_finish(9, 41.5, 40.0)
	await _until(func() -> bool: return app.room.pilots[1].place == LanRoom.Place.FINISHED)
	app.end_flight()
	await _until(func() -> bool: return app.standings_screen.visible, 20.0)
	_check("leaving the race leads back to the room", app.state == app.State.MENU and app.room.is_open() and not app.result_screen.visible and not app.race.shared)
	_check("  ...where the result stands", menu._table.get_child(1).text == "Ali" and menu._table.get_child(2).text == "0:41.50", menu._table.get_child(2).text)
	_check("  ...and the final order opens there too", app.standings_screen.visible and not menu.visible)
	_check("  ...with the winner, and who gave up below", app.standings_screen._headline.text == app.tr("LAN_WINNER") % "Ali" and _standing(app, 0, 2) == "0:41.50"
		and _standing(app, 1, 0) == "–", app.standings_screen._headline.text)
	app.standings_screen.leave_requested.emit()
	_check("  ...and leads back to the room", menu.visible and not app.standings_screen.visible and app.room.is_open())
	# Another race, finished properly this time.
	menu._start.pressed.emit()
	await _until(func() -> bool: return app.race.state == RaceManager.State.WAITING, 30.0)
	guest.report_loaded()
	await _until(func() -> bool: return app.race.state == RaceManager.State.RUNNING, 20.0)
	await _ticks(240)
	app.race.lap_times.append(12.0)
	app.race._finish()
	await get_tree().process_frame
	_check("who arrives sees the table while others fly", app.state == app.State.RESULT and app.result_screen.visible and app.result_screen._grid.get_child_count() == 4
		and app.result_screen._remark.text == app.tr("LAN_OTHERS_FLY") and not app.result_screen._replay.visible, app.result_screen._remark.text)
	guest.report_finish(9, 999.0, 900.0)
	await _until(func() -> bool: return app.room.stage == LanRoom.Stage.LOBBY)
	await get_tree().process_frame
	_check("  ...and the final order when all are in", app.standings_screen.visible and not app.result_screen.visible
		and app.standings_screen._headline.text == app.tr("RESULT_WON") and _standing(app, 1, 1) == "Ali" and _standing(app, 1, 3).begins_with("+"), app.standings_screen._headline.text)
	app.standings_screen.leave_requested.emit()
	await _until(func() -> bool: return menu.visible, 20.0)
	# A teacher who only watches stays in the room, and ends the race for those still flying.
	app.room.owner_flies = false
	app.room.prepare(_track(), 1, false)
	guest.report_loaded()
	await _until(func() -> bool: return app.room.stage == LanRoom.Stage.RACING)
	guest.report_progress(3)
	await _until(func() -> bool: return app.room.pilots[1].passed == 3)
	_check("who only watches stays in the room", menu.visible and not app.standings_screen.visible)
	app.room.end_race()
	_check("  ...and sees the final order too", app.standings_screen.visible and not menu.visible and app.standings_screen._headline.text == app.tr("LAN_ENDED")
		and _standing(app, 0, 2) == app.tr("LAN_NOT_FINISHED") % 3, _standing(app, 0, 2))
	var many: Array[Dictionary] = []
	for i in LanRoom.MAX_PILOTS:
		many.append({"name": "W".repeat(LanRoom.NAME_LENGTH), "color": "red", "own": i == 15, "finished": i < 15, "total": 3600.0 + i, "best": 3600.0, "passed": 999})
	app.standings_screen.present("W".repeat(60), many)
	await get_tree().process_frame
	await get_tree().process_frame
	var table: Rect2 = app.standings_screen._table.get_global_rect()
	_check("sixteen long names fit on the screen", table.end.x <= screen.end.x - 90.0 and table.end.y <= screen.end.y - 40.0, str(table))
	app.standings_screen.leave_requested.emit()
	# As a guest: the owner starts while the result is still open, then disappears.
	app.room.leave()
	menu._refresh()
	await _until(func() -> bool: return not guest.is_open())
	guest.open("Ali", {})
	menu._join("127.0.0.1")
	await _until(func() -> bool: return app.room.is_open() and guest.pilots.size() == 2)
	_check("as a guest there is nothing to start", menu._lobby.visible and not menu._start.visible and not menu._owner_form.visible)
	guest.prepare(_track("hall_sprint"), 1, true)
	guest.report_loaded()
	await _until(func() -> bool: return app.race.state == RaceManager.State.RUNNING, 30.0)
	_check("the owner's start takes the guest along", app.race.shared and app.environment.current_id == "hall" and app.drone.config.id == "racing")
	# The owner ends the race and closes the room at once: the order stays until it has been read.
	guest.end_race()
	await _until(func() -> bool: return app.standings_screen.visible)
	_check("the guest sees the final order when the owner ends the race", app.standings_screen.visible and app.state == app.State.RESULT and not app.hud.visible)
	guest.leave()
	await _until(func() -> bool: return not app.room.is_open())
	_check("  ...even when the room closes", app.standings_screen.visible and app.standings_screen._table.get_child_count() == 15)
	app.standings_screen.leave_requested.emit()
	await _until(func() -> bool: return menu.visible, 20.0)
	_check("  ...and then learns that it has closed", menu.visible and menu._notice.text == app.tr("LAN_CLOSED"), menu._notice.text)
	guest.open("Ali", {})
	menu._join("127.0.0.1")
	await _until(func() -> bool: return app.room.is_open() and guest.pilots.size() == 2)
	guest.prepare(_track("hall_sprint"), 1, true)
	guest.report_loaded()
	await _until(func() -> bool: return app.race.state == RaceManager.State.RUNNING, 30.0)
	guest.leave()
	await _until(func() -> bool: return menu.visible, 20.0)
	_check("when the owner disappears the screen says why", menu.visible and not app.room.is_open() and menu._notice.text == app.tr("LAN_CLOSED") and app.state == app.State.MENU, menu._notice.text)
	menu._on_cancel()
	menu.close()
	await _until(func() -> bool: return app.race_menu.visible, 20.0)
	_check("back leads to the race menu on the own map", app.race_menu.visible and app.environment.current_id == "park")
	app.race_menu.hide()
	await app.start_race(_track())
	_check("an ordinary race is as before", not app.race.shared and app.race.state == RaceManager.State.COUNTDOWN and app.race.opponents.size() == int(SettingsManager.get_value("race_rivals")))
	app.pause()
	_check("  ...with a pause that stops everything", get_tree().paused and app.pause_menu._reset.visible)
	app.resume()
	far.queue_free()
	app.queue_free()
	await _clear()


# --- three copies of the application ------------------------------------------------------------

func _three_copies() -> void:
	var folder := ProjectSettings.globalize_path("user://")
	var files := []
	var processes := []
	for i in 3:
		var file := "%stest_lan_%d_%d.json" % [folder, OS.get_process_id(), i]
		files.append(file)
		processes.append(OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "res://tests/test_runner.tscn",
			"--", "lan", "part=pilot", "copy=%d" % i, "port=%d" % LanRoom.port, "file=" + file]))
	var done := await _until(func() -> bool: return processes.all(func(p: int) -> bool: return not OS.is_process_running(p)), 100.0)
	for p: int in processes:
		if OS.is_process_running(p):
			OS.kill(p)
	_check("three copies of the application race to the end", done)
	var results := files.map(func(f: String) -> Dictionary: return SaveManager.load_json(f) if FileAccess.file_exists(f) else {})
	for f: String in files:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)
	if results.any(func(r: Dictionary) -> bool: return r.is_empty()):
		_check("all three report", false, str(results.map(func(r: Dictionary) -> int: return r.size())))
		return
	_check("all three show the same order and times", results[0]["order"] == results[1]["order"] and results[1]["order"] == results[2]["order"], str(results[0]["order"]))
	_check("all three have arrived", results[0]["order"].size() == 3 and results[0]["order"].all(func(e: Array) -> bool: return float(e[1]) > 5.0))
	var starts := results.map(func(r: Dictionary) -> float: return r["start"])
	_check("they started together", starts.max() - starts.min() < 0.08, "%.0f ms apart" % ((starts.max() - starts.min()) * 1000.0))
	# Each one wrote down where it saw the others; compare with where they were.
	for seer in 3:
		for flown in 3:
			if seer == flown:
				continue
			var errors: Array[float] = []
			for look: Array in results[seer]["seen"].get(str(flown), []):
				var best := INF
				for at: Array in results[flown]["own"]:
					if absf(at[0] - look[0]) < 0.4:
						best = minf(best, Vector3(at[1], at[2], at[3]).distance_to(Vector3(look[1], look[2], look[3])))
				if best < INF:
					errors.append(best)
			errors.sort()
			_check("copy %d sees copy %d on its path" % [seer, flown], errors.size() > 30 and errors[int(errors.size() * 0.95)] < 0.8,
				"%d looks, 95 %% within %.2f m, worst %.2f" % [errors.size(), errors[int(errors.size() * 0.95)] if not errors.is_empty() else -1.0, errors.max() if not errors.is_empty() else -1.0])


## One of the three: flies by itself and writes down what it saw.
func _fly_as_copy() -> void:
	var copy := 0
	var file := ""
	for a in arguments:
		if a.begins_with("copy="):
			copy = int(a.trim_prefix("copy="))
		elif a.begins_with("file="):
			file = a.trim_prefix("file=")
	var app := await _start_app()
	var room: LanRoom = app.room
	app.main_menu.hide()
	app.lan_menu.open()
	var name := "Pilot %d" % copy
	if copy == 0:
		room.open(name, RemotePilot.describe_look("racing"))
		await _until(func() -> bool: return room.pilots.size() == 3, 40.0)
		await _real(0.3)
		room.prepare(_track(), 1, false)
	else:
		# One after the other, so that the numbers are known.
		await _until(func() -> bool: return not app.lan_menu._finder.rooms.is_empty() and int(app.lan_menu._finder.rooms.values()[0]["pilots"]) >= copy, 40.0)
		room.join("127.0.0.1", name, RemotePilot.describe_look("racing"))
	var start := [0.0]
	room.race_started.connect(func() -> void: start[0] = Time.get_unix_time_from_system())
	await _until(func() -> bool: return app.race.shared and app.race.state == RaceManager.State.RUNNING, 50.0)
	app.controller.enabled = false
	var pilot := AutoPilot.new()
	pilot.setup(app.drone)
	pilot.top_speed = 7.0 + copy
	var own := []
	var seen := {}
	var tick := 0
	while app.state == app.State.FLYING and tick < 240 * 70:
		var gate: Transform3D = app.race.gates[app.race.get_next_gate()]
		var type: String = app.race.track.gates[app.race.get_next_gate()].type
		pilot.fly_through(GateZone.get_center(type, gate), -gate.basis.z, 4.0)
		if app.drone.is_crashed:
			app.race.respawn()
		var now := Time.get_unix_time_from_system()
		if tick % 12 == 0:
			own.append([now, app.drone.global_position.x, app.drone.global_position.y, app.drone.global_position.z])
		if tick % 48 == 0 and app.race.clock > 1.0:
			for rival: RemotePilot in app.race.opponents:
				if rival.pilot.place == LanRoom.Place.FLYING:
					var p := rival.drone.global_position
					seen.get_or_add(str(rival.pilot.id), []).append([now, p.x, p.y, p.z])
		tick += 1
		await _ticks(1)
	await _until(func() -> bool: return room.stage == LanRoom.Stage.LOBBY, 60.0)
	await _real(0.5)
	# Only a copy that shows the final order reports at all.
	if not app.standings_screen.visible:
		return
	SaveManager.save_json(file, {"order": room.get_standings().map(func(p: LanRoom.Pilot) -> Array: return [p.name, snappedf(p.total, 0.001)]), "start": start[0], "own": own, "seen": seen})
	await _real(1.0)
	app.queue_free()
	await _ticks(2)
