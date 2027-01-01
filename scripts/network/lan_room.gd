class_name LanRoom
extends Node
## A race between computers of one local network, without internet or a server: one of them
## opens the room, the others join. Everybody flies the own drone on the own computer and
## tells the room where it is; the owner of the room passes that on, starts the race and
## keeps the order.
##
## Nothing that arrives is trusted: every message is checked for type and size, objects are
## never decoded, and only the owner can start or end anything.

signal entered                              # joined or opened
signal closed(reason: String)               # translation key, "" if it was the own wish
signal changed                              # pilots, their places or the stage
signal race_prepared(plan: Dictionary)      # load the map, then call report_loaded()
signal race_started                         # the countdown begins now
signal race_ended                           # nobody flies any more, or the owner ended it

enum Stage { LOBBY, LOADING, RACING }
enum Place { LOBBY, LOADING, READY, FLYING, FINISHED, GONE }
## Messages: from a pilot to the owner, then from the owner to the pilots.
enum { HELLO, LOADED, PROGRESS, FINISH, GIVE_UP, STATE, WELCOME, REFUSED, ROSTER, PREPARE, GO, END, STATES }

const PORT := 47811
const PROTOCOL := 1
const MAX_PILOTS := 16
const NAME_LENGTH := 24
const LONGEST_MESSAGE := 65536
const JOIN_TIME := 6.0                      # s to get an answer
const LOAD_TIME := 60.0                     # s until the race starts without the slowest
const STATE_RATE := 1.0 / 30.0
const LEAD := 0.3                           # s between "go" and the countdown, evens out the way
const STATE_SIZE := 35
const COLORS: Array[String] = ["red", "cyan", "yellow", "green", "purple", "orange", "pink", "white",
	"blue", "red", "cyan", "yellow", "green", "purple", "orange", "pink"]


class Pilot:
	var id := 0                 # 0 is the owner
	var name := ""
	var look := {}
	var place := Place.LOBBY
	var passed := 0
	var total := 0.0            # with penalties, when finished
	var best := 0.0
	var slot := -1              # on the starting grid, -1 = not in this race
	var peer := 0
	# Where the drone was, see add_state()
	var samples: Array[Array] = []
	var offset := INF

	func color() -> String:
		return COLORS[id % COLORS.size()]

	func is_racing() -> bool:
		return slot >= 0 and place in [Place.LOADING, Place.READY, Place.FLYING]


## Another port for tests, so that they never meet a real room.
static var port := PORT

var stage := Stage.LOBBY
var own_id := -1
var pilots := {}               # id -> Pilot
var plan := {}                 # of the race being flown, or of the last one
var owner_flies := true

var _peer: ENetMultiplayerPeer
var _is_owner := false
var _ids := {}                 # peer -> pilot id, only for the owner
var _hello := {}
var _finder := LanFinder.new()
var _deadline := 0             # ms, for the answer or for the slowest computer
var _start_at := -1            # ms, when the countdown begins
var _state_wait := 0.0
var _roster_wait := -1.0
var _own_state := PackedByteArray()
## Who came and went, [peer, came]. Dealt with after polling: closing a connection while it
## reports something crashes the engine.
var _events: Array[Array] = []


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	add_child(_finder)


func is_open() -> bool:
	return _peer != null and own_id >= 0


func is_owner() -> bool:
	return _is_owner


func is_joining() -> bool:
	return _peer != null and own_id < 0


func get_own() -> Pilot:
	return pilots.get(own_id)


# --- opening, joining, leaving --------------------------------------------------------

## Returns "" or the translation key of what went wrong.
func open(pilot_name: String, look: Dictionary) -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(port, MAX_PILOTS + 8) != OK:
		return "LAN_ERR_PORT"
	_connect(peer)
	_is_owner = true
	own_id = 0
	_add_pilot(0, pilot_name, look)
	_finder.answer(port, _describe)
	entered.emit()
	changed.emit()
	return ""


func join(address: String, pilot_name: String, look: Dictionary) -> String:
	leave()
	address = address.strip_edges()
	if not address.is_valid_ip_address():
		return "LAN_ERR_ADDRESS"
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, port) != OK:
		return "LAN_ERR_ADDRESS"
	_connect(peer)
	_hello = {"protocol": PROTOCOL, "version": get_version(), "name": clean_name(pilot_name), "look": look}
	_deadline = Time.get_ticks_msec() + int(JOIN_TIME * 1000.0)
	return ""


func leave() -> void:
	_shut("", false)


static func get_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version"))


static func clean_name(text: String) -> String:
	var clean := text.strip_edges().replace("\n", " ").replace("\t", " ").left(NAME_LENGTH)
	return clean if clean != "" else "Pilot"


## Addresses the others can type in when they do not find the room by themselves.
static func get_addresses() -> PackedStringArray:
	var found := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and (a.begins_with("192.168.") or a.begins_with("10.") or _is_172(a)):
			found.append(a)
	return found


static func _is_172(a: String) -> bool:
	return a.begins_with("172.") and int(a.get_slice(".", 1)) in range(16, 32)


func _connect(peer: ENetMultiplayerPeer) -> void:
	_peer = peer
	_events.clear()
	_peer.peer_connected.connect(_note_connected)
	_peer.peer_disconnected.connect(_note_disconnected)


func _shut(reason: String, tell := true) -> void:
	if _peer == null:
		return
	var peer := _peer
	_peer = null
	_finder.stop()
	peer.peer_connected.disconnect(_note_connected)
	peer.peer_disconnected.disconnect(_note_disconnected)
	_events.clear()
	peer.close()
	_is_owner = false
	own_id = -1
	pilots.clear()
	_ids.clear()
	plan = {}
	stage = Stage.LOBBY
	_start_at = -1
	_roster_wait = -1.0
	_own_state.clear()
	if tell:
		closed.emit(reason)


func _exit_tree() -> void:
	leave()


# --- what the owner does ---------------------------------------------------------------

## Everybody in the room takes part, whatever screen they look at.
func prepare(track: TrackData, laps: int, same_drone: bool) -> void:
	if not _is_owner or stage != Stage.LOBBY:
		return
	var slots := {}
	for id: int in pilots:
		var p: Pilot = pilots[id]
		p.slot = -1
		p.passed = 0
		p.total = 0.0
		p.best = 0.0
		p.place = Place.LOBBY
		p.samples.clear()
		if id != 0 or owner_flies:
			p.slot = slots.size()
			p.place = Place.LOADING
			slots[id] = p.slot
	if slots.is_empty():
		return
	stage = Stage.LOADING
	_deadline = Time.get_ticks_msec() + int(LOAD_TIME * 1000.0)
	var message := {"track": track.to_dict(), "title": track.title, "builtin": track.builtin, "laps": laps, "same_drone": same_drone, "slots": slots}
	_send_roster()
	_send(0, [PREPARE, message])
	plan = message
	if slots.has(0):
		race_prepared.emit(plan)       # who only watches stays in the room


func end_race() -> void:
	if not _is_owner or stage == Stage.LOBBY:
		return
	for p: Pilot in pilots.values():
		if p.is_racing():
			p.place = Place.GONE
	_finish_race()


func _finish_race() -> void:
	stage = Stage.LOBBY
	_start_at = -1
	_send_roster()
	_send(0, [END])
	race_ended.emit()
	changed.emit()


## Starts the race once every computer has loaded the map, or without the slowest.
func _check_loaded(out_of_time := false) -> void:
	if stage != Stage.LOADING:
		return
	var racing := pilots.values().filter(func(p: Pilot) -> bool: return p.is_racing())
	if racing.is_empty():
		_finish_race()
		return
	var ready := racing.filter(func(p: Pilot) -> bool: return p.place == Place.READY)
	if ready.is_empty() or (ready.size() < racing.size() and not out_of_time):
		return
	stage = Stage.RACING
	for p: Pilot in ready:
		_let_go(p)
	_send_roster()


## A message needs half a round trip; the others wait that much longer.
func _let_go(p: Pilot) -> void:
	p.place = Place.FLYING
	if p.id == 0:
		_start_at = Time.get_ticks_msec() + int(LEAD * 1000.0)
		return
	var link := _peer.get_peer(p.peer)
	var way := 0.0
	if link != null:
		# The mean starts at half a second and comes down slowly; the last one is nearer the truth.
		way = minf(link.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME), link.get_statistic(ENetPacketPeer.PEER_LAST_ROUND_TRIP_TIME)) / 2000.0
	_send(p.peer, [GO, LEAD - minf(way, 0.1)])


func _check_over() -> void:
	if stage == Stage.RACING and not pilots.values().any(func(p: Pilot) -> bool: return p.is_racing()):
		_finish_race()


## Best first: those who arrived by their time, then those on the way by gates passed.
func get_standings() -> Array[Pilot]:
	var list: Array[Pilot] = []
	for p: Pilot in pilots.values():
		if p.slot >= 0:
			list.append(p)
	list.sort_custom(func(a: Pilot, b: Pilot) -> bool:
		if (a.place == Place.FINISHED) != (b.place == Place.FINISHED):
			return a.place == Place.FINISHED
		if a.place == Place.FINISHED:
			return a.total < b.total if a.total != b.total else a.id < b.id
		if (a.place == Place.GONE) != (b.place == Place.GONE):
			return b.place == Place.GONE
		return a.passed > b.passed if a.passed != b.passed else a.id < b.id)
	return list


## The order as it stands, to keep: pilots who leave the room disappear from it.
func get_result() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for p in get_standings():
		result.append({"name": p.name, "color": p.color(), "own": p.id == own_id, "finished": p.place == Place.FINISHED,
			"total": p.total, "best": p.best, "passed": p.passed})
	return result


# --- what every pilot reports --------------------------------------------------------------

func report_loaded() -> void:
	_report([LOADED])


func report_progress(passed: int) -> void:
	_report([PROGRESS, passed])


func report_finish(passed: int, total: float, best: float) -> void:
	_report([FINISH, passed, total, best])


func report_gone() -> void:
	_report([GIVE_UP])


## Position and movement of the own drone; sent on at a steady rate.
func report_state(drone: Drone) -> void:
	_own_state = pack_state(drone, Time.get_ticks_msec())


func _report(message: Array) -> void:
	if not is_open():
		return
	if _is_owner:
		_on_report(get_own(), message)
	else:
		_send(1, message)


# --- messages -------------------------------------------------------------------------------

## to: 0 = all, 1 = the owner.
func _send(to: int, message: Array, reliable := true) -> void:
	if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if to == 0 and _ids.is_empty():
		return
	_peer.set_target_peer(to)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if reliable else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE
	_peer.put_packet(var_to_bytes(message))


func _process(delta: float) -> void:
	if _peer == null:
		return
	_peer.poll()
	for came: bool in [true, false]:
		if not came:
			_read_messages()
		for event: Array in _events.duplicate():
			if event[1] == came and _peer != null:
				_events.erase(event)
				if came:
					_on_peer_connected(event[0])
				else:
					_on_peer_disconnected(event[0])
	if _peer == null:
		return
	if own_id < 0:
		if Time.get_ticks_msec() > _deadline or _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
			_shut("LAN_ERR_NO_ANSWER")
		return
	if _is_owner:
		_run_room(delta)
	if _start_at >= 0 and Time.get_ticks_msec() >= _start_at:
		_start_at = -1
		race_started.emit()
	_pass_on_states(delta)


func _read_messages() -> void:
	while _peer != null and _peer.get_available_packet_count() > 0:
		var from := _peer.get_packet_peer()
		var bytes := _peer.get_packet()
		if bytes.size() < 8 or bytes.size() > LONGEST_MESSAGE:
			continue
		var message: Variant = bytes_to_var(bytes)
		if message is Array and not message.is_empty() and message[0] is int:
			if _is_owner:
				_on_pilot_message(from, message)
			elif from == 1:
				_on_owner_message(message)


func _note_connected(id: int) -> void:
	_events.append([id, true])


func _note_disconnected(id: int) -> void:
	_events.append([id, false])


func _run_room(delta: float) -> void:
	if stage == Stage.LOADING:
		_check_loaded(Time.get_ticks_msec() > _deadline)
	if _roster_wait >= 0.0:
		_roster_wait -= delta
		if _roster_wait < 0.0:
			_send_roster()


func _on_peer_connected(id: int) -> void:
	var link := _peer.get_peer(id)
	if link != null:
		# Loading a large map keeps a computer busy for a while; that is no reason to drop it.
		link.set_timeout(32, 20000, 40000)
	if not _is_owner:
		_send(1, [HELLO, _hello])


func _on_peer_disconnected(id: int) -> void:
	if not _is_owner:
		_shut("LAN_ERR_NO_ANSWER" if own_id < 0 else "LAN_CLOSED")
		return
	if not _ids.has(id):
		return
	(pilots[_ids[id]] as Pilot).place = Place.GONE     # whoever still draws it sees that
	pilots.erase(_ids[id])
	_ids.erase(id)
	_send_roster()
	_check_loaded()
	_check_over()


## From a pilot to the owner.
func _on_pilot_message(peer: int, message: Array) -> void:
	if message[0] == HELLO:
		_on_hello(peer, message)
	elif _ids.has(peer):
		_on_report(pilots[_ids[peer]], message)


func _on_hello(peer: int, message: Array) -> void:
	if _ids.has(peer):
		return
	var info: Dictionary = message[1] if message.size() > 1 and message[1] is Dictionary else {}
	var reason := ""
	if not info.get("protocol") is int or info["protocol"] != PROTOCOL or str(info.get("version")) != get_version():
		reason = "LAN_ERR_VERSION"
	elif pilots.size() >= MAX_PILOTS:
		reason = "LAN_ERR_FULL"
	if reason != "":
		_send(peer, [REFUSED, reason, get_version()])
		return
	var id := 1
	while pilots.has(id):
		id += 1
	_ids[peer] = id
	_add_pilot(id, str(info.get("name", "")), info.get("look", {}) if info.get("look") is Dictionary else {}).peer = peer
	_send(peer, [WELCOME, id])
	_send_roster()


func _on_report(p: Pilot, message: Array) -> void:
	match message[0]:
		STATE:
			if message.size() > 1 and message[1] is PackedByteArray and message[1].size() == STATE_SIZE and p.id != 0:
				add_state(p, message[1])
		LOADED:
			if p.place != Place.LOADING:
				return
			p.place = Place.READY
			if stage == Stage.RACING:
				_let_go(p)          # the others did not wait for this one
			_roster_soon()
			_check_loaded()
		PROGRESS:
			if p.place == Place.FLYING and message.size() > 1 and message[1] is int:
				p.passed = clampi(message[1], p.passed, 100000)
				_roster_soon()
		FINISH:
			if p.place != Place.FLYING or message.size() < 4 or not message[1] is int or not message[2] is float or not message[3] is float:
				return
			if not is_finite(message[2]) or not is_finite(message[3]) or message[2] <= 0.0:
				return
			p.passed = clampi(message[1], p.passed, 100000)
			p.total = message[2]
			p.best = message[3]
			p.place = Place.FINISHED
			_roster_soon()
			_check_over()
		GIVE_UP:
			if p.is_racing():
				p.place = Place.GONE
				_roster_soon()
				_check_loaded()
				_check_over()


## From the owner to a pilot.
func _on_owner_message(message: Array) -> void:
	match message[0]:
		WELCOME:
			if own_id < 0 and message.size() > 1 and message[1] is int and message[1] > 0:
				own_id = message[1]
				_add_pilot(own_id, _hello["name"], _hello["look"])
				entered.emit()
		REFUSED:
			var reason := str(message[1]) if message.size() > 1 else ""
			_shut(reason if reason in ["LAN_ERR_VERSION", "LAN_ERR_FULL"] else "LAN_ERR_NO_ANSWER")
		ROSTER:
			if own_id >= 0 and message.size() > 2 and message[1] is int and message[2] is Array:
				_read_roster(message[1], message[2])
		PREPARE:
			if own_id >= 0 and message.size() > 1 and message[1] is Dictionary:
				var wanted := check_plan(message[1])
				if wanted.is_empty():
					report_gone()
					return
				plan = wanted
				for p: Pilot in pilots.values():
					p.samples.clear()
				if plan["slots"].has(own_id):
					race_prepared.emit(plan)
		GO:
			if own_id >= 0 and message.size() > 1 and message[1] is float:
				_start_at = Time.get_ticks_msec() + int(clampf(message[1], 0.0, LEAD) * 1000.0)
		END:
			if own_id >= 0:
				_start_at = -1
				race_ended.emit()
		STATES:
			if own_id < 0 or message.size() < 2 or not message[1] is PackedByteArray:
				return
			var all: PackedByteArray = message[1]
			for at in range(0, all.size() - STATE_SIZE, STATE_SIZE + 1):
				if all[at] != own_id and pilots.has(all[at]):
					add_state(pilots[all[at]], all.slice(at + 1, at + 1 + STATE_SIZE))


func _add_pilot(id: int, pilot_name: String, look: Dictionary) -> Pilot:
	var p := Pilot.new()
	p.id = id
	p.name = clean_name(pilot_name)
	p.look = RemotePilot.check_look(look)
	pilots[id] = p
	return p


## Several things often change together; one message is enough.
func _roster_soon() -> void:
	if _roster_wait < 0.0:
		_roster_wait = 0.1
	changed.emit()


func _send_roster() -> void:
	_roster_wait = -1.0
	var list := []
	for p: Pilot in pilots.values():
		list.append([p.id, p.name, p.place, p.passed, p.total, p.best, p.slot, p.look])
	_send(0, [ROSTER, stage, list])
	changed.emit()


func _read_roster(new_stage: int, list: Array) -> void:
	stage = clampi(new_stage, 0, Stage.RACING) as Stage
	var seen := {}
	for entry: Variant in list.slice(0, MAX_PILOTS):
		if not entry is Array or entry.size() != 8 or not entry[0] is int or not entry[1] is String or not entry[2] is int \
				or not entry[3] is int or not entry[4] is float or not entry[5] is float or not entry[6] is int or not entry[7] is Dictionary:
			continue
		var id: int = entry[0]
		var p: Pilot = pilots[id] if pilots.has(id) else _add_pilot(id, entry[1], entry[7])
		p.place = clampi(entry[2], 0, Place.GONE) as Place
		p.passed = entry[3]
		p.total = entry[4]
		p.best = entry[5]
		p.slot = entry[6]
		seen[id] = true
	for id: int in pilots.keys():
		if not seen.has(id) and id != own_id:
			(pilots[id] as Pilot).place = Place.GONE
			pilots.erase(id)
	changed.emit()


## A plan from the network, or {} if anything about it is wrong.
static func check_plan(d: Dictionary) -> Dictionary:
	if not d.get("track") is Dictionary or not d.get("laps") is int or not d.get("same_drone") is bool \
			or not d.get("builtin") is bool or not d.get("title") is String or not d.get("slots") is Dictionary:
		return {}
	var track: Dictionary = d["track"]
	if not track.get("map") is String or not track["map"] in EnvironmentManager.MAPS or not track.get("gates") is Array or not track.get("start") is Dictionary:
		return {}
	var numbers := [track["start"].get("heading_deg")]
	if not track["start"].get("position") is Array or track["start"]["position"].size() != 2:
		return {}
	numbers.append_array(track["start"]["position"])
	if track["gates"].size() < TrackData.MIN_GATES or track["gates"].size() > 200:
		return {}
	for g: Variant in track["gates"]:
		if not g is Dictionary or not g.get("position") is Array or g["position"].size() != 3:
			return {}
		numbers.append(g.get("heading_deg"))
		numbers.append_array(g["position"])
	for n: Variant in numbers:
		if not (n is float or n is int) or not is_finite(n) or absf(n) > 10000.0:
			return {}
	for id: Variant in d["slots"]:
		if not id is int or not d["slots"][id] is int or d["slots"][id] < 0 or d["slots"][id] >= MAX_PILOTS:
			return {}
	return {"track": track, "title": d["title"].left(60), "builtin": d["builtin"], "laps": clampi(d["laps"], 1, 10),
		"same_drone": d["same_drone"], "slots": d["slots"]}


# --- where the drones are ----------------------------------------------------------------------

func _pass_on_states(delta: float) -> void:
	_state_wait -= delta
	if _state_wait > 0.0 or stage == Stage.LOBBY:
		return
	_state_wait = maxf(_state_wait + STATE_RATE, 0.0)
	var own := get_own()
	var flying := not _own_state.is_empty() and own != null and own.slot >= 0
	if not _is_owner:
		if flying:
			_send(1, [STATE, _own_state], false)
			_own_state = PackedByteArray()
		return
	var all := PackedByteArray()
	if flying:
		all.append(0)
		all.append_array(_own_state)
		_own_state = PackedByteArray()
	for p: Pilot in pilots.values():
		if p.id != 0 and not p.samples.is_empty() and p.place in [Place.READY, Place.FLYING, Place.FINISHED]:
			all.append(p.id)
			all.append_array(p.samples.back()[6])
	if not all.is_empty():
		_send(0, [STATES, all], false)


static func pack_state(drone: Drone, time_ms: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(STATE_SIZE)
	var p := drone.global_position
	var q := drone.global_basis.get_rotation_quaternion()
	var v := drone.linear_velocity
	b.encode_u32(0, time_ms)
	b.encode_float(4, p.x)
	b.encode_float(8, p.y)
	b.encode_float(12, p.z)
	b.encode_half(16, q.x)
	b.encode_half(18, q.y)
	b.encode_half(20, q.z)
	b.encode_half(22, q.w)
	b.encode_half(24, v.x)
	b.encode_half(26, v.y)
	b.encode_half(28, v.z)
	for i in 4:
		b.encode_u8(30 + i, clampi(roundi(drone.model.motors[i].speed * 200.0), 0, 255))
	b.encode_u8(34, 1 if drone.armed else 0)
	return b


## Keeps the last second. Samples: [time of the sender (s), position, attitude, velocity, motors, armed, bytes]
static func add_state(p: Pilot, b: PackedByteArray) -> void:
	var time := b.decode_u32(0) / 1000.0
	var at := Vector3(b.decode_float(4), b.decode_float(8), b.decode_float(12))
	var q := Quaternion(b.decode_half(16), b.decode_half(18), b.decode_half(20), b.decode_half(22))
	var v := Vector3(b.decode_half(24), b.decode_half(26), b.decode_half(28))
	if not at.is_finite() or not q.is_finite() or not v.is_finite() or at.length() > 20000.0 or q.length_squared() < 0.5:
		return
	if not p.samples.is_empty():
		var last: float = p.samples.back()[0]
		if time <= last and time > last - 5.0:
			return              # overtaken on the way
		if time <= last - 5.0 or time > last + 5.0:
			p.samples.clear()   # another flight
			p.offset = INF
	# The quickest message shows best how far the clocks are apart; slowly forget it again.
	var gap := Time.get_ticks_msec() / 1000.0 - time
	p.offset = gap if gap < p.offset or absf(gap - p.offset) > 2.0 else lerpf(p.offset, gap, 0.004)
	p.samples.append([time, at, q.normalized(), v, [b.decode_u8(30) / 200.0, b.decode_u8(31) / 200.0, b.decode_u8(32) / 200.0, b.decode_u8(33) / 200.0], b.decode_u8(34) == 1, b])
	while p.samples.size() > 40:
		p.samples.pop_front()


func _describe() -> Dictionary:
	return {"name": pilots[0].name if pilots.has(0) else "", "pilots": pilots.size(), "most": MAX_PILOTS, "racing": stage != Stage.LOBBY, "version": get_version()}
