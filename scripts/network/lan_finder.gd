class_name LanFinder
extends Node
## Finds rooms in the local network. Whoever looks for one asks everybody; whoever has one
## answers. Asking this way round needs no open port on the computer that looks.

signal found

const PORT := 47812
const QUESTION := "FPV Academy: rooms?"
const ANSWER := "FPV Academy: room"
const INTERVAL := 1.0
const FORGET := 4.0           # s without an answer

static var port := PORT

## address -> {name, pilots, most, racing, version, port, seen}
var rooms := {}

var _socket: PacketPeerUDP
var _describe := Callable()
var _room_port := 0
var _asking := false
var _wait := 0.0


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS


## Answers questions with what describe returns.
func answer(room_port: int, describe: Callable) -> void:
	stop()
	_socket = PacketPeerUDP.new()
	_room_port = room_port
	_describe = describe
	if _socket.bind(port, "0.0.0.0") != OK:
		_socket = null          # the address can still be typed in


func search() -> void:
	stop()
	_socket = PacketPeerUDP.new()
	if _socket.bind(0, "0.0.0.0") != OK:
		_socket = null
		return
	_socket.set_broadcast_enabled(true)
	_asking = true
	_wait = 0.0


func is_searching() -> bool:
	return _asking


func stop() -> void:
	if _socket != null:
		_socket.close()
	_socket = null
	_asking = false
	_describe = Callable()
	rooms.clear()


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	if _socket == null:
		return
	if _asking:
		_wait -= delta
		if _wait <= 0.0:
			_wait = INTERVAL
			_ask()
	while _socket != null and _socket.get_available_packet_count() > 0:
		var bytes := _socket.get_packet()
		var address := _socket.get_packet_ip()
		if _asking:
			_read_answer(address, bytes)
		elif bytes.size() < 64 and bytes.get_string_from_utf8() == QUESTION:
			_socket.set_dest_address(address, _socket.get_packet_port())
			_socket.put_packet(JSON.stringify(_describe.call().merged({"app": ANSWER, "port": _room_port})).to_utf8_buffer())


func _ask() -> void:
	var question := QUESTION.to_utf8_buffer()
	for address in get_targets():
		_socket.set_dest_address(address, port)
		_socket.put_packet(question)
	var now := Time.get_ticks_msec()
	for address: String in rooms.keys():
		if now - int(rooms[address]["seen"]) > FORGET * 1000.0:
			rooms.erase(address)
			found.emit()


## Everybody, the usual group of every network card, and this computer itself.
static func get_targets() -> PackedStringArray:
	var targets := PackedStringArray(["127.0.0.1", "255.255.255.255"])
	for a in LanRoom.get_addresses():
		targets.append(a.left(a.rfind(".")) + ".255")
	return targets


func _read_answer(address: String, bytes: PackedByteArray) -> void:
	if bytes.size() > 1024:
		return
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return
	var d: Dictionary = json.data
	if d.get("app") != ANSWER or not d.get("name") is String or not d.get("pilots") is float or not d.get("most") is float \
			or not d.get("racing") is bool or not d.get("version") is String or not d.get("port") is float:
		return
	# The own room answers on every address of this computer; one is enough.
	if address == "127.0.0.1" and not LanRoom.get_addresses().is_empty():
		var others := rooms.keys().filter(func(a: String) -> bool: return a in LanRoom.get_addresses())
		if not others.is_empty():
			return
	elif address in LanRoom.get_addresses():
		rooms.erase("127.0.0.1")
	rooms[address] = {"name": LanRoom.clean_name(d["name"]), "pilots": int(d["pilots"]), "most": int(d["most"]), "racing": d["racing"],
		"version": d["version"].left(16), "port": int(d["port"]), "seen": Time.get_ticks_msec()}
	found.emit()
