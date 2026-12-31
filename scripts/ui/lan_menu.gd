class_name LanMenu
extends MenuScreen
## Race with the other computers of the class: find or open a room, then wait in it.

const PLACES := {LanRoom.Place.LOBBY: "LAN_PLACE_LOBBY", LanRoom.Place.LOADING: "LAN_PLACE_LOADING", LanRoom.Place.READY: "LAN_PLACE_READY",
	LanRoom.Place.FLYING: "LAN_PLACE_FLYING", LanRoom.Place.FINISHED: "", LanRoom.Place.GONE: "LAN_PLACE_GONE"}

var room: LanRoom

var _finder := LanFinder.new()
var _search := VBoxContainer.new()
var _lobby := VBoxContainer.new()
var _rooms := VBoxContainer.new()
var _none := UIStyle.label("LAN_SEARCHING", 24, UIStyle.MUTED)
var _address := LineEdit.new()
var _notice := UIStyle.label("", 24, UIStyle.RED_BRIGHT, UIStyle.bold())
var _heading := UIStyle.label("", 34, UIStyle.TEXT, UIStyle.bold())
var _status := UIStyle.label("", 23, UIStyle.MUTED)
var _table := GridContainer.new()
var _owner_form := UIForm.new()
var _create: Button
var _start: Button
var _end: Button
var _tracks: Array[TrackData] = []
var _track := 0


func _ready() -> void:
	setup_frame("LAN_TITLE")
	side_bar.custom_minimum_size.x = 420
	_create = UIStyle.menu_button("LAN_CREATE", _open_room, true)
	_start = UIStyle.menu_button("LAN_START", _start_race, true)
	_end = UIStyle.menu_button("LAN_END_RACE", func() -> void: room.end_race())
	for b: Button in [_create, _start, _end]:
		b.custom_minimum_size.x = 0
		side_bar.add_child(b)
	var help := UIStyle.label("LAN_HELP", 20, UIStyle.MUTED)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side_bar.add_child(help)
	add_back_button()
	add_child(_finder)
	_finder.found.connect(_show_rooms)
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(_notice)
	_build_search()
	_build_lobby()


func _build_search() -> void:
	_search.size_flags_vertical = SIZE_EXPAND_FILL
	_search.add_theme_constant_override("separation", 14)
	content.add_child(_search)
	_search.add_child(UIStyle.label("LAN_ROOMS", 34, UIStyle.TEXT, UIStyle.bold()))
	_search.add_child(_none)
	_rooms = add_scroll(_search)
	_search.add_child(UIStyle.label("LAN_BY_ADDRESS", 21, UIStyle.MUTED, UIStyle.bold()))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 14)
	_search.add_child(line)
	_address.placeholder_text = "192.168.1.20"
	_address.max_length = 40
	_address.custom_minimum_size.x = 380
	_address.text_submitted.connect(func(_t: String) -> void: _join(_address.text))
	line.add_child(_address)
	var go := Button.new()
	go.text = "LAN_JOIN"
	go.pressed.connect(func() -> void: _join(_address.text))
	line.add_child(go)


func _build_lobby() -> void:
	_lobby.size_flags_vertical = SIZE_EXPAND_FILL
	_lobby.add_theme_constant_override("separation", 14)
	content.add_child(_lobby)
	_lobby.add_child(_heading)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby.add_child(_status)
	_owner_form.choice("LAN_TRACK", _get_track_names, func() -> int: return _track, func(i: int) -> void: _track = i)
	_owner_form.setting_choice("RACE_LAPS", "race_laps", {1: "1", 2: "2", 3: "3", 5: "5", 10: "10"})
	_owner_form.setting_toggle("LAN_SAME_DRONE", "lan_same_drone")
	_owner_form.setting_toggle("LAN_OWNER_FLIES", "lan_owner_flies")
	_lobby.add_child(_owner_form)
	_lobby.add_child(UIStyle.label("LAN_PILOTS", 21, UIStyle.MUTED, UIStyle.bold()))
	_table.columns = 3
	_table.add_theme_constant_override("h_separation", 50)
	_table.add_theme_constant_override("v_separation", 8)
	add_scroll(_lobby).add_child(_table)


func bind_room(new_room: LanRoom) -> void:
	room = new_room
	room.entered.connect(func() -> void:
		_notice.text = ""
		_refresh()
		if visible:
			(_start if room.is_owner() else back_button).grab_focus())
	room.changed.connect(_refresh)
	room.closed.connect(func(reason: String) -> void:
		_refresh()
		show_notice(reason))


## A translation key, or "" for none.
func show_notice(key: String) -> void:
	_notice.text = (tr(key) % LanRoom.get_version() if key == "LAN_ERR_VERSION" else tr(key)) if key != "" else ""
	_notice.visible = key != ""


func _on_open() -> void:
	show_notice("")
	_load_tracks()
	_owner_form.refresh()
	_refresh()
	(_create if _create.visible else (_start if _start.visible and not _start.disabled else back_button)).grab_focus()


func close() -> void:
	room.leave()
	_finder.stop()
	super()


func _on_cancel() -> bool:
	if room.is_open() or room.is_joining():
		room.leave()               # first out of the room, then out of the screen
		_refresh()
		_create.grab_focus()
		return true
	return false


## Tracks on maps that every computer has.
func _load_tracks() -> void:
	_tracks = TrackData.list_all().filter(func(t: TrackData) -> bool: return t.map in EnvironmentManager.MAPS and t.gates.size() >= TrackData.MIN_GATES)
	_track = clampi(_track, 0, _tracks.size() - 1)


func _get_track_names() -> Dictionary:
	var names := {}
	for i in _tracks.size():
		names[i] = _tracks[i].get_display_name()
	return names


func _open_room() -> void:
	_finder.stop()
	room.owner_flies = SettingsManager.get_value("lan_owner_flies")
	var problem := room.open(ProfileManager.get_active()["name"], RemotePilot.describe_look(SettingsManager.get_value("drone")))
	_refresh()
	show_notice(problem)


func _join(address: String) -> void:
	show_notice("")
	var problem := room.join(address, ProfileManager.get_active()["name"], RemotePilot.describe_look(SettingsManager.get_value("drone")))
	_refresh()
	show_notice(problem)


func _start_race() -> void:
	room.owner_flies = SettingsManager.get_value("lan_owner_flies")
	if room.pilots.size() < 2 and not room.owner_flies:
		show_notice("LAN_ERR_ALONE")
		return
	show_notice("")
	room.prepare(_tracks[_track], SettingsManager.get_value("race_laps"), SettingsManager.get_value("lan_same_drone"))


func _refresh() -> void:
	if room == null or not visible:
		if not visible:
			_finder.stop()
		return
	var inside := room.is_open()
	_search.visible = not inside
	_lobby.visible = inside
	_create.visible = not inside
	_create.disabled = room.is_joining()
	_start.visible = inside and room.is_owner() and room.stage == LanRoom.Stage.LOBBY
	_end.visible = inside and room.is_owner() and room.stage != LanRoom.Stage.LOBBY
	_owner_form.visible = _start.visible
	back_button.text = "LAN_LEAVE" if inside else "MENU_BACK"
	if inside:
		_finder.stop()
		_show_pilots()
	elif not _finder.is_searching() and not room.is_joining():
		_finder.search()
	if not inside:
		_show_rooms()


func _show_rooms() -> void:
	for child in _rooms.get_children():
		_rooms.remove_child(child)
		child.queue_free()
	_none.text = "LAN_JOINING" if room.is_joining() else "LAN_SEARCHING"
	_none.visible = room.is_joining() or _finder.rooms.is_empty()
	if room.is_joining():
		return
	for address: String in _finder.rooms:
		var r: Dictionary = _finder.rooms[address]
		var b := Button.new()
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = tr("LAN_ROOM") % [r["name"], r["pilots"], r["most"]]
		if r["version"] != LanRoom.get_version():
			b.text += "   ·   " + tr("LAN_OTHER_VERSION") % r["version"]
			b.disabled = true
		elif r["racing"]:
			b.text += "   ·   " + tr("LAN_RACING")
		b.pressed.connect(_join.bind(address))
		_rooms.add_child(b)


func _show_pilots() -> void:
	_heading.text = tr("LAN_OWN_ROOM") if room.is_owner() else tr("LAN_ROOM_OF") % (room.pilots[0].name if room.pilots.has(0) else "")
	if room.stage != LanRoom.Stage.LOBBY:
		_status.text = tr("LAN_RACE_RUNS")
	elif room.is_owner():
		var addresses := LanRoom.get_addresses()
		_status.text = tr("LAN_YOUR_ADDRESS") % ", ".join(addresses) if not addresses.is_empty() else tr("LAN_NO_NETWORK")
	else:
		_status.text = tr("LAN_WAIT_FOR_OWNER")
	for child in _table.get_children():
		_table.remove_child(child)
		child.queue_free()
	var standings := room.get_standings()
	for p: LanRoom.Pilot in room.pilots.values():
		if not p in standings:
			standings.append(p)
	for i in standings.size():
		var p := standings[i]
		var name_label := UIStyle.label(p.name + ("  ·  " + tr("LAN_YOU") if p.id == room.own_id else ""), 25, SurfaceLibrary.DEFINITIONS["plastic_" + p.color()][1], UIStyle.bold())
		var place := UIStyle.label("%d." % (i + 1) if p.slot >= 0 else "–", 25, UIStyle.MUTED)
		for l: Label in [place, name_label, UIStyle.label(describe(p), 25)]:
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			_table.add_child(l)


## What a pilot is doing or has reached.
static func describe(p: LanRoom.Pilot) -> String:
	if p.place == LanRoom.Place.FINISHED:
		return HUD.format_time(p.total)
	var text := String(TranslationServer.translate(PLACES[p.place]))
	return text % p.passed if p.place == LanRoom.Place.FLYING else text
