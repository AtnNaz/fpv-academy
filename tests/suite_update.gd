extends TestSuite
## Updates: the release information, the download from a server of its own, unpacking, changing
## places with the old version, everything that can go wrong, and the question in the menu.
## parts: fetch problems app

var _server := TCPServer.new()
var _clients: Array[StreamPeerTCP] = []
var _answers := {}             # path -> PackedByteArray
var _asked: Array[String] = []
var _slow := false             # sends only the beginning of a package
var _base := ""
var _old_home := Updater.home


func run() -> void:
	_base = OS.get_user_data_dir() + "/test_update_%d" % OS.get_process_id()
	var port := 21000 + OS.get_process_id() % 20000
	_check("the test server runs", _server.listen(port, "127.0.0.1") == OK)
	Updater.home = "http://127.0.0.1:%d/releases" % port
	var parts := Array(arguments).filter(func(a: String) -> bool: return a.begins_with("part="))
	if parts.is_empty() or "part=fetch" in parts:
		_versions()
		_manifests()
		await _looking()
		for system: String in ["windows", "linux", "macos"]:
			await _replacing(system)
	if parts.is_empty() or "part=problems" in parts:
		await _problems()
	if parts.is_empty() or "part=app" in parts:
		await _in_the_app()
	Updater.home = _old_home
	_server.stop()
	Updater.remove_tree(_base)
	_check("nothing is left behind", not DirAccess.dir_exists_absolute(_base))


func _process(_delta: float) -> void:
	while _server.is_connection_available():
		_clients.append(_server.take_connection())
	for client: StreamPeerTCP in _clients.duplicate():
		client.poll()
		if client.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			_clients.erase(client)
			continue
		if client.get_available_bytes() == 0:
			continue
		var text: String = client.get_utf8_string(client.get_available_bytes())
		_asked.append(text)
		var path := text.get_slice(" ", 1)
		var found := _answers.has(path)
		var body: PackedByteArray = _answers.get(path, PackedByteArray())
		client.put_data(("HTTP/1.1 %s\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % ["200 OK" if found else "404 Not Found", body.size()]).to_utf8_buffer())
		if _slow and path.contains("/download/v"):
			client.put_data(body.slice(0, body.size() / 2))
			continue
		client.put_data(body)
		client.disconnect_from_host()


func _until(condition: Callable, seconds := 15.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await get_tree().process_frame
		OS.delay_usec(500)
	return condition.call()


func _versions() -> void:
	_check("0.10.0 is newer than 0.9.9", Updater.is_newer("0.10.0", "0.9.9") and not Updater.is_newer("0.9.9", "0.10.0"))
	_check("the same version is not newer", not Updater.is_newer("0.9.5", "0.9.5"))
	_check("odd versions are never newer", ["", "1", "v1.0.0", "1.0.0-beta", "9.9.9\n", "99999.0.0", "1.0.0/../x"].all(func(v: String) -> bool: return not Updater.is_newer(v, "0.1.0")))
	_check("the version of the project can be compared", Updater.is_newer("999.0.0", Updater.get_current_version()))
	_check("a project that runs from source is not replaced", not Updater.can_update())
	_check("the real address is GitHub over https", _old_home.begins_with("https://github.com/"))


func _manifest(version: String, file: Dictionary) -> Dictionary:
	return {"version": version, "notes": {"tr": "Yenilikler", "en": "News"}, "files": {"windows": file, "linux": file, "macos": file}}


func _manifests() -> void:
	var good := {"name": "FPVAcademy-Windows.zip", "size": 100, "sha256": "a".repeat(64)}
	_check("a proper answer is read", Updater.read_manifest(JSON.stringify(_manifest("1.2.3", good)), "windows").get("version") == "1.2.3")
	_check("a system without a package has no update", Updater.read_manifest(JSON.stringify(_manifest("1.2.3", good)), "freebsd").is_empty())
	var refused := 0
	var odd: Array[Dictionary] = [{"name": "../evil.zip"}, {"name": "a/b.zip"}, {"name": ""}, {"name": 5}, {"size": 0}, {"size": -4}, {"size": 9e12}, {"size": "100"},
		{"sha256": ""}, {"sha256": "z".repeat(64)}, {"sha256": null}]
	for change in odd:
		refused += int(Updater.read_manifest(JSON.stringify(_manifest("1.2.3", good.merged(change, true))), "windows").is_empty())
	_check("odd names, sizes and check sums are refused", refused == odd.size(), "%d of %d" % [refused, odd.size()])
	_check("answers that are not the expected form are refused", ["", "[]", "nonsense", "{}", "null", '{"version": "1.2.3", "files": []}', '{"version": 3, "files": {}}'].all(
		func(text: String) -> bool: return Updater.read_manifest(text, "windows").is_empty()))


func _updater(system := "windows") -> Updater:
	var u := Updater.new()
	u.system = system
	u.folder = _base + "/download/"
	u.application = _base + "/app/" + {"windows": "FPV Öğrenci & 1.exe", "linux": "FPVAcademy.x86_64", "macos": "FPV Academy.app"}[system]
	add_child(u)
	return u


func _offer(version: String, package: PackedByteArray, change := {}) -> void:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(package if not package.is_empty() else PackedByteArray([0]))
	var file := {"name": "package.bin", "size": package.size(), "sha256": hash.finish().hex_encode()}.merged(change, true)
	_answers = {"/releases/latest/download/update.json": JSON.stringify(_manifest(version, file)).to_utf8_buffer(),
		"/releases/download/v%s/package.bin" % version: package}


func _looking() -> void:
	var u := _updater()
	_offer("999.1.0", PackedByteArray([1, 2, 3]))
	_asked.clear()
	u.check()
	_check("a newer release is found", await _until(func() -> bool: return u.stage == Updater.Stage.AVAILABLE) and u.version == "999.1.0")
	_check("  ...with its notes", u.get_notes() in ["Yenilikler", "News"])
	_check("  ...without naming this computer", _asked.size() == 1 and _asked[0].contains("User-Agent: FPVAcademy\r\n") and not _asked[0].contains(OS.get_name()) and not _asked[0].contains("Godot"))
	_offer(Updater.get_current_version(), PackedByteArray([1]))
	u.check()
	_check("the installed version is the newest", await _until(func() -> bool: return u.stage == Updater.Stage.CURRENT))
	u.install()
	_check("  ...and is not installed again", u.stage == Updater.Stage.CURRENT)
	_offer("0.0.1", PackedByteArray([1]))
	u.check()
	_check("an older release is no update", await _until(func() -> bool: return u.stage == Updater.Stage.CURRENT))
	_answers.clear()
	u.check()
	_check("a release without the information is reported", await _until(func() -> bool: return u.stage == Updater.Stage.FAILED) and u.error == "UPDATE_ERR_ANSWER", u.error)
	_answers["/releases/latest/download/update.json"] = "x".repeat(200000).to_utf8_buffer()
	u.check()
	_check("an endless answer is cut off", await _until(func() -> bool: return u.stage == Updater.Stage.FAILED), u.error)
	u.queue_free()


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## The installed application and a package with a newer one, as tools/make_release.sh packs it.
func _prepare(system: String, u: Updater) -> PackedByteArray:
	Updater.remove_tree(_base)
	var inner := "/Contents/MacOS/FPV Academy" if system == "macos" else ""
	_write(u.application + inner, "MZ old")
	_write(_base + "/app/OKUBENI.txt", "keep")
	_write(_base + "/pack/note.txt", "x")
	var archive := _base + "/archive"
	match system:
		"windows":
			var zip := ZIPPacker.new()
			zip.open(archive)
			for entry: Array in [["FPVAcademy/OKUBENI.txt", "text"], ["FPVAcademy/FPVAcademy.exe", "MZ new"]]:
				zip.start_file(entry[0])
				zip.write_file(entry[1].to_utf8_buffer())
				zip.close_file()
			zip.close()
		"linux":
			_write(_base + "/pack/FPVAcademy/FPVAcademy.x86_64", "MZ new")
			OS.execute("tar", ["-czf", archive, "-C", _base + "/pack", "FPVAcademy"])
		"macos":
			_write(_base + "/pack/FPV Academy.app" + inner, "MZ new")
			OS.execute("/usr/bin/ditto", ["-c", "-k", "--keepParent", _base + "/pack/FPV Academy.app", archive])
	return FileAccess.get_file_as_bytes(archive)


func _get_installed(u: Updater) -> String:
	return FileAccess.get_file_as_string(u.application + ("/Contents/MacOS/FPV Academy" if u.system == "macos" else ""))


func _fetch(u: Updater) -> void:
	u.check()
	await _until(func() -> bool: return not u.is_busy())
	u.install()
	await _until(func() -> bool: return not u.is_busy())


func _replacing(system: String) -> void:
	if system == "macos" and OS.get_name() != "macOS":
		return
	var u := _updater(system)
	_offer("999.1.0", _prepare(system, u))
	await _fetch(u)
	_check("%s: the package is fetched and unpacked" % system, u.stage == Updater.Stage.READY, u.error)
	_check("  ...the old version is still in place", _get_installed(u) == "MZ old")
	_check("  ...then they change places", u.swap() and _get_installed(u) == "MZ new", _get_installed(u))
	if system == "linux" and OS.get_name() != "Windows":
		_check("  ...and it may be started", FileAccess.get_unix_permissions(u.application) & 0x40 != 0)
	u.clean_up()
	_check("  ...the rest is tidied up, other files stay", Array(DirAccess.get_directories_at(_base + "/app")) == (["FPV Academy.app"] if system == "macos" else [])
		and FileAccess.file_exists(_base + "/app/OKUBENI.txt") and DirAccess.get_files_at(u.folder).is_empty(), str(DirAccess.get_directories_at(_base + "/app")))
	u.queue_free()


func _problems() -> void:
	var u := _updater()
	var package := _prepare("windows", u)
	_offer("999.1.0", package, {"sha256": "b".repeat(64)})
	await _fetch(u)
	_check("a package with a wrong check sum is refused", u.stage == Updater.Stage.FAILED and u.error == "UPDATE_ERR_DAMAGED" and _get_installed(u) == "MZ old", u.error)
	_check("  ...and deleted", DirAccess.get_files_at(u.folder).is_empty() and DirAccess.get_directories_at(_base + "/app").is_empty())
	_offer("999.1.0", "no archive at all".to_utf8_buffer())
	await _fetch(u)
	_check("a package without a program is refused", u.error == "UPDATE_ERR_DAMAGED" and _get_installed(u) == "MZ old", u.error)
	_offer("999.1.0", package, {"size": 10})
	await _fetch(u)
	_check("a package larger than announced is refused", u.error == "UPDATE_ERR_DOWNLOAD", u.error)
	_offer("999.1.0", package)
	_answers.erase("/releases/download/v999.1.0/package.bin")
	await _fetch(u)
	_check("a missing package is reported", u.error == "UPDATE_ERR_DOWNLOAD", u.error)
	_offer("999.1.0", package)
	_slow = true
	u.check()
	await _until(func() -> bool: return not u.is_busy())
	u.install()
	_check("the progress is shown", await _until(func() -> bool: return u.progress > 0.2) and u.stage == Updater.Stage.LOADING)
	var before := Time.get_ticks_msec()
	u.cancel()
	_check("the download can be cancelled at once", Time.get_ticks_msec() - before < 1000 and u.stage == Updater.Stage.AVAILABLE and _get_installed(u) == "MZ old")
	u.stalled = 1500
	u.install()
	_check("a download that stops is given up", await _until(func() -> bool: return u.stage == Updater.Stage.FAILED, 6.0) and u.error == "UPDATE_ERR_DOWNLOAD", u.error)
	u.stalled = Updater.STALLED
	_slow = false
	u.install()
	await _until(func() -> bool: return not u.is_busy())
	_check("  ...and started again", u.stage == Updater.Stage.READY, u.error)
	DirAccess.remove_absolute(_base + "/app/" + Updater.WORK + "/new")
	_check("without the new file nothing changes", not u.swap() and u.stage == Updater.Stage.FAILED and _get_installed(u) == "MZ old")
	if OS.get_name() != "Windows":
		FileAccess.set_unix_permissions(_base + "/app", 0x16d)       # r-xr-xr-x
		await _fetch(u)
		_check("a folder that cannot be written to is noticed before the download", u.error == "UPDATE_ERR_FOLDER" and u.progress < 1.0, u.error)
		FileAccess.set_unix_permissions(_base + "/app", 0x1ed)
	u.application = "/private/var/folders/x/AppTranslocation/1/d/FPV Academy.app"
	await _fetch(u)
	_check("a copy that macOS runs from elsewhere asks to be moved", u.error == "UPDATE_ERR_MOVE", u.error)
	u.queue_free()


func _in_the_app() -> void:
	get_tree().root.size = Vector2i(1920, 1080)
	SettingsManager.set_value("map", "park")
	var app: Node = load("res://scenes/main/main.tscn").instantiate()
	add_child(app)
	while app.state == app.State.LOADING:
		await get_tree().process_frame
	_check("a project from source does not look for updates", app.updater.stage == Updater.Stage.IDLE and app.main_menu.visible)
	app.settings_menu.open()
	app.settings_menu._open_page(5)
	await get_tree().process_frame
	await get_tree().process_frame
	_check("  ...and the settings say so", app.settings_menu._update_button.disabled and app.settings_menu._update_state.text == "UPDATE_NOT_HERE")
	_check("the settings fit on the screen", app.settings_menu.back_button.get_global_rect().end.y <= app.settings_menu.get_viewport_rect().end.y - 20.0)
	app.settings_menu.hide()
	var u: Updater = app.updater
	u.system = "windows"
	u.folder = _base + "/download/"
	u.application = _base + "/app/game.exe"
	_offer("999.1.0", _prepare("windows", u))
	app.main_menu.hide()
	app.map_menu.open()
	u.check()
	await _until(func() -> bool: return u.stage == Updater.Stage.AVAILABLE)
	await get_tree().process_frame
	_check("the question does not cover another screen", not app.update_screen.visible)
	app.map_menu.close()
	_check("it appears in the main menu", await _until(func() -> bool: return app.update_screen.visible) and not app.main_menu.visible)
	_check("  ...with both versions", app.update_screen._headline.text.contains("999.1.0") and app.update_screen._headline.text.contains(Updater.get_current_version()))
	_check("  ...and waits for an answer", u.stage == Updater.Stage.AVAILABLE and app.update_screen._install.disabled)
	await _until(func() -> bool: return not app.update_screen._install.disabled)
	var screen: Rect2 = app.update_screen.get_viewport_rect()
	_check("everything fits", app.update_screen.find_children("*", "Button", true, false).all(func(b: Button) -> bool: return not b.visible or screen.encloses(b.get_global_rect())))
	app.update_screen._later.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("\"later\" leads back to the menu and is not asked again", app.main_menu.visible and not app.update_screen.visible)
	SettingsManager.set_value("updates", "off")
	app._update_offered = false
	await get_tree().process_frame
	await get_tree().process_frame
	_check("switched off, nothing is offered", not app.update_screen.visible)
	# The last step would close this test, so only the way to it is taken.
	app.update_screen.restart_requested.disconnect(app._restart_updated)
	var ready := []
	app.update_screen.restart_requested.connect(func() -> void: ready.append(true))
	SettingsManager.set_value("updates", "auto")
	SettingsManager.set_value("update_tried", "999.1.0")
	await _until(func() -> bool: return app.update_screen.visible)
	await get_tree().process_frame
	_check("a version that failed before is not installed without a question", app.update_screen.visible and u.stage == Updater.Stage.AVAILABLE)
	app.update_screen._later.pressed.emit()
	SettingsManager.set_value("update_tried", "")
	app._update_offered = false
	_check("\"by itself\" installs without a question", await _until(func() -> bool: return u.stage == Updater.Stage.READY) and not ready.is_empty(), u.error)
	_check("  ...and cannot be left any more", not app.update_screen._later.visible and app.update_screen._on_cancel() and app.update_screen.visible)
	app.queue_free()
	await get_tree().process_frame
	SettingsManager.set_value("updates", "ask")
